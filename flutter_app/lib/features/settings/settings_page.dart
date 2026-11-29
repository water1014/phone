import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/widgets/app_side_drawer.dart';

const _page = Color(0xFFF2F2F7);
const _ink = Color(0xFF202124);
const _muted = Color(0xFF8A8D93);
const _line = Color(0xFFEDEEF0);

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 12),
          child: Text('小窝的各项偏好与功能配置', style: TextStyle(fontSize: 12, color: _muted)),
        ),
        _group('聊天与模型', [
          const _SettingEntry(Icons.chat_bubble_outline_rounded, '聊天设置', '气泡、消息显示、输入与回复方式', '/chat/settings'),
          const _SettingEntry(Icons.hub_outlined, '模型与连接', 'API 服务商、模型参数与连接测试', '/chat/settings/connection'),
        ], context),
        _group('角色与关系', [
          const _SettingEntry(Icons.person_pin_circle_outlined, '角色设定', '人设提示词、外貌描述与生图提示词', '/persona'),
          const _SettingEntry(Icons.people_outline_rounded, '联系人管理', '联系人资料、NPC 与独立会话', '/contacts'),
          const _SettingEntry(Icons.menu_book_outlined, '世界书', '全局设定、局部设定与关键词触发', '/worldbook'),
          const _SettingEntry(Icons.auto_awesome_outlined, '记忆管理', '长期记忆、确认规则与原文追溯', '/memory'),
        ], context),
        _group('外观与扩展', [
          const _SettingEntry(Icons.palette_outlined, '聊天外观', '聊天背景、气泡、颜色与布局', '/chat/settings/beautify'),
          const _SettingEntry(Icons.extension_outlined, 'MCP 工具', '本机工具、远程服务与调用记录', '/mcp'),
        ], context),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
          child: const Row(children: [
            Icon(Icons.tune_rounded, size: 18, color: _muted),
            SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('设置中心', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
              SizedBox(height: 4),
              Text('这里先集中已有的配置入口。数据管理、通知、隐私与应用行为等全局选项会在后续分区逐步补齐，不会用空开关假装已经实现。', style: TextStyle(fontSize: 11, height: 1.55, color: _muted)),
            ])),
          ]),
        ),
      ],
    ),
  );

  Widget _group(String title, List<_SettingEntry> entries, BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 17),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted)),
      ),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
        child: Column(children: [
          for (var i = 0; i < entries.length; i++) ...[
            _SettingTile(entry: entries[i], onTap: () => context.push(entries[i].route)),
            if (i != entries.length - 1) const Padding(padding: EdgeInsets.only(left: 48), child: Divider(height: 1, thickness: 1, color: _line)),
          ],
        ]),
      ),
    ]),
  );
}

class _SettingEntry {
  const _SettingEntry(this.icon, this.title, this.subtitle, this.route);
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.entry, required this.onTap});
  final _SettingEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
    leading: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(9)),
      child: Icon(entry.icon, size: 17, color: const Color(0xFF555A62)),
    ),
    title: Text(entry.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink)),
    subtitle: Padding(padding: const EdgeInsets.only(top: 3), child: Text(entry.subtitle, style: const TextStyle(fontSize: 10, color: _muted))),
    trailing: const Icon(Icons.chevron_right_rounded, size: 19, color: Color(0xFFB8BBC1)),
    minVerticalPadding: 8,
  );
}
