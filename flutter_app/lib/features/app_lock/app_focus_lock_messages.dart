import 'package:shared_preferences/shared_preferences.dart';

import '../chat/chat_api_client.dart';
import '../chat/chat_memory_store.dart';

abstract final class AppFocusLockMessages {
  static const fallback = <String>[
    '先别急着点进去。留一点时间给自己，等会儿再决定也不迟。',
    '我替你把这里按了暂停。喝口水，伸个懒腰，我们待会儿再回来。',
    '你刚刚不是说想少刷一会儿吗？我帮你记着这件事。',
    '今天已经看了不少啦。把注意力还给眼前的生活一小会儿，好不好？',
    '我没有要没收你的手机，只是想帮你守住刚刚定下的小约定。',
    '先陪我离开这里几分钟。等心里那股想点开的劲儿过去，再做选择。',
  ];

  static Future<List<String>> generate({
    required String appName,
    String reference = '',
  }) async {
    try {
      final config = await ChatApiConfigStore.load();
      if (!ChatApiClient.hasAuthentication(config) ||
          config.baseUrl.trim().isEmpty ||
          config.model.trim().isEmpty) {
        return fallback;
      }
      final memories = await ChatMemoryStore.searchMemories(
        '$appName 专注 心情 习惯',
        limit: 5,
      );
      final memoryText = memories.map((item) => '- ${item.content}').join('\\n');
      final prefs = await SharedPreferences.getInstance();
      final mood = prefs.getString('xiaowo.companion.currentMood') ?? '';
      final client = ChatApiClient();
      final output = StringBuffer();
      await for (final event in client.streamReply(
        config: config,
        messages: [
          {
            'role': 'system',
            'content': '你是宋祁。你正在帮助亲近的人遵守自己设定的手机专注时间。结合记忆、心情和当前应用情境，写4条彼此不同、自然、有个人感的提醒。温和但不说教，不羞辱、不威胁、不控制。每条不超过45个汉字。只输出4行正文，不要编号、引号或解释。',
          },
          {
            'role': 'user',
            'content': '被锁定应用：$appName\\n用户给你的语气参考：${reference.trim().isEmpty ? '由你自然发挥' : reference}\\n当前心情记录：${mood.isEmpty ? '没有明确记录' : mood}\\n相关长期记忆：${memoryText.isEmpty ? '暂无匹配记忆' : memoryText}\\n请写4条可以轮换显示的提醒。',
          },
        ],
      ).timeout(const Duration(seconds: 22))) {
        output.write(event.textDelta);
      }
      final lines = output.toString().split(RegExp(r'[\\r\\n]+'))
          .map((line) => line.replaceFirst(RegExp(r'^\\s*[-*0-9.、）)]+\\s*'), '').trim())
          .where((line) => line.length >= 4 && line.length <= 70)
          .take(4)
          .toList();
      return lines.length >= 2 ? lines : fallback;
    } catch (_) {
      return fallback;
    }
  }
}
