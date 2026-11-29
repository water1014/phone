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

class _SettingsPageState extends State<SettingsPage> {
  final _myName = TextEditingController();
  final _partnerName = TextEditingController();
  DateTime _relationshipDate = DateTime(2026, 10, 28);
  bool _loading = true;
  bool _savingProfile = false;
  bool _loadingStorage = false;
  int _selectedTab = -1;
  String _apiProvider = '尚未读取';
  String _apiModel = '';
  String _apiUrl = '';
  bool _apiConfigured = false;
  String _documentsSize = '计算中…';
  String _cacheSize = '计算中…';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _myName.dispose();
    _partnerName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await ChatPreferenceStore.load();
    final prefs = await SharedPreferences.getInstance();
    final chat = ChatPreferenceStore.value.value;
    final date = DateTime.tryParse(prefs.getString('xw_loveDate') ?? '');
    final api = await ChatApiConfigStore.load();
    if (!mounted) return;
    setState(() {
      _myName.text = chat.myName;
      _partnerName.text = chat.partnerName;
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
    await prefs.setString('xw_loveDate', _relationshipDate.toIso8601String().substring(0, 10));
    if (!mounted) return;
    setState(() => _savingProfile = false);
    _notice('档案已保存');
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
      title: Text(_selectedTab < 0 ? '设置' : _detailTitle(_selectedTab), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
      automaticallyImplyLeading: false,
      leading: _selectedTab < 0 ? null : IconButton(
        icon: const Icon(Icons.chevron_left_rounded, color: _ink, size: 27),
        onPressed: () => setState(() => _selectedTab = -1),
        tooltip: '返回设置',
      ),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _selectedTab < 0 ? _settingsHome() : _selectedTabContent(),
          ),
  );

  String _detailTitle(int index) => switch (index) {
    0 => '外观',
    1 => '个人档案',
    2 => 'AI 连接',
    3 => '提示词与世界书',
    _ => '数据与备份',
  };

  Widget _settingsHome() => ListView(
    key: const PageStorageKey<String>('settings-home'),
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
    children: [
      _profileHeader(),
      const Padding(
        padding: EdgeInsets.fromLTRB(5, 5, 5, 9),
        child: Text('偏好设置', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _muted)),
      ),
      _homeGroup([
        _homeRow(Icons.palette_outlined, '外观', onTap: () => setState(() => _selectedTab = 0)),
        _homeRow(Icons.person_outline_rounded, '个人档案', onTap: () => setState(() => _selectedTab = 1)),
      ]),
      const Padding(
        padding: EdgeInsets.fromLTRB(5, 15, 5, 9),
        child: Text('AI 与聊天', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _muted)),
      ),
      _homeGroup([
        _homeRow(Icons.hub_outlined, 'AI 连接', onTap: () => setState(() => _selectedTab = 2)),
        _homeRow(Icons.tune_rounded, '提示词管理', onTap: () => context.push('/prompt-manager')),
        _homeRow(Icons.menu_book_outlined, '世界书', onTap: () => context.push('/worldbook')),
        _homeRow(Icons.extension_outlined, 'MCP 工具', onTap: () => context.push('/mcp')),
      ]),
      const Padding(
        padding: EdgeInsets.fromLTRB(5, 15, 5, 9),
        child: Text('数据与内容', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _muted)),
      ),
      _homeGroup([
        _homeRow(Icons.auto_awesome_outlined, '记忆管理', onTap: () => context.push('/memory')),
        _homeRow(Icons.folder_open_outlined, '文件仓库', onTap: () => context.push('/workspace')),
        _homeRow(Icons.storage_outlined, '数据与备份', onTap: () => setState(() => _selectedTab = 4)),
      ]),
      const Padding(
        padding: EdgeInsets.only(top: 18),
        child: Center(child: Text('XIAOWO  ·  SETTINGS', style: TextStyle(fontSize: 9, letterSpacing: 1.4, color: Color(0xFFB2B5BB)))),
      ),
    ],
  );

  Widget _homeGroup(List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: _line),
    ),
    child: Column(children: [
      for (var i = 0; i < children.length; i++) ...[
        children[i],
        if (i != children.length - 1)
          const Padding(
            padding: EdgeInsets.only(left: 48),
            child: Divider(height: 1, thickness: .7, color: _line),
          ),
      ],
    ]),
  );

  Widget _homeRow(IconData icon, String title, {required VoidCallback onTap}) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(children: [
          SizedBox(width: 24, child: Icon(icon, size: 19, color: const Color(0xFF62666D))),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink))),
          const Icon(Icons.chevron_right_rounded, size: 19, color: Color(0xFFB7BAC0)),
        ]),
      ),
    ),
  );

  Widget _profileHeader() => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () => setState(() => _selectedTab = 1),
      borderRadius: BorderRadius.circular(15),
      child: Container(
        margin: const EdgeInsets.only(bottom: 19),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _line),
        ),
        child: Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.tune_rounded, size: 23, color: _ink),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_myName.text.isEmpty ? '我' : _myName.text}  ·  ${_partnerName.text.isEmpty ? '宋祁' : _partnerName.text}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 4),
            const Text('小窝偏好、关系档案与应用管理', style: TextStyle(fontSize: 10, color: _muted)),
          ])),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB7BAC0), size: 19),
        ]),
      ),
    ),
  );

  Widget _sectionTabs() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: SingleChildScrollView(
        key: const PageStorageKey<String>('settings-section-tabs'),
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          _tabItem('外观', 0, Icons.palette_outlined),
          _tabItem('档案', 1, Icons.person_outline_rounded),
          _tabItem('AI连接', 2, Icons.hub_outlined),
          _tabItem('提示词', 3, Icons.edit_note_rounded),
          _tabItem('数据', 4, Icons.storage_outlined),
        ]),
      ),
    ),
  );

  Widget _tabItem(String label, int index, IconData icon) {
    final selected = _selectedTab == index;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 66,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
          decoration: BoxDecoration(
            color: selected ? _ink : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: selected ? Colors.white : _muted),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : _muted,
            )),
          ]),
        ),
      ),
    );
  }

  Widget _selectedTabContent() => switch (_selectedTab) {
    0 => _appearanceTab(),
    1 => _profileTab(),
    2 => _connectionTab(),
    3 => _promptsTab(),
    _ => _dataTab(),
  };

  Widget _pageList(List<Widget> children) => ListView(
    key: PageStorageKey<String>('settings-tab-$_selectedTab'),
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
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
    _group('联系人与角色', '每位联系人自己的聊天人设、外貌与生图提示词，都在联系人资料中统一编辑。', [
      _rowAction(Icons.people_outline_rounded, '联系人管理', '编辑联系人资料、聊天人设、固定外貌与生图提示词', () => context.push('/contacts')),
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
    _group('提示词管理', '集中管理内置规则和你自己添加的提示词。它们按顺序注入聊天请求，可单独编辑、启用、禁用或删除。', [
      _rowAction(Icons.tune_rounded, '打开提示词管理', '管理内置提示词、添加自定义规则与调整注入顺序', () => context.push('/prompt-manager')),
    ]),
    _group('世界观资料', '世界书用于补充角色之外的世界背景和规则，与提示词管理完全独立。', [
      _rowAction(Icons.menu_book_outlined, '世界书', '世界观、地点、人物关系与关键词触发', () => context.push('/worldbook')),
    ]),
  ]);

  Widget _dataTab() => _pageList([
    _group('本机存储', '统计应用文件目录与系统临时缓存，不包含 Android 系统私有缓存之外的数据。', [
      _infoLine('应用文件', _documentsSize),
      _infoLine('临时缓存', _cacheSize),
      _rowAction(Icons.refresh_rounded, '刷新存储统计', '重新计算本机目录大小', _refreshStorage, value: _loadingStorage ? '计算中' : '刷新'),
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(10)),
        child: const Text('暂不开放一键清理缓存，避免误删正在使用的临时图片或媒体文件。', style: TextStyle(fontSize: 10, height: 1.5, color: _muted)),
      ),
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
