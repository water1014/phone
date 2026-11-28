import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'mcp_store.dart';
import '../chat/chat_memory_store.dart';

typedef ToolApproval = Future<bool> Function(String title, String detail);

class McpToolRuntime {
  static Future<List<Map<String, dynamic>>> enabledToolSchemas() async {
    final result = <Map<String, dynamic>>[];
    for (final tool in xiaowoBuiltInTools) {
      if (await McpStore.isToolEnabled(tool.name)) result.add(tool.toOpenAiTool());
    }
    final servers = await McpStore.loadServers();
    final settings = await McpStore.loadToolSettings();
    for (final server in servers.where((item) => item.enabled)) {
      for (final tool in server.tools) {
        final remoteName = 'mcp_${server.id}__${tool['name']}';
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
        final prefix = 'mcp_${server.id}__';
        if (!name.startsWith(prefix)) continue;
        final remoteName = name.substring(prefix.length);
        final enabled = await McpStore.loadToolSettings();
        if (enabled['remote:${server.id}:${remoteName}'] != true) {
          throw Exception('这个远程工具尚未启用：$remoteName');
        }
        final ask = await McpStore.confirmWrites();
        if (ask && !await approve('调用远程 MCP 工具', '「${server.name}」将执行工具 $remoteName。远程工具可能读取或修改服务端数据，请确认是否继续。')) {
          return '用户取消了这次工具调用。';
        }
        return McpStore.callRemoteTool(server, remoteName, arguments);
      }
      throw Exception('工具不存在或已停用：$name');
    }

    final definition = definitionMatches.first;
    if (!await McpStore.isToolEnabled(name)) throw Exception('这个小窝工具尚未启用：$name');
    if (definition.write && await McpStore.confirmWrites()) {
      final approved = await approve(definition.title, '宋祁希望使用「${definition.title}」。\n参数：${jsonEncode(arguments)}\n是否允许执行？');
      if (!approved) return '用户取消了这次写入操作，没有修改任何数据。';
    }

    switch (name) {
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
        final limit = ((arguments['limit'] as num?)?.toInt() ?? 10).clamp(1, 20);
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
