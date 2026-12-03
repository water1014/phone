import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaowo/features/chat/chat_memory_store.dart';
import 'package:xiaowo/features/chat/chat_conversation_store.dart';
import 'package:xiaowo/features/chat/chat_message.dart';

ChatMemoryRecord memory({
  required String id,
  required String content,
  String category = '偏好习惯',
  bool pending = false,
}) {
  final now = DateTime(2026, 11, 29);
  return ChatMemoryRecord(
    id: id,
    content: content,
    category: category,
    sourceConversationId: 'conversation_$id',
    sourceCreatedAt: now,
    sourceText: content,
    createdAt: now,
    pending: pending,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('xiaowo-chat-test-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') return directory.path;
      return null;
    });
  });

  test('backs up malformed memory data before returning an empty list', () async {
    const malformed = '{not-valid-json';
    SharedPreferences.setMockInitialValues({
      'chat.longTermMemories.v1': malformed,
    });

    expect(await ChatMemoryStore.load(), isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('chat.longTermMemories.corruptBackup.v1'),
      malformed,
    );
    expect(prefs.getString('chat.longTermMemories.v1'), malformed);
  });

  test('flags near-identical memories as possible duplicates', () {
    final existing = memory(id: 'old', content: '我喜欢喝咖啡');
    final candidate = memory(id: 'new', content: '我也喜欢喝咖啡');

    final relations = ChatMemoryStore.reviewRelations(candidate, [candidate, existing]);

    expect(relations, hasLength(1));
    expect(relations.single.kind, 'duplicate');
    expect(relations.single.record.id, 'old');
  });

  test('flags opposite preference as a conflict, not a duplicate', () {
    final existing = memory(id: 'old', content: '我喜欢喝咖啡');
    final candidate = memory(id: 'new', content: '我不喜欢喝咖啡');

    final relations = ChatMemoryStore.reviewRelations(candidate, [candidate, existing]);

    expect(relations, hasLength(1));
    expect(relations.single.kind, 'conflict');
    expect(relations.single.record.id, 'old');
  });

  test('does not compare against unapproved pending memories', () {
    final existing = memory(id: 'old', content: '我喜欢喝咖啡', pending: true);
    final candidate = memory(id: 'new', content: '我喜欢喝咖啡');

    final relations = ChatMemoryStore.reviewRelations(candidate, [candidate, existing]);

    expect(relations, isEmpty);
  });

  test('automatic memory suggestions can be disabled', () async {
    await ChatMemoryStore.saveSettings(
      const ChatMemorySettings(autoSuggest: false),
    );

    await ChatMemoryStore.captureUserMessage(
      text: '我喜欢喝咖啡',
      conversationId: 'conversation_settings',
      createdAt: DateTime(2026, 11, 29),
    );

    expect(await ChatMemoryStore.load(), isEmpty);
  });

  test('explicit remember requests can be saved directly', () async {
    await ChatMemoryStore.saveSettings(
      const ChatMemorySettings(
        autoSuggest: false,
        explicitRequestsAutoApprove: true,
      ),
    );

    await ChatMemoryStore.captureUserMessage(
      text: '记住：我喜欢喝咖啡',
      conversationId: 'conversation_explicit',
      createdAt: DateTime(2026, 11, 29),
    );

    final records = await ChatMemoryStore.load();
    expect(records, hasLength(1));
    expect(records.single.content, '我喜欢喝咖啡');
    expect(records.single.pending, isFalse);
  });

  test('explicit remember requests can require approval', () async {
    await ChatMemoryStore.saveSettings(
      const ChatMemorySettings(
        autoSuggest: false,
        explicitRequestsAutoApprove: false,
      ),
    );

    await ChatMemoryStore.captureUserMessage(
      text: '记住：我喜欢喝咖啡',
      conversationId: 'conversation_pending',
      createdAt: DateTime(2026, 11, 29),
    );

    final records = await ChatMemoryStore.load();
    expect(records, hasLength(1));
    expect(records.single.pending, isTrue);
  });

  test('archive search ranks an exact phrase above a partial keyword match', () {
    final exact = ChatMemoryStore.scoreArchiveSearch(
      source: '我喜欢喝手冲咖啡',
      query: '手冲咖啡',
      candidateTerms: {'手冲', '冲咖', '咖啡'},
      documentFrequency: {'手冲': 2, '冲咖': 2, '咖啡': 8},
      documentCount: 20,
    );
    final partial = ChatMemoryStore.scoreArchiveSearch(
      source: '我平时会喝咖啡',
      query: '手冲咖啡',
      candidateTerms: {'手冲', '冲咖', '咖啡'},
      documentFrequency: {'手冲': 2, '冲咖': 2, '咖啡': 8},
      documentCount: 20,
    );

    expect(exact, greaterThan(partial));
  });

  test('archive search gives rarer matching terms more weight', () {
    final rare = ChatMemoryStore.scoreArchiveSearch(
      source: '我喜欢手冲咖啡',
      query: '手冲咖啡',
      candidateTerms: {'手冲', '冲咖', '咖啡'},
      documentFrequency: {'手冲': 1, '冲咖': 1, '咖啡': 1},
      documentCount: 30,
    );
    final common = ChatMemoryStore.scoreArchiveSearch(
      source: '我喜欢手冲咖啡',
      query: '手冲咖啡',
      candidateTerms: {'手冲', '冲咖', '咖啡'},
      documentFrequency: {'手冲': 20, '冲咖': 20, '咖啡': 20},
      documentCount: 30,
    );

    expect(rare, greaterThan(common));
  });

  test('reconciles an outdated original-message index without changing archive text', () async {
    final conversation = await ChatConversationStore.create(contactId: 'contact_a');
    final first = ChatMessageRecord(
      text: '旧档案关键词',
      mine: true,
      createdAt: DateTime(2026, 11, 29, 10),
    );
    await ChatConversationStore.saveMessages(conversation.id, [first]);

    final initialMatches = await ChatMemoryStore.searchOriginalMessages(
      query: '旧档案关键词',
      activeConversationId: '',
      recentMessageKeys: const {},
    );
    expect(initialMatches.map((item) => item.text), contains('旧档案关键词'));

    final replacement = ChatMessageRecord(
      text: '新档案关键词',
      mine: true,
      createdAt: DateTime(2026, 11, 29, 11),
    );
    await ChatConversationStore.saveMessages(conversation.id, [replacement]);

    final refreshedMatches = await ChatMemoryStore.searchOriginalMessages(
      query: '新档案关键词',
      activeConversationId: '',
      recentMessageKeys: const {},
    );
    expect(refreshedMatches.map((item) => item.text), contains('新档案关键词'));
    expect((await ChatConversationStore.loadMessages(conversation.id)).map((item) => item.text), ['新档案关键词']);
  });

  test('does not mutate or remove any memory records', () {
    final existing = memory(id: 'old', content: '我喜欢喝咖啡', category: '偏好习惯');
    final candidate = memory(id: 'new', content: '我不喜欢喝咖啡', category: '偏好习惯');
    final records = [candidate, existing];

    ChatMemoryStore.reviewRelations(candidate, records);

    expect(records, hasLength(2));
    expect(records.map((item) => item.id), ['new', 'old']);
    expect(existing.content, '我喜欢喝咖啡');
  });
}
