import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'mcp_store.dart';
import '../chat/chat_memory_store.dart';
import '../app_lock/app_focus_lock_messages.dart';
import '../device/device_control_bridge.dart';
import '../music/music_page.dart';
import '../workshop/workshop_store.dart';
import '../contacts/contact_store.dart';
import '../worldbook/worldbook_store.dart';

typedef ToolApproval = Future<bool> Function(String title, String detail);

class McpToolRuntime {
  // Serialize checkpointed writes to the same file. Without this, two tool
  // calls can both validate the same old length and the later write can erase
  // the earlier append.
  static final Map<String, Future<void>> _workshopFileLocks = {};

  static Future<T> _withWorkshopFileLock<T>(
    String key,
    Future<T> Function() action,
  ) async {
    final previous = _workshopFileLocks[key] ?? Future<void>.value();
    final release = Completer<void>();
    final queued = release.future;
    _workshopFileLocks[key] = queued;
    await previous;
    try {
      return await action();
    } finally {
      release.complete();
      if (identical(_workshopFileLocks[key], queued)) {
        _workshopFileLocks.remove(key);
      }
    }
  }

  static Future<List<Map<String, dynamic>>> enabledToolSchemas() async {
    final result = <Map<String, dynamic>>[];
    for (final tool in xiaowoBuiltInTools) {
      if (await McpStore.isToolEnabled(tool.name)) result.add(tool.toOpenAiTool());
    }
    final servers = await McpStore.loadServers();
    final settings = await McpStore.loadToolSettings();
    for (final server in servers.where((item) => item.enabled)) {
      for (var index = 0; index < server.tools.length; index++) {
        final tool = server.tools[index];
        final remoteName = 'mcp_${server.id}__tool_$index';
        if (settings['remote:${server.id}:${tool['name']}'] != true) continue;
        final schema = tool['inputSchema'] is Map
            ? Map<String, dynamic>.from(tool['inputSchema'] as Map)
            : <String, dynamic>{'type': 'object', 'properties': <String, dynamic>{}};
        result.add({
          'type': 'function',
          'function': {
            'name': remoteName,
            'description': '[${server.name}] ${tool['description'] ?? tool['name']}',
            'parameters': schema,
          },
        });
      }
    }
    return result;
  }

  static Future<String> titleForTool(String name) async {
    final builtIn = xiaowoBuiltInTools.where((item) => item.name == name);
    if (builtIn.isNotEmpty) return builtIn.first.title;
    final servers = await McpStore.loadServers();
    for (final server in servers) {
      for (var index = 0; index < server.tools.length; index++) {
        if (name != 'mcp_${server.id}__tool_$index') continue;
        return '${server.name} · ${server.tools[index]['name'] ?? '远程工具'}';
      }
    }
    return name;
  }

  static Future<String> execute({
    required String name,
    required Map<String, dynamic> arguments,
    required String activeConversationId,
    required Set<String> recentMessageKeys,
    required ToolApproval approve,
  }) async {
    final definitionMatches = xiaowoBuiltInTools.where((item) => item.name == name);
    if (definitionMatches.isEmpty) {
      final servers = await McpStore.loadServers();
      for (final server in servers.where((item) => item.enabled)) {
        for (var index = 0; index < server.tools.length; index++) {
          final tool = server.tools[index];
          final functionName = 'mcp_${server.id}__tool_$index';
          if (name != functionName) continue;
          final remoteName = (tool['name'] ?? '').toString();
          final enabled = await McpStore.loadToolSettings();
          if (enabled['remote:${server.id}:$remoteName'] != true) {
            throw Exception('这个远程工具尚未启用：$remoteName');
          }
          final ask = await McpStore.confirmWrites();
          if (ask && !await approve('调用远程 MCP 工具', '「${server.name}」将执行工具 $remoteName。远程工具可能读取或修改服务端数据，请确认是否继续。')) {
            return '用户取消了这次工具调用。';
          }
          return McpStore.callRemoteTool(server, remoteName, arguments);
        }
      }
      throw Exception('工具不存在或已停用：$name');
    }

    final definition = definitionMatches.first;
    if (!await McpStore.isToolEnabled(name)) throw Exception('这个小窝工具尚未启用：$name');
    if (await McpStore.confirmWrites()) {
      final approved = await approve(definition.title, '宋祁希望调用「${definition.title}」。\n参数：${jsonEncode(arguments)}\n是否允许这次工具调用？');
      if (!approved) return '用户取消了这次工具调用，没有执行任何操作。';
    }

    switch (name) {
      case 'create_workshop_app': {
        final appName = (arguments['name'] ?? '').toString().trim();
        final description = (arguments['description'] ?? '').toString().trim();
        if (appName.isEmpty) throw Exception('请提供 App 名称');
        final forceNew = arguments['force_new'] == true;
        final existingProjects = forceNew ? <WorkshopProject>[] : await WorkshopStore.listProjects();
        // Retry prompts can paraphrase the description. Matching both name
        // and description exactly used to create duplicate projects after a retry.
        // Prefer an exact description match, otherwise reuse the most recently
        // updated project with the same normalized name. force_new is the only
        // way to intentionally create another project with that name.
        final existing = existingProjects.where((item) =>
          item.name.trim().toLowerCase() == appName.toLowerCase()
        ).toList()
          ..sort((left, right) {
            final leftExact = left.description.trim() == description ? 1 : 0;
            final rightExact = right.description.trim() == description ? 1 : 0;
            final byDescription = rightExact.compareTo(leftExact);
            return byDescription != 0
                ? byDescription
                : right.updatedAt.compareTo(left.updatedAt);
          });
        final reusedExisting = existing.isNotEmpty;
        var project = reusedExisting
            ? existing.first
            : await WorkshopStore.createProject(name: appName, description: description);
        final rawFiles = arguments['files'];
        var writtenFiles = 0;
        if (rawFiles != null) {
          if (rawFiles is! Map) throw Exception('files 必须是文件名到文本内容的对象');
          for (final entry in rawFiles.entries) {
            final fileName = WorkshopStore.validateFileName(entry.key.toString());
            if (entry.value is! String) throw Exception('文件 $fileName 的内容必须是文本');
            project = await WorkshopStore.writeFile(project.id, fileName, entry.value as String);
            writtenFiles++;
          }
        }
        return jsonEncode({
          'success': true,
          'project_id': project.id,
          'project_name': project.name,
          'description': project.description,
          'files': project.files,
          'written_files': writtenFiles,
          'reused_existing': reusedExisting,
          'published': project.published,
          'message': reusedExisting
              ? writtenFiles > 0 ? '已复用同名项目并更新 $writtenFiles 个文件，没有创建重复项目。' : '已找到并复用已有项目，请读取已有文件后从断点继续，不要重新创建。'
              : writtenFiles > 0 ? '已创建独立工坊项目并一次性保存 $writtenFiles 个文件。' : '已创建独立工坊项目，请继续写入完整页面、样式和脚本文件。',
        });
      }
      case 'list_workshop_projects': {
        final projects = await WorkshopStore.listProjects();
        return jsonEncode(projects.map((project) => {
          'project_id': project.id,
          'name': project.name,
          'description': project.description,
          'files': project.files,
          'published': project.published,
          'updated_at': project.updatedAt.toIso8601String(),
        }).toList());
      }
      case 'list_workshop_files': {
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        if (projectId.isEmpty) throw Exception('请提供工坊项目编号');
        final project = await WorkshopStore.getProject(projectId);
        if (project == null) throw Exception('没有找到这个工坊项目');
        return jsonEncode({
          'project_id': project.id,
          'project_name': project.name,
          'files': project.files,
        });
      }
      case 'read_workshop_file': {
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        final fileName = (arguments['file_name'] ?? '').toString().trim();
        if (projectId.isEmpty || fileName.isEmpty) throw Exception('请提供项目编号和文件名');
        final project = await WorkshopStore.getProject(projectId);
        if (project == null) throw Exception('没有找到这个工坊项目');
        if (!project.files.contains(fileName)) throw Exception('项目中不存在文件：$fileName');
        final content = await WorkshopStore.readFile(projectId, fileName);
        final totalLength = content.length;
        final tailChars = arguments['tail_chars'];
        final requestedOffset = arguments['start_offset'];
        final requestedMax = arguments['max_chars'];
        final int maxChars = requestedMax is int ? requestedMax.clamp(1, 60000).toInt() : 24000;
        final int? tailWindow = tailChars is int
            ? tailChars.clamp(1, 60000).toInt()
            : null;
        // A tail read must end at EOF. Previously, tail_chars moved the start
        // backwards but max_chars stopped the read early, returning the middle
        // of the requested tail instead of the actual end of the file.
        final int start = tailWindow != null
            ? (totalLength - (tailWindow < maxChars ? tailWindow : maxChars))
                .clamp(0, totalLength).toInt()
            : requestedOffset is int
                ? requestedOffset.clamp(0, totalLength).toInt()
                : 0;
        final end = tailWindow != null
            ? totalLength
            : (start + maxChars).clamp(start, totalLength).toInt();
        final chunk = content.substring(start, end);
        return jsonEncode({
          'project_id': projectId,
          'project_name': project.name,
          'file_name': fileName,
          'content': chunk,
          'content_length': totalLength,
          'start_offset': start,
          'end_offset': end,
          'has_more': end < totalLength,
          'message': '读取区间 $start-$end / $totalLength。追加写入必须使用完整文件的 content_length 作为 expected_length。',
        });
      }
      case 'write_workshop_file': {
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        final fileName = (arguments['file_name'] ?? '').toString().trim();
        final rawContent = arguments['content'];
        final append = arguments['append'] == true;
        if (projectId.isEmpty || fileName.isEmpty || rawContent is! String) {
          throw Exception('请提供项目编号、文件名和文本内容');
        }
        final project = await WorkshopStore.getProject(projectId);
        if (project == null) throw Exception('没有找到这个工坊项目');
        final existed = project.files.contains(fileName);
        if (append && !existed) {
          throw Exception('追加失败：文件尚不存在，请先用 append=false 创建文件并写入第一段');
        }
        final expectedLength = arguments['expected_length'];
        late final String content;
        if (append) {
          content = await _withWorkshopFileLock('$projectId/$fileName', () async {
            final existingContent = await WorkshopStore.readFile(projectId, fileName);
            if (expectedLength is! int || expectedLength != existingContent.length) {
              throw Exception('追加已停止以防止重复内容：当前文件长度为 ${existingContent.length}，你提交的 expected_length 为 ${expectedLength ?? '未提供'}。请先读取文件末尾，确认已保存内容后再从断点续写。');
            }
            // Validate and write under the same per-file lock so concurrent
            // appends cannot both pass against one stale length.
            final combined = '$existingContent$rawContent';
            await WorkshopStore.writeFile(projectId, fileName, combined);
            return combined;
          });
        } else {
          // Serialize overwrites with appends too. Otherwise a concurrent
          // append can pass its expected_length check and then be erased by
          // an overwrite that was not participating in the same file lock.
          content = await _withWorkshopFileLock('$projectId/$fileName', () async {
            await WorkshopStore.writeFile(projectId, fileName, rawContent);
            return rawContent;
          });
        }
        final updated = await WorkshopStore.getProject(projectId);
        if (updated == null) throw Exception('文件已写入，但项目元数据读取失败，请先检查工坊项目，不要重复创建。');
        if (updated.name == 'AI生成文件') {
          final root = await getApplicationDocumentsDirectory();
          final directory = Directory('${root.path}/chat_generated');
          if (!await directory.exists()) await directory.create(recursive: true);
          final target = File('${directory.path}/$fileName');
          final temporary = File('${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}');
          await temporary.writeAsString(content, flush: true);
          if (await target.exists()) await target.delete();
          await temporary.rename(target.path);
          await File('${target.path}.source.txt').writeAsString(content, flush: true);
        }
        return jsonEncode({
          'success': true,
          'project_id': updated.id,
          'project_name': updated.name,
          'file_name': fileName,
          'content_length': content.length,
          'operation': append ? 'appended' : existed ? 'overwritten' : 'created',
          'message': append ? '已将新片段追加到原文件末尾，之前内容保持不变。' : existed ? '已覆盖并保存原文件，没有创建副本。' : '已在原项目中创建文件。',
        });
      }
      case 'delete_workshop_file': {
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        final fileName = (arguments['file_name'] ?? '').toString().trim();
        if (projectId.isEmpty || fileName.isEmpty) throw Exception('请提供项目编号和文件名');
        final project = await WorkshopStore.getProject(projectId);
        if (project == null) throw Exception('没有找到这个工坊项目');
        if (!project.files.contains(fileName)) throw Exception('项目中不存在文件：$fileName');
        final updated = await WorkshopStore.deleteFile(projectId, fileName);
        if (project.name == 'AI生成文件') {
          final root = await getApplicationDocumentsDirectory();
          final local = File('${root.path}/chat_generated/$fileName');
          if (await local.exists()) await local.delete();
          final sidecar = File('${local.path}.source.txt');
          if (await sidecar.exists()) await sidecar.delete();
        }
        return jsonEncode({
          'success': true,
          'project_id': updated.id,
          'project_name': updated.name,
          'deleted_file': fileName,
          'remaining_files': updated.files,
        });
      }
      case 'list_schedules': {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.assistant.schedules.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('日程数据格式无法读取');
        final from = (arguments['from'] as num?)?.toInt();
        final to = (arguments['to'] as num?)?.toInt();
        final items = decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).where((item) {
          final timestamp = (item['timestamp'] as num?)?.toInt() ?? 0;
          return (from == null || timestamp >= from) && (to == null || timestamp <= to);
        }).toList()..sort((a, b) => ((a['timestamp'] as num?)?.toInt() ?? 0).compareTo((b['timestamp'] as num?)?.toInt() ?? 0));
        return jsonEncode(items);
      }
      case 'add_schedule': {
        final title = (arguments['title'] ?? '').toString().trim();
        final timestamp = (arguments['timestamp'] as num?)?.toInt();
        if (title.isEmpty) throw Exception('日程标题不能为空');
        if (timestamp == null || timestamp.toString().length != 13) throw Exception('请提供 13 位 Unix 毫秒时间戳');
        final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
        if (date.isBefore(DateTime.now().subtract(const Duration(minutes: 1)))) throw Exception('不能添加已经过去的日程');
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.assistant.schedules.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('日程数据格式无法读取');
        final id = 'sch_${DateTime.now().microsecondsSinceEpoch}';
        final item = <String, dynamic>{
          'id': id,
          'title': title,
          'timestamp': timestamp,
          'note': (arguments['note'] ?? '').toString(),
          'remind': false,
          'done': false,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
          'source': 'assistant',
        };
        final items = decoded.whereType<Map>().map((value) => Map<String, dynamic>.from(value)).toList()..add(item);
        await prefs.setString('xiaowo.assistant.schedules.v1', jsonEncode(items));
        return jsonEncode({'success': true, ...item, 'message': '已保存到小窝日程。当前版本先保存日程记录，尚未启用系统弹窗提醒。'});
      }
      case 'change_schedule': {
        final id = (arguments['id'] ?? '').toString().trim();
        if (id.isEmpty) throw Exception('请提供日程 ID');
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.assistant.schedules.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('日程数据格式无法读取');
        final items = decoded.whereType<Map>().map((value) => Map<String, dynamic>.from(value)).toList();
        final index = items.indexWhere((item) => item['id'] == id);
        if (index < 0) return jsonEncode({'success': false, 'message': '没有找到这个日程'});
        if (arguments['delete'] == true) {
          items.removeAt(index);
          await prefs.setString('xiaowo.assistant.schedules.v1', jsonEncode(items));
          return jsonEncode({'success': true, 'deleted': id});
        }
        final item = items[index];
        if (arguments.containsKey('title')) item['title'] = (arguments['title'] ?? '').toString().trim();
        if (arguments.containsKey('timestamp')) {
          final timestamp = (arguments['timestamp'] as num?)?.toInt();
          if (timestamp == null || timestamp.toString().length != 13) throw Exception('请提供 13 位 Unix 毫秒时间戳');
          item['timestamp'] = timestamp;
        }
        if (arguments.containsKey('note')) item['note'] = (arguments['note'] ?? '').toString();
        if (arguments.containsKey('done')) item['done'] = arguments['done'] == true;
        await prefs.setString('xiaowo.assistant.schedules.v1', jsonEncode(items));
        return jsonEncode({'success': true, ...item});
      }
      case 'add_alarm': {
        final hour = (arguments['hour'] as num?)?.toInt();
        final minute = (arguments['minute'] as num?)?.toInt();
        if (hour == null || hour < 0 || hour > 23 || minute == null || minute < 0 || minute > 59) {
          throw Exception('闹钟时间无效，小时需为 0 到 23，分钟需为 0 到 59');
        }
        final message = (arguments['message'] ?? '小窝闹钟').toString().trim();
        final days = (arguments['days'] as List?)?.whereType<num>().map((value) => value.toInt()).toList();
        if (days != null && days.any((day) => day < 1 || day > 7)) throw Exception('重复星期需为 1 到 7');
        await XiaowoDeviceControlBridge.setSystemAlarm(
          hour: hour,
          minute: minute,
          message: message.isEmpty ? '小窝闹钟' : message,
          days: days,
        );
        return jsonEncode({
          'success': true,
          'hour': hour,
          'minute': minute,
          'days': days ?? <int>[],
          'message': '已打开 Android 系统时钟的闹钟设置页面，请在系统时钟中确认并保存。',
        });
      }
      case 'list_contacts': {
        final contacts = await ContactStore.load();
        final activeId = await ContactStore.activeId();
        return jsonEncode({
          'active_contact_id': activeId,
          'contacts': contacts.map((item) => {
            'id': item.id, 'name': item.name, 'bio': item.bio,
            'handle': item.handle, 'group': item.group, 'kind': item.kind,
            'is_active': item.id == activeId,
          }).toList(),
        });
      }
      case 'read_contact_profile': {
        final id = (arguments['contact_id'] ?? '').toString().trim();
        if (id.isEmpty) throw Exception('请提供联系人 ID');
        final contacts = await ContactStore.load();
        final matches = contacts.where((value) => value.id == id).toList();
        if (matches.isEmpty) throw Exception('没有找到这个联系人');
        final item = matches.first;
        return jsonEncode({
          'id': item.id, 'name': item.name, 'bio': item.bio,
          'persona_prompt': item.prompt, 'appearance_prompt': item.appearancePrompt,
          'image_prompt': item.imagePrompt, 'negative_image_prompt': item.negativeImagePrompt,
          'greeting': item.greeting, 'group': item.group, 'kind': item.kind,
        });
      }
      case 'search_worldbook': {
        final query = (arguments['query'] ?? '').toString().trim().toLowerCase();
        if (query.isEmpty) throw Exception('请提供世界书搜索关键词');
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 10).clamp(1, 30);
        final entries = await WorldbookStore.loadEntries();
        final matches = entries.where((item) =>
          [item.title, item.content, item.keys, item.secondaryKeys, item.category, item.bookName]
            .any((value) => value.toLowerCase().contains(query))
        ).take(limit).map((item) => {
          'id': item.id, 'title': item.title, 'content': item.content,
          'keys': item.keys, 'secondary_keys': item.secondaryKeys,
          'scope': item.scope, 'category': item.category,
          'book_name': item.bookName, 'enabled': item.enabled,
        }).toList();
        return jsonEncode({'count': matches.length, 'entries': matches});
      }
      case 'list_ledger_entries': {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.ledger.entries.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('账本数据格式无法读取');
        final month = (arguments['month'] ?? '').toString().trim();
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 30).clamp(1, 100);
        final items = decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).where((item) {
          if (month.isEmpty) return true;
          final date = (item['date'] ?? item['day'] ?? '').toString();
          return date.startsWith(month);
        }).toList()..sort((a, b) => (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));
        return jsonEncode({'count': items.length, 'entries': items.take(limit).toList()});
      }
      case 'read_mood_history': {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.mood.entries.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('心情记录格式无法读取');
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 30).clamp(1, 100);
        final items = decoded.whereType<Map>().toList()
          ..sort((a, b) => (b['created'] ?? '').toString().compareTo((a['created'] ?? '').toString()));
        return jsonEncode({'count': items.length, 'entries': items.take(limit).toList()});
      }
      case 'list_moments': {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.moments.posts.v1') ?? '[]';
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw Exception('动态数据格式无法读取');
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 20).clamp(1, 100);
        final items = decoded.whereType<Map>().toList()
          ..sort((a, b) => (b['createdAt'] ?? '').toString().compareTo((a['createdAt'] ?? '').toString()));
        return jsonEncode({'count': items.length, 'posts': items.take(limit).toList()});
      }
      case 'read_wakeup_state': {
        final prefs = await SharedPreferences.getInstance();
        final state = jsonDecode(prefs.getString('xiaowo.wakeup.state.v1') ?? '{}');
        final events = jsonDecode(prefs.getString('xiaowo.wakeup.events.v1') ?? '[]');
        return jsonEncode({
          'state': state is Map ? state : {},
          'recent_events': events is List ? events.take(20).toList() : [],
          'background_scheduler_enabled': false,
          'note': '当前读取的是本地状态配置；真正的 Android 后台唤醒调度尚未接入。',
        });
      }
      case 'list_workflows': {
        final prefs = await SharedPreferences.getInstance();
        final decoded = jsonDecode(prefs.getString('xiaowo.workflows.v1') ?? '[]');
        if (decoded is! List) throw Exception('工作流数据格式无法读取');
        return jsonEncode(decoded);
      }
      case 'read_current_app': {
        final app = await XiaowoDeviceControlBridge.currentApp();
        if (app['permissionRequired'] == true) {
          return jsonEncode({
            'permissionRequired': true,
            'permission': 'accessibility',
            'message': '需要你先在系统无障碍设置中主动启用小窝服务，才能识别当前前台应用。',
          });
        }
        if (app.isEmpty || app['packageName'] == null) {
          return jsonEncode({'available': false, 'message': '暂时没有获取到前台应用信息'});
        }
        return jsonEncode({'available': true, ...app});
      }
      case 'open_accessibility_settings': {
        final opened = await XiaowoDeviceControlBridge.openAccessibilitySettings();
        if (opened['opened'] != true) throw Exception('设备没有提供无障碍设置快捷入口，请手动打开系统设置');
        if (opened['screen'] == 'settings_fallback') return jsonEncode(opened);
        return '已打开 Android 无障碍设置。是否启用小窝的专注锁服务由你决定。';
      }
      case 'read_notification_access_status': {
        final status = await XiaowoDeviceControlBridge.notificationAccessStatus();
        return jsonEncode(status);
      }
      case 'read_notifications': {
        final status = await XiaowoDeviceControlBridge.notificationAccessStatus();
        if (status['granted'] != true) {
          return jsonEncode({
            'permissionRequired': true,
            'permission': 'notification_listener',
            'message': '需要你先在 Android 通知使用权设置中主动允许小窝读取通知。',
          });
        }
        final scope = (arguments['scope'] ?? 'current').toString();
        if (!const {'current', 'recent'}.contains(scope)) throw Exception('通知范围只能是 current 或 recent');
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 30).clamp(1, 50);
        final packageName = arguments['package_name']?.toString().trim();
        final notifications = await XiaowoDeviceControlBridge.readNotifications(
          scope: scope,
          packageName: packageName,
          limit: limit,
        );
        return jsonEncode({
          'scope': scope,
          'count': notifications.length,
          'notifications': notifications,
        });
      }
      case 'open_notification_listener_settings': {
        final opened = await XiaowoDeviceControlBridge.openNotificationListenerSettings();
        if (opened['opened'] != true) throw Exception('设备没有提供通知使用权设置快捷入口，请手动打开系统设置');
        if (opened['screen'] == 'settings_fallback') return jsonEncode(opened);
        return '已打开 Android 通知使用权设置。是否授权由你在系统页面中决定。';
      }
      case 'read_device_info': {
        final info = await XiaowoDeviceControlBridge.deviceInfo();
        if (info.isEmpty) throw Exception('暂时无法读取手机设备信息');
        return jsonEncode(info);
      }
      case 'read_battery': {
        final battery = await XiaowoDeviceControlBridge.batteryStatus();
        if (battery.isEmpty) throw Exception('暂时无法读取手机电量');
        return jsonEncode(battery);
      }
      case 'list_installed_apps': {
        final apps = await XiaowoDeviceControlBridge.installedApps();
        return jsonEncode(apps);
      }
      case 'open_app': {
        var packageName = (arguments['package_name'] ?? '').toString().trim();
        final appName = (arguments['app_name'] ?? '').toString().trim();
        String? resolvedName;
        if (packageName.isEmpty) {
          if (appName.isEmpty) throw Exception('请提供应用名称或包名');
          final apps = await XiaowoDeviceControlBridge.installedApps();
          final normalized = appName.toLowerCase().replaceAll(RegExp(r'\s+'), '');
          final exact = apps.where((app) =>
            (app['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'\s+'), '') == normalized
          ).toList();
          final matches = exact.isNotEmpty ? exact : apps.where((app) {
            final name = (app['name'] ?? '').toString().toLowerCase().replaceAll(RegExp(r'\s+'), '');
            return name.contains(normalized) || normalized.contains(name);
          }).toList();
          if (matches.isEmpty) throw Exception('手机应用列表中没有找到「$appName」。请先查看已安装应用列表确认名称。');
          if (matches.length > 1) {
            throw Exception('找到多个匹配应用，请指定其中一个：${matches.map((app) => app['name']).join('、')}');
          }
          packageName = (matches.first['packageName'] ?? '').toString();
          resolvedName = (matches.first['name'] ?? appName).toString();
        }
        if (!packageName.contains('.')) throw Exception('应用包名无效：$packageName');
        final opened = await XiaowoDeviceControlBridge.openApp(packageName);
        if (!opened) throw Exception('系统中没有找到可启动的应用：${resolvedName ?? packageName}');
        return jsonEncode({
          'success': true,
          'packageName': packageName,
          'appName': resolvedName ?? appName,
          'message': '已请求系统打开应用',
        });
      }
      case 'read_sound_state': {
        final state = await XiaowoDeviceControlBridge.soundState();
        if (state.isEmpty) throw Exception('暂时无法读取手机声音状态');
        return jsonEncode(state);
      }
      case 'set_sound_state': {
        final mode = arguments['mode']?.toString();
        final stream = arguments['stream']?.toString();
        final level = (arguments['level'] as num?)?.toInt();
        final dnd = arguments['dnd']?.toString();
        if (mode == null && stream == null && dnd == null) {
          throw Exception('请提供要调整的铃声模式、勿扰状态或音量参数');
        }
        if (level != null && (level < 0 || level > 100)) {
          throw Exception('音量百分比必须在 0 到 100 之间');
        }
        if (stream != null && !const {'music', 'ring', 'notification', 'alarm'}.contains(stream)) {
          throw Exception('不支持这个音量通道');
        }
        if (mode != null && !const {'normal', 'vibrate', 'silent'}.contains(mode)) {
          throw Exception('不支持这个铃声模式');
        }
        if (dnd != null && !const {'on', 'off'}.contains(dnd)) {
          throw Exception('勿扰状态只能是 on 或 off');
        }
        final result = await XiaowoDeviceControlBridge.setSound(
          mode: mode, stream: stream, level: level, dnd: dnd,
        );
        return jsonEncode(result);
      }
      case 'open_notification_policy_settings': {
        await XiaowoDeviceControlBridge.openNotificationPolicySettings();
        return '已打开 Android 勿扰访问权限设置。是否授权由你在系统页面中决定。';
      }
      case 'list_locked_apps': {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.app_focus_locks.v1');
        if (raw == null || raw.isEmpty) return '当前没有配置应用专注锁。';
        final decoded = jsonDecode(raw);
        if (decoded is! List) return '应用专注锁数据格式无法读取。';
        final now = DateTime.now();
        final active = decoded.whereType<Map>().where((item) {
          final until = DateTime.tryParse(item['until']?.toString() ?? '');
          return until != null && until.isAfter(now);
        }).map((item) => {
          'packageName': item['packageName'] ?? '',
          'appName': item['appName'] ?? '',
          'until': item['until'] ?? '',
        }).toList();
        return jsonEncode(active);
      }
      case 'lock_app': {
        final packageName = (arguments['package_name'] ?? '').toString().trim();
        final appName = (arguments['app_name'] ?? '').toString().trim();
        final minutes = (arguments['minutes'] as num?)?.toInt();
        final mode = (arguments['mode'] ?? 'normal').toString() == 'strict' ? 'strict' : 'normal';
        if (packageName.isEmpty || !packageName.contains('.') || appName.isEmpty) {
          throw Exception('请提供有效的应用名称和 Android 包名');
        }
        if (packageName == 'com.water1014.xiaowo') {
          throw Exception('不能锁定小窝自身，避免把你锁在应用外');
        }
        if (minutes == null || minutes < 15 || minutes > 1440) {
          throw Exception('锁定时长必须在 15 到 1440 分钟之间');
        }
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.app_focus_locks.v1');
        final decoded = raw == null || raw.isEmpty ? <dynamic>[] : jsonDecode(raw);
        if (decoded is! List) throw Exception('应用专注锁数据格式无法读取');
        final locks = decoded.whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => item['packageName'] != packageName && DateTime.tryParse(item['until']?.toString() ?? '')?.isAfter(DateTime.now()) == true)
            .toList();
        final messages = await AppFocusLockMessages.generate(appName: appName, reference: (arguments['message_context'] ?? '').toString());
        final until = DateTime.now().add(Duration(minutes: minutes));
        locks.add({
          'packageName': packageName,
          'appName': appName,
          'until': until.toIso8601String(),
          'note': '由宋祁发起的专注锁',
          'messages': messages,
          'mode': mode,
        });
        await prefs.setString('xiaowo.app_focus_locks.v1', jsonEncode(locks));
        return jsonEncode({'success': true, 'appName': appName, 'packageName': packageName, 'until': until.toIso8601String(), 'minutes': minutes,
          'messagesPrepared': messages.length});
      }
      case 'unlock_app': {
        final packageName = (arguments['package_name'] ?? '').toString().trim();
        if (packageName.isEmpty) throw Exception('请提供要解除锁定的应用包名');
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('xiaowo.app_focus_locks.v1');
        final decoded = raw == null || raw.isEmpty ? <dynamic>[] : jsonDecode(raw);
        if (decoded is! List) throw Exception('应用专注锁数据格式无法读取');
        final target = decoded.whereType<Map>().where((item) => item['packageName'] == packageName).toList();
        if (target.isEmpty) return jsonEncode({'success': true, 'removed': 0, 'packageName': packageName});
        final lock = Map<String, dynamic>.from(target.first);
        if (lock['mode'] == 'strict') {
          final requestedAt = DateTime.tryParse(lock['unlockRequestedAt']?.toString() ?? '');
          if (requestedAt == null) {
            lock['unlockRequestedAt'] = DateTime.now().toIso8601String();
            final updated = decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
            final index = updated.indexWhere((item) => item['packageName'] == packageName);
            if (index >= 0) updated[index] = lock;
            await prefs.setString('xiaowo.app_focus_locks.v1', jsonEncode(updated));
            return jsonEncode({'success': false, 'cooldownStarted': true, 'waitMinutes': 5, 'message': '严格锁已申请解除，5 分钟冷静期结束后再调用一次 unlock_app。'});
          }
          final availableAt = requestedAt.add(const Duration(minutes: 5));
          if (DateTime.now().isBefore(availableAt)) {
            final remaining = availableAt.difference(DateTime.now());
            return jsonEncode({'success': false, 'cooldown': true, 'waitSeconds': remaining.inSeconds, 'message': '严格锁仍在冷静期，暂不能解除。'});
          }
        }
        final before = decoded.length;
        final locks = decoded.whereType<Map>()
            .where((item) => item['packageName'] != packageName)
            .map((item) => Map<String, dynamic>.from(item)).toList();
        await prefs.setString('xiaowo.app_focus_locks.v1', jsonEncode(locks));
        return jsonEncode({'success': true, 'removed': before - locks.length, 'packageName': packageName});
      }
      case 'list_workshop_apps':
        final apps = await WorkshopStore.listProjects(publishedOnly: true);
        return jsonEncode(apps.map((app) => {
          'id': app.id,
          'name': app.name,
          'description': app.description,
          'files': app.files,
        }).toList());
      case 'read_workshop_app':
        final appId = (arguments['app_id'] ?? '').toString().trim();
        if (appId.isEmpty) throw Exception('请提供工坊应用编号');
        final apps = await WorkshopStore.listProjects(publishedOnly: true);
        if (!apps.any((app) => app.id == appId)) throw Exception('应用不存在或尚未发布，宋祁只能读取已发布的工坊应用');
        final permissions = await WorkshopStore.assistantPermissions(appId);
        if (permissions['read'] != true) throw Exception('这个应用尚未授权宋祁读取内容');
        return WorkshopStore.readAppContext(appId);
      case 'write_workshop_app_data':
        final appId = (arguments['app_id'] ?? '').toString().trim();
        final rawData = arguments['data'];
        if (appId.isEmpty || rawData is! Map) throw Exception('请提供应用编号和 JSON 数据对象');
        final apps = await WorkshopStore.listProjects(publishedOnly: true);
        if (!apps.any((app) => app.id == appId)) throw Exception('应用不存在或尚未发布，不能写入');
        final permissions = await WorkshopStore.assistantPermissions(appId);
        if (permissions['write'] != true) throw Exception('这个应用尚未授权宋祁写入数据，请先在工坊权限设置中开启');
        final updated = await WorkshopStore.writeAppData(appId, Map<String, dynamic>.from(rawData));
        return jsonEncode({'success': true, 'app': updated.name, 'saved': 'data.json', 'data': await WorkshopStore.readAppData(appId)});
      case 'call_workshop_app_action':
        final appId = (arguments['app_id'] ?? '').toString().trim();
        final actionId = (arguments['action_id'] ?? '').toString().trim();
        final rawPayload = arguments['payload'];
        if (appId.isEmpty || actionId.isEmpty || rawPayload is! Map) {
          throw Exception('请提供应用编号、动作编号和参数对象');
        }
        final apps = await WorkshopStore.listProjects(publishedOnly: true);
        if (!apps.any((app) => app.id == appId)) throw Exception('应用不存在或尚未发布');
        return jsonEncode(await WorkshopStore.executeAppAction(
          appId,
          actionId,
          Map<String, dynamic>.from(rawPayload),
        ));
      case 'search_memories':
        final query = (arguments['query'] ?? '').toString();
        final matches = await ChatMemoryStore.searchMemories(query, limit: 8);
        return jsonEncode(matches.map((item) => {
          'content': item.content,
          'category': item.category,
          'locked': item.locked,
          'sourceText': item.sourceText,
          'sourceCreatedAt': item.sourceCreatedAt.toIso8601String(),
        }).toList());
      case 'search_chat_history':
        final query = (arguments['query'] ?? '').toString();
        final matches = await ChatMemoryStore.searchOriginalMessages(
          query: query,
          activeConversationId: activeConversationId,
          recentMessageKeys: recentMessageKeys,
          limit: 8,
        );
        return jsonEncode(matches.map((item) => {
          'conversation': item.conversationTitle,
          'time': item.createdAt.toIso8601String(),
          'speaker': item.mine ? '用户' : '宋祁',
          'text': item.text,
          'score': item.score,
        }).toList());
      case 'list_diary_entries':
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('flutter_diary_entries');
        if (raw == null || raw.isEmpty) return '日记里还没有记录。';
        final decoded = jsonDecode(raw);
        if (decoded is! List) return '日记数据格式暂时无法读取。';
        final type = (arguments['type'] ?? 'all').toString();
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 10).clamp(1, 20).toInt();
        final entries = decoded.whereType<Map>().where((entry) =>
          type == 'all' || (entry['type'] ?? 'long').toString() == type).toList();
        entries.sort((a, b) => (b['time'] ?? '').toString().compareTo((a['time'] ?? '').toString()));
        return jsonEncode(entries.take(limit).map((entry) => {
          'type': entry['type'] ?? 'long',
          'owner': entry['owner'] ?? 'me',
          'title': entry['title'] ?? '',
          'content': entry['body'] ?? entry['content'] ?? '',
          'time': entry['time'] ?? entry['date'] ?? '',
        }).toList());
      case 'list_stickers':
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('chat.stickers.v1');
        if (raw == null || raw.isEmpty) return '还没有收藏表情包。';
        final decoded = jsonDecode(raw);
        if (decoded is! List) return '表情包数据格式暂时无法读取。';
        return jsonEncode(decoded.whereType<Map>().map((item) => {
          'category': item['category'] ?? '常用',
          'type': item['type'] ?? 'url',
          'source': item['source'] ?? '',
        }).toList());

      case 'read_music_account_status':
        return MusicPage.readMusicAccountStatusForTool();
      case 'search_music':
        return MusicPage.searchSongsForTool(
          (arguments['query'] ?? '').toString(),
          limit: ((arguments['limit'] as num?)?.toInt() ?? 8).clamp(1, 10).toInt(),
        );
      case 'play_music':
        return MusicPage.playSongForTool(
          (arguments['query'] ?? '').toString(),
          index: ((arguments['index'] as num?)?.toInt() ?? 1).clamp(1, 30).toInt(),
        );
      case 'list_music_queue':
        return MusicPage.readQueueForTool();
      case 'pause_music':
        return MusicPage.pauseForTool();
      case 'resume_music':
        return MusicPage.resumeForTool();
      case 'next_music':
        return MusicPage.nextForTool();
      case 'search_workspace_files': {
        final root = await getApplicationDocumentsDirectory();
        final directory = Directory('${root.path}/chat_generated');
        final query = (arguments['query'] ?? '').toString().trim().toLowerCase();
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 15).clamp(1, 30).toInt();
        final files = <Map<String, dynamic>>[];
        if (await directory.exists()) {
          await for (final entity in directory.list(followLinks: false)) {
            if (entity is! File) continue;
            final name = entity.uri.pathSegments.isEmpty ? '' : Uri.decodeComponent(entity.uri.pathSegments.last);
            if (name.startsWith('.') || name.contains('.bak-') || name.contains('.tmp-') || name.endsWith('.source.txt')) continue;
            if (query.isNotEmpty && !name.toLowerCase().contains(query)) continue;
            final stat = await entity.stat();
            files.add({
              'filename': name,
              'extension': name.contains('.') ? name.split('.').last.toLowerCase() : '',
              'sizeBytes': stat.size,
              'modified': stat.modified.toIso8601String(),
              'storage': 'chat_generated',
            });
          }
        }
        final project = await WorkshopStore.findGeneratedFilesProject();
        if (project != null) {
          for (final name in project.files) {
            if (query.isNotEmpty && !name.toLowerCase().contains(query)) continue;
            try {
              final size = await WorkshopStore.fileSize(project.id, name);
              files.add({
                'filename': name,
                'extension': name.contains('.') ? name.split('.').last.toLowerCase() : '',
                'sizeBytes': size,
                'modified': project.updatedAt.toIso8601String(),
                'storage': 'workshop',
                'project_id': project.id,
                'project_name': project.name,
              });
            } catch (_) {}
          }
        }
        files.sort((a, b) => (b['modified'] as String).compareTo(a['modified'] as String));
        final seenNames = <String>{};
        final uniqueFiles = files.where((item) => seenNames.add((item['filename'] ?? '').toString())).toList();
        return jsonEncode(uniqueFiles.take(limit).toList());
      }
      case 'read_workspace_text_file': {
        final filename = (arguments['filename'] ?? '').toString().trim();
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        if (filename.isEmpty || filename == '.' || filename == '..' ||
            filename.contains('/') || filename.contains(String.fromCharCode(92))) {
          throw Exception('请提供不含路径的完整文件名');
        }
        final extension = filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
        const readableExtensions = {
          'txt', 'md', 'markdown', 'csv', 'json', 'html', 'htm', 'css', 'js',
          'mjs', 'ts', 'tsx', 'jsx', 'xml', 'yaml', 'yml', 'log', 'svg',
          'dart', 'py', 'java', 'kt', 'kts', 'swift', 'c', 'h', 'cpp',
          'hpp', 'rs', 'go', 'php', 'rb', 'sh', 'bash', 'sql', 'toml',
          'ini', 'conf', 'properties', 'gradle',
        };
        if (!readableExtensions.contains(extension)) {
          throw Exception('出于安全考虑，目前只允许读取文本、网页和代码文件');
        }
        String content;
        if (projectId.isNotEmpty) {
          content = await WorkshopStore.readFile(projectId, filename);
        } else {
          final root = await getApplicationDocumentsDirectory();
          final file = File('${root.path}/chat_generated/$filename');
          if (await file.exists() && await FileSystemEntity.type(file.path, followLinks: false) == FileSystemEntityType.file) {
            if (await file.length() > 2 * 1024 * 1024) throw Exception('文件超过 2 MB，暂不通过聊天工具读取');
            content = await file.readAsString();
          } else {
            final project = await WorkshopStore.findGeneratedFilesProject();
            if (project == null || !project.files.contains(filename)) throw Exception('仓库或工坊中没有找到这个文件');
            content = await WorkshopStore.readFile(project.id, filename);
          }
        }
        final truncated = content.length > 12000;
        return jsonEncode({
          'filename': filename,
          'content': truncated ? content.substring(0, 12000) : content,
          'truncated': truncated,
          'totalCharacters': content.length,
        });
      }
      case 'write_workspace_text_file': {
        final filename = WorkshopStore.validateFileName((arguments['filename'] ?? '').toString());
        final content = (arguments['content'] ?? '').toString();
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        if (utf8.encode(content).length > 2 * 1024 * 1024) throw Exception('单个文本文件不能超过 2 MB');
        WorkshopProject? project;
        if (projectId.isNotEmpty) {
          project = await WorkshopStore.writeFile(projectId, filename, content);
        } else {
          final existingProject = await WorkshopStore.findGeneratedFilesProject();
          if (existingProject != null && existingProject.files.contains(filename)) {
            project = await WorkshopStore.writeFile(existingProject.id, filename, content);
          } else {
            project = await WorkshopStore.saveGeneratedFile(
              fileName: filename,
              content: content,
              overwriteExisting: true,
            );
          }
        }
        // Mirror only the dedicated AI-generated-files project. An explicit
        // write into another workshop project must not overwrite a chat file
        // that happens to have the same filename.
        if (projectId.isEmpty || project.name == 'AI生成文件') {
          final root = await getApplicationDocumentsDirectory();
          final directory = Directory('${root.path}/chat_generated');
          if (!await directory.exists()) await directory.create(recursive: true);
          final target = File('${directory.path}/$filename');
          final temporary = File('${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}');
          await temporary.writeAsString(content, flush: true);
          if (await target.exists()) await target.delete();
          await temporary.rename(target.path);
          await File('${target.path}.source.txt').writeAsString(content, flush: true);
        }
        return jsonEncode({
          'success': true,
          'filename': filename,
          'project_id': project.id,
          'message': '已覆盖保存原文件「$filename」，没有创建新副本。',
        });
      }
      case 'delete_workspace_file': {
        final filename = WorkshopStore.validateFileName((arguments['filename'] ?? '').toString());
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        var deleted = false;
        final root = await getApplicationDocumentsDirectory();
        final file = File('${root.path}/chat_generated/$filename');
        if (projectId.isNotEmpty) {
          final project = await WorkshopStore.getProject(projectId);
          if (project == null || !project.files.contains(filename)) throw Exception('工坊项目中没有找到这个文件');
          await WorkshopStore.deleteFile(projectId, filename);
          if (project.name == 'AI生成文件') {
            final root = await getApplicationDocumentsDirectory();
            final local = File('${root.path}/chat_generated/$filename');
            if (await local.exists()) await local.delete();
            final sidecar = File('${local.path}.source.txt');
            if (await sidecar.exists()) await sidecar.delete();
          }
          deleted = true;
        } else {
          final projectDeleted = await WorkshopStore.deleteGeneratedFile(filename);
          deleted = deleted || projectDeleted;
        }
        // Only mirror files in the AI-generated project (or legacy calls
        // without a project id) to chat_generated. A same-named file in an
        // unrelated workshop project must never delete another local file.
        if (projectId.isEmpty && await file.exists() &&
            await FileSystemEntity.type(file.path, followLinks: false) == FileSystemEntityType.file) {
          await file.delete();
          deleted = true;
          final source = File('${file.path}.source.txt');
          if (await source.exists()) await source.delete();
        }
        if (!deleted) throw Exception('没有找到需要删除的文件：$filename');
        return jsonEncode({'success': true, 'deleted': filename});
      }
      case 'rename_workspace_file': {
        final filename = WorkshopStore.validateFileName((arguments['filename'] ?? '').toString());
        final newFilename = WorkshopStore.validateFileName((arguments['new_filename'] ?? '').toString());
        final projectId = (arguments['project_id'] ?? '').toString().trim();
        if (filename == newFilename) throw Exception('新旧文件名相同');
        final root = await getApplicationDocumentsDirectory();
        final directory = Directory('${root.path}/chat_generated');
        final source = File('${directory.path}/$filename');
        final target = File('${directory.path}/$newFilename');
        final project = projectId.isNotEmpty
            ? await WorkshopStore.getProject(projectId)
            : await WorkshopStore.findGeneratedFilesProject();
        final inProject = project != null && project.files.contains(filename);
        // Keep local chat-generated copies in sync only for the generated-files
        // project. Other workshop projects may legitimately share a filename.
        final mirrorsChatGenerated = projectId.isEmpty || project?.name == 'AI生成文件';
        final inLocal = mirrorsChatGenerated && await source.exists();
        if (!inProject && !inLocal) throw Exception('没有找到需要重命名的文件：$filename');
        if (inLocal && await target.exists()) throw Exception('目标文件名已经存在：$newFilename');
        var renamedLocal = false;
        try {
          if (inProject) await WorkshopStore.renameFile(project.id, filename, newFilename);
          if (inLocal) {
            await source.rename(target.path);
            renamedLocal = true;
            final sourceSidecar = File('${source.path}.source.txt');
            if (await sourceSidecar.exists()) await sourceSidecar.rename('${target.path}.source.txt');
          }
        } catch (_) {
          if (renamedLocal && await target.exists() && !await source.exists()) {
            await target.rename(source.path);
          }
          rethrow;
        }
        return jsonEncode({'success': true, 'old_filename': filename, 'filename': newFilename});
      }
      case 'save_memory':
        final content = (arguments['content'] ?? '').toString().trim();
        if (content.isEmpty) throw Exception('记忆内容不能为空');
        await ChatMemoryStore.addManual(
          content: content,
          category: (arguments['category'] ?? '重要记忆').toString(),
        );
        return '已将内容保存到小窝长期记忆。原始聊天记录保持不变。';
      case 'create_diary_entry':
        final body = (arguments['content'] ?? '').toString().trim();
        if (body.isEmpty) throw Exception('日记内容不能为空');
        final now = DateTime.now();
        final title = (arguments['title'] ?? '').toString().trim();
        final type = (arguments['type'] ?? 'long').toString() == 'note' ? 'note' : 'long';
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('flutter_diary_entries');
        final entries = <dynamic>[];
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) entries.addAll(decoded);
        }
        entries.insert(0, {
          'id': 'diary_${now.microsecondsSinceEpoch}',
          'type': type,
          'owner': 'ta',
          'title': title,
          'body': body,
          'content': body,
          'date': now.toIso8601String(),
          'time': now.toIso8601String(),
          'updatedAt': now.toIso8601String(),
          'imagePath': '',
          'image': '',
          'comment': '',
        });
        await prefs.setString('flutter_diary_entries', jsonEncode(entries));
        return '已写入日记，归属为宋祁的记录。';
      default:
        throw Exception('暂不支持这个小窝工具：$name');
    }
  }
}
