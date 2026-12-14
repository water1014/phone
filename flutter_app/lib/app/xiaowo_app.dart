import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../features/home/home_page.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/app_icon_settings_page.dart';
import '../features/settings/ui_beautify_page.dart';
import '../features/chat/prompt_manager_page.dart';
import 'app_settings.dart';
import '../features/chat/chat_page.dart';
import '../features/chat/sticker_page.dart';
import '../features/chat/chat_settings_page.dart';
import '../features/chat/chat_beautify_page.dart';
import '../features/chat/chat_connection_settings_page.dart';
import '../features/music/music_page.dart';
import '../features/diary/diary_page.dart';
import '../features/workspace/workspace_page.dart';
import '../features/memory/memory_page.dart';
import '../features/mcp/mcp_page.dart';
import '../features/contacts/contacts_page.dart';
import '../features/moments/moments_page.dart';
import '../features/workflow/workflow_page.dart';
import '../features/app_lock/app_focus_lock_page.dart';
import '../features/wakeup/wakeup_page.dart';

import '../features/worldbook/worldbook_page.dart';
import '../features/calendar/calendar_schedule_page.dart';
import '../features/ledger/ledger_page.dart';
import '../features/health/health_page.dart';
import '../features/favorite/favorite_page.dart';
import '../features/album/album_page.dart';
import '../features/workshop/workshop_page.dart';
import 'theme/app_theme.dart';
import 'widgets/global_side_menu.dart';

class XiaowoApp extends StatelessWidget {
  const XiaowoApp({super.key});

  static final _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomePage()),
      GoRoute(path: '/settings', builder: (context, state) => const SettingsPage()),
      GoRoute(path: '/settings/app-icon', builder: (context, state) => const AppIconSettingsPage()),
      GoRoute(path: '/beautify', builder: (context, state) => const UiBeautifyPage()),
      GoRoute(path: '/prompt-manager', builder: (context, state) => const PromptManagerPage()),
      GoRoute(path: '/music', builder: (context, state) => const MusicPage()),
      GoRoute(path: '/diary', builder: (context, state) => const DiaryPage()),
      GoRoute(path: '/workspace', builder: (context, state) => const WorkspacePage()),
      GoRoute(path: '/workshop', builder: (context, state) => const WorkshopPage()),
      GoRoute(path: '/workshop/app/:projectId', builder: (context, state) => WorkshopPreviewPage(projectId: state.pathParameters['projectId']!)),
      GoRoute(path: '/memory', builder: (context, state) => const MemoryPage()),
      GoRoute(path: '/stickers', builder: (context, state) => const StickerPage()),
      GoRoute(path: '/mcp', builder: (context, state) => const McpPage()),
      GoRoute(path: '/contacts', builder: (context, state) => const ContactsPage()),
      GoRoute(path: '/moments', builder: (context, state) => const MomentsPage()),
      GoRoute(path: '/workflow', builder: (context, state) => const WorkflowPage()),
      GoRoute(path: '/app-lock', builder: (context, state) => const AppFocusLockPage()),
      GoRoute(path: '/wakeup', builder: (context, state) => const WakeupPage()),
      GoRoute(path: '/calendar', builder: (context, state) => const CalendarSchedulePage()),
      GoRoute(path: '/mood', builder: (context, state) => const CalendarSchedulePage(initialMood: true)),
      GoRoute(path: '/ledger', builder: (context, state) => const LedgerPage()),
      GoRoute(path: '/health', builder: (context, state) => const HealthPage()),
      GoRoute(path: '/favorite', builder: (context, state) => const FavoritePage()),
      GoRoute(path: '/album', builder: (context, state) => const AlbumPage()),

      GoRoute(path: '/worldbook', builder: (context, state) => const WorldbookPage()),
      GoRoute(
        path: '/chat',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is Map) {
            final conversationId = extra['conversationId'] as String?;
            final messageText = extra['messageText'] as String?;
            final messageTimeRaw = extra['messageTime'] as String?;
            return ChatPage(
              initialConversationId: conversationId,
              initialMessageText: messageText,
              initialDraftText: extra['draftText'] as String?,
              initialMessageTime: messageTimeRaw == null ? null : DateTime.tryParse(messageTimeRaw),
            );
          }
          return const ChatPage();
        },
        routes: [
          GoRoute(
            path: 'settings',
            builder: (context, state) => const ChatSettingsPage(),
            routes: [
              GoRoute(
                path: 'beautify',
                builder: (context, state) => const ChatBeautifyPage(),
              ),
              GoRoute(
                path: 'connection',
                builder: (context, state) => const ChatConnectionSettingsPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppSettings>(
        valueListenable: AppSettingsStore.value,
        builder: (context, settings, _) {
          final light = AppTheme.light.copyWith(
            textTheme: AppTheme.light.textTheme.apply(fontSizeFactor: settings.fontScale),
            primaryTextTheme: AppTheme.light.primaryTextTheme.apply(fontSizeFactor: settings.fontScale),
          );
          final dark = AppTheme.dark.copyWith(
            textTheme: AppTheme.dark.textTheme.apply(fontSizeFactor: settings.fontScale),
            primaryTextTheme: AppTheme.dark.primaryTextTheme.apply(fontSizeFactor: settings.fontScale),
          );
          return MaterialApp.router(
            title: '小窝',
            debugShowCheckedModeBanner: false,
            theme: light,
            darkTheme: dark,
            themeMode: settings.themeMode == 'light'
                ? ThemeMode.light
                : settings.themeMode == 'dark'
                    ? ThemeMode.dark
                    : ThemeMode.system,
            routerConfig: _router,
            builder: (context, child) {
              GlobalSideMenuController.navigate = (path) {
                final current = _router.routeInformationProvider.value.uri.path;
                if (current != path) _router.push(path);
              };
              return GlobalSideMenuHost(child: child ?? const SizedBox.shrink());
            },
          );
        },
      );
}
