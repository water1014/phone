import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaowo/features/chat/chat_preferences.dart';
import 'package:xiaowo/features/worldbook/worldbook_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ChatPreferenceStore.load();
  });

  test('imports a named multi-entry worldbook as one grouped book', () async {
    final source = jsonEncode({
      'name': '雾都设定集',
      'entries': {
        '0': {
          'uid': 0,
          'comment': '城市背景',
          'content': '这是一座常年起雾的城市。',
          'key': ['雾都'],
        },
        '1': {
          'uid': 1,
          'comment': '钟楼规则',
          'content': '午夜钟声响起后街道会改变。',
          'key': ['钟楼'],
        },
      },
    });

    await WorldbookStore.importJson(source);
    final entries = await WorldbookStore.loadEntries();

    expect(entries, hasLength(2));
    expect(entries.map((entry) => entry.title).toSet(), {'城市背景', '钟楼规则'});
    expect(entries.every((entry) => entry.bookName == '雾都设定集'), isTrue);

    final exported = jsonDecode(await WorldbookStore.exportJson()) as Map;
    final exportedEntries = (exported['entries'] as List).cast<Map>();
    expect(exportedEntries.every((entry) => entry['bookName'] == '雾都设定集'), isTrue);
  });

  test('unwraps a nested worldbook container and keeps its book name', () async {
    await WorldbookStore.importJson(jsonEncode({
      'worldbook': {
        'name': '海边来信',
        'entries': [
          {'uid': 1, 'comment': '灯塔', 'content': '灯塔在海湾东侧。'},
          {'uid': 2, 'comment': '旧车站', 'content': '旧车站已经停运。'},
        ],
      },
    }));

    final entries = await WorldbookStore.loadEntries();
    expect(entries, hasLength(2));
    expect(entries.every((entry) => entry.bookName == '海边来信'), isTrue);
  });
}
