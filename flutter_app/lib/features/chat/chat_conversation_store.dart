import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_message.dart';
import 'chat_message_store.dart';

class ChatConversationRecord {
  const ChatConversationRecord({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.summary = '',
    this.contactId = '',
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String summary;
  final String contactId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'summary': summary,
    'contactId': contactId,
  };

  factory ChatConversationRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return ChatConversationRecord(
      id: json['id'] as String? ?? 'conversation',
      title: json['title'] as String? ?? '新聊天',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? now,
      summary: json['summary'] as String? ?? '',
      contactId: json['contactId'] as String? ?? '',
    );
  }

  ChatConversationRecord copyWith({
    String? title,
    DateTime? updatedAt,
    String? summary,
    String? contactId,
  }) => ChatConversationRecord(
    id: id,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    summary: summary ?? this.summary,
    contactId: contactId ?? this.contactId,
  );
}

abstract final class ChatConversationStore {
  static const _indexKey = 'chat.conversations.v1';
  static const _activeKey = 'chat.activeConversation.v1';
  static const _contextLimitKey = 'chat.contextWindowTokens.v1';
  static String _messagesKey(String id) => 'chat.messages.v2.$id';
  static final Map<String, Future<void>> _messageWriteQueues = {};

  static Future<File> _messageFile(String id) async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/xiaowo/conversations');
    if (!await directory.exists()) await directory.create(recursive: true);
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${directory.path}/$safeId.json');
  }

  static Future<void> _writeMessageFile(String id, String encoded) async {
    final target = await _messageFile(id);
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');
    await temporary.writeAsString(encoded, flush: true);
    var movedOld = false;
    try {
      if (await backup.exists()) await backup.delete();
      if (await target.exists()) {
        await target.rename(backup.path);
        movedOld = true;
      }
      await temporary.rename(target.path);
      if (movedOld && await backup.exists()) await backup.delete();
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (movedOld && await backup.exists()) {
        if (await target.exists()) await target.delete();
        await backup.rename(target.path);
      }
      rethrow;
    }
  }

  static String _contextLimitKeyFor(String modelKey) =>
      '$_contextLimitKey.${Uri.encodeComponent(modelKey)}';

  static Future<int> loadContextLimit(String modelKey) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_contextLimitKeyFor(modelKey)) ?? 32768;
  }

  static Future<void> saveContextLimit(String modelKey, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_contextLimitKeyFor(modelKey), value);
  }

  static String _cacheUsageKey(String modelKey) =>
      'chat.cacheUsage.v1.${Uri.encodeComponent(modelKey)}';

  static Future<Map<String, int>> loadCacheUsage(String modelKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheUsageKey(modelKey));
    if (raw == null || raw.isEmpty) {
      return const {
        'hits': 0,
        'misses': 0,
        'creations': 0,
        'reported': 0,
      };
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        'hits': (decoded['hits'] as num?)?.toInt() ?? 0,
        'misses': (decoded['misses'] as num?)?.toInt() ?? 0,
        'creations': (decoded['creations'] as num?)?.toInt() ?? 0,
        'reported': (decoded['reported'] as num?)?.toInt() ?? 0,
      };
    } catch (_) {
      return const {'hits': 0, 'misses': 0, 'creations': 0, 'reported': 0};
    }
  }

  static Future<void> recordCacheUsage(
    String modelKey, {
    int? hits,
    int? misses,
    int? creations,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadCacheUsage(modelKey);
    await prefs.setString(_cacheUsageKey(modelKey), jsonEncode({
      'hits': current['hits']! + (hits ?? 0),
      'misses': current['misses']! + (misses ?? 0),
      'creations': current['creations']! + (creations ?? 0),
      'reported': 1,
    }));
  }

  static Future<List<ChatConversationRecord>> loadConversations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_indexKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatConversationRecord.fromJson)
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      return const [];
    }
  }

  static Future<ChatConversationRecord> ensureActive() async {
    final prefs = await SharedPreferences.getInstance();
    var conversations = await loadConversations();
    if (conversations.isEmpty) {
      final legacyMessages = await ChatMessageStore.load();
      final now = DateTime.now();
      final firstUserMessages = legacyMessages.where((m) => m.mine && m.text.trim().isNotEmpty).toList();
      final firstUserMessage = firstUserMessages.isEmpty ? null : firstUserMessages.first;
      final title = firstUserMessage == null
          ? '旧聊天记录'
          : _titleFrom(firstUserMessage.text);
      final initial = ChatConversationRecord(
        id: 'conversation_legacy',
        title: title,
        createdAt: legacyMessages.isEmpty ? now : legacyMessages.first.createdAt,
        updatedAt: legacyMessages.isEmpty ? now : legacyMessages.last.createdAt,
      );
      conversations = [initial];
      await prefs.setString(_messagesKey(initial.id), ChatMessageRecord.encodeList(legacyMessages));
      await _writeIndex(prefs, conversations);
      await prefs.setString(_activeKey, initial.id);
      return initial;
    }

    // The default chat entry always resumes the most recently updated window.
    // Explicit window navigation is handled by ChatPage before this fallback.
    final latest = conversations.first;
    if (prefs.getString(_activeKey) != latest.id) {
      await prefs.setString(_activeKey, latest.id);
    }
    return latest;
  }

  static Future<List<ChatMessageRecord>> loadMessages(String id) async {
    final pending = _messageWriteQueues[id];
    if (pending != null) await pending;
    final prefs = await SharedPreferences.getInstance();
    final legacyRaw = prefs.getString(_messagesKey(id));
    final file = await _messageFile(id);
    final backup = File('${file.path}.bak');
    if (!await file.exists() && await backup.exists()) {
      // Recover the previous complete snapshot if the app stopped between
      // renaming the old file and promoting the new temporary file.
      await backup.rename(file.path);
    }
    Future<List<ChatMessageRecord>?> tryRead(File source) async {
      if (!await source.exists()) return null;
      try {
        final raw = await source.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is! List) return null;
        final records = ChatMessageRecord.decodeList(raw);
        // A non-empty archive that decodes to zero records is malformed, not
        // a valid empty conversation. Let backup/legacy recovery handle it.
        if (decoded.isNotEmpty && records.isEmpty) return null;
        return records;
      } catch (_) {
        return null;
      }
    }
    final fileMessages = await tryRead(file);
    if (fileMessages != null) return fileMessages;
    final backupMessages = await tryRead(backup);
    if (backupMessages != null) {
      if (await file.exists()) await file.delete();
      await backup.rename(file.path);
      return backupMessages;
    }
    final legacyMessages = ChatMessageRecord.decodeList(legacyRaw);
    if (legacyRaw != null && legacyRaw.isNotEmpty) {
      await saveMessages(id, legacyMessages);
    }
    return legacyMessages;
  }

  static Future<void> saveMessages(String id, List<ChatMessageRecord> messages) async {
    final encoded = ChatMessageRecord.encodeList(messages);
    final previous = _messageWriteQueues[id] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) => _writeMessageFile(id, encoded));
    _messageWriteQueues[id] = next;
    try {
      await next;
    } finally {
      if (identical(_messageWriteQueues[id], next)) _messageWriteQueues.remove(id);
    }
    final prefs = await SharedPreferences.getInstance();
    final conversations = await loadConversations();
    final index = conversations.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final current = conversations[index];
    var title = current.title;
    if (title == '新聊天') {
      final firstUserMessages = messages.where((item) => item.mine && item.text.trim().isNotEmpty).toList();
      final firstUserMessage = firstUserMessages.isEmpty ? null : firstUserMessages.first;
      if (firstUserMessage != null) title = _titleFrom(firstUserMessage.text);
    }
    conversations[index] = current.copyWith(title: title, updatedAt: DateTime.now());
    await _writeIndex(prefs, conversations);
  }

  static Future<ChatConversationRecord> create({String summary = '', String contactId = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final id = 'conversation_${now.microsecondsSinceEpoch}';
    final record = ChatConversationRecord(
      id: id,
      title: '新聊天',
      createdAt: now,
      updatedAt: now,
      summary: summary,
      contactId: contactId,
    );
    // loadConversations returns an immutable empty const list when no chats exist.
    // Copy before inserting so creating the very first conversation is safe.
    final conversations = (await loadConversations()).toList();
    conversations.insert(0, record);
    await _writeIndex(prefs, conversations);
    await prefs.setString(_activeKey, id);
    await prefs.setString(_messagesKey(id), '[]');
    return record;
  }

  static Future<ChatConversationRecord> ensureForContact(String contactId) async {
    final conversations = await loadConversations();
    final matches = conversations.where((item) => item.contactId == contactId).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (matches.isNotEmpty) {
      await switchTo(matches.first.id);
      return matches.first;
    }
    final active = await ensureActive();
    if (active.contactId.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final updated = active.copyWith(contactId: contactId);
      final all = await loadConversations();
      final index = all.indexWhere((item) => item.id == active.id);
      if (index >= 0) {
        all[index] = updated;
        await _writeIndex(prefs, all);
      }
      await switchTo(updated.id);
      return updated;
    }
    return create(contactId: contactId);
  }

  static Future<void> switchTo(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeKey, id);
  }

  static Future<void> updateSummary(String id, String summary) async {
    final prefs = await SharedPreferences.getInstance();
    final conversations = await loadConversations();
    final index = conversations.indexWhere((item) => item.id == id);
    if (index < 0) return;
    conversations[index] = conversations[index].copyWith(
      summary: summary.trim(),
      updatedAt: DateTime.now(),
    );
    await _writeIndex(prefs, conversations);
  }

  static String _titleFrom(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 22) return compact;
    return '${compact.substring(0, 22)}…';
  }

  static Future<void> _writeIndex(
    SharedPreferences prefs,
    List<ChatConversationRecord> conversations,
  ) => prefs.setString(
    _indexKey,
    jsonEncode(conversations.map((item) => item.toJson()).toList()),
  );
}
