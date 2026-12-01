import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WakeupPage extends StatefulWidget {
  const WakeupPage({super.key});
  @override
  State<WakeupPage> createState() => _WakeupPageState();
}

class _WakeupPageState extends State<WakeupPage> {
  static const _stateKey = 'xiaowo.wakeup.state.v1';
  static const _eventsKey = 'xiaowo.wakeup.events.v1';
  double _drive = .45, _tone = .5, _drift = .2;
  bool _paused = true, _loading = true;
  List<Map<String, dynamic>> _events = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final state = jsonDecode(prefs.getString(_stateKey) ?? '{}') as Map;
      final events = jsonDecode(prefs.getString(_eventsKey) ?? '[]') as List;
      _drive = (state['drive'] as num?)?.toDouble() ?? .45;
      _tone = (state['tone'] as num?)?.toDouble() ?? .5;
      _drift = (state['drift'] as num?)?.toDouble() ?? .2;
      _paused = state['paused'] as bool? ?? true;
      _events = events.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).take(80).toList();
    } catch (_) { _events = []; }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save(String title, String detail) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_stateKey, jsonEncode({
      'drive': _drive, 'tone': _tone, 'drift': _drift, 'paused': _paused,
      'updatedAt': DateTime.now().toIso8601String(),
    }));
    _events.insert(0, {
      'time': DateTime.now().toIso8601String(), 'title': title, 'detail': detail,
    });
    if (_events.length > 80) _events = _events.take(80).toList();
    await prefs.setString(_eventsKey, jsonEncode(_events));
  }

  Future<void> _toggle() async {
    setState(() => _paused = !_paused);
    await _save(_paused ? '主动状态已暂停' : '主动状态已恢复',
      _paused ? '已暂停唤醒配置' : '已恢复配置，Android 后台调度尚未接入');
  }

  Future<void> _setValue(String key, double value) async {
    setState(() {
      if (key == 'Drive') _drive = value;
      if (key == 'Tone') _tone = value;
      if (key == 'Drift') _drift = value;
    });
    await _save('调整' + key, '当前值 ' + (value * 100).round().toString() + '%');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F4F6),
    appBar: AppBar(title: const Text('主动状态'), centerTitle: true,
      backgroundColor: const Color(0xFFF4F4F6), surfaceTintColor: Colors.transparent),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE6E7EA))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('唤醒状态', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              Text(_paused ? '已暂停' : '配置已开启',
                style: TextStyle(fontSize: 11, color: _paused ? Colors.black54 : const Color(0xFF39734A))),
            ]),
            const SizedBox(height: 8),
            const Text('Drive 是短期驱动力，Tone 是近期活跃底色，Drift 是带惯性的随机波动。它们影响唤醒倾向，不会强迫宋祁一定发消息。',
              style: TextStyle(fontSize: 12, height: 1.65, color: Color(0xFF777B83))),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _toggle,
              icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
              label: Text(_paused ? '恢复主动状态' : '暂停主动状态'),
            )),
          ]),
        ),
        const SizedBox(height: 14),
        _control('Drive', '短期激活驱动力', _drive),
        _control('Tone', '近期活跃底色', _tone),
        _control('Drift', '惯性随机波动', _drift),
        const SizedBox(height: 15),
        Row(children: [
          const Text('唤醒与行动记录', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(_events.length.toString() + ' 条', style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
        ]),
        const SizedBox(height: 8),
        if (_events.isEmpty)
          Container(padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: const Text('还没有记录。状态调整和暂停操作会保存在这里。',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Color(0xFF92969D)))),
        for (final event in _events)
          Container(
            margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
            child: Row(children: [
              const Icon(Icons.circle, size: 7, color: Color(0xFF777D87)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(event['title']?.toString() ?? '状态记录',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                if ((event['detail']?.toString() ?? '').isNotEmpty)
                  Text(event['detail'].toString(), style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
              ])),
              Text((event['time']?.toString() ?? '').replaceFirst('T', ' ').substring(0,
                (event['time']?.toString() ?? '').length >= 16 ? 16 : (event['time']?.toString() ?? '').length),
                style: const TextStyle(fontSize: 9, color: Color(0xFF999DA4))),
            ]),
          ),
        const SizedBox(height: 8),
        const Text('当前先保存状态和操作记录。真正的后台唤醒调度、随机门槛 Θ、自动行动及通知还需接入 Android 后台任务，不能仅靠页面定时器保证。',
          style: TextStyle(fontSize: 11, height: 1.6, color: Color(0xFF92969D))),
      ],
    ),
  );

  Widget _control(String name, String description, double value) => Container(
    margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
    child: Column(children: [
      Row(children: [
        Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Text(description, style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
        const Spacer(),
        Text((value * 100).round().toString() + '%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
      Slider(value: value.clamp(0, 1).toDouble(),
        onChanged: (v) => setState(() {
          if (name == 'Drive') _drive = v;
          if (name == 'Tone') _tone = v;
          if (name == 'Drift') _drift = v;
        }),
        onChangeEnd: (v) => _setValue(name, v)),
    ]),
  );
}
