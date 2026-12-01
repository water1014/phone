import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'chat_conversation_store.dart';
import 'chat_message.dart';

class ChatMemoryRecord {
  const ChatMemoryRecord({
    required this.id,
    required this.content,
    required this.category,
    required this.sourceConversationId,
    required this.sourceCreatedAt,
    required this.sourceText,
    required this.createdAt,
    this.locked = false,
    this.origin = 'auto',
    this.pending = false,
  });

  final String id;
  final String content;
  final String category;
  final String sourceConversationId;
  final DateTime sourceCreatedAt;
  final String sourceText;
  final DateTime createdAt;
  final bool locked;
  final String origin;
  final bool pending;

  ChatMemoryRecord copyWith({
    String? content,
    String? category,
    bool? locked,
    bool? pending,
  }) => ChatMemoryRecord(
    id: id,
    content: content ?? this.content,
    category: category ?? this.category,
    sourceConversationId: sourceConversationId,
    sourceCreatedAt: sourceCreatedAt,
    sourceText: sourceText,
    createdAt: createdAt,
    locked: locked ?? this.locked,
    origin: origin,
    pending: pending ?? this.pending,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'content': content,
    'category': category,
    'sourceConversationId': sourceConversationId,
    'sourceCreatedAt': sourceCreatedAt.toIso8601String(),
    'sourceText': sourceText,
    'createdAt': createdAt.toIso8601String(),
    'locked': locked,
    'origin': origin,
    'pending': pending,
  };

  factory ChatMemoryRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return ChatMemoryRecord(
      id: json['id'] as String? ?? 'memory_${now.microsecondsSinceEpoch}',
      content: json['content'] as String? ?? '',
      category: json['category'] as String? ?? '重要记忆',
      sourceConversationId: json['sourceConversationId'] as String? ?? '',
      sourceCreatedAt: DateTime.tryParse(json['sourceCreatedAt'] as String? ?? '') ?? now,
      sourceText: json['sourceText'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? now,
      locked: json['locked'] as bool? ?? false,
      origin: json['origin'] as String? ?? 'auto',
      pending: json['pending'] as bool? ?? false,
    );
  }
}

class ChatMemorySettings {
  const ChatMemorySettings({
    this.autoSuggest = true,
    this.explicitRequestsAutoApprove = true,
  });

  final bool autoSuggest;
  final bool explicitRequestsAutoApprove;

  ChatMemorySettings copyWith({
    bool? autoSuggest,
    bool? explicitRequestsAutoApprove,
  }) => ChatMemorySettings(
    autoSuggest: autoSuggest ?? this.autoSuggest,
    explicitRequestsAutoApprove:
        explicitRequestsAutoApprove ?? this.explicitRequestsAutoApprove,
  );
}

class ChatMemoryRelation {
  const ChatMemoryRelation({required this.kind, required this.record, required this.score});

  /// "duplicate" or "conflict". These are review hints, never automatic actions.
  final String kind;
  final ChatMemoryRecord record;
  final double score;
}

class ChatHistoryMatch {
  const ChatHistoryMatch({
    required this.conversationId,
    required this.conversationTitle,
    required this.createdAt,
    required this.mine,
    required this.text,
    required this.score,
  });

  final String conversationId;
  final String conversationTitle;
  final DateTime createdAt;
  final bool mine;
  final String text;
  final int score;
}

abstract final class ChatMemoryStore {
  static const _settingsKey = 'chat.longTermMemories.settings.v1';

  static Future<ChatMemorySettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return ChatMemorySettings(
      autoSuggest: prefs.getBool('$_settingsKey.autoSuggest') ?? true,
      explicitRequestsAutoApprove:
          prefs.getBool('$_settingsKey.explicitRequestsAutoApprove') ?? true,
    );
  }

  static Future<void> saveSettings(ChatMemorySettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final autoSuggestSaved = await prefs.setBool(
      '$_settingsKey.autoSuggest',
      settings.autoSuggest,
    );
    final approvalSaved = await prefs.setBool(
      '$_settingsKey.explicitRequestsAutoApprove',
      settings.explicitRequestsAutoApprove,
    );
    if (!autoSuggestSaved || !approvalSaved) {
      throw StateError('记忆规则保存失败');
    }
  }

  static const _storageKey = 'chat.longTermMemories.v1';
  static const _corruptBackupKey = 'chat.longTermMemories.corruptBackup.v1';

  static Future<List<ChatMemoryRecord>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return <ChatMemoryRecord>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatMemoryRecord.fromJson)
          .where((item) => item.content.trim().isNotEmpty)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (error) {
      // Preserve malformed legacy data before allowing a clean list to be
      // written. A bad JSON payload must never disappear silently.
      if (prefs.getString(_corruptBackupKey) == null) {
        final backedUp = await prefs.setString(_corruptBackupKey, raw);
        if (!backedUp) {
          throw StateError('无法备份损坏的记忆数据，已停止修改以保护原内容');
        }
      }
      debugPrint('Long-term memory data was malformed and has been backed up: $error');
      return <ChatMemoryRecord>[];
    }
  }

  static Future<void> _save(List<ChatMemoryRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _storageKey,
      jsonEncode(records.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('长期记忆保存失败');
  }

  static bool _isExplicitMemoryRequest(String text) => RegExp(
    r'^(?:请)?(?:帮我)?(?:记住|记一下|记下来|记得)：?\s*',
  ).hasMatch(text.trim());

  static String? _memoryCandidate(String text) {
    final value = text.trim();
    if (value.length < 5 || value.length > 1200) return null;
    final explicit = RegExp(
      r'^(?:请)?(?:帮我)?(?:记住|记一下|记下来|记得)：?\s*',
    );
    if (explicit.hasMatch(value)) {
      final cleaned = value.replaceFirst(explicit, '').trim();
      return cleaned.isEmpty ? value : cleaned;
    }
    final durableSignals = RegExp(
      r'(我喜欢|我不喜欢|我讨厌|我希望|我习惯|我偏好|以后不要|以后别|以后记得|请不要忘记|我的生日|我的名字|我的职业|我的专业|我的目标|我正在|我目前|我在准备|我打算|我计划|我养了|我家有|我们的约定|我们约定|我们决定|我们第一次|每年|每周|每天|通常|对我来说很重要)',
    );
    if (durableSignals.hasMatch(value)) return value;
    return null;
  }

  static String _categoryFor(String text) {
    if (RegExp(r'(喜欢|不喜欢|讨厌|偏好|习惯|希望)').hasMatch(text)) return '偏好习惯';
    if (RegExp(r'(生日|名字|职业|住在|家人|朋友)').hasMatch(text)) return '个人信息';
    if (RegExp(r'(约定|第一次|纪念|重要|那天|回忆)').hasMatch(text)) return '共同回忆';
    if (RegExp(r'(以后|记住|不要|别)').hasMatch(text)) return '重要约定';
    return '重要记忆';
  }

  static String _reviewComparableText(String text) {
    return text.toLowerCase()
        .replaceAll(RegExp(r'(不喜欢|不想|不希望|不习惯|不要|不能|不可以|不接受|喜欢|想|希望|习惯|要|可以|接受)'), '')
        .replaceAll(RegExp(r'[\s，。！？、；：,.!?;:（）()《》“”"\x27]'), '');
  }

  static Set<String> _reviewBigrams(String text) {
    final value = _reviewComparableText(text);
    final terms = <String>{};
    if (value.length == 1) return {value};
    for (var i = 0; i + 1 < value.length; i++) {
      terms.add(value.substring(i, i + 2));
    }
    return terms;
  }

  static int? _reviewPolarity(String text) {
    final value = text.toLowerCase();
    final negative = RegExp(r'(不喜欢|不想|不希望|不习惯|不要|不能|不可以|不接受)').hasMatch(value);
    final withoutNegative = value.replaceAll(
      RegExp(r'(不喜欢|不想|不希望|不习惯|不要|不能|不可以|不接受)'),
      '',
    );
    final positive = RegExp(r'(喜欢|想|希望|习惯|要|可以|接受)').hasMatch(withoutNegative);
    if (negative == positive) return null;
    return negative ? -1 : 1;
  }

  /// Finds possible duplicates and contradictions for human review.
  /// No record is merged, overwritten, approved, or deleted here.
  static List<ChatMemoryRelation> reviewRelations(
    ChatMemoryRecord candidate,
    List<ChatMemoryRecord> allRecords, {
    int limit = 3,
  }) {
    final candidateText = candidate.content.trim();
    if (candidateText.isEmpty) return const [];
    final candidateTerms = _reviewBigrams(candidateText);
    if (candidateTerms.isEmpty) return const [];
    final candidatePolarity = _reviewPolarity(candidateText);
    final relations = <ChatMemoryRelation>[];
    for (final existing in allRecords) {
      if (existing.id == candidate.id || existing.pending) continue;
      if (existing.category != candidate.category &&
          existing.content.trim() != candidateText) {
        continue;
      }
      final existingText = existing.content.trim();
      final existingTerms = _reviewBigrams(existingText);
      if (existingTerms.isEmpty) continue;
      final intersection = candidateTerms.intersection(existingTerms).length;
      final score = (2 * intersection) / (candidateTerms.length + existingTerms.length);
      final exact = _reviewComparableText(candidateText) ==
          _reviewComparableText(existingText);
      final existingPolarity = _reviewPolarity(existingText);
      if (candidatePolarity != null &&
          existingPolarity != null &&
          candidatePolarity != existingPolarity &&
          score >= 0.42) {
        relations.add(ChatMemoryRelation(
          kind: 'conflict',
          record: existing,
          score: score,
        ));
      } else if (exact || score >= 0.55) {
        relations.add(ChatMemoryRelation(
          kind: 'duplicate',
          record: existing,
          score: exact ? 1 : score,
        ));
      }
    }
    relations.sort((a, b) {
      final kindOrder = (a.kind == 'conflict' ? 0 : 1).compareTo(
        b.kind == 'conflict' ? 0 : 1,
      );
      return kindOrder != 0 ? kindOrder : b.score.compareTo(a.score);
    });
    return relations.take(limit).toList();
  }

  static const _backfillKey = 'chat.longTermMemories.backfilled.v1';

  static Future<void> backfillFromArchive() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_backfillKey) == true) return;
    final records = await load();
    final settings = await loadSettings();
    final knownSources = records
        .map((item) => '${item.sourceConversationId}:${item.sourceCreatedAt.microsecondsSinceEpoch}')
        .toSet();
    final conversations = await ChatConversationStore.loadConversations();
    for (final conversation in conversations) {
      final messages = await ChatConversationStore.loadMessages(conversation.id);
      for (final message in messages) {
        if (!message.mine || message.isSystem || message.isTyping) continue;
        final explicit = _isExplicitMemoryRequest(message.text);
        if (!settings.autoSuggest && !explicit) continue;
        final candidate = _memoryCandidate(message.text);
        if (candidate == null) continue;
        final sourceKey = '${conversation.id}:${message.createdAt.microsecondsSinceEpoch}';
        if (knownSources.contains(sourceKey)) continue;
        if (records.any((item) => item.sourceConversationId == conversation.id && item.content == candidate)) {
          knownSources.add(sourceKey);
          continue;
        }
        records.insert(0, ChatMemoryRecord(
          id: 'memory_${message.createdAt.microsecondsSinceEpoch}',
          content: candidate,
          category: _categoryFor(candidate),
          sourceConversationId: conversation.id,
          sourceCreatedAt: message.createdAt,
          sourceText: message.text,
          createdAt: DateTime.now(),
          pending: !explicit || !settings.explicitRequestsAutoApprove,
        ));
        knownSources.add(sourceKey);
      }
    }
    await _save(records);
    await prefs.setBool(_backfillKey, true);
  }

  static Future<void> captureUserMessage({
    required String text,
    required String conversationId,
    required DateTime createdAt,
  }) async {
    final settings = await loadSettings();
    final explicit = _isExplicitMemoryRequest(text);
    if (!settings.autoSuggest && !explicit) return;
    final candidate = _memoryCandidate(text);
    if (candidate == null) return;
    final records = await load();
    final sourceKey = '$conversationId:${createdAt.microsecondsSinceEpoch}';
    if (records.any((item) => '${item.sourceConversationId}:${item.sourceCreatedAt.microsecondsSinceEpoch}' == sourceKey)) {
      return;
    }
    if (records.any((item) => item.content == candidate && item.sourceConversationId == conversationId)) {
      return;
    }
    records.insert(0, ChatMemoryRecord(
      id: 'memory_${createdAt.microsecondsSinceEpoch}',
      content: candidate,
      category: _categoryFor(candidate),
      sourceConversationId: conversationId,
      sourceCreatedAt: createdAt,
      sourceText: text,
      createdAt: DateTime.now(),
      pending: !explicit || !settings.explicitRequestsAutoApprove,
    ));
    await _save(records);
  }

  static Future<void> addManual({
    required String content,
    String category = '重要记忆',
  }) async {
    final value = content.trim();
    if (value.isEmpty) return;
    final records = await load();
    records.insert(0, ChatMemoryRecord(
      id: 'memory_${DateTime.now().microsecondsSinceEpoch}',
      content: value,
      category: category,
      sourceConversationId: '',
      sourceCreatedAt: DateTime.now(),
      sourceText: value,
      createdAt: DateTime.now(),
      origin: 'manual',
    ));
    await _save(records);
  }

  static Future<void> update(ChatMemoryRecord updated) async {
    final records = await load();
    final index = records.indexWhere((item) => item.id == updated.id);
    if (index < 0) return;
    records[index] = updated;
    await _save(records);
  }

  static Future<void> delete(String id) async {
    final records = await load();
    records.removeWhere((item) => item.id == id && !item.locked);
    await _save(records);
  }

  static String _normalizeSearchText(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[\s，。！？、；：,.!?;:（）()《》“”"\x27]'), '');

  /// BM25-inspired local ranking over the inverted index. It combines exact
  /// phrase matches, rare-term weighting, and query-term coverage without
  /// requiring embeddings, network access, or an external vector database.
  static int scoreArchiveSearch({
    required String source,
    required String query,
    required Set<String> candidateTerms,
    required Map<String, int> documentFrequency,
    required int documentCount,
  }) {
    final value = _normalizeSearchText(source);
    final normalizedQuery = _normalizeSearchText(query);
    if (value.isEmpty || candidateTerms.isEmpty) return 0;

    var score = 0;
    if (normalizedQuery.length >= 2 && value.contains(normalizedQuery)) {
      score += 24;
    }

    var matchedTerms = 0;
    for (final term in candidateTerms) {
      if (!value.contains(term)) continue;
      matchedTerms++;
      final frequency = documentFrequency[term] ?? documentCount;
      final idf = (1 + (documentCount - frequency + 0.5) /
              (frequency + 0.5))
          .clamp(1.0, 8.0);
      score += (idf * 5).round();
    }

    final coverage = matchedTerms / candidateTerms.length;
    score += (coverage * 16).round();

    // Longer overlapping phrases add a modest bonus, while exact phrase
    // matching remains the strongest signal.
    for (final match in RegExp(r'[a-zA-Z0-9_]{3,}|[\u4e00-\u9fff]{3,}')
        .allMatches(query.toLowerCase())) {
      final token = match.group(0)!;
      if (value.contains(token)) {
        score += token.length >= 5 ? 4 : 2;
      }
    }
    return score;
  }

  static Future<List<ChatMemoryRecord>> searchMemories(String query, {int limit = 4}) async {
    if (query.trim().length < 2) return const [];
    final records = (await load()).where((item) => !item.pending).toList();
    if (records.isEmpty) return const [];

    final candidateTerms = _indexTerms(query);
    if (candidateTerms.isEmpty) return const [];
    final documentFrequency = <String, int>{};
    for (final item in records) {
      for (final searchableText in [item.content, item.sourceText]) {
        for (final term in _indexTerms(searchableText)) {
          documentFrequency[term] = (documentFrequency[term] ?? 0) + 1;
        }
      }
    }
    final documentCount = records.length * 2;
    final ranked = records.map((item) {
      // The editable memory is the primary document. Its original wording is
      // searched separately so a remembered fact remains findable by how it
      // was first expressed in chat.
      final contentScore = scoreArchiveSearch(
        source: item.content,
        query: query,
        candidateTerms: candidateTerms,
        documentFrequency: documentFrequency,
        documentCount: documentCount,
      );
      final sourceScore = scoreArchiveSearch(
        source: item.sourceText,
        query: query,
        candidateTerms: candidateTerms,
        documentFrequency: documentFrequency,
        documentCount: documentCount,
      );
      final score = contentScore * 2 +
          sourceScore +
          (item.locked && contentScore + sourceScore > 0 ? 20 : 0);
      return (item: item, score: score);
    }).where((entry) => entry.score > 0).toList()
      ..sort((a, b) {
        final score = b.score.compareTo(a.score);
        if (score != 0) return score;
        return b.item.createdAt.compareTo(a.item.createdAt);
      });
    return ranked.take(limit).map((entry) => entry.item).toList();
  }

  static const _originalIndexKey = 'chat.originalMessageIndex.v2';
  static const _originalIndexBuiltKey = 'chat.originalMessageIndex.built.v2';

  static Set<String> _indexTerms(String text) {
    final terms = <String>{};
    final tokens = RegExp(r'[a-zA-Z0-9_]+|[\u4e00-\u9fff]+');
    for (final match in tokens.allMatches(text.toLowerCase())) {
      final token = match.group(0)!;
      if (RegExp(r'^[a-z0-9_]+$').hasMatch(token)) {
        terms.add(token);
        if (token.length > 10) terms.add(token.substring(0, 3));
      } else {
        for (var i = 0; i + 1 < token.length; i++) {
          terms.add(token.substring(i, i + 2));
        }
      }
    }
    return terms;
  }

  static Map<String, dynamic> _buildConversationIndex(
    String title,
    List<ChatMessageRecord> messages, {
    DateTime? updatedAt,
  }) {
    final postings = <String, List<int>>{};
    for (var index = 0; index < messages.length; index++) {
      final message = messages[index];
      if (message.isSystem || message.isTyping || message.text.trim().isEmpty) continue;
      for (final term in _indexTerms(message.text)) {
        (postings[term] ??= <int>[]).add(index);
      }
    }
    return {
      'title': title,
      'messageCount': messages.length,
      'updatedAt': updatedAt?.toIso8601String() ?? '',
      'postings': postings,
    };
  }

  /// Reconciles the lightweight index against the authoritative archive.
  /// Only changed/new conversations are read again; original message text
  /// remains exclusively in ChatConversationStore and is never rewritten.
  static Future<void> ensureOriginalMessageIndex() async {
    final prefs = await SharedPreferences.getInstance();
    final conversations = await ChatConversationStore.loadConversations();
    final raw = prefs.getString(_originalIndexKey);
    Map<String, dynamic> index;
    try {
      index = raw == null || raw.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      index = <String, dynamic>{};
    }

    final activeIds = conversations.map((item) => item.id).toSet();
    final previousLength = index.length;
    index.removeWhere((id, _) => !activeIds.contains(id));
    var changed = index.length != previousLength;
    for (final conversation in conversations) {
      final existing = index[conversation.id];
      final needsRefresh = existing is! Map ||
          existing['title'] != conversation.title ||
          existing['updatedAt'] != conversation.updatedAt.toIso8601String() ||
          existing['postings'] is! Map ||
          existing['messageCount'] is! int;
      if (!needsRefresh) continue;
      final messages = await ChatConversationStore.loadMessages(conversation.id);
      index[conversation.id] = _buildConversationIndex(
        conversation.title,
        messages,
        updatedAt: conversation.updatedAt,
      );
      changed = true;
    }
    if (changed || raw == null || raw.isEmpty) {
      await prefs.setString(_originalIndexKey, jsonEncode(index));
    }
    if (prefs.getBool(_originalIndexBuiltKey) != true) {
      await prefs.setBool(_originalIndexBuiltKey, true);
    }
  }

  /// Refreshes the index for the conversation just saved.
  static Future<void> updateOriginalMessageIndex({
    required String conversationId,
    required String title,
    required List<ChatMessageRecord> messages,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final conversations = await ChatConversationStore.loadConversations();
    DateTime? updatedAt;
    for (final conversation in conversations) {
      if (conversation.id == conversationId) {
        updatedAt = conversation.updatedAt;
        break;
      }
    }
    final raw = prefs.getString(_originalIndexKey);
    Map<String, dynamic> index;
    try {
      index = raw == null || raw.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      index = <String, dynamic>{};
    }
    index[conversationId] = _buildConversationIndex(
      title,
      messages,
      updatedAt: updatedAt,
    );
    await prefs.setString(_originalIndexKey, jsonEncode(index));
  }

  static Future<List<ChatHistoryMatch>> searchOriginalMessages({
    required String query,
    required String activeConversationId,
    required Set<String> recentMessageKeys,
    int limit = 4,
  }) async {
    if (query.trim().length < 2) return const [];
    await ensureOriginalMessageIndex();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_originalIndexKey);
    if (raw == null || raw.isEmpty) return const [];
    Map<String, dynamic> index;
    try {
      index = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const [];
    }

    final candidateTerms = _indexTerms(query);
    final documentFrequency = <String, int>{};
    var documentCount = 0;
    for (final indexed in index.values) {
      if (indexed is! Map) continue;
      final rawPostings = indexed['postings'];
      if (rawPostings is! Map) continue;
      final rawMessageCount = indexed['messageCount'];
      if (rawMessageCount is num) documentCount += rawMessageCount.toInt();
      for (final entry in rawPostings.entries) {
        if (entry.value is List) {
          documentFrequency[entry.key.toString()] =
              (documentFrequency[entry.key.toString()] ?? 0) +
              (entry.value as List).length;
        }
      }
    }
    if (documentCount < 1) documentCount = 1;
    final conversations = await ChatConversationStore.loadConversations();
    final matches = <ChatHistoryMatch>[];
    for (final conversation in conversations) {
      final indexed = index[conversation.id];
      if (indexed is! Map) continue;
      final rawPostings = indexed['postings'];
      if (rawPostings is! Map) continue;
      final candidatePositions = <int>{};
      for (final term in candidateTerms) {
        final positions = rawPostings[term];
        if (positions is List) {
          candidatePositions.addAll(
            positions.whereType<num>().map((value) => value.toInt()),
          );
        }
      }
      if (candidatePositions.isEmpty) continue;

      final messages = await ChatConversationStore.loadMessages(conversation.id);
      for (final position in candidatePositions) {
        if (position < 0 || position >= messages.length) continue;
        final message = messages[position];
        if (message.isSystem || message.isTyping || message.text.trim().isEmpty) continue;
        final key = '${message.createdAt.microsecondsSinceEpoch}:${message.mine}:${message.text}';
        if (conversation.id == activeConversationId && recentMessageKeys.contains(key)) continue;
        final score = scoreArchiveSearch(
          source: message.text,
          query: query,
          candidateTerms: candidateTerms,
          documentFrequency: documentFrequency,
          documentCount: documentCount,
        );
        if (score < 5) continue;
        matches.add(ChatHistoryMatch(
          conversationId: conversation.id,
          conversationTitle: conversation.title,
          createdAt: message.createdAt,
          mine: message.mine,
          text: message.text,
          score: score,
        ));
      }
    }
    matches.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : b.createdAt.compareTo(a.createdAt);
    });
    return matches.take(limit).toList();
  }
}
