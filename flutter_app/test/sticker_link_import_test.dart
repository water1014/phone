import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/chat/sticker_page.dart';

void main() {
  test('parses named image links using Chinese or ASCII separators', () {
    final result = parseStickerLinkText(
      '开心：https://cdn.example.com/happy.png\n'
      '抱抱: https://cdn.example.com/hug.webp\n'
      '开心：https://cdn.example.com/happy.png\n'
      '# 注释\n'
      '这一行没有链接',
    );

    expect(result, hasLength(2));
    expect(result[0]['name'], '开心');
    expect(result[0]['source'], 'https://cdn.example.com/happy.png');
    expect(result[1]['name'], '抱抱');
    expect(result[1]['source'], 'https://cdn.example.com/hug.webp');
  });

  test('rejects invalid schemes and empty names', () {
    final result = parseStickerLinkText(
      '坏链接：file:///tmp/a.png\n'
      '：https://cdn.example.com/a.png\n'
      '没有分隔符',
    );
    expect(result, isEmpty);
  });
}
