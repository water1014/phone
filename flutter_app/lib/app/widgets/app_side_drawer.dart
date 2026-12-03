import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../../features/workshop/workshop_store.dart';

class AppSideDrawer extends StatefulWidget {
  const AppSideDrawer({super.key, required this.active, this.onClose, this.onNavigate});
  final String active;
  final VoidCallback? onClose;
  final ValueChanged<String>? onNavigate;

  @override
  State<AppSideDrawer> createState() => _AppSideDrawerState();
}

class _AppSideDrawerState extends State<AppSideDrawer> {
  @override
  void initState() {
    super.initState();
    unawaited(WorkshopStore.refreshPublished());
  }

  static const _groups = <_DrawerGroup>[
    _DrawerGroup('聊天与关系', [
      _DrawerEntry('聊天', Icons.chat_bubble_outline_rounded, 'chat'),
      _DrawerEntry('联系人', Icons.people_outline_rounded, 'contacts'),
      _DrawerEntry('记忆', Icons.auto_awesome_outlined, 'memory'),
      _DrawerEntry('世界书', Icons.menu_book_outlined, 'worldbook'),
      _DrawerEntry('动态', Icons.dynamic_feed_outlined, 'moments'),
    ]),
    _DrawerGroup('生活与记录', [
      _DrawerEntry('日记', Icons.edit_note_rounded, 'diary'),
      _DrawerEntry('日程', Icons.calendar_month_outlined, 'calendar'),
      _DrawerEntry('记账', Icons.account_balance_wallet_outlined, 'ledger'),
      _DrawerEntry('健康', Icons.favorite_border_rounded, 'health'),
    ]),
    _DrawerGroup('内容与收藏', [
      _DrawerEntry('相册', Icons.photo_library_outlined, 'album'),
      _DrawerEntry('表情包', Icons.emoji_emotions_outlined, 'stickers'),
      _DrawerEntry('一起听', Icons.music_note_rounded, 'music'),
      _DrawerEntry('仓库', Icons.inventory_2_outlined, 'workspace'),
      _DrawerEntry('收藏', Icons.bookmark_border_rounded, 'favorite'),
      _DrawerEntry('游戏', Icons.sports_esports_outlined, 'game'),
      _DrawerEntry('生图室', Icons.image_outlined, 'imageStudio'),
    ]),
    _DrawerGroup('系统与扩展', [
      _DrawerEntry('MCP', Icons.extension_outlined, 'mcp'),
      _DrawerEntry('工作流', Icons.account_tree_outlined, 'workflow'),
      _DrawerEntry('应用专注锁', Icons.lock_outline_rounded, 'app-lock'),
      _DrawerEntry('主动状态', Icons.bolt_outlined, 'wakeup'),
      _DrawerEntry('工坊', Icons.construction_outlined, 'workshop'),
      _DrawerEntry('美化', Icons.palette_outlined, 'beautify'),
      _DrawerEntry('设置', Icons.settings_outlined, 'settings'),
    ]),
  ];

  void _close(BuildContext context) {
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _navigate(BuildContext context, String path) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(path);
    } else {
      context.push(path);
    }
  }

  void _open(BuildContext context, _DrawerEntry entry) {
    final currentPath = widget.onNavigate == null ? GoRouterState.of(context).uri.path : '';
    _close(context);
    if (entry.id == 'chat') {
      if (currentPath != '/chat') _navigate(context, '/chat');
    } else if (entry.id == 'diary') {
      _navigate(context, '/diary');
    } else if (entry.id == 'music') {
      // Keep the home route underneath music so Android's edge-back gesture returns home.
      _navigate(context, '/music');
    } else if (entry.id == 'mcp') {
      _navigate(context, '/mcp');
    } else if (entry.id == 'stickers') {
      _navigate(context, '/stickers');
    } else if (entry.id == 'workshop') {
      _navigate(context, '/workshop');
    } else if (entry.id.startsWith('workshop_app_')) {
      final projectId = entry.id.substring('workshop_app_'.length);
      _navigate(context, '/workshop/app/$projectId');
    } else if (entry.id == 'workspace') {
      _navigate(context, '/workspace');
    } else if (entry.id == 'memory') {
      _navigate(context, '/memory');
    } else if (entry.id == 'contacts') {
      _navigate(context, '/contacts');
    } else if (entry.id == 'moments') {
      _navigate(context, '/moments');
    } else if (entry.id == 'workflow') {
      _navigate(context, '/workflow');
    } else if (entry.id == 'app-lock') {
      _navigate(context, '/app-lock');
    } else if (entry.id == 'wakeup') {
      _navigate(context, '/wakeup');
    } else if (entry.id == 'settings') {
      _navigate(context, '/settings');
    } else if (entry.id == 'worldbook') {
      _navigate(context, '/worldbook');
    } else if (entry.id == 'calendar') {
      _navigate(context, '/calendar');
    } else if (entry.id == 'ledger') {
      _navigate(context, '/ledger');
    } else if (entry.id == 'health') {
      _navigate(context, '/health');
    } else if (entry.id == 'favorite') {
      _navigate(context, '/favorite');
    } else if (entry.id == 'album') {
      _navigate(context, '/album');
    } else if (entry.id == 'home') {
      if (widget.onNavigate != null || currentPath != '/') _navigate(context, '/');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${entry.title}页面正在按旧版功能迁移，入口先为你保留'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Drawer(
    width: 310,
    elevation: 18,
    shadowColor: const Color(0x33000000),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.horizontal(right: Radius.circular(25)),
    ),
    backgroundColor: const Color(0xFFFAFAFA),
    surfaceTintColor: Colors.transparent,
    child: SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(19, 17, 18, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3A3A3A), Color(0xFF171717)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 5)),
                  ],
                ),
                child: const Center(child: Text('祁', style: TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w600))),
              ),
              const SizedBox(width: 11),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('小窝', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink, letterSpacing: .3)),
                SizedBox(height: 4),
                Text('X I A O W O   ·   和宋祁一起生活', style: TextStyle(fontSize: 9, color: AppColors.muted, letterSpacing: .35)),
              ])),
              IconButton(
                tooltip: '关闭侧栏',
                onPressed: () => _close(context),
                icon: const Icon(Icons.close_rounded, size: 19, color: AppColors.muted),
              ),
            ]),
            const SizedBox(height: 17),
            InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: () => _open(context, const _DrawerEntry('首页', Icons.home_outlined, 'home')),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFFE7E7E7)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x08000000), blurRadius: 12, offset: Offset(0, 4)),
                  ],
                ),
                child: const Row(children: [
                  Icon(Icons.home_outlined, size: 18, color: AppColors.secondary),
                  SizedBox(width: 10),
                  Text('回到首页', style: TextStyle(fontSize: 12, color: AppColors.secondary, fontWeight: FontWeight.w500)),
                  Spacer(),
                  Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.muted),
                ]),
              ),
            ),
          ]),
        ),
        const Divider(height: 1, color: Color(0xFFE7E7E7)),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(13, 17, 13, 20),
            children: [
              for (final group in _groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 0, 9, 8),
                  child: Text(group.title, style: const TextStyle(fontSize: 10, letterSpacing: .5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                ),
                for (final entry in group.entries)
                  _DrawerItemTile(
                    entry: entry,
                    selected: widget.active == entry.id,
                    onTap: () => _open(context, entry),
                  ),
                const SizedBox(height: 17),
              ],
              ValueListenableBuilder<List<WorkshopProject>>(
                valueListenable: WorkshopStore.publishedProjects,
                builder: (context, apps, _) {
                  if (apps.isEmpty) return const SizedBox.shrink();
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(9, 0, 9, 8),
                      child: Text('工坊应用', style: TextStyle(fontSize: 10, letterSpacing: .5, fontWeight: FontWeight.w600, color: AppColors.muted)),
                    ),
                    for (final project in apps)
                      _DrawerItemTile(
                        entry: _DrawerEntry(project.name, Icons.widgets_outlined, 'workshop_app_${project.id}'),
                        selected: false,
                        onTap: () => _open(context, _DrawerEntry(project.name, Icons.widgets_outlined, 'workshop_app_${project.id}')),
                      ),
                    const SizedBox(height: 17),
                  ]);
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 17),
          child: Row(children: [
            const Icon(Icons.cloud_outlined, size: 14, color: AppColors.muted),
            const SizedBox(width: 7),
            const Text('小窝 · Flutter', style: TextStyle(fontSize: 10, color: AppColors.muted)),
            const Spacer(),
            Text('侧边导航', style: TextStyle(fontSize: 10, color: AppColors.muted.withValues(alpha: .8))),
          ]),
        ),
      ]),
    ),
  );
}

class _DrawerItemTile extends StatelessWidget {
  const _DrawerItemTile({required this.entry, required this.selected, required this.onTap});
  final _DrawerEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF242424) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        boxShadow: selected
            ? const [BoxShadow(color: Color(0x18000000), blurRadius: 10, offset: Offset(0, 3))]
            : const [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            height: 45,
            child: Row(children: [
              const SizedBox(width: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 29,
                height: 29,
                decoration: BoxDecoration(
                  color: selected ? Colors.white.withValues(alpha: .13) : const Color(0xFFEFEFEF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(entry.icon, size: 16, color: selected ? Colors.white : AppColors.secondary),
              ),
              const SizedBox(width: 11),
              Expanded(child: Text(
                entry.title,
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: .1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? Colors.white : AppColors.secondary,
                ),
              )),
              if (selected)
                Container(
                  width: 5,
                  height: 5,
                  margin: const EdgeInsets.only(right: 14),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                )
              else
                const SizedBox(width: 14),
            ]),
          ),
        ),
      ),
    ),
  );
}

class _DrawerGroup {
  const _DrawerGroup(this.title, this.entries);
  final String title;
  final List<_DrawerEntry> entries;
}

class _DrawerEntry {
  const _DrawerEntry(this.title, this.icon, this.id);
  final String title;
  final IconData icon;
  final String id;
}
