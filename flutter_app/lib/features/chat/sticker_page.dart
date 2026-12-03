import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_side_drawer.dart';

List<Map<String, String>> parseStickerLinkText(String source) {
  final parsed = <Map<String, String>>[];
  final seen = <String>{};
  for (final rawLine in const LineSplitter().convert(source)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final separator = line.contains('：') ? line.indexOf('：') : line.indexOf(':');
    if (separator <= 0 || separator >= line.length - 1) continue;
    final name = line.substring(0, separator).trim();
    final link = line.substring(separator + 1).trim();
    final uri = Uri.tryParse(link);
    if (name.isEmpty || uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) continue;
    if (!seen.add(link)) continue;
    parsed.add({'name': name, 'source': link, 'type': 'url'});
  }
  return parsed;
}

class StickerPage extends StatefulWidget {
  const StickerPage({super.key});
  @override
  State<StickerPage> createState() => _StickerPageState();
}

class _StickerPageState extends State<StickerPage> {
  static const _key = 'chat.stickers.v1';
  static const _defaults = ['常用', '表情', '日常', '爱心'];
  final _picker = ImagePicker();
  List<Map<String, String>> _items = [];
  String _category = '全部';
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    var result = <Map<String, String>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        result = (jsonDecode(raw) as List<dynamic>).whereType<Map>().map((e) => {
          'source': (e['source'] ?? '').toString(),
          'name': (e['name'] ?? '').toString(),
          'category': (e['category'] ?? '常用').toString(),
          'type': (e['type'] ?? 'url').toString(),
        }).where((e) => e['source']!.isNotEmpty).toList();
      } catch (_) {}
    }
    if (mounted) setState(() { _items = result; _loading = false; });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_items));
  }

  List<String> get _categories => ['全部', ...{..._defaults, ..._items.map((e) => e['category']!)}];
  List<Map<String, String>> get _visible => _items.where((e) => _category == '全部' || e['category'] == _category).toList();

  Future<String?> _askCategory([String initial = '常用']) async {
    final c = TextEditingController(text: initial);
    final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('表情包分类'),
      content: TextField(controller: c, autofocus: true, maxLength: 16, decoration: const InputDecoration(hintText: '例如：表情、日常、爱心')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('保存')),
      ],
    ));
    c.dispose();
    return value == null || value.trim().isEmpty ? null : value.trim();
  }

  Future<void> _addImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90, maxWidth: 1200, maxHeight: 1200);
    if (picked == null || !mounted) return;
    final category = await _askCategory();
    if (category == null || !mounted) return;
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDir.path}/chat_stickers');
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = picked.path.contains('.') ? picked.path.split('.').last : 'jpg';
    final target = File('${dir.path}/sticker_${DateTime.now().microsecondsSinceEpoch}.$ext');
    await File(picked.path).copy(target.path);
    setState(() { _items.add({'source': target.path, 'category': category, 'type': 'file'}); _category = category; });
    await _save();
  }

  Future<void> _addUrl() async {
    final url = TextEditingController();
    final cat = TextEditingController(text: '常用');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('添加图床表情包'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: url, keyboardType: TextInputType.url, autocorrect: false, decoration: const InputDecoration(labelText: '图片 URL', hintText: 'https://…')),
        const SizedBox(height: 8),
        TextField(controller: cat, decoration: const InputDecoration(labelText: '分类')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('添加')),
      ],
    ));
    final link = url.text.trim();
    final category = cat.text.trim();
    url.dispose(); cat.dispose();
    if (ok != true || !mounted) return;
    final uri = Uri.tryParse(link);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入有效的图片链接')));
      return;
    }
    setState(() => _items.add({'source': link, 'category': category.isEmpty ? '常用' : category, 'type': 'url'}));
    await _save();
  }

  Future<void> _importBatchLinks() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'csv', 'md'],
      withData: true,
      allowMultiple: false,
    );
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final bytes = picked.files.single.bytes;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有读取到文件内容，请换一个 UTF-8 文本文件')),
      );
      return;
    }
    final raw = utf8.decode(bytes, allowMalformed: true);
    final category = await _askCategory('常用');
    if (category == null || !mounted) return;
    final parsed = parseStickerLinkText(raw);
    final added = parsed.where((item) =>
      !_items.any((existing) => existing['source'] == item['source'])
    ).map((item) => <String, String>{
      ...item,
      'category': category,
    }).toList();
    final invalid = raw.split('\n').where((line) =>
      line.trim().isNotEmpty &&
      !line.trim().startsWith('#') &&
      parseStickerLinkText(line).isEmpty
    ).length;
    if (added.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('没有导入新表情包，格式为「名称：图片链接」' + (invalid > 0 ? '，$invalid 行格式不正确' : ''))),
      );
      return;
    }
    setState(() {
      _items.addAll(added);
      _category = category;
    });
    await _save();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已批量导入 ' + added.length.toString() + ' 张表情包' + (invalid > 0 ? '，跳过 $invalid 行无效内容' : ''))),
      );
    }
  }

  Future<void> _manageCategory(String category) async {
    final action = await showModalBottomSheet<String>(context: context, showDragHandle: true, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('重命名分类'), onTap: () => Navigator.pop(ctx, 'rename')),
      if (category != '常用') ListTile(leading: const Icon(Icons.delete_outline), title: const Text('删除分类'), subtitle: const Text('表情包会移动到常用'), onTap: () => Navigator.pop(ctx, 'delete')),
    ])));
    if (!mounted) return;
    if (action == 'rename') {
      final name = await _askCategory(category);
      if (name == null || name == category) return;
      for (final item in _items) { if (item['category'] == category) item['category'] = name; }
      setState(() => _category = name);
      await _save();
    } else if (action == 'delete') {
      final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('删除这个分类？'),
        content: Text('「$category」中的表情包会保留，并移动到「常用」。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ));
      if (yes != true) return;
      for (final item in _items) { if (item['category'] == category) item['category'] = '常用'; }
      setState(() => _category = '全部');
      await _save();
    }
  }

  Future<void> _delete(Map<String, String> item) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('删除这个表情包？'),
      content: const Text('只会删除表情包收藏，不会影响已经发送的聊天记录。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
      ],
    ));
    if (yes != true) return;
    setState(() => _items.remove(item));
    await _save();
  }

  void _preview(Map<String, String> item) {
    final src = item['source']!;
    final local = item['type'] == 'file';
    showDialog<void>(context: context, barrierColor: Colors.black87, builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      child: GestureDetector(onTap: () => Navigator.pop(ctx), child: InteractiveViewer(
        child: local ? Image.file(File(src), fit: BoxFit.contain) : Image.network(src, fit: BoxFit.contain),
      )),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF8F8F6),
    drawer: const AppSideDrawer(active: 'stickers'),
    appBar: AppBar(title: const Text('表情包'), backgroundColor: const Color(0xFFF8F8F6), surfaceTintColor: Colors.transparent),
    body: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 15), child: Container(
        width: double.infinity, padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(color: const Color(0xFF252525), borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('MY STICKER LIBRARY', style: TextStyle(color: Color(0xFFBEBEBE), fontSize: 9, letterSpacing: 1.4)),
          const SizedBox(height: 8),
          const Text('把喜欢的表情收在这里', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          Text('${_items.length} 张收藏 · 聊天输入框中也可以直接发送', style: const TextStyle(color: Color(0xFFBEBEBE), fontSize: 11)),
        ]),
      )),
      Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 8), child: Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: _addImage, icon: const Icon(Icons.add_photo_alternate_outlined, size: 17), label: const Text('上传图片'))),
        const SizedBox(width: 9),
        Expanded(child: OutlinedButton.icon(onPressed: _addUrl, icon: const Icon(Icons.link_rounded, size: 17), label: const Text('添加图床链接'))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 10), child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _importBatchLinks,
          icon: const Icon(Icons.playlist_add_rounded, size: 17),
          label: const Text('批量导入文本文件（名称：链接）'),
        ),
      )),
      SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 15), children: [
        for (final category in _categories) Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: GestureDetector(
          onLongPress: category == '全部' ? null : () => _manageCategory(category),
          child: ChoiceChip(label: Text(category), selected: _category == category, onSelected: (_) => setState(() => _category = category), selectedColor: const Color(0xFFE5E5E5), backgroundColor: Colors.white, side: BorderSide.none, labelStyle: const TextStyle(fontSize: 11)),
        )),
      ])),
      const SizedBox(height: 8),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _visible.isEmpty
        ? const Center(child: Text('这里还空空的，上传图片或添加图床链接吧', style: TextStyle(fontSize: 12, color: AppColors.muted)))
        : GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 11, mainAxisSpacing: 11),
          itemCount: _visible.length,
          itemBuilder: (ctx, index) {
            final item = _visible[index]; final src = item['source']!; final local = item['type'] == 'file';
            return GestureDetector(onTap: () => _preview(item), onLongPress: () => _delete(item), child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFECECE9))),
              child: Column(children: [
                Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: local
                  ? Image.file(File(src), fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))
                  : Image.network(src, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)))),
                if ((item['name'] ?? '').isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                    item['name']!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9, color: AppColors.muted),
                  )),
              ]),
            ));
          },
        )),
      const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('点击预览 · 长按删除 · 长按分类可重命名或整理', style: TextStyle(fontSize: 10, color: AppColors.muted))),
    ])),
  );
}
