import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_settings.dart';
import '../../app/widgets/app_side_drawer.dart';
import '../chat/chat_api_client.dart';
import '../chat/chat_preferences.dart';

const _page = Color(0xFFF2F2F7);
const _ink = Color(0xFF202124);
const _muted = Color(0xFF858A92);
const _line = Color(0xFFE7E8EC);
const _soft = Color(0xFFF6F6F8);

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _myName = TextEditingController();
  final _partnerName = TextEditingController();
  final _globalPrompt = TextEditingController();
  DateTime _relationshipDate = DateTime(2026, 10, 28);
  bool _loading = true;
  bool _savingProfile = false;
  bool _savingPrompt = false;
  bool _loadingStorage = false;
  String _apiProvider = '尚未读取';
  String _apiModel = '';
  String _apiUrl = '';
  bool _apiConfigured = false;
  String _documentsSize = '计算中…';
  String _cacheSize = '计算中…';

  static const _tabNames = ['外观', '档案', 'AI连接', '提示词', '数据'];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _tabNames.length, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _myName.dispose();
    _partnerName.dispose();
    _globalPrompt.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await ChatPreferenceStore.load();
    final prefs = await SharedPreferences.getInstance();
    final chat = ChatPreferenceStore.value.value;
    final date = DateTime.tryParse(prefs.getString('profile.relationshipStartDate') ?? '');
    final api = await ChatApiConfigStore.load();
    if (!mounted) return;
    setState(() {
      _myName.text = chat.myName;
      _partnerName.text = chat.partnerName;
      _globalPrompt.text = chat.additionalSystemPrompt;
      _relationshipDate = date ?? DateTime(2026, 10, 28);
      _apiProvider = switch (api.provider) {
        'opencode' => 'OpenCode Go',
        'openai' => 'OpenAI 兼容接口',
        _ => 'DeepSeek 官方',
      };
      _apiModel = api.model;
      _apiUrl = api.baseUrl;
      _apiConfigured = api.apiKey.trim().isNotEmpty && api.baseUrl.trim().isNotEmpty && api.model.trim().isNotEmpty;
      _loading = false;
    });
    _refreshStorage();
  }

  Future<void> _saveProfile() async {
    if (_savingProfile) return;
    setState(() => _savingProfile = true);
    final chat = ChatPreferenceStore.value.value;
    await ChatPreferenceStore.update(chat.copyWith(
      myName: _myName.text.trim().isEmpty ? '我' : _myName.text.trim(),
      partnerName: _partnerName.text.trim().isEmpty ? '宋祁' : _partnerName.text.trim(),
    ));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile.relationshipStartDate', _relationshipDate.toIso8601String());
    if (!mounted) return;
    setState(() => _savingProfile = false);
    _notice('档案已保存');
  }

  Future<void> _savePrompt() async {
    if (_savingPrompt) return;
    setState(() => _savingPrompt = true);
    final chat = ChatPreferenceStore.value.value;
    await ChatPreferenceStore.update(chat.copyWith(additionalSystemPrompt: _globalPrompt.text));
    if (!mounted) return;
    setState(() => _savingPrompt = false);
    _notice('全局提示词已保存');
  }

  Future<void> _pickRelationshipDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _relationshipDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
      helpText: '选择关系开始日期',
      confirmText: '确定',
      cancelText: '取消',
    );
    if (picked != null && mounted) setState(() => _relationshipDate = picked);
  }

  String _dateText(DateTime date) =>
      '${date.year}年${date.month.toString().padLeft(2, '0')}月${date.day.toString().padLeft(2, '0')}日';

  Future<void> _refreshStorage() async {
    if (_loadingStorage) return;
    setState(() => _loadingStorage = true);
    try {
      final docs = await getApplicationDocumentsDirectory();
      final temp = await getTemporaryDirectory();
      final docsBytes = await _directoryBytes(docs);
      final tempBytes = await _directoryBytes(temp);
      if (!mounted) return;
      setState(() {
        _documentsSize = _formatBytes(docsBytes);
        _cacheSize = _formatBytes(tempBytes);
        _loadingStorage = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _documentsSize = '暂不可用';
        _cacheSize = '暂不可用';
        _loadingStorage = false;
      });
    }
  }

  Future<int> _directoryBytes(Directory directory) async {
    if (!await directory.exists()) return 0;
    var total = 0;
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理临时缓存？'),
        content: const Text('只清理系统临时目录，不会删除聊天记录、记忆、联系人、世界书或仓库文件。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('清理缓存')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final temp = await getTemporaryDirectory();
      if (await temp.exists()) {
        await for (final entity in temp.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      await _refreshStorage();
      if (mounted) _notice('临时缓存已清理');
    } catch (error) {
      if (mounted) _notice('清理失败：$error');
    }
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _page,
    drawer: const AppSideDrawer(active: 'settings'),
    appBar: AppBar(
      backgroundColor: _page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      title: const Text('设置', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : Column(children: [
            Container(
              color: _page,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: _line)),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: _ink,
                unselectedLabelColor: _muted,
                labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                labelPadding: const EdgeInsets.symmetric(horizontal: 15),
                tabs: [for (final name in _tabNames) Tab(height: 37, text: name)],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _appearanceTab(),
                  _profileTab(),
                  _connectionTab(),
                  _promptsTab(),
                  _dataTab(),
                ],
              ),
            ),
          ]),
  );

  Widget _pageList(List<Widget> children) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
    children: children,
  );

  Widget _group(String title, String subtitle, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 13),
    padding: const EdgeInsets.fromLTRB(15, 14, 15, 13),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: _line),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(fontSize: 10, height: 1.5, color: _muted)),
      ],
      const SizedBox(height: 12),
      ...children,
    ]),
  );

  Widget _rowAction(IconData icon, String title, String subtitle, VoidCallback onTap, {String? value}) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          width: 31,
          height: 31,
          decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(9)),
          child: Icon(icon, size: 16, color: const Color(0xFF62666D)),
        ),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _ink)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(fontSize: 10, height: 1.4, color: _muted)),
          ],
        ])),
        if (value != null) ...[
          const SizedBox(width: 8),
          Text(value, style: const TextStyle(fontSize: 10, color: _muted)),
        ],
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFB7BAC0)),
      ]),
    ),
  );

  Widget _appearanceTab() => ValueListenableBuilder<AppSettings>(
    valueListenable: AppSettingsStore.value,
    builder: (context, settings, _) => _pageList([
      _group('主题模式', '控制应用主题基调。部分独立页面仍在逐步适配深色模式。', [
        Wrap(spacing: 7, runSpacing: 7, children: [
          _choice('跟随系统', settings.themeMode == 'system', () => AppSettingsStore.update(settings.copyWith(themeMode: 'system'))),
          _choice('浅色', settings.themeMode == 'light', () => AppSettingsStore.update(settings.copyWith(themeMode: 'light'))),
          _choice('深色', settings.themeMode == 'dark', () => AppSettingsStore.update(settings.copyWith(themeMode: 'dark'))),
        ]),
      ]),
      _group('全局文字', '调整应用主题文字比例，不改变聊天记录原文。', [
        Row(children: [
          const Expanded(child: Text('界面文字大小', style: TextStyle(fontSize: 12, color: _ink))),
          Text('${(settings.fontScale * 100).round()}%', style: const TextStyle(fontSize: 11, color: _muted)),
        ]),
        Slider(
          value: settings.fontScale,
          min: .85,
          max: 1.2,
          divisions: 7,
          onChanged: (value) => AppSettingsStore.update(settings.copyWith(fontScale: value)),
        ),
        const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('较小', style: TextStyle(fontSize: 10, color: _muted)),
          Text('较大', style: TextStyle(fontSize: 10, color: _muted)),
        ]),
      ]),
      _group('聊天外观', '聊天气泡、背景和输入框有独立的细节设置。', [
        _rowAction(Icons.chat_bubble_outline_rounded, '打开聊天外观', '气泡、背景、颜色、圆角与排版', () => context.push('/chat/settings/beautify')),
        _rowAction(Icons.tune_rounded, '打开聊天设置', '头像、昵称、时间、输入和回复方式', () => context.push('/chat/settings')),
      ]),
    ]),
  );

  Widget _choice(String title, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(title),
    selected: selected,
    onSelected: (_) => onTap(),
    showCheckmark: false,
    labelStyle: TextStyle(fontSize: 11, color: selected ? Colors.white : _ink, fontWeight: FontWeight.w500),
    selectedColor: _ink,
    backgroundColor: _soft,
    side: BorderSide(color: selected ? _ink : _line),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
  );

  Widget _profileTab() => _pageList([
    _group('个人资料', '这里管理聊天中显示的昵称。', [
      _textEditor('我的昵称', _myName, '例如：我'),
      _textEditor('宋祁的聊天显示名', _partnerName, '例如：宋祁'),
      _primaryButton(_savingProfile ? '保存中…' : '保存档案', _savingProfile ? null : _saveProfile),
    ]),
    _group('关系纪念日', '用于记录你们开始相伴的日期。', [
      _rowAction(Icons.favorite_border_rounded, '关系开始日期', _dateText(_relationshipDate), _pickRelationshipDate, value: '修改'),
      _primaryButton('保存关系日期', _savingProfile ? null : _saveProfile),
    ]),
    _group('角色资料', '宋祁和其他联系人的人物设定独立保存。', [
      _rowAction(Icons.person_pin_circle_outlined, '角色与外貌设定', '聊天人设、固定外貌、生图正反向提示词', () => context.push('/persona')),
      _rowAction(Icons.people_outline_rounded, '联系人管理', '联系人、NPC 与独立会话', () => context.push('/contacts')),
    ]),
  ]);

  Widget _textEditor(String label, TextEditingController controller, String hint) => Padding(
    padding: const EdgeInsets.only(bottom: 11),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: _ink)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          filled: true,
          fillColor: _soft,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
        style: const TextStyle(fontSize: 12, color: _ink),
      ),
    ]),
  );

  Widget _connectionTab() => _pageList([
    _group('当前 AI 连接', '聊天模型接口与密钥由独立安全配置页管理。', [
      Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: _apiConfigured ? const Color(0xFF4D9A71) : const Color(0xFFD49A4A), shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(_apiConfigured ? '配置已填写' : '尚未完成配置', style: const TextStyle(fontSize: 11, color: _muted)),
      ]),
      const SizedBox(height: 9),
      _infoLine('服务商', _apiProvider),
      _infoLine('模型', _apiModel.isEmpty ? '未设置' : _apiModel),
      _infoLine('接口地址', _apiUrl.isEmpty ? '未设置' : _apiUrl),
      const SizedBox(height: 8),
      _primaryButton('管理 AI 连接', () async {
        await context.push('/chat/settings/connection');
        final api = await ChatApiConfigStore.load();
        if (!mounted) return;
        setState(() {
          _apiProvider = switch (api.provider) {
            'opencode' => 'OpenCode Go',
            'openai' => 'OpenAI 兼容接口',
            _ => 'DeepSeek 官方',
          };
          _apiModel = api.model;
          _apiUrl = api.baseUrl;
          _apiConfigured = api.apiKey.trim().isNotEmpty && api.baseUrl.trim().isNotEmpty && api.model.trim().isNotEmpty;
        });
      }),
    ]),
    _group('工具与扩展', 'MCP 工具配置不会与聊天模型接口混为一处。', [
      _rowAction(Icons.extension_outlined, 'MCP 工具管理', '本机工具、远程服务与调用记录', () => context.push('/mcp')),
    ]),
  ]);

  Widget _infoLine(String title, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 70, child: Text(title, style: const TextStyle(fontSize: 10, color: _muted))),
      Expanded(child: Text(value, style: const TextStyle(fontSize: 10, color: _ink), maxLines: 2, overflow: TextOverflow.ellipsis)),
    ]),
  );

  Widget _promptsTab() => _pageList([
    _group('全局补充提示词', '对所有聊天生效的额外规则。角色专属人设请在角色设定页编辑。', [
      TextField(
        controller: _globalPrompt,
        minLines: 7,
        maxLines: 14,
        textAlignVertical: TextAlignVertical.top,
        decoration: InputDecoration(
          hintText: '例如：回复时优先保持自然对话，不要擅自替我做决定……',
          hintStyle: const TextStyle(fontSize: 11, color: Color(0xFFB5B8BE)),
          filled: true,
          fillColor: _soft,
          contentPadding: const EdgeInsets.all(12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide.none),
        ),
        style: const TextStyle(fontSize: 12, height: 1.55, color: _ink),
      ),
      const SizedBox(height: 11),
      _primaryButton(_savingPrompt ? '保存中…' : '保存全局提示词', _savingPrompt ? null : _savePrompt),
    ]),
    _group('独立设定', '这些内容有各自的存储位置，不会互相覆盖。', [
      _rowAction(Icons.person_pin_circle_outlined, '角色人设与生图提示词', '每个联系人独立保存', () => context.push('/persona')),
      _rowAction(Icons.menu_book_outlined, '世界书', '世界观、地点、人物关系与关键词触发', () => context.push('/worldbook')),
    ]),
  ]);

  Widget _dataTab() => _pageList([
    _group('本机存储', '统计应用文件目录与系统临时缓存，不包含 Android 系统私有缓存之外的数据。', [
      _infoLine('应用文件', _documentsSize),
      _infoLine('临时缓存', _cacheSize),
      _rowAction(Icons.refresh_rounded, '刷新存储统计', '重新计算本机目录大小', _refreshStorage, value: _loadingStorage ? '计算中' : '刷新'),
      _rowAction(Icons.cleaning_services_outlined, '清理临时缓存', '只清理临时目录，不动聊天与资料', _clearCache),
    ]),
    _group('聊天与记忆数据', '原始聊天记录与长期记忆分开保存。编辑记忆不会删除原始聊天。', [
      _rowAction(Icons.auto_awesome_outlined, '记忆管理', '查看、编辑、锁定和追溯记忆', () => context.push('/memory')),
      _rowAction(Icons.folder_open_outlined, '文件仓库', '查看小窝生成和保存的文件', () => context.push('/workspace')),
    ]),
    _group('备份与恢复', '完整备份需要同时覆盖聊天档案、媒体文件、联系人、世界书、记忆和安全配置。', [
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(10)),
        child: const Text('完整备份与恢复尚未接通。这里暂不提供不完整的“备份”按钮，避免让你误以为所有聊天和图片都已安全打包。', style: TextStyle(fontSize: 10, height: 1.55, color: _muted)),
      ),
    ]),
  ]);

  Widget _primaryButton(String label, VoidCallback? onPressed) => SizedBox(
    width: double.infinity,
    height: 42,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFB9BBC0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}
