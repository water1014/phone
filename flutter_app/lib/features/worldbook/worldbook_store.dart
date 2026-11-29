import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../chat/chat_preferences.dart';

class WorldbookEntry {
  const WorldbookEntry({
    required this.id, required this.title, required this.content,
    this.keys = '', this.secondaryKeys = '', this.scope = 'global',
    this.trigger = 'always', this.position = 'after', this.enabled = true,
    this.contacts = const [], this.category = '', this.bookName = '', this.raw = const {},
  });

  final String id, title, content, keys, secondaryKeys, scope, trigger, position, category, bookName;
  final bool enabled;
  final List<String> contacts;
  final Map<String, dynamic> raw;

  WorldbookEntry copyWith({
    String? title, String? content, String? keys, String? secondaryKeys,
    String? scope, String? trigger, String? position, bool? enabled,
    List<String>? contacts, String? category, String? bookName,
  }) => WorldbookEntry(
    id: id, title: title ?? this.title, content: content ?? this.content,
    keys: keys ?? this.keys, secondaryKeys: secondaryKeys ?? this.secondaryKeys,
    scope: scope ?? this.scope, trigger: trigger ?? this.trigger,
    position: position ?? this.position, enabled: enabled ?? this.enabled,
    contacts: contacts ?? this.contacts, category: category ?? this.category, bookName: bookName ?? this.bookName, raw: raw,
  );

  Map<String, dynamic> toJson() {
    final map = Map<String, dynamic>.from(raw);
    map.addAll({
      'id': id, 'comment': title, 'name': title, 'content': content,
      'key': _splitKeys(keys), 'keysecondary': _splitKeys(secondaryKeys),
      'constant': trigger == 'always', 'enabled': enabled, 'disable': !enabled,
      'scope': scope, 'contacts': contacts, 'position': position,
      'cat': category, 'trigger': trigger, 'bookName': bookName,
    });
    return map;
  }

  factory WorldbookEntry.fromJson(Map<String, dynamic> json) {
    final keys = _joinKeys(json['key'] ?? json['keys']);
    final secondary = _joinKeys(json['keysecondary'] ?? json['secondary_keys']);
    final trigger = (json['trigger'] ?? '').toString().isNotEmpty
        ? (json['trigger'] ?? '').toString()
        : ((json['constant'] == true || json['always_active'] == true || keys.trim().isEmpty) ? 'always' : 'keyword');
    final rawContacts = json['contacts'];
    return WorldbookEntry(
      id: (json['id'] ?? 'world_${DateTime.now().microsecondsSinceEpoch}').toString(),
      title: (json['comment'] ?? json['title'] ?? json['name'] ?? '').toString(),
      content: (json['content'] ?? json['text'] ?? '').toString(),
      keys: keys, secondaryKeys: secondary,
      scope: (json['scope'] ?? 'global').toString() == 'contact' ? 'contact' : 'global',
      trigger: trigger == 'keyword' ? 'keyword' : 'always',
      position: (json['position'] ?? 'after').toString() == 'before' ? 'before' : 'after',
      enabled: json['enabled'] != false && json['disable'] != true,
      contacts: rawContacts is List ? rawContacts.map((item) => item.toString()).toList() : const [],
      category: (json['cat'] ?? json['category'] ?? '').toString(),
      bookName: (json['bookName'] ?? json['book_name'] ?? json['worldbook_name'] ?? '').toString(),
      raw: Map<String, dynamic>.from(json),
    );
  }
}

List<String> _splitKeys(String raw) => raw.split(RegExp(r'[,，;；\n]'))
    .map((item) => item.trim()).where((item) => item.isNotEmpty).toList();

String _joinKeys(dynamic value) {
  if (value is List) return value.map((item) => item.toString()).join(', ');
  return (value ?? '').toString();
}

abstract final class WorldbookStore {
  static const _categoriesKey = 'chat.worldbookCategories.v1';
  static const _defaultCategories = <String>['世界观', '人物关系', '地点设定', '故事规则'];

  static dynamic _entriesFrom(dynamic container) {
    if (container is Map) {
      if (container['entries'] != null) return container['entries'];
      if (container['character_book'] is Map) {
        return (container['character_book'] as Map)['entries'];
      }
    }
    return container;
  }

  static String _bookNameFrom(dynamic decoded) {
    if (decoded is! Map) return '';
    final nested = decoded['worldbook'];
    final candidates = [
      decoded['book_name'], decoded['worldbook_name'], decoded['name'], decoded['title'],
      if (nested is Map) nested['book_name'],
      if (nested is Map) nested['name'],
      if (nested is Map) nested['title'],
      if (decoded['data'] is Map) (decoded['data'] as Map)['name'],
      if (decoded['character_book'] is Map) (decoded['character_book'] as Map)['name'],
    ];
    for (final value in candidates) {
      final name = (value ?? '').toString().trim();
      if (name.isNotEmpty) return name;
    }
    return '';
  }

  static List<WorldbookEntry> _extractEntries(String raw) {
    if (raw.trim().isEmpty) return [];
    final decoded = jsonDecode(raw);
    dynamic entries;
    if (decoded is List) {
      entries = decoded;
    } else if (decoded is Map) {
      entries = decoded['entries'];
      if (entries == null && decoded['worldbook'] != null) {
        entries = _entriesFrom(decoded['worldbook']);
      }
      if (entries == null && decoded['data'] != null) {
        entries = _entriesFrom(decoded['data']);
      }
      if (entries == null && decoded['character_book'] is Map) {
        entries = (decoded['character_book'] as Map)['entries'];
      }
    }
    final values = entries is Map ? entries.values.whereType<Map>() :
      entries is List ? entries.whereType<Map>() : const <Map>[];
    return values.map((item) => WorldbookEntry.fromJson(Map<String, dynamic>.from(item)))
      .where((item) => item.title.trim().isNotEmpty || item.content.trim().isNotEmpty).toList();
  }

  static Future<List<WorldbookEntry>> loadEntries() async {
    if (ChatPreferenceStore.value.value.worldbookJson.isEmpty) await ChatPreferenceStore.load();
    try { return _extractEntries(ChatPreferenceStore.value.value.worldbookJson); } catch (_) { return []; }
  }

  static Future<void> saveEntries(List<WorldbookEntry> entries) async {
    final current = ChatPreferenceStore.value.value;
    final raw = jsonEncode({'entries': entries.map((item) => item.toJson()).toList()});
    await ChatPreferenceStore.update(current.copyWith(worldbookJson: raw));
  }

  static Future<List<String>> loadCategories(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_categoriesKey);
    Map<String, dynamic> decoded = {};
    if (raw != null) { try { decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) {} }
    final value = decoded[scope];
    if (value is List && value.isNotEmpty) return value.map((item) => item.toString()).toList();
    return List<String>.from(_defaultCategories);
  }

  static Future<void> saveCategories(String scope, List<String> categories) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> decoded = {};
    final raw = prefs.getString(_categoriesKey);
    if (raw != null) { try { decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) {} }
    decoded[scope] = categories;
    await prefs.setString(_categoriesKey, jsonEncode(decoded));
  }

  static Future<void> addCategory(String scope, String name) async {
    final categories = await loadCategories(scope);
    final value = name.trim();
    if (value.isEmpty || categories.contains(value)) return;
    categories.add(value);
    await saveCategories(scope, categories);
  }

  static Future<void> renameCategory(String scope, String oldName, String newName) async {
    final categories = await loadCategories(scope);
    final index = categories.indexOf(oldName);
    if (index < 0 || newName.trim().isEmpty) return;
    categories[index] = newName.trim();
    await saveCategories(scope, categories);
    final entries = await loadEntries();
    await saveEntries(entries.map((item) => item.scope == scope && item.category == oldName
      ? item.copyWith(category: newName.trim()) : item).toList());
  }

  static Future<void> deleteCategory(String scope, String name) async {
    final categories = await loadCategories(scope);
    categories.remove(name);
    await saveCategories(scope, categories);
    final entries = await loadEntries();
    await saveEntries(entries.map((item) => item.scope == scope && item.category == name
      ? item.copyWith(category: '') : item).toList());
  }

  static Future<void> importJson(String raw, {String? fallbackBookName}) async {
    final decoded = jsonDecode(raw);
    if (decoded is Map && decoded['categories'] is Map) {
      final categories = decoded['categories'] as Map;
      for (final scope in ['global', 'contact']) {
        final value = categories[scope];
        if (value is List) {
          await saveCategories(scope, value.map((item) => item.toString()).toList());
        }
      }
    }
    final imported = _extractEntries(raw);
    if (imported.isEmpty) throw Exception('没有找到可用的世界书条目');
    final parsedBookName = _bookNameFrom(decoded);\n    final bookName = parsedBookName.isNotEmpty ? parsedBookName : (fallbackBookName ?? '').trim();
    final grouped = imported.map((item) => item.bookName.trim().isNotEmpty || bookName.isEmpty
      ? item : item.copyWith(bookName: bookName)).toList();
    final current = await loadEntries();
    var added = 0;
    for (final item in grouped) {
      final duplicate = current.any((old) => old.title.trim() == item.title.trim() &&
        old.content.trim() == item.content.trim() && old.scope == item.scope &&
        old.bookName.trim() == item.bookName.trim());
      if (duplicate) continue;
      current.add(item); added++;
    }
    if (added == 0) throw Exception('这些条目已经存在，没有重复导入');
    await saveEntries(current);
  }

  static Future<String> exportJson() async {
    final entries = await loadEntries();
    return const JsonEncoder.withIndent('  ').convert({
      'entries': entries.map((item) => item.toJson()).toList(),
      'categories': {'global': await loadCategories('global'), 'contact': await loadCategories('contact')},
    });
  }
}
