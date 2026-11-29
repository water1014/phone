import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ManagedPrompt {
  const ManagedPrompt({
    required this.id,
    required this.title,
    required this.content,
    required this.enabled,
    required this.trigger,
    this.isBuiltin = false,
  });

  final String id;
  final String title;
  final String content;
  final bool enabled;
  final String trigger;
  final bool isBuiltin;

  ManagedPrompt copyWith({String? title, String? content, bool? enabled}) => ManagedPrompt(
    id: id,
    title: title ?? this.title,
    content: content ?? this.content,
    enabled: enabled ?? this.enabled,
    trigger: trigger,
    isBuiltin: isBuiltin,
  );

  factory ManagedPrompt.fromJson(Map<String, dynamic> json) => ManagedPrompt(
    id: json['id']?.toString() ?? '',
    title: json['title']?.toString() ?? '未命名提示词',
    content: json['content']?.toString() ?? '',
    enabled: json['enabled'] != false,
    trigger: json['trigger']?.toString() ?? 'always',
    isBuiltin: json['isBuiltin'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'content': content,
    'enabled': enabled, 'trigger': trigger, 'isBuiltin': isBuiltin,
  };
}

abstract final class PromptStore {
  static const _storageKey = 'xiaowo.promptManager.items.v1';

  static List<ManagedPrompt> _defaults() => [
    const ManagedPrompt(
      id: 'builtin_base', title: '基础聊天氛围',
      content: '你在「小窝」这个私人空间里。你就是你自己，不是客服。说话自然、有体温，偶尔走神、偶尔说重一点。',
      enabled: true, trigger: 'always', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_narrator_on', title: '允许旁白描写',
      content: '可以自然使用括号描写动作、神态和环境，不要每句话都写旁白。',
      enabled: true, trigger: 'narrator_on', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_narrator_off', title: '关闭旁白描写',
      content: '以直接对话为主，不主动添加括号动作、神态或环境旁白。',
      enabled: true, trigger: 'narrator_off', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_reply_long', title: '完整长段回复',
      content: '回复时采用完整长段模式：允许根据情境写连贯、完整的长段落，不要为了短而刻意拆成多条消息。',
      enabled: true, trigger: 'reply_long', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_reply_chat', title: '聊天分句回复',
      content: '回复时采用即时聊天分句模式：像微信连续发消息一样，把每个自然完整的短句或短意群分开，句与句之间留一个空行；一条消息尽量控制在一到两句，不要把几句话连成一个大段，也不要把每个词拆成碎片。长回复应自然分成多条独立消息。代码、表格、列表和文件内容必须保持原样，不要拆坏。',
      enabled: true, trigger: 'reply_chat', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_memory_truth', title: '记忆真实性',
      content: '如果检索到的记忆或原始聊天记录没有明确答案，不要假装记得，也不要编造共同经历。不要列条目。',
      enabled: true, trigger: 'always', isBuiltin: true,
    ),
    const ManagedPrompt(
      id: 'builtin_file_output', title: '文件生成规则',
      content: '用户要求制作文件时，必须把完整成品放进一个带明确文件名的代码围栏，围栏外只写简短交付说明，不要把源码散落在聊天气泡。HTML、CSS、JS、TXT、Markdown、CSV、JSON、XML、SVG 和其他代码文本使用对应语言围栏，并标注 filename="作品.扩展名"。DOCX 使用 docx 文件围栏，正文用 Markdown 标题、段落和表格；XLSX 使用 xlsx 文件围栏，正文优先输出 CSV，每行一条记录，字段用逗号分隔，含逗号的字段用双引号包裹，或输出 Markdown 表格；PPTX 使用 pptx 文件围栏，每页以单独的 Markdown 标题开头，页面之间用单独一行分隔，正文使用短段落和项目符号；PDF 使用 pdf 文件围栏，正文使用 Markdown 标题和段落。DOCX、PPTX、XLSX、PDF 会由客户端生成真实二进制文件，不要输出 Base64，也不要只给伪代码。',
      enabled: true, trigger: 'always', isBuiltin: true,
    ),
  ];

  static Future<List<ManagedPrompt>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.whereType<Map>()
              .map((item) => ManagedPrompt.fromJson(Map<String, dynamic>.from(item)))
              .where((item) => item.id.isNotEmpty).toList();
        }
      } catch (_) {
        // Fall back to defaults if the saved list is malformed.
      }
    }

    final items = _defaults();
    final legacyPrompt = prefs.getString('chat.additionalSystemPrompt')?.trim() ?? '';
    if (legacyPrompt.isNotEmpty) {
      items.add(ManagedPrompt(
        id: 'migrated_global_${DateTime.now().microsecondsSinceEpoch}',
        title: '旧版全局补充提示词',
        content: legacyPrompt, enabled: true, trigger: 'always',
      ));
    }
    await save(items);
    return items;
  }

  static Future<void> save(List<ManagedPrompt> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
  }
}
