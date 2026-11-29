import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/chat/chat_page.dart';

void main() {
  test('injects entries from a nested worldbook.entries wrapper', () {
    final result = resolveWorldbookContexts(
      jsonEncode({
        'worldbook': {
          'name': '海边来信',
          'entries': [
            {'comment': '灯塔', 'content': '灯塔在海湾东侧。', 'key': ['海边']},
          ],
        },
      }),
      '我们今天去了海边。',
      '',
    );
    expect(result['after'], contains('[灯塔]'));
    expect(result['after'], contains('灯塔在海湾东侧。'));
  });

  test('keeps global entries and filters contact-only entries', () {
    final result = resolveWorldbookContexts(
      jsonEncode({
        'entries': [
          {'comment': '全局', 'content': '全局规则', 'constant': true},
          {'comment': '指定联系人', 'content': '只属于联系人 A 的规则',
            'scope': 'contact', 'contacts': ['contact_a'], 'constant': true},
        ],
      }),
      '你好',
      'contact_b',
    );
    expect(result['after'], contains('全局规则'));
    expect(result['after'], isNot(contains('只属于联系人 A 的规则')));
  });
}
