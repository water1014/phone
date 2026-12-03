import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/favorite/favorite_page.dart';

void main() {
  group('FavoriteItem', () {
    test('preserves title, content, category and date', () {
      final original = FavoriteItem(
        id: 'fav-1',
        title: '灵感',
        content: 'https://example.com/note',
        category: '链接',
        createdAt: DateTime(2026, 12, 3, 10, 30),
        isLink: true,
      );

      final restored = FavoriteItem.fromJson(original.toJson());

      expect(restored, isNotNull);
      expect(restored!.id, 'fav-1');
      expect(restored.title, '灵感');
      expect(restored.content, 'https://example.com/note');
      expect(restored.category, '链接');
      expect(restored.isLink, isTrue);
      expect(restored.createdAt, original.createdAt);
    });

    test('rejects records without content or a valid date', () {
      expect(
        FavoriteItem.fromJson({
          'id': 'missing-content',
          'title': '空收藏',
          'createdAt': '2026-12-03T10:00:00',
        }),
        isNull,
      );
      expect(
        FavoriteItem.fromJson({
          'id': 'missing-date',
          'title': '无日期',
          'content': 'text',
          'createdAt': 'not-a-date',
        }),
        isNull,
      );
    });
  });
}
