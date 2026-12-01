import 'dart:async';
import 'package:flutter/material.dart';
import '../../app/widgets/app_side_drawer.dart';
import 'mcp_store.dart';
import '../device/device_control_bridge.dart';

const _ink = Color(0xFF171717);
const _muted = Color(0xFF888888);
const _line = Color(0xFFE5E5EA);
const _soft = Color(0xFFF2F2F7);

class McpPage extends StatefulWidget {
  const McpPage({super.key});
  @override
  State<McpPage> createState() => _McpPageState();
}

class _McpPageState extends State<McpPage> with WidgetsBindingObserver {
  int _tab = 0;
  bool _loading = true;
  String? _loadError;
  bool _confirmWrites = true;
  Map<String, bool> _toolSettings = {};
  List<McpServerRecord> _servers = [];
  List<McpCallRecord> _calls = [];
  String? _connectingId;
  String _toolQuery = '';
  String _callQuery = '';
  bool _accessibilityGranted = false;
  bool _notificationGranted = false;
  bool _permissionLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _loadDevicePermissions();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadDevicePermissions());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadDevicePermissions() async {
    if (mounted) setState(() => _permissionLoading = true);
    try {
      final values = await Future.wait([
        XiaowoDeviceControlBridge.accessibilityStatus(),
        XiaowoDeviceControlBridge.notificationAccessStatus(),
      ]);
      if (!mounted) return;
      setState(() {
        _accessibilityGranted = values[0] as bool;
        _notificationGranted = (values[1] as Map<String, dynamic>)['granted'] == true;
        _permissionLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _permissionLoading = false);
    }
  }

  Future<void> _openAccessibilitySettings() async {
    try {
      await XiaowoDeviceControlBridge.openAccessibilitySettings();
      _notice('请在系统设置中自行决定是否启用小窝无障碍服务');
    } catch (error) { _notice('无法打开无障碍设置：$error'); }
  }

  Future<void> _openNotificationSettings() async {
    try {
      await XiaowoDeviceControlBridge.openNotificationListenerSettings();
      _notice('请在系统设置中自行决定是否允许小窝读取通知');
    } catch (error) { _notice('无法打开通知使用权设置：$error'); }
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final values = await Future.wait([
        McpStore.loadServers(), McpStore.loadToolSettings(),
        McpStore.confirmWrites(), McpStore.loadCalls(),
      ]);
      if (!mounted) return;
      setState(() {
        _servers = values[0] as List<McpServerRecord>;
        _toolSettings = values[1] as Map<String, bool>;
        _confirmWrites = values[2] as bool;
        _calls = values[3] as List<McpCallRecord>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = error.toString();
      });
    }
  }

  bool _enabled(String name, {bool fallback = false}) => _toolSettings[name] ?? fallback;

  Future<void> _toggleTool(String name, bool enabled) async {
    try {
      await McpStore.setToolEnabled(name, enabled);
      if (mounted) setState(() => _toolSettings[name] = enabled);
    } catch (error) {
      if (mounted) _notice('更新工具设置失败：$error');
    }
  }

  Future<void> _addServer() async {
    final result = await showDialog<_ServerDraft>(
      context: context,
      builder: (_) => const _McpServerDialog(),
    );
    if (!mounted || result == null) return;
    final uri = Uri.tryParse(result.url);
    if (result.name.isEmpty || uri == null || !uri.hasScheme ||
        !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      _notice('请填写名称和有效的 HTTP / HTTPS MCP 地址');
      return;
    }
    final server = McpServerRecord(
      id: 'mcp_${DateTime.now().microsecondsSinceEpoch}',
      name: result.name,
      url: result.url,
    );
    try {
      if (result.secret.isNotEmpty) {
        await McpStore.saveServerSecret(server.id, result.secret);
      }
      if (!mounted) return;
      await _connect(server, addIfMissing: true);
    } catch (error) {
      if (mounted) _notice('保存 MCP 服务失败：$error');
    }
  }

  Future<void> _connect(McpServerRecord server, {bool addIfMissing = false}) async {
    if (!mounted) return;
    setState(() => _connectingId = server.id);
    try {
      final connected = await McpStore.connect(server);
      final next = [..._servers.where((item) => item.id != server.id), connected];
      await McpStore.saveServers(next);
      if (!mounted) return;
      setState(() => _servers = next);
      _notice('已连接 ${connected.name}，发现 ${connected.tools.length} 个工具');
    } catch (error) {
      final failed = server.copyWith(lastError: error.toString().replaceFirst('Exception: ', ''));
      final next = [..._servers.where((item) => item.id != server.id), if (addIfMissing) failed];
      try {
        await McpStore.saveServers(next);
        if (!mounted) return;
        setState(() => _servers = next);
      } catch (storageError) {
        if (mounted) _notice('连接失败，且无法保存错误状态：$storageError');
      }
      if (mounted) _notice('连接失败：${failed.lastError}');
    } finally {
      if (mounted) setState(() => _connectingId = null);
    }
  }

  Future<void> _toggleServer(McpServerRecord server, bool enabled) async {
    final next = _servers.map((item) => item.id == server.id ? item.copyWith(enabled: enabled) : item).toList();
    try {
      await McpStore.saveServers(next);
      if (mounted) setState(() => _servers = next);
    } catch (error) {
      if (mounted) _notice('更新 MCP 服务失败：$error');
    }
  }

  Future<void> _removeServer(McpServerRecord server) async {
    final confirmed = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('移除这个 MCP 服务？'),
      content: Text('将移除「${server.name}」及其工具列表。不会影响服务端的数据。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('移除')),
      ],
    ));
    if (confirmed != true) return;
    final next = _servers.where((item) => item.id != server.id).toList();
    try {
      await McpStore.saveServers(next);
      await McpStore.deleteServerSecret(server.id);
      if (mounted) setState(() => _servers = next);
    } catch (error) {
      if (mounted) _notice('移除 MCP 服务失败：$error');
    }
  }

  Future<void> _clearCalls() async {
    if (_calls.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空调用记录？'),
        content: const Text('只清除小窝本机保存的工具调用历史，不会影响聊天记录或远程 MCP 服务的数据。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('清空记录')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await McpStore.clearCalls();
      if (mounted) setState(() => _calls = []);
    } catch (error) {
      if (mounted) _notice('清空调用记录失败：$error');
    }
  }

  Future<void> _setConfirmWrites(bool value) async {
    try {
      await McpStore.setConfirmWrites(value);
      if (mounted) setState(() => _confirmWrites = value);
    } catch (error) {
      if (mounted) _notice('保存安全设置失败：$error');
    }
  }

  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF2F2F7),
    drawer: const AppSideDrawer(active: 'mcp'),
    appBar: AppBar(
      backgroundColor: const Color(0xFFF2F2F7), surfaceTintColor: Colors.transparent, elevation: 0,
      centerTitle: true,
      title: const Text('MCP', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
      actions: [IconButton(onPressed: _loading ? null : _load, tooltip: '刷新', icon: const Icon(Icons.refresh_rounded, color: _muted)), const SizedBox(width: 5)],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2, color: _ink))
        : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 30, color: _muted),
                      const SizedBox(height: 10),
                      const Text('MCP 数据暂时无法读取', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
                      const SizedBox(height: 6),
                      Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: _muted)),
                      const SizedBox(height: 14),
                      OutlinedButton(onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
        _hero(), const SizedBox(height: 16), _tabs(), const SizedBox(height: 16),
        if (_tab == 0) ..._builtInSection(),
        if (_tab == 1) ..._serverSection(),
        if (_tab == 2) ..._callSection(),
        const SizedBox(height: 20), _securityNote(),
      ])),
  );

  Widget _heroMetric(String label, String value) => Expanded(child: Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(value, style: const TextStyle(fontSize: 25, height: 1.1, fontWeight: FontWeight.w600, color: _ink)),
      const SizedBox(height: 5),
      Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
    ],
  ));

  Widget _hero() => Container(
    padding: const EdgeInsets.fromLTRB(16, 17, 16, 14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('工具与连接', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
      const SizedBox(height: 5),
      const Text('管理小窝能力、外部 MCP 服务，以及聊天中的工具调用', style: TextStyle(fontSize: 11, height: 1.5, color: _muted)),
      const SizedBox(height: 16),
      Row(children: [
        _heroMetric('本机工具', '${xiaowoBuiltInTools.length}'),
        Container(width: 1, height: 32, color: _line),
        _heroMetric('远程服务', '${_servers.length}'),
        Container(width: 1, height: 32, color: _line),
        _heroMetric('调用记录', '${_calls.length}'),
      ]),
    ]),
  );

  Widget _tabs() => Container(
    padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: const Color(0xFFE5E5EA), borderRadius: BorderRadius.circular(11)),
    child: Row(children: [_tabButton('小窝工具', 0), _tabButton('MCP 服务', 1), _tabButton('调用记录', 2)]),
  );

  Widget _tabButton(String title, int index) => Expanded(child: GestureDetector(
    onTap: () => setState(() => _tab = index),
    child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: _tab == index ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(8), boxShadow: _tab == index ? [const BoxShadow(color: Color(0x12000000), blurRadius: 3, offset: Offset(0, 1))] : const []),
      child: Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: _tab == index ? FontWeight.w700 : FontWeight.w400, color: _tab == index ? _ink : _muted))),
  ));

  List<Widget> _builtInSection() {
    final query = _toolQuery.trim().toLowerCase();
    final visibleTools = xiaowoBuiltInTools.where((tool) =>
      query.isEmpty || tool.title.toLowerCase().contains(query) ||
      tool.name.toLowerCase().contains(query) || tool.description.toLowerCase().contains(query)
    ).toList();
    const groups = <({String title, String subtitle, List<String> names})>[
      (title: '工坊与应用', subtitle: '创建网页 App、管理项目文件，并操作已发布应用', names: ['create_workshop_app', 'list_workshop_projects', 'list_workshop_files', 'read_workshop_file', 'write_workshop_file', 'delete_workshop_file', 'list_workshop_apps', 'read_workshop_app', 'write_workshop_app_data', 'call_workshop_app_action']),
      (title: '联系人、世界书与记忆', subtitle: '查看角色设定、检索世界书和长期记忆', names: ['list_contacts', 'read_contact_profile', 'search_worldbook', 'search_memories', 'search_chat_history', 'save_memory']),
      (title: '日记与收藏', subtitle: '查看或写入日记，读取收藏表情包', names: ['list_diary_entries', 'create_diary_entry', 'list_stickers']),
      (title: '音乐播放器', subtitle: '验证网易云账号、搜索歌曲、查看队列和控制播放', names: ['read_music_account_status', 'search_music', 'list_music_queue', 'play_music', 'pause_music', 'resume_music', 'next_music']),
      (title: '文件仓库', subtitle: '搜索、读取、保存、重命名和删除聊天生成文件', names: ['search_workspace_files', 'read_workspace_text_file', 'write_workspace_text_file', 'delete_workspace_file', 'rename_workspace_file']),
      (title: '手机与系统', subtitle: '读取设备状态、打开应用；通知和无障碍仍需 Android 系统授权', names: ['read_current_app', 'open_accessibility_settings', 'read_notification_access_status', 'read_notifications', 'open_notification_listener_settings', 'read_device_info', 'read_battery', 'list_installed_apps', 'open_app', 'read_sound_state', 'set_sound_state', 'open_notification_policy_settings']),
      (title: '日程与专注', subtitle: '管理日程、设置系统闹钟和应用专注锁', names: ['list_schedules', 'add_schedule', 'change_schedule', 'add_alarm', 'list_locked_apps', 'lock_app', 'unlock_app']),
      (title: '生活记录与自动化', subtitle: '读取账本、心情、朋友圈、主动状态和已保存工作流', names: ['list_ledger_entries', 'read_mood_history', 'list_moments', 'read_wakeup_state', 'list_workflows']),
    ];
    return [
    _sectionHeading('手机权限', '前台应用识别和通知读取需要你在 Android 系统中主动授权'),
    _devicePermissionPanel(),
    const SizedBox(height: 17),
    _sectionHeading('小窝工具', '像整理自己的工具抽屉一样，逐项决定宋祁可以使用什么'),
    Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: TextField(
        onChanged: (value) => setState(() => _toolQuery = value),
        decoration: const InputDecoration(
          hintText: '搜索工具名称或用途',
          prefixIcon: Icon(Icons.search_rounded, size: 18, color: _muted),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 13),
        ),
        style: const TextStyle(fontSize: 12, color: _ink),
      ),
    ),
    const SizedBox(height: 17),
    for (final group in groups) ...[
      if (visibleTools.any((tool) => group.names.contains(tool.name))) ...[
        _sectionHeading(group.title, group.subtitle),
        for (final tool in visibleTools.where((tool) => group.names.contains(tool.name))) _toolTile(tool),
        const SizedBox(height: 9),
      ],
    ],
    if (visibleTools.isEmpty)
      _card(children: const [Text('没有找到匹配的工具', style: TextStyle(fontSize: 11, color: _muted))]),
    const SizedBox(height: 12),
    _card(children: [SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero, activeColor: _ink,
      title: const Text('每次调用工具前询问我', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
      subtitle: const Text('开启：无论读取还是修改，宋祁每次调用工具都先征求同意。关闭：已启用的工具直接执行，不再逐次弹窗。', style: TextStyle(fontSize: 10, color: _muted, height: 1.5)),
      value: _confirmWrites, onChanged: _setConfirmWrites,
    )]),
    const SizedBox(height: 12),
    _card(children: const [Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.lightbulb_outline_rounded, size: 17, color: _muted), SizedBox(width: 9),
      Expanded(child: Text('开启工具后，宋祁可以在聊天中根据需要主动提出调用。关闭的工具不会发送给模型，也无法执行。', style: TextStyle(fontSize: 10, height: 1.6, color: _muted))),
    ])]),
    ];
  }

  Widget _devicePermissionPanel() => _card(children: [
    Row(children: [
      const Icon(Icons.accessibility_new_rounded, size: 18, color: _ink),
      const SizedBox(width: 8),
      const Expanded(child: Text('无障碍服务', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink))),
      _permissionTag(_accessibilityGranted),
    ]),
    const SizedBox(height: 4),
    const Text('用于识别当前前台应用，也为应用专注锁提供拦截能力。', style: TextStyle(fontSize: 10, height: 1.5, color: _muted)),
    Align(alignment: Alignment.centerRight, child: TextButton(
      onPressed: _permissionLoading ? null : _openAccessibilitySettings,
      child: const Text('打开系统设置', style: TextStyle(fontSize: 10, color: _ink)),
    )),
    const Divider(height: 15, color: _line),
    Row(children: [
      const Icon(Icons.notifications_none_rounded, size: 18, color: _ink),
      const SizedBox(width: 8),
      const Expanded(child: Text('通知读取权限', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink))),
      _permissionTag(_notificationGranted),
    ]),
    const SizedBox(height: 4),
    const Text('用于读取当前通知和最近通知。通知内容可能包含私人信息，仅在你授权后读取。', style: TextStyle(fontSize: 10, height: 1.5, color: _muted)),
    Align(alignment: Alignment.centerRight, child: TextButton(
      onPressed: _permissionLoading ? null : _openNotificationSettings,
      child: const Text('打开系统设置', style: TextStyle(fontSize: 10, color: _ink)),
    )),
    Row(children: [
      const Spacer(),
      TextButton.icon(
        onPressed: _permissionLoading ? null : _loadDevicePermissions,
        icon: const Icon(Icons.refresh_rounded, size: 14),
        label: const Text('刷新权限状态', style: TextStyle(fontSize: 10)),
        style: TextButton.styleFrom(foregroundColor: _muted, visualDensity: VisualDensity.compact),
      ),
    ]),
    if (_permissionLoading) const LinearProgressIndicator(minHeight: 2, color: _ink, backgroundColor: _soft),
  ]);

  Widget _permissionTag(bool granted) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: granted ? const Color(0xFFEAF2EC) : _soft, borderRadius: BorderRadius.circular(20)),
    child: Text(granted ? '已授权' : '未授权', style: TextStyle(fontSize: 9, color: granted ? const Color(0xFF52745D) : _muted)),
  );

  Widget _toolTile(XiaowoToolDefinition tool) {
    final enabled = _enabled(tool.name, fallback: tool.defaultEnabled);
    return _card(margin: const EdgeInsets.only(bottom: 9), children: [Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 36, height: 36, decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(12)), child: Icon(_toolIcon(tool.name), size: 18, color: _ink)),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Flexible(child: Text(tool.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink))),
          if (tool.write) ...[const SizedBox(width: 6), _tag('可修改数据')]]),
        const SizedBox(height: 4), Text(tool.description, style: const TextStyle(fontSize: 10, height: 1.5, color: _muted)),
      ])),
      const SizedBox(width: 8), Switch.adaptive(value: enabled, activeColor: _ink, onChanged: (v) => _toggleTool(tool.name, v)),
    ])]);
  }

  IconData _toolIcon(String name) => switch (name) {
    'search_memories' => Icons.auto_awesome_outlined,
    'search_chat_history' => Icons.manage_search_rounded,
    'list_diary_entries' => Icons.edit_note_rounded,
    'list_stickers' => Icons.emoji_emotions_outlined,
    'save_memory' => Icons.bookmark_add_outlined,
    'create_diary_entry' => Icons.note_add_outlined,
    'search_music' || 'play_music' || 'pause_music' || 'resume_music' || 'next_music' || 'list_music_queue' => Icons.music_note_rounded,
    'search_workspace_files' || 'read_workspace_text_file' => Icons.folder_open_outlined,
    'read_current_app' || 'open_accessibility_settings' => Icons.phone_android_rounded,
    'read_notifications' || 'read_notification_access_status' || 'open_notification_listener_settings' => Icons.notifications_none_rounded,
    _ => Icons.extension_outlined,
  };

  List<Widget> _serverSection() => [
    Row(children: [
      Expanded(child: _sectionHeading('远程 MCP 服务', '连接支持 HTTP MCP 协议的工具服务')),
      FilledButton.icon(onPressed: _addServer, style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
        icon: const Icon(Icons.add_rounded, size: 16), label: const Text('添加服务', style: TextStyle(fontSize: 11))),
    ]),
    const SizedBox(height: 10),
    if (_servers.isEmpty) _card(children: const [
      SizedBox(height: 14), Center(child: Icon(Icons.hub_outlined, size: 28, color: Color(0xFFBBBBBB))),
      SizedBox(height: 10), Center(child: Text('还没有连接 MCP 服务', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink))),
      SizedBox(height: 5), Center(child: Text('添加服务地址后，可以发现它提供的工具', style: TextStyle(fontSize: 10, color: _muted))),
      SizedBox(height: 14),
    ]) else for (final server in _servers) _serverTile(server),
  ];

  Widget _serverTile(McpServerRecord server) => _card(margin: const EdgeInsets.only(bottom: 10), children: [
    Row(children: [
      Container(width: 36, height: 36, decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.dns_outlined, size: 18, color: _ink)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(server.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 3), Text(server.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: _muted)),
      ])),
      Switch.adaptive(value: server.enabled, activeColor: _ink, onChanged: (v) => _toggleServer(server, v)),
    ]),
    const SizedBox(height: 10),
    Row(children: [
      _tag(server.lastError.isNotEmpty ? '连接异常' : server.lastConnectedAt == null ? '尚未连接' : '已连接 · ${server.tools.length} 个工具'),
      const Spacer(),
      TextButton(onPressed: _connectingId == server.id ? null : () => _connect(server), child: Text(_connectingId == server.id ? '连接中…' : '重新连接', style: const TextStyle(fontSize: 10, color: _ink))),
      IconButton(onPressed: () => _removeServer(server), tooltip: '移除服务', icon: const Icon(Icons.delete_outline_rounded, size: 18, color: _muted)),
    ]),
    if (server.lastError.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(server.lastError, style: const TextStyle(fontSize: 10, color: Color(0xFF9B5555)))),
    if (server.tools.isNotEmpty) ...[
      const Divider(height: 18, color: _line),
      for (final tool in server.tools) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
        const Icon(Icons.extension_outlined, size: 14, color: _muted), const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tool['name']?.toString() ?? '未命名工具', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _ink)),
          if ((tool['description']?.toString() ?? '').isNotEmpty) Text(tool['description'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: _muted)),
        ])),
        Switch.adaptive(value: _enabled('remote:${server.id}:${tool['name']}', fallback: false), activeColor: _ink,
          onChanged: (v) => _toggleTool('remote:${server.id}:${tool['name']}', v)),
      ])),
    ],
  ]);

  List<Widget> _callSection() {
    final query = _callQuery.trim().toLowerCase();
    final visibleCalls = _calls.where((call) =>
      query.isEmpty ||
      call.title.toLowerCase().contains(query) ||
      call.name.toLowerCase().contains(query) ||
      call.result.toLowerCase().contains(query) ||
      call.arguments.toLowerCase().contains(query)
    ).toList();
    return [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: _sectionHeading('最近调用', '记录宋祁调用过的工具和执行结果')),
      if (_calls.isNotEmpty) TextButton.icon(
        onPressed: _clearCalls,
        icon: const Icon(Icons.delete_sweep_outlined, size: 15),
        label: const Text('清空', style: TextStyle(fontSize: 10)),
        style: TextButton.styleFrom(foregroundColor: _muted, visualDensity: VisualDensity.compact),
      ),
    ]),
    if (_calls.isNotEmpty) ...[
      _card(children: [TextField(
        onChanged: (value) => setState(() => _callQuery = value),
        decoration: const InputDecoration(
          hintText: '搜索工具、参数或执行结果',
          prefixIcon: Icon(Icons.search_rounded, size: 18, color: _muted),
          border: InputBorder.none,
          isDense: true,
        ),
        style: const TextStyle(fontSize: 11, color: _ink),
      )]),
      const SizedBox(height: 8),
    ],
    if (_calls.isEmpty) _card(children: const [
      SizedBox(height: 17), Center(child: Icon(Icons.receipt_long_outlined, size: 27, color: Color(0xFFBBBBBB))),
      SizedBox(height: 9), Center(child: Text('还没有工具调用记录', style: TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w600))),
      SizedBox(height: 5), Center(child: Text('开始在聊天中使用工具后，记录会出现在这里', style: TextStyle(fontSize: 10, color: _muted))),
      SizedBox(height: 17),
    ]) else if (visibleCalls.isEmpty) _card(children: const [
      Text('没有找到匹配的调用记录', style: TextStyle(fontSize: 11, color: _muted)),
    ]) else for (final call in visibleCalls) _card(margin: const EdgeInsets.only(bottom: 8), children: [
      Row(children: [
        Icon(call.success ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, size: 16, color: call.success ? const Color(0xFF4F8066) : const Color(0xFFAA6666)),
        const SizedBox(width: 8), Expanded(child: Text(call.title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _ink))),
        Text('${call.time.month}/${call.time.day} ${call.time.hour.toString().padLeft(2, '0')}:${call.time.minute.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 9, color: _muted)),
      ]),
      const SizedBox(height: 7), Text(call.name, style: const TextStyle(fontSize: 9, color: _muted)),
      if (call.result.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: Text(call.result, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, height: 1.5, color: _muted))),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        dense: true,
        title: const Text('查看调用详情', style: TextStyle(fontSize: 10, color: _muted)),
        children: [
          if (call.arguments.isNotEmpty) Align(alignment: Alignment.centerLeft, child: SelectableText('参数：${call.arguments}', style: const TextStyle(fontSize: 9, height: 1.5, color: _muted))),
          Align(alignment: Alignment.centerLeft, child: SelectableText('结果：${call.result}', style: const TextStyle(fontSize: 9, height: 1.5, color: _muted))),
        ],
      ),
    ]),
  ];
  }

  Widget _sectionHeading(String title, String subtitle) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6D6D72))),
    const SizedBox(height: 4), Text(subtitle, style: const TextStyle(fontSize: 10, color: Color(0xFF8E8E93))),
  ]));

  Widget _tag(String text) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(20)), child: Text(text, style: const TextStyle(fontSize: 9, color: _muted)));

  Widget _card({required List<Widget> children, EdgeInsets margin = EdgeInsets.zero}) => Container(
    margin: margin, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _securityNote() => Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFFF1F1F1), borderRadius: BorderRadius.circular(15)), child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(Icons.shield_outlined, size: 16, color: _muted), SizedBox(width: 8),
    Expanded(child: Text('安全提示：只连接可信任的 MCP 服务。工具可能读取或修改数据；小窝会区分读取与写入操作，并保留调用记录。外部服务的可用性取决于其协议兼容程度。', style: TextStyle(fontSize: 10, height: 1.55, color: _muted))),
  ]));
}

class _ServerDraft {
  const _ServerDraft(this.name, this.url, this.secret);
  final String name;
  final String url;
  final String secret;
}


class _McpServerDialog extends StatefulWidget {
  const _McpServerDialog();

  @override
  State<_McpServerDialog> createState() => _McpServerDialogState();
}

class _McpServerDialogState extends State<_McpServerDialog> {
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _secret;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _url = TextEditingController();
    _secret = TextEditingController();
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    title: const Text('连接 MCP 服务', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: '服务名称', hintText: '例如：我的工具箱')),
          const SizedBox(height: 12),
          TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'MCP 服务地址', hintText: 'https://example.com/mcp')),
          const SizedBox(height: 12),
          TextField(controller: _secret, obscureText: true, decoration: const InputDecoration(labelText: 'Bearer Token（可选）', helperText: '密钥会保存在 Android 安全存储中')),
          const SizedBox(height: 8),
          const Text('目前连接远程 HTTP MCP 服务。仅填写你信任的服务地址；连接后会读取它公开的工具名称和说明。', style: TextStyle(fontSize: 11, height: 1.5, color: _muted)),
        ]),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
      FilledButton(
        onPressed: () => Navigator.pop(context, _ServerDraft(_name.text.trim(), _url.text.trim(), _secret.text.trim())),
        style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
        child: const Text('连接'),
      ),
    ],
  );
}
