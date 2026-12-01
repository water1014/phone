import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_focus_lock_bridge.dart';
import 'app_focus_lock_messages.dart';

const _key = 'xiaowo.app_focus_locks.v1';

class _FocusLock {
  const _FocusLock({required this.packageName, required this.appName, required this.until, required this.note, this.messages = const [], this.mode = 'normal', this.unlockRequestedAt});
  final String packageName;
  final String appName;
  final DateTime until;
  final String note;
  final List<String> messages;
  final String mode;
  final DateTime? unlockRequestedAt;
  Map<String, dynamic> toJson() => {'packageName': packageName, 'appName': appName, 'until': until.toIso8601String(), 'note': note, 'messages': messages, 'mode': mode, 'unlockRequestedAt': unlockRequestedAt?.toIso8601String()};
  factory _FocusLock.fromJson(Map<String, dynamic> json) => _FocusLock(
    packageName: json['packageName']?.toString() ?? '',
    appName: json['appName']?.toString() ?? '',
    until: DateTime.tryParse(json['until']?.toString() ?? '') ?? DateTime.now(),
    note: json['note']?.toString() ?? '',
    messages: (json['messages'] as List? ?? const []).map((item) => item.toString()).where((item) => item.trim().isNotEmpty).toList(),
    mode: json['mode']?.toString() == 'strict' ? 'strict' : 'normal',
    unlockRequestedAt: DateTime.tryParse(json['unlockRequestedAt']?.toString() ?? ''),
  );
}

class AppFocusLockPage extends StatefulWidget {
  const AppFocusLockPage({super.key});
  @override
  State<AppFocusLockPage> createState() => _AppFocusLockPageState();
}

class _AppFocusLockPageState extends State<AppFocusLockPage> {
  final _app = TextEditingController();
  final _package = TextEditingController();
  final _note = TextEditingController(text: '先歇一会儿，我想和你说说话。');
  List<_FocusLock> _locks = [];
  int _minutes = 60;
  bool _strictMode = false;
  Timer? _refreshTicker;
  bool _loading = true;
  bool _serviceEnabled = false;
  bool _checkingService = false;

  @override
  void initState() { super.initState(); _load(); _refreshService(); _refreshTicker = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); }); }
  @override
  void dispose() { _refreshTicker?.cancel(); _app.dispose(); _package.dispose(); _note.dispose(); super.dispose(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    try {
      _locks = raw == null ? [] : (jsonDecode(raw) as List).whereType<Map>().map((e) => _FocusLock.fromJson(Map<String, dynamic>.from(e))).where((e) => e.until.isAfter(DateTime.now())).toList();
    } catch (_) { _locks = []; }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_locks.map((e) => e.toJson()).toList()));
  }

  Future<void> _refreshService() async {
    setState(() => _checkingService = true);
    try {
      final enabled = await AppFocusLockBridge.isFocusLockServiceEnabled();
      if (mounted) setState(() => _serviceEnabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _serviceEnabled = false);
    } finally {
      if (mounted) setState(() => _checkingService = false);
    }
  }

  Future<void> _openAccessibilitySettings() async {
    try {
      await AppFocusLockBridge.openAccessibilitySettings();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法打开无障碍设置：$error')),
        );
      }
    }
  }

  Future<void> _chooseInstalledApp() async {
    try {
      final apps = await AppFocusLockBridge.listLaunchableApps();
      if (!mounted) return;
      final selected = await showModalBottomSheet<FocusLockInstalledApp>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * .72,
            child: Column(children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('选择手机应用', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              Expanded(child: apps.isEmpty
                ? const Center(child: Text('没有读取到可启动的应用'))
                : ListView.separated(
                    itemCount: apps.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 58),
                    itemBuilder: (_, index) {
                      final app = apps[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFF0F1F3),
                          child: Icon(Icons.apps_rounded, color: Color(0xFF555B65)),
                        ),
                        title: Text(app.name, style: const TextStyle(fontSize: 13)),
                        subtitle: Text(app.packageName, style: const TextStyle(fontSize: 10)),
                        onTap: () => Navigator.pop(sheetContext, app),
                      );
                    },
                  )),
            ]),
          ),
        ),
      );
      if (selected != null && mounted) {
        _app.text = selected.name;
        _package.text = selected.packageName;
        setState(() {});
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('读取已安装应用失败：$error')),
        );
      }
    }
  }

  Future<void> _add() async {
    final app = _app.text.trim(), pkg = _package.text.trim();
    if (app.isEmpty || pkg.isEmpty || !pkg.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写应用名称和正确的包名')));
      return;
    }
    final messages = await AppFocusLockMessages.generate(appName: app, reference: _note.text);
    if (!mounted) return;
    setState(() {
      _locks.removeWhere((e) => e.packageName == pkg);
      _locks.add(_FocusLock(packageName: pkg, appName: app, until: DateTime.now().add(Duration(minutes: _minutes)), note: _note.text.trim(), messages: messages, mode: _strictMode ? 'strict' : 'normal'));
      _app.clear(); _package.clear();
    });
    await _save();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove(_FocusLock item) async {
    if (item.mode == 'strict') {
      final requestedAt = item.unlockRequestedAt;
      if (requestedAt == null) {
        final now = DateTime.now();
        setState(() {
          final index = _locks.indexWhere((e) => e.packageName == item.packageName);
          if (index >= 0) {
            _locks[index] = _FocusLock(packageName: item.packageName, appName: item.appName, until: item.until, note: item.note, messages: item.messages, mode: item.mode, unlockRequestedAt: now);
          }
        });
        await _save();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已申请解除。5 分钟冷静期结束后，可以再次点击确认解除。')));
        return;
      }
      final availableAt = requestedAt.add(const Duration(minutes: 5));
      if (DateTime.now().isBefore(availableAt)) {
        final left = availableAt.difference(DateTime.now());
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('严格锁还在冷静期，请再等 ${left.inMinutes + 1} 分钟。')));
        return;
      }
    }
    setState(() => _locks.removeWhere((e) => e.packageName == item.packageName));
    await _save();
  }

  String _remaining(DateTime until) {
    final d = until.difference(DateTime.now());
    if (d.inHours > 0) return '剩余 ${d.inHours}小时${d.inMinutes.remainder(60)}分钟';
    return '剩余 ${d.inMinutes.clamp(1, 59)}分钟';
  }

  void _showAdd() {
    showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Colors.white, builder: (context) => StatefulBuilder(builder: (context, setSheet) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        const Text('添加专注锁', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _chooseInstalledApp, icon: const Icon(Icons.apps_rounded), label: const Text('从手机已安装应用中选择'))),
        TextField(controller: _app, decoration: const InputDecoration(labelText: '应用名称', hintText: '例如：抖音')),
        TextField(controller: _package, decoration: const InputDecoration(labelText: '应用包名', hintText: '例如：com.ss.android.ugc.aweme')),
        const SizedBox(height: 12),
        const Text('锁定模式', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('普通专注锁'), selected: !_strictMode, onSelected: (_) => setSheet(() => _strictMode = false)),
          ChoiceChip(label: const Text('严格锁 · 5 分钟冷静期'), selected: _strictMode, onSelected: (_) => setSheet(() => _strictMode = true)),
        ]),
        const SizedBox(height: 12),
        const Text('锁定时长', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        Wrap(spacing: 8, children: [
          for (final v in [15, 30, 60, 120, 360, 1440])
            ChoiceChip(
              label: Text(v == 1440 ? '直到明天' : v >= 60 ? '${v ~/ 60}小时' : '$v分钟'),
              selected: _minutes == v,
              onSelected: (_) => setSheet(() => _minutes = v),
            ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLines: 2, decoration: const InputDecoration(labelText: '宋祁的拦截语气参考', hintText: '可留空，由宋祁临场发挥')),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _add, child: const Text('添加锁定'))),
      ])),
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F4F6),
    appBar: AppBar(title: const Text('应用专注锁'), centerTitle: true, backgroundColor: const Color(0xFFF4F4F6), surfaceTintColor: Colors.transparent),
    floatingActionButton: FloatingActionButton.extended(onPressed: _showAdd, icon: const Icon(Icons.add), label: const Text('锁定应用')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(18), children: [
      Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE7E7EA))), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('把想暂时远离的应用交给宋祁', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        SizedBox(height: 6),
        Text('锁定时间内打开应用时，将由宋祁出现提醒。拦截卡片的文字会结合当时情境变化，不使用一条固定文案。', style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF777B83))),
      ])),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE7E7EA))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.shield_outlined, size: 19),
            const SizedBox(width: 8),
            const Expanded(child: Text('系统拦截服务', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            Text(_checkingService ? '检查中' : _serviceEnabled ? '已开启' : '未开启',
              style: TextStyle(fontSize: 11, color: _serviceEnabled ? const Color(0xFF39734A) : const Color(0xFF858A92))),
          ]),
          const SizedBox(height: 6),
          const Text('开启无障碍服务后，才能在你打开被锁定的应用时显示宋祁的拦截卡片。', style: TextStyle(fontSize: 11, height: 1.55, color: Color(0xFF777B83))),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _openAccessibilitySettings, child: const Text('前往开启'))),
            const SizedBox(width: 8),
            IconButton(onPressed: _refreshService, tooltip: '刷新状态', icon: const Icon(Icons.refresh_rounded)),
          ]),
        ]),
      ),
      const SizedBox(height: 18),
      Row(children: [const Text('正在锁定', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)), const Spacer(), Text('${_locks.length} 个应用', style: const TextStyle(fontSize: 12, color: Color(0xFF858A92)))]),
      const SizedBox(height: 9),
      if (_locks.isEmpty) Container(padding: const EdgeInsets.symmetric(vertical: 30), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: const Text('还没有锁定应用', style: TextStyle(color: Color(0xFF999DA4), fontSize: 13))),
      for (final item in _locks) Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE7E7EA))), child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: const Color(0xFFF0F1F3), borderRadius: BorderRadius.circular(11)), child: const Icon(Icons.lock_outline_rounded, size: 19)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.appName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), const SizedBox(height: 4), Text(_remaining(item.until), style: const TextStyle(fontSize: 11, color: Color(0xFF858A92)))])),
        TextButton(
          onPressed: item.mode == 'strict' && item.unlockRequestedAt != null && item.unlockRequestedAt!.add(const Duration(minutes: 5)).isAfter(DateTime.now()) ? null : () => _remove(item),
          child: Text(item.mode != 'strict' ? '解除' : item.unlockRequestedAt == null ? '申请解除' : item.unlockRequestedAt!.add(const Duration(minutes: 5)).isAfter(DateTime.now()) ? '冷静中' : '确认解除'),
        ),
      ])),
      const SizedBox(height: 80),
    ]),
  );
}
