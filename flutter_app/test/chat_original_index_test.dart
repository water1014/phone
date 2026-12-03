import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaowo/features/chat/chat_conversation_store.dart';
import 'package:xiaowo/features/chat/chat_memory_store.dart';
import 'package:xiaowo/features/chat/chat_message.dart';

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

  test('removed conversations are removed from the original-message index', () async {
    await ChatConversationStore.create(contactId: 'songqi');
    await ChatMemoryStore.ensureOriginalMessageIndex();
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('chat.originalMessageIndex.v2')!) as Map, isNotEmpty);

    await prefs.setString('chat.conversations.v1', '[]');
    await ChatMemoryStore.ensureOriginalMessageIndex();

    expect(jsonDecode(prefs.getString('chat.originalMessageIndex.v2')!) as Map, isEmpty);
  });

  test('malformed postings are rebuilt from the unchanged original archive', () async {
    final conversation = await ChatConversationStore.create(contactId: 'songqi');
    final original = [
      ChatMessageRecord(
        text: '这是一条需要永久保留的原始聊天记录',
        mine: true,
        createdAt: DateTime(2026, 11, 29),
      ),
    ];
    await ChatConversationStore.saveMessages(conversation.id, original);
    await ChatMemoryStore.ensureOriginalMessageIndex();

    final prefs = await SharedPreferences.getInstance();
    final index = Map<String, dynamic>.from(
      jsonDecode(prefs.getString('chat.originalMessageIndex.v2')!) as Map,
    );
    final entry = Map<String, dynamic>.from(index[conversation.id] as Map);
    entry['postings'] = 'broken';
    index[conversation.id] = entry;
    await prefs.setString('chat.originalMessageIndex.v2', jsonEncode(index));

    await ChatMemoryStore.ensureOriginalMessageIndex();

    final rebuilt = jsonDecode(prefs.getString('chat.originalMessageIndex.v2')!) as Map;
    expect(rebuilt[conversation.id]['postings'], isA<Map>());
    expect(rebuilt[conversation.id]['messageCount'], 1);
    expect((await ChatConversationStore.loadMessages(conversation.id)).single.text,
        '这是一条需要永久保留的原始聊天记录');
  });
}
