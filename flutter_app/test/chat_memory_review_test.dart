import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/chat/chat_memory_store.dart';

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
