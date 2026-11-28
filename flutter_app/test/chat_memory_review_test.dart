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
