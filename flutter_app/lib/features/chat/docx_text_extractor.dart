import 'dart:convert';

import 'package:archive/archive.dart';

/// Extracts selectable text from a DOCX (Office Open XML) document.
/// DOCX is a ZIP package; the main document body is stored in
/// word/document.xml. Paragraph, line-break and tab boundaries are preserved.
String extractDocxText(List<int> bytes) {
  if (bytes.isEmpty) throw const FormatException('文件为空');
  final archive = ZipDecoder().decodeBytes(bytes);
  final document = archive.findFile('word/document.xml');
  if (document == null) {
    throw const FormatException('文件中没有 word/document.xml，不是有效的 DOCX 文档');
  }
  final xml = utf8.decode(document.content as List<int>);
  final output = StringBuffer();
  final tokens = RegExp(
    r'<w:p(?:\s[^>]*)?>|</w:p>|<w:tab\b[^>]*/?>|<w:br\b[^>]*/?>|<w:cr\b[^>]*/?>|<w:t(?:\s[^>]*)?>([\s\S]*?)</w:t>|<w:delText(?:\s[^>]*)?>([\s\S]*?)</w:delText>',
  );
  for (final match in tokens.allMatches(xml)) {
    final token = match.group(0)!;
    if (token.startsWith('</w:p')) {
      output.write('\n');
    } else if (token.startsWith('<w:tab')) {
      output.write('\t');
    } else if (token.startsWith('<w:br') || token.startsWith('<w:cr')) {
      output.write('\n');
    } else {
      final raw = match.group(1) ?? match.group(2);
      if (raw != null) output.write(_decodeDocxXmlText(raw));
    }
  }
  final text = output
      .toString()
      .replaceAll('\r', '')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  // Keep the prompt bounded for unusually large Word files.
  if (text.length > 120000) {
    return '${text.substring(0, 120000)}\n\n[文档正文过长，后续内容已截断]';
  }
  return text;
}

String _decodeDocxXmlText(String value) {
  return value.replaceAllMapped(
    RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);'),
    (match) {
      final entity = match.group(1)!;
      switch (entity) {
        case 'amp': return '&';
        case 'lt': return '<';
        case 'gt': return '>';
        case 'quot': return '"';
        case 'apos': return "'";
      }
      try {
        final codePoint = entity.startsWith('#x')
            ? int.parse(entity.substring(2), radix: 16)
            : int.parse(entity.substring(1));
        return String.fromCharCode(codePoint);
      } catch (_) {
        return match.group(0)!;
      }
    },
  );
}

