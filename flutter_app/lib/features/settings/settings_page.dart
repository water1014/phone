import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/widgets/app_side_drawer.dart';

const _page = Color(0xFFF2F2F7);
const _ink = Color(0xFF202124);
const _muted = Color(0xFF8A8D93);
const _line = Color(0xFFE9EAED);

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
        _profileShortcut(context),
        const SizedBox(height: 22),
        _group(context, '模型与服务', [
          _Entry(Icons.hub_outlined, '模型与 API', '对话模型、接口地址与连接测试', '/chat/settings/connection'),
          _Entry(Icons.extension_outlined, 'MCP 工具', '本机工具、远程服务与调用记录', '/mcp'),
        ]),
        _group(context, '聊天体验', [
          _Entry(Icons.chat_bubble_outline_rounded, '聊天设置', '消息显示、气泡、输入与回复方式', '/chat/settings'),
          _Entry(Icons.palette_outlined, '聊天外观', '聊天背景、颜色、字体与布局', '/chat/settings/beautify'),
        ]),
        _group(context, '角色与记忆', [
          _Entry(Icons.people_outline_rounded, '联系人', '管理角色资料与独立会话', '/contacts'),
          _Entry(Icons.person_pin_circle_outlined, '角色设定', '人设提示词、固定外貌与生图提示词', '/persona'),
          _Entry(Icons.menu_book_outlined, '世界书', '全局设定、局部设定与关键词触发', '/worldbook'),
          _Entry(Icons.auto_awesome_outlined, '记忆管理', '长期记忆、确认规则与原文追溯', '/memory'),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 1, 4, 8),
          child: Text('更多设置正在整理中', style: TextStyle(fontSize: 11, color: _muted)),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13), border: Border.all(color: _line)),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline_rounded, size: 17, color: _muted),
            SizedBox(width: 9),
            Expanded(child: Text(
              '通知与主动消息、数据备份、隐私安全、生图服务、语音和应用行为等独立设置，会按功能完成情况逐项加入。尚未接通的选项不会显示成可用开关。',
              style: TextStyle(fontSize: 11, height: 1.55, color: _muted),
            )),
          ]),
        ),
      ],
    ),
  );

  Widget _profileShortcut(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => context.push('/persona'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        child: Row(children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(color: const Color(0xFFF0F1F3), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.person_outline_rounded, size: 22, color: Color(0xFF555A62)),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('角色与个人设定', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            SizedBox(height: 4),
            Text('编辑聊天人设、外貌资料和生图描述', style: TextStyle(fontSize: 11, color: _muted)),
          ])),
          const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFFB8BBC1)),
        ]),
      ),
    ),
  );

  Widget _group(BuildContext context, String title, List<_Entry> entries) => Padding(
    padding: const EdgeInsets.only(bottom: 19),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted)),
      ),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13), border: Border.all(color: _line)),
        child: Column(children: [
          for (var i = 0; i < entries.length; i++) ...[
            _SettingRow(entry: entries[i], onTap: () => context.push(entries[i].route)),
            if (i != entries.length - 1)
              const Padding(padding: EdgeInsets.only(left: 48), child: Divider(height: 1, thickness: 1, color: _line)),
          ],
        ]),
      ),
    ]),
  );
}

class _Entry {
  const _Entry(this.icon, this.title, this.subtitle, this.route);
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.entry, required this.onTap});
  final _Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
    leading: Container(
      width: 31,
      height: 31,
      decoration: BoxDecoration(color: const Color(0xFFF4F4F6), borderRadius: BorderRadius.circular(9)),
      child: Icon(entry.icon, size: 17, color: const Color(0xFF62666D)),
    ),
    title: Text(entry.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink)),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(entry.subtitle, style: const TextStyle(fontSize: 10, color: _muted)),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, size: 19, color: Color(0xFFB8BBC1)),
    minVerticalPadding: 8,
  );
}
