import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/chat_preferences.dart';

class ContactRecord {
  const ContactRecord({
    required this.id,
    required this.name,
    this.handle = '',
    this.bio = '',
    this.prompt = '',
    this.appearancePrompt = '',
    this.imagePrompt = '',
    this.negativeImagePrompt = '',
    this.greeting = '',
    this.avatarPath = '',
    this.group = '',
    this.kind = 'contact',
    this.boundContactId = '',
    this.faceReferencePath = '',
    this.createdAt,
  });

  final String id;
  final String name;
  final String handle;
  final String bio;
  final String prompt;
  final String appearancePrompt;
  final String imagePrompt;
  final String negativeImagePrompt;
  final String greeting;
  final String avatarPath;
  final String group;
  final String kind;
  final String boundContactId;
  final String faceReferencePath;
  final DateTime? createdAt;

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'handle': handle, 'bio': bio, 'prompt': prompt,
    'appearancePrompt': appearancePrompt, 'imagePrompt': imagePrompt,
    'negativeImagePrompt': negativeImagePrompt, 'greeting': greeting, 'avatarPath': avatarPath, 'group': group,
    'kind': kind, 'boundContactId': boundContactId,
    'faceReferencePath': faceReferencePath,
    'createdAt': createdAt?.toIso8601String(),
  };

  factory ContactRecord.fromJson(Map<String, dynamic> json) => ContactRecord(
    id: (json['id'] ?? 'contact_${DateTime.now().microsecondsSinceEpoch}').toString(),
    name: (json['name'] ?? '').toString(),
    handle: (json['handle'] ?? '').toString(),
    bio: (json['bio'] ?? json['description'] ?? '').toString(),
    prompt: (json['prompt'] ?? json['persona'] ?? '').toString(),
    appearancePrompt: (json['appearancePrompt'] ?? json['appearance'] ?? '').toString(),
    imagePrompt: (json['imagePrompt'] ?? json['image_prompt'] ?? '').toString(),
    negativeImagePrompt: (json['negativeImagePrompt'] ?? json['negative_prompt'] ?? '').toString(),
    greeting: (json['greeting'] ?? json['greet'] ?? '').toString(),
    avatarPath: (json['avatarPath'] ?? json['avatar'] ?? '').toString(),
    group: (json['group'] ?? '').toString(),
    kind: const ['npc', 'n'].contains((json['kind'] ?? json['type'] ?? 'contact').toString()) ? 'npc' : 'contact',
    boundContactId: (json['boundContactId'] ?? json['bind'] ?? '').toString(),
    faceReferencePath: (json['faceReferencePath'] ?? json['faceLock'] ?? '').toString(),
    createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()),
  );

  ContactRecord copyWith({
    String? name, String? handle, String? bio, String? prompt,
    String? appearancePrompt, String? imagePrompt, String? negativeImagePrompt,
    String? greeting, String? avatarPath, String? group, String? kind,
    String? boundContactId, String? faceReferencePath,
  }) => ContactRecord(
    id: id, name: name ?? this.name, handle: handle ?? this.handle,
    bio: bio ?? this.bio, prompt: prompt ?? this.prompt,
    appearancePrompt: appearancePrompt ?? this.appearancePrompt,
    imagePrompt: imagePrompt ?? this.imagePrompt,
    negativeImagePrompt: negativeImagePrompt ?? this.negativeImagePrompt,
    greeting: greeting ?? this.greeting, avatarPath: avatarPath ?? this.avatarPath,
    group: group ?? this.group, kind: kind ?? this.kind,
    boundContactId: boundContactId ?? this.boundContactId,
    faceReferencePath: faceReferencePath ?? this.faceReferencePath,
    createdAt: createdAt,
  );
}

abstract final class ContactStore {
  static const _key = 'xiaowo.contacts.v1';
  static const _activeKey = 'xiaowo.contacts.active.v1';

  static Future<List<ContactRecord>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.whereType<Map>().map((item) =>
            ContactRecord.fromJson(Map<String, dynamic>.from(item))).toList();
        }
      } catch (_) {}
    }
    final chat = ChatPreferenceStore.value.value;
    final initial = ContactRecord(
      id: 'songqi',
      name: chat.partnerName.trim().isEmpty ? '宋祁' : chat.partnerName.trim(),
      bio: '小窝里的聊天对象',
      avatarPath: chat.partnerAvatarPath ?? '',
      createdAt: DateTime.now(),
    );
    await saveAll([initial]);
    await prefs.setString(_activeKey, initial.id);
    return [initial];
  }

  static Future<void> saveAll(List<ContactRecord> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(contacts.map((item) => item.toJson()).toList()));
  }

  static Future<String> activeId() async {
    final prefs = await SharedPreferences.getInstance();
    final contacts = await load();
    final saved = prefs.getString(_activeKey);
    if (saved != null && contacts.any((item) => item.id == saved)) return saved;
    final fallback = contacts.isEmpty ? '' : contacts.first.id;
    await prefs.setString(_activeKey, fallback);
    return fallback;
  }

  static Future<ContactRecord?> active() async {
    final contacts = await load();
    final id = await activeId();
    for (final item in contacts) {
      if (item.id == id) return item;
    }
    return contacts.isEmpty ? null : contacts.first;
  }

  static Future<void> setActive(String id) async {
    final contacts = await load();
    ContactRecord? selected;
    for (final item in contacts) {
      if (item.id == id) selected = item;
    }
    if (selected == null) throw Exception('联系人不存在');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeKey, id);
    final current = ChatPreferenceStore.value.value;
    await ChatPreferenceStore.update(current.copyWith(
      partnerName: selected.name.isEmpty ? '未命名联系人' : selected.name,
      partnerAvatarPath: selected.avatarPath,
    ));
  }

  static Future<void> upsert(ContactRecord contact) async {
    final contacts = await load();
    final index = contacts.indexWhere((item) => item.id == contact.id);
    if (index < 0) { contacts.add(contact); } else { contacts[index] = contact; }
    await saveAll(contacts);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_activeKey) == contact.id) {
      final current = ChatPreferenceStore.value.value;
      await ChatPreferenceStore.update(current.copyWith(
        partnerName: contact.name.isEmpty ? '未命名联系人' : contact.name,
        partnerAvatarPath: contact.avatarPath,
      ));
    }
  }

  static Future<void> delete(String id) async {
    final contacts = await load();
    contacts.removeWhere((item) => item.id == id);
    await saveAll(contacts);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_activeKey) == id) {
      if (contacts.isEmpty) {
        await prefs.remove(_activeKey);
        final current = ChatPreferenceStore.value.value;
        await ChatPreferenceStore.update(current.copyWith(
          partnerName: '宋祁',
          partnerAvatarPath: '',
        ));
      } else {
        await setActive(contacts.first.id);
      }
    }
  }

  static Future<String> storeAvatar(File source) async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDir.path}/contact_avatars');
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = source.path.contains('.') ? source.path.split('.').last : 'jpg';
    final target = File('${dir.path}/contact_${DateTime.now().microsecondsSinceEpoch}.$ext');
    await source.copy(target.path);
    return target.path;
  }

  static Future<void> importJson(String raw) async {
    final decoded = jsonDecode(raw);
    dynamic list;
    if (decoded is List) { list = decoded; }
    else if (decoded is Map) { list = decoded['contacts'] ?? decoded['personas'] ?? decoded['characters']; }
    if (list is! List) throw Exception('文件中没有找到联系人或人设列表');
    final imported = list.whereType<Map>().map((item) =>
      ContactRecord.fromJson(Map<String, dynamic>.from(item))).where((item) =>
        item.name.trim().isNotEmpty || item.prompt.trim().isNotEmpty).toList();
    if (imported.isEmpty) throw Exception('没有可导入的联系人资料');
    final current = await load();
    for (final item in imported) {
      final id = current.any((old) => old.id == item.id)
          ? 'contact_${DateTime.now().microsecondsSinceEpoch}_${current.length}'
          : item.id;
      current.add(ContactRecord(
        id: id, name: item.name, handle: item.handle, bio: item.bio,
        prompt: item.prompt, appearancePrompt: item.appearancePrompt,
        imagePrompt: item.imagePrompt, negativeImagePrompt: item.negativeImagePrompt,
        greeting: item.greeting, avatarPath: item.avatarPath,
        group: item.group, kind: item.kind, boundContactId: item.boundContactId,
        faceReferencePath: item.faceReferencePath, createdAt: item.createdAt,
      ));
    }
    await saveAll(current);
  }
}
