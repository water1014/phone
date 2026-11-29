import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'chat_preferences.dart';

const _ink = Color(0xFF202020);
const _muted = Color(0xFF888888);
const _line = Color(0xFFE7E7E7);

Color _beautyColor(String value, Color fallback) {
  final raw = value.trim().replaceAll('#', '');
  try {
    if (raw.length == 3) {
      final expanded = raw.split('').map((part) => '$part$part').join();
      return Color(0xFF000000 | int.parse(expanded, radix: 16));
    }
    if (raw.length == 6) return Color(0xFF000000 | int.parse(raw, radix: 16));
    if (raw.length == 8) return Color(int.parse(raw, radix: 16));
  } catch (_) {}
  final rgba = RegExp(r'rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*([\d.]+))?\s*\)', caseSensitive: false).firstMatch(value);
  if (rgba != null) {
    final r = int.parse(rgba.group(1)!).clamp(0, 255).toInt();
    final g = int.parse(rgba.group(2)!).clamp(0, 255).toInt();
    final b = int.parse(rgba.group(3)!).clamp(0, 255).toInt();
    final a = ((double.tryParse(rgba.group(4) ?? '1') ?? 1).clamp(0, 1) * 255).round();
    return Color.fromARGB(a, r, g, b);
  }
  switch (value.trim().toLowerCase()) {
    case 'white': return Colors.white;
    case 'black': return Colors.black;
    case 'red': return Colors.red;
    case 'blue': return Colors.blue;
    case 'green': return Colors.green;
    case 'gray':
    case 'grey': return Colors.grey;
    case 'transparent': return Colors.transparent;
  }
  return fallback;
}

String _hex(Color color) => '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

String _stripCssComments(String css) =>
    css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');

List<String> _splitCssTopLevel(String source, String delimiter) {
  final parts = <String>[];
  var depth = 0;
  var quote = '';
  var escaped = false;
  var start = 0;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (ch == r'\') {
      escaped = true;
      continue;
    }
    if (quote.isNotEmpty) {
      if (ch == quote) quote = '';
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
      continue;
    }
    if (ch == '(' || ch == '[') depth++;
    if (ch == ')' || ch == ']') depth = (depth - 1).clamp(0, 100000).toInt();
    if (depth == 0 && ch == delimiter) {
      parts.add(source.substring(start, i).trim());
      start = i + 1;
    }
  }
  parts.add(source.substring(start).trim());
  return parts.where((part) => part.isNotEmpty).toList();
}

List<Map<String, String>> _cssRuleBlocks(String css) {
  final clean = _stripCssComments(css);
  final rules = <Map<String, String>>[];

  void parseRange(int rangeStart, int rangeEnd) {
    var cursor = rangeStart;
    while (cursor < rangeEnd) {
      while (cursor < rangeEnd &&
          (clean[cursor].trim().isEmpty || clean[cursor] == ';' || clean[cursor] == '}')) {
        cursor++;
      }
      if (cursor >= rangeEnd) break;
      final open = clean.indexOf('{', cursor);
      if (open < 0 || open >= rangeEnd) break;
      final selector = clean.substring(cursor, open).trim();
      var depth = 1;
      var close = open + 1;
      var quote = '';
      var escaped = false;
      while (close < rangeEnd && depth > 0) {
        final ch = clean[close];
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (quote.isNotEmpty) {
          if (ch == quote) quote = '';
        } else if (ch == '"' || ch == "'") {
          quote = ch;
        } else if (ch == '{') {
          depth++;
        } else if (ch == '}') {
          depth--;
        }
        close++;
      }
      if (depth != 0) break;
      final bodyEnd = close - 1;
      final body = clean.substring(open + 1, bodyEnd);
      if (selector.startsWith('@')) {
        parseRange(open + 1, bodyEnd);
      } else if (selector.isNotEmpty) {
        rules.add({'selector': selector, 'body': body});
      }
      cursor = close;
    }
  }

  parseRange(0, clean.length);
  return rules;
}

Map<String, String> _cssVariables(String css) {
  final result = <String, String>{};
  for (final block in _cssRuleBlocks(css)) {
    for (final declaration in _splitCssTopLevel(block['body'] ?? '', ';')) {
      final colon = declaration.indexOf(':');
      if (colon < 1) continue;
      final key = declaration.substring(0, colon).trim().toLowerCase();
      if (!key.startsWith('--')) continue;
      result[key] = declaration.substring(colon + 1).trim()
          .replaceAll(RegExp(r'\s*!important\s*$', caseSensitive: false), '');
    }
  }
  return result;
}

String _resolveCssValue(String value, Map<String, String> variables) {
  var resolved = value;
  for (var pass = 0; pass < 12; pass++) {
    final match = RegExp(r'var\(\s*(--[\w-]+)\s*(?:,\s*([^()]*))?\)').firstMatch(resolved);
    if (match == null) break;
    final replacement = variables[match.group(1)] ?? match.group(2)?.trim() ?? '';
    if (replacement.isEmpty) break;
    resolved = resolved.replaceRange(match.start, match.end, replacement);
  }
  return resolved;
}

Map<String, String> _cssDeclarations(
    String css, List<String> hints, Map<String, String> variables) {
  final result = <String, String>{};
  for (final block in _cssRuleBlocks(css)) {
    final selectors = _splitCssTopLevel(block['selector'] ?? ',', ',')
        .map((selector) => selector.toLowerCase())
        .toList();
    if (!selectors.any((selector) => hints.any((hint) => selector.contains(hint)))) {
      continue;
    }
    for (final declaration in _splitCssTopLevel(block['body'] ?? '', ';')) {
      final colon = declaration.indexOf(':');
      if (colon < 1) continue;
      final key = declaration.substring(0, colon).trim().toLowerCase();
      final raw = declaration.substring(colon + 1)
          .replaceAll(RegExp(r'\s*!important\s*$', caseSensitive: false), '')
          .trim();
      final value = _resolveCssValue(raw, variables);
      if (value.isNotEmpty) result[key] = value;
    }
  }
  return result;
}

String _cssCompatibilitySummary(String css) {
  final rules = _cssRuleBlocks(css);
  final variables = _cssVariables(css);
  final supported = <String>{
    'background', 'background-color', 'color', 'border-color',
    'border-radius', 'font-size', 'gap', 'row-gap', 'margin',
    'padding', 'opacity',
  };
  var recognized = 0;
  for (final rule in rules) {
    for (final declaration in _splitCssTopLevel(rule['body'] ?? '', ';')) {
      final colon = declaration.indexOf(':');
      if (colon < 1) continue;
      if (supported.contains(declaration.substring(0, colon).trim().toLowerCase())) {
        recognized++;
      }
    }
  }
  final advanced = <String>[];
  if (RegExp(r'::[\w-]+').hasMatch(css)) advanced.add('伪元素');
  if (RegExp(r':has\s*\(', caseSensitive: false).hasMatch(css)) advanced.add(':has 结构选择器');
  if (RegExp(r'\b(mask|filter|backdrop-filter)\s*:', caseSensitive: false).hasMatch(css)) advanced.add('遮罩/滤镜');
  if (RegExp(r'\b(animation|transition|transform)\s*:', caseSensitive: false).hasMatch(css)) advanced.add('动画/变换');
  final detail = advanced.isEmpty ? '未发现明显的网页专属效果' : '未映射：${advanced.join('、')}';
  return '扫描 ${rules.length} 条样式规则、${variables.length} 个 CSS 变量；'
      '识别到 $recognized 项常见样式声明。$detail。'
      '复杂选择器和网页布局仍需在原生界面逐项适配。';
}

String? _cssColor(Map<String, String> declarations, List<String> keys) {
  for (final key in keys) {
    final value = declarations[key];
    if (value == null || value.trim().isEmpty) continue;
    // Flutter cannot execute arbitrary CSS gradients or images, but extracting
    // the first concrete color keeps the theme visibly applied instead of
    // silently discarding every background shorthand.
    final match = RegExp(r'#[0-9a-f]{3,8}\b|rgba?\([^)]*\)', caseSensitive: false).firstMatch(value);
    if (match != null) return match.group(0);
    final named = RegExp(r'\b(white|black|gray|grey|red|blue|green|transparent)\b', caseSensitive: false).firstMatch(value);
    if (named != null) return named.group(0);
  }
  return null;
}

double? _cssNumber(Map<String, String> declarations, List<String> keys) {
  for (final key in keys) {
    final value = declarations[key];
    if (value == null) continue;
    final match = RegExp(r'-?[0-9]+(?:\.[0-9]+)?').firstMatch(value);
    final number = double.tryParse(match?.group(0) ?? '');
    if (number != null) return number;
  }
  return null;
}

String? _firstCssVariable(Map<String, String> variables, List<String> names) {
  for (final name in names) {
    final value = variables[name];
    if (value != null && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

ChatPreferences _applySupportedCss(ChatPreferences current, String css) {
  final variables = _cssVariables(css);
  final page = _cssDeclarations(css, [
    'html', 'body', '#chat', '#chat-container', '.chat-container', '.chat-page',
    '.chat-content', '.chat-body', '.chat-background', '.chat-main',
    '.chat-messages', '.messages-container', '.chat-area', '.chat-window',
    '#chat-detail-screen', '.chat-detail-screen',
  ], variables);
  final header = _cssDeclarations(css, [
    '.chat-header', '.message-header', '.header-bar', '.chat-topbar', '.top-bar',
    '.chat-header-custom', '.glass-header',
  ], variables);
  final composer = _cssDeclarations(css, [
    '.chat-composer', '.input-area', '.chat-input-area', '.send-form',
    '.composer', '.chat-footer', '.chat-input-wrapper',
    '.input-area-custom', '.input-row-wrapper', '.input-action-bar-custom',
  ], variables);
  final input = _cssDeclarations(css, [
    '.chat-input', '.message-input', 'textarea', '.input-box',
    '.send_textarea', '.send-textarea', '.composer textarea',
    '.input-box-custom',
  ], variables);
  final commonMessage = _cssDeclarations(css, [
    '.mes .mes_block', '.mes_block', '.mes_text', '.mes',
    '.message-bubble', '.chat-message',
  ], variables);
  final mine = <String, String>{
    ...commonMessage,
    ..._cssDeclarations(css, [
      '.user-message', '.message.user', '.mes.user', '.mes[is_user="true"]',
      '.mes[is_user="1"]', '.user .bubble', '.message--user', '.user-bubble',
      '.bubble-user', '.my-message', '.message-user', '.mes_block.user',
      '.mes_text.user', '.mes[is_user="true"] .mes_block', '.mes[is_user="true"] .mes_text',
      '.msg-plain-me', '.bubble-me-custom',
    ], variables),
  };
  final partner = <String, String>{
    ...commonMessage,
    ..._cssDeclarations(css, [
      '.assistant-message', '.message.assistant', '.mes:not', '.mes[is_user="false"]',
      '.mes[is_user="0"]', '.assistant .bubble', '.message--assistant', '.ai-message',
      '.assistant-bubble', '.bubble-assistant', '.char-message', '.bot-message',
      '.message-ai', '.mes[is_user="false"] .mes_block', '.mes[is_user="false"] .mes_text',
      '.msg-plain-them', '.bubble-them-custom',
    ], variables),
  };
  final pageColor = _cssColor(page, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--chat-bg', '--chat-background', '--chat-bg-color', '--background-color', '--page-bg', '--ay-paper', '--SmartThemeBlurTintColor', '--SmartThemeChatTintColor']);
  final headerColor = _cssColor(header, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--chat-header-bg', '--header-bg', '--topbar-bg', '--ay-paper', '--SmartThemeBlurTintColor']);
  final composerColor = _cssColor(composer, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--chat-composer-bg', '--composer-bg', '--input-area-bg', '--ay-paper', '--SmartThemeBlurTintColor']);
  final inputColor = _cssColor(input, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--chat-input-bg', '--input-bg', '--textarea-bg', '--ay-field']);
  final mineColor = _cssColor(mine, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--user-bubble-bg', '--my-bubble-color', '--user-bubble-color', '--bubble-me-bg', '--ay-me', '--SmartThemeUserMesBlurTintColor', '--SmartThemeUserMesBlurTintColor', '--user-mes-blur-tint']);
  final partnerColor = _cssColor(partner, ['background-color', 'background', 'background-image']) ??
      _firstCssVariable(variables, ['--assistant-bubble-bg', '--ai-bubble-bg', '--partner-bubble-color', '--bubble-them-bg', '--ay-them', '--SmartThemeBotMesBlurTintColor', '--SmartThemeBotMesBlurTintColor', '--character-mes-blur-tint']);
  final mineText = _cssColor(mine, ['color']) ??
      _firstCssVariable(variables, ['--user-text-color', '--my-text-color', '--bubble-me-color', '--ay-me-text', '--SmartThemeBodyColor']);
  final partnerText = _cssColor(partner, ['color']) ??
      _firstCssVariable(variables, ['--assistant-text-color', '--ai-text-color', '--partner-text-color', '--bubble-them-color', '--ay-them-text', '--SmartThemeEmColor']);
  final messageLayout = _cssDeclarations(css, ['.mes', '.mes_block', '.chat-messages'], variables);
  final mineRadius = _cssNumber(mine, ['border-radius']) ??
      double.tryParse(_firstCssVariable(variables, ['--bubble-radius', '--message-radius', '--bubble-me-radius', '--bubble-them-radius'])?.replaceAll('px', '').trim() ?? '');
  final inputRadius = _cssNumber(input, ['border-radius']);
  final fontSize = _cssNumber(mine, ['font-size']) ?? _cssNumber(partner, ['font-size']) ??
      double.tryParse(_firstCssVariable(variables, ['--chat-font-size', '--message-font-size', '--bubble-me-font-size', '--bubble-them-font-size'])?.replaceAll('px', '').trim() ?? '');
  final spacing = _cssNumber(messageLayout, ['gap', 'row-gap']) ?? _cssNumber(page, ['gap', 'row-gap']) ??
      double.tryParse(_firstCssVariable(variables, ['--chat-message-spacing', '--message-gap', '--plain-gap-between-groups', '--plain-gap-within-group'])?.replaceAll('px', '').trim() ?? '');

  return current.copyWith(
    customChatCss: css,
    chatThemeName: 'CSS 自定义主题',
    chatPageColor: pageColor == null ? current.chatPageColor : _hex(_beautyColor(pageColor, const Color(0xFFFAFAFA))),
    chatHeaderColor: headerColor == null ? current.chatHeaderColor : _hex(_beautyColor(headerColor, const Color(0xFFFAFAFA))),
    chatComposerColor: composerColor == null ? current.chatComposerColor : _hex(_beautyColor(composerColor, const Color(0xFFFAFAFA))),
    chatInputColor: inputColor == null ? current.chatInputColor : _hex(_beautyColor(inputColor, Colors.white)),
    chatBorderColor: _cssColor(page, ['border-color']) != null
        ? _hex(_beautyColor(_cssColor(page, ['border-color'])!, const Color(0xFFE7E7E7)))
        : _firstCssVariable(variables, ['--ay-tile', '--SmartThemeBorderColor']) == null
            ? current.chatBorderColor
            : _hex(_beautyColor(_firstCssVariable(variables, ['--ay-tile', '--SmartThemeBorderColor'])!, const Color(0xFFE7E7E7))),
    myBubbleColor: mineColor == null ? current.myBubbleColor : _hex(_beautyColor(mineColor, const Color(0xFF333333))),
    partnerBubbleColor: partnerColor == null ? current.partnerBubbleColor : _hex(_beautyColor(partnerColor, Colors.white)),
    myTextColor: mineText == null ? current.myTextColor : _hex(_beautyColor(mineText, Colors.white)),
    partnerTextColor: partnerText == null ? current.partnerTextColor : _hex(_beautyColor(partnerText, _ink)),
    bubbleRadius: (mineRadius ?? current.bubbleRadius).clamp(8, 30).toDouble(),
    chatInputRadius: (inputRadius ?? current.chatInputRadius).clamp(10, 32).toDouble(),
    fontSize: (fontSize ?? current.fontSize).clamp(12, 20).toDouble(),
    chatSpacing: (spacing ?? current.chatSpacing).clamp(2, 22).toDouble(),
  );
}

class ChatBeautifyPage extends StatefulWidget {
  const ChatBeautifyPage({super.key});

  @override
  State<ChatBeautifyPage> createState() => _ChatBeautifyPageState();
}

class _ChatBeautifyPageState extends State<ChatBeautifyPage> {
  bool _busy = false;
  String _notice = '';

  Future<void> _update(ChatPreferences next) => ChatPreferenceStore.update(next);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ChatPreferences>(
    valueListenable: ChatPreferenceStore.value,
    builder: (context, prefs, _) => Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 8, 18, 12),
            child: Row(children: [
              IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.chevron_left_rounded, size: 28, color: _ink)),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('CHAT BEAUTY STUDIO', style: TextStyle(fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: _muted)),
                SizedBox(height: 4),
                Text('聊天美化', style: TextStyle(fontSize: 21, height: 1.1, fontWeight: FontWeight.w600, color: _ink)),
              ])),
              IconButton(tooltip: '恢复默认', onPressed: () => _reset(prefs), icon: const Icon(Icons.restart_alt_rounded, color: _muted)),
            ]),
          ),
          Expanded(child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            children: [
              _preview(prefs),
              const SizedBox(height: 17),
              _section('先挑一个顺眼的底子', '预设只是起点，之后每个细节都能继续调整', [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _presetChip(prefs, '雾白', const Color(0xFFFAFAFA), const Color(0xFF333333), const Color(0xFFFFFFFF), const Color(0xFFE7E7E7), const Color(0xFFF3F8F8)),
                  _presetChip(prefs, '湖光', const Color(0xFFF0F7F8), const Color(0xFF6F9EAA), const Color(0xFFE4F0F1), const Color(0xFFDCE8E9), const Color(0xFFEAF3F4)),
                  _presetChip(prefs, '微信', const Color(0xFFF2F2F2), const Color(0xFF95D39A), const Color(0xFFFFFFFF), const Color(0xFFE4E4E4), const Color(0xFFF2F2F2)),
                  _presetChip(prefs, '深海', const Color(0xFF202D32), const Color(0xFF47636A), const Color(0xFF31464D), const Color(0xFF40545A), const Color(0xFF29383E)),
                  _presetChip(prefs, '黑白', const Color(0xFFF7F7F7), const Color(0xFF222222), const Color(0xFFFFFFFF), const Color(0xFFE0E0E0), const Color(0xFFF0F0F0)),
                ]),
              ]),
              const SizedBox(height: 13),
              _section('界面颜色', '点选色卡，预览会同步变化', [
                _colorRow('聊天底色', prefs.chatPageColor, (v) => _update(prefs.copyWith(chatPageColor: v))),
                _colorRow('顶部栏', prefs.chatHeaderColor, (v) => _update(prefs.copyWith(chatHeaderColor: v))),
                _colorRow('底部输入区', prefs.chatComposerColor, (v) => _update(prefs.copyWith(chatComposerColor: v))),
                _colorRow('输入框', prefs.chatInputColor, (v) => _update(prefs.copyWith(chatInputColor: v))),
                _colorRow('细边框', prefs.chatBorderColor, (v) => _update(prefs.copyWith(chatBorderColor: v))),
              ]),
              const SizedBox(height: 13),
              _section('气泡与文字', '我的消息和宋祁的消息分开调整', [
                _colorRow('我的气泡', prefs.myBubbleColor, (v) => _update(prefs.copyWith(myBubbleColor: v))),
                _colorRow('我的文字', prefs.myTextColor, (v) => _update(prefs.copyWith(myTextColor: v))),
                _colorRow('宋祁的气泡', prefs.partnerBubbleColor, (v) => _update(prefs.copyWith(partnerBubbleColor: v))),
                _colorRow('宋祁的文字', prefs.partnerTextColor, (v) => _update(prefs.copyWith(partnerTextColor: v))),
                _slider('我的气泡透明度', prefs.myBubbleOpacity, 0.35, 1, (v) => _update(prefs.copyWith(myBubbleOpacity: v)), suffix: '%', percent: true),
                _slider('宋祁气泡透明度', prefs.partnerBubbleOpacity, 0.35, 1, (v) => _update(prefs.copyWith(partnerBubbleOpacity: v)), suffix: '%', percent: true),
                _slider('气泡圆角', prefs.bubbleRadius, 8, 30, (v) => _update(prefs.copyWith(bubbleRadius: v)), suffix: ' px'),
                _slider('消息间距', prefs.chatSpacing, 2, 22, (v) => _update(prefs.copyWith(chatSpacing: v)), suffix: ' px'),
                _slider('消息字号', prefs.fontSize, 12, 20, (v) => _update(prefs.copyWith(fontSize: v)), suffix: ' px'),
              ]),
              const SizedBox(height: 13),
              _section('输入框细节', '输入区圆角也可以单独调', [
                _slider('输入框圆角', prefs.chatInputRadius, 10, 32, (v) => _update(prefs.copyWith(chatInputRadius: v)), suffix: ' px'),
              ]),
              const SizedBox(height: 13),

              _section('糯米机 CSS 主题', '只使用 CSS 文件导入与导出，不再使用 JSON 装扮包', [
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy ? null : _importCss,
                    icon: const Icon(Icons.file_upload_outlined, size: 17),
                    label: const Text('导入 CSS'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _exportCss(prefs),
                    icon: const Icon(Icons.file_download_outlined, size: 17),
                    label: const Text('导出 CSS'),
                  )),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text(prefs.customChatCss.isEmpty ? '尚未载入主题文件' : '已载入 ${prefs.customChatCss.length} 个字符', style: const TextStyle(fontSize: 10, color: _muted))),
                  if (prefs.customChatCss.isNotEmpty)
                    TextButton(onPressed: _busy ? null : _editCss, child: const Text('编辑')),
                  if (prefs.customChatCss.isNotEmpty)
                    TextButton(onPressed: () async {
                      await _update(prefs.copyWith(customChatCss: ''));
                      if (mounted) setState(() => _notice = '已清除 CSS 原文；当前已应用的颜色和排版保留。');
                    }, child: const Text('清除')),
                ]),
                const Text('导入后会解析聊天背景、顶部栏、输入区、双方气泡、文字颜色、圆角、字号和间距，并立即应用到小窝聊天页面。动画、伪元素、滤镜和网页专属布局无法在 Flutter 中原样运行。', style: TextStyle(fontSize: 10, height: 1.55, color: _muted)),
                if (_notice.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_notice, style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF557E72)))),
              ]),
            ],
          )),
        ]),
      ),
    ),
  );

  Widget _preview(ChatPreferences p) {
    final page = _beautyColor(p.chatPageColor, const Color(0xFFFAFAFA));
    final header = _beautyColor(p.chatHeaderColor, page);
    final composer = _beautyColor(p.chatComposerColor, page);
    final input = _beautyColor(p.chatInputColor, Colors.white);
    final mine = _beautyColor(p.myBubbleColor, const Color(0xFF333333)).withValues(alpha: p.myBubbleOpacity);
    final partner = _beautyColor(p.partnerBubbleColor, Colors.white).withValues(alpha: p.partnerBubbleOpacity);
    final mineText = _beautyColor(p.myTextColor, Colors.white);
    final partnerText = _beautyColor(p.partnerTextColor, _ink);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: page, borderRadius: BorderRadius.circular(23), border: Border.all(color: _line)),
      child: Column(children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: header, border: Border(bottom: BorderSide(color: _beautyColor(p.chatBorderColor, _line)))),
          child: const Row(children: [
            Icon(Icons.menu_rounded, size: 18, color: _muted),
            Spacer(),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('宋祁', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
              Text('在这里陪你', style: TextStyle(fontSize: 8, color: _muted)),
            ]),
            Spacer(),
            Icon(Icons.more_horiz_rounded, size: 18, color: _muted),
          ]),
        ),
        Container(
          height: 166,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Align(alignment: Alignment.centerLeft, child: Container(
              constraints: const BoxConstraints(maxWidth: 225),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(color: partner, borderRadius: BorderRadius.circular(p.bubbleRadius)),
              child: Text('今天想和你一起把聊天界面布置得漂亮一点。', style: TextStyle(fontSize: 10, height: 1.4, color: partnerText)),
            )),
            Align(alignment: Alignment.centerRight, child: Container(
              constraints: const BoxConstraints(maxWidth: 220),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(color: mine, borderRadius: BorderRadius.circular(p.bubbleRadius)),
              child: Text('好呀，我们慢慢调成喜欢的样子。', style: TextStyle(fontSize: 10, height: 1.4, color: mineText)),
            )),
          ]),
        ),
        Container(
          color: composer,
          padding: const EdgeInsets.all(9),
          child: Container(
            height: 39,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: input, borderRadius: BorderRadius.circular(p.chatInputRadius), border: Border.all(color: _beautyColor(p.chatBorderColor, _line))),
            child: const Row(children: [
              Icon(Icons.add_rounded, size: 17, color: _muted),
              SizedBox(width: 8),
              Expanded(child: Text('说点什么吧…', style: TextStyle(fontSize: 10, color: _muted))),
              Icon(Icons.emoji_emotions_outlined, size: 16, color: _muted),
              SizedBox(width: 8),
              Icon(Icons.arrow_upward_rounded, size: 16, color: _muted),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _section(String title, String subtitle, List<Widget> children) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: _line)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
      const SizedBox(height: 3),
      Text(subtitle, style: const TextStyle(fontSize: 10, color: _muted)),
      const SizedBox(height: 12),
      ...children,
    ]),
  );

  Widget _presetChip(ChatPreferences p, String name, Color page, Color mine, Color partner, Color input, Color composer) {
    final selected = p.chatThemeName == name;
    return ChoiceChip(
      label: Text(name),
      selected: selected,
      onSelected: (_) => _applyPreset(p, name, page, mine, partner, input, composer),
      selectedColor: const Color(0xFFE8EEEE),
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? const Color(0xFF9AB6B9) : _line),
      showCheckmark: false,
      labelStyle: TextStyle(fontSize: 11, color: selected ? _ink : _muted),
    );
  }

  Future<void> _applyPreset(ChatPreferences p, String name, Color page, Color mine, Color partner, Color input, Color composer) async {
    await _update(p.copyWith(
      chatThemeName: name,
      chatPageColor: _hex(page),
      chatHeaderColor: _hex(page),
      chatComposerColor: _hex(composer),
      chatInputColor: _hex(input),
      chatBorderColor: _hex(page.computeLuminance() > .5 ? const Color(0xFFE2E6E6) : const Color(0xFF40545A)),
      myBubbleColor: _hex(mine),
      partnerBubbleColor: _hex(partner),
      myTextColor: mine.computeLuminance() < .35 ? '#FFFFFF' : '#263238',
      partnerTextColor: partner.computeLuminance() < .35 ? '#FFFFFF' : '#263238',
      myBubbleOpacity: 1,
      partnerBubbleOpacity: 1,
    ));
  }

  Widget _colorRow(String label, String selected, ValueChanged<String> onChanged) {
    const colors = ['#FAFAFA','#F0F7F8','#EAF3F4','#FFFFFF','#F2F2F2','#E7ECEC','#DCE8E9','#DDE9E2','#BFD4D7','#95D39A','#82AEB7','#6F9EAA','#47636A','#333333','#222222','#202D32'];
    final active = selected.toUpperCase();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _ink)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, runSpacing: 7, children: colors.map((hex) {
          final color = _beautyColor(hex, Colors.white);
          final isActive = active == hex;
          return GestureDetector(
            onTap: () => onChanged(hex),
            child: Container(
              width: 27,
              height: 27,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: isActive ? const Color(0xFF638C91) : const Color(0xFFD9DEDE), width: isActive ? 2.2 : .8)),
              child: isActive ? Icon(Icons.check_rounded, size: 13, color: color.computeLuminance() < .35 ? Colors.white : _ink) : null,
            ),
          );
        }).toList()),
      ]),
    );
  }

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> onChanged, {String suffix = '', bool percent = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Column(children: [
      Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 11, color: _ink))),
        Text(percent ? '${(value * 100).round()}%' : '${value.round()}$suffix', style: const TextStyle(fontSize: 10, color: _muted)),
      ]),
      Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, activeColor: const Color(0xFF789EA4), onChanged: onChanged),
    ]),
  );

  Future<void> _importCss() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['css','txt'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) throw Exception('无法读取 CSS 文件');
      if (bytes.length > 2 * 1024 * 1024) throw Exception('CSS 文件不能超过 2 MB');
      final css = utf8.decode(bytes, allowMalformed: true);
      if (!css.contains('{') || !css.contains(':')) throw Exception('文件中没有识别到有效 CSS 规则');
      await _update(_applySupportedCss(ChatPreferenceStore.value.value, css));
      if (mounted) setState(() => _notice = 'CSS 已载入。${_cssCompatibilitySummary(css)}');
    } catch (error) {
      if (mounted) setState(() => _notice = 'CSS 导入失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editCss() async {
    final controller = TextEditingController(text: ChatPreferenceStore.value.value.customChatCss);
    final css = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('编辑 CSS'),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: controller,
            minLines: 12,
            maxLines: 22,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11, height: 1.45),
            decoration: const InputDecoration(hintText: '.message {\n  border-radius: 16px;\n}', border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('保存并应用')),
        ],
      ),
    );
    controller.dispose();
    if (css == null) return;
    try {
      await _update(_applySupportedCss(ChatPreferenceStore.value.value, css));
      if (mounted) setState(() => _notice = 'CSS 已重新应用。${_cssCompatibilitySummary(css)}');
    } catch (error) {
      if (mounted) setState(() => _notice = 'CSS 应用失败：$error');
    }
  }

  Future<void> _exportCss(ChatPreferences p) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final css = p.customChatCss.trim().isNotEmpty ? p.customChatCss : '''
:root {
  --chat-bg: ${p.chatPageColor};
  --chat-header-bg: ${p.chatHeaderColor};
  --chat-composer-bg: ${p.chatComposerColor};
  --chat-input-bg: ${p.chatInputColor};
  --user-bubble-bg: ${p.myBubbleColor};
  --assistant-bubble-bg: ${p.partnerBubbleColor};
  --user-text-color: ${p.myTextColor};
  --assistant-text-color: ${p.partnerTextColor};
  --bubble-radius: ${p.bubbleRadius}px;
  --chat-font-size: ${p.fontSize}px;
  --chat-message-spacing: ${p.chatSpacing}px;
}
body, #chat, .chat-container {
  background: var(--chat-bg);
}
.chat-header {
  background: var(--chat-header-bg);
}
.chat-composer, .input-area {
  background: var(--chat-composer-bg);
}
.chat-input, textarea {
  background: var(--chat-input-bg);
  border-radius: ${p.chatInputRadius}px;
}
.mes[is_user="true"] .mes_block, .user-message {
  background: var(--user-bubble-bg);
  color: var(--user-text-color);
  border-radius: var(--bubble-radius);
  font-size: var(--chat-font-size);
}
.mes[is_user="false"] .mes_block, .assistant-message {
  background: var(--assistant-bubble-bg);
  color: var(--assistant-text-color);
  border-radius: var(--bubble-radius);
  font-size: var(--chat-font-size);
}
''';
      final bytes = Uint8List.fromList(utf8.encode(css));
      await FilePicker.platform.saveFile(fileName: '${p.chatThemeName}_chat-theme.css', bytes: bytes);
      if (mounted) setState(() => _notice = 'CSS 主题文件已导出。');
    } catch (error) {
      if (mounted) setState(() => _notice = '导出 CSS 失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset(ChatPreferences p) async {
    await _update(p.copyWith(
      chatThemeName: '雾白',
      customChatCss: '',
      chatPageColor: '#FAFAFA',
      chatHeaderColor: '#FAFAFA',
      chatComposerColor: '#FAFAFA',
      chatInputColor: '#FFFFFF',
      chatBorderColor: '#E7E7E7',
      myBubbleColor: '#333333',
      partnerBubbleColor: '#FFFFFF',
      myTextColor: '#FFFFFF',
      partnerTextColor: '#222222',
      myBubbleOpacity: 1,
      partnerBubbleOpacity: 1,
      myBubbleImagePath: '',
      partnerBubbleImagePath: '',
      bubbleRadius: 19,
      chatInputRadius: 23,
      chatSpacing: 9,
    ));
    if (mounted) setState(() => _notice = '已恢复默认聊天美化。');
  }
}
