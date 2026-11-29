import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/app_side_drawer.dart';
import '../chat/chat_preferences.dart';
import '../contacts/contact_store.dart';
import 'worldbook_store.dart';

const _ink = Color(0xFF17191D);
const _muted = Color(0xFF858B94);
const _soft = Color(0xFFF4F5F6);
const _line = Color(0xFFE9EBEE);

class WorldbookPage extends StatefulWidget {
  const WorldbookPage({super.key});
  @override
  State<WorldbookPage> createState() => _WorldbookPageState();
}

class _WorldbookPageState extends State<WorldbookPage> {
  List<WorldbookEntry> _entries = [];
  List<String> _categories = [];
  String _scope = 'global', _category = '', _bookName = '', _query = '';
  bool _searching = false, _loading = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() => _query = _search.text));
    _load();
  }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    await ChatPreferenceStore.load();
    final entries = await WorldbookStore.loadEntries();
    final categories = await WorldbookStore.loadCategories(_scope);
    if (!mounted) return;
    setState(() { _entries = entries; _categories = categories; _loading = false; });
  }

  List<WorldbookEntry> get _scoped => _entries.where((e) => e.scope == _scope).toList();
  List<WorldbookEntry> get _visible => _scoped.where((e) {
    final q = _query.trim().toLowerCase();
    if (_bookName.isNotEmpty) return e.bookName == _bookName;
    if (q.isNotEmpty) return [e.title, e.content, e.keys, e.secondaryKeys, e.bookName].any((v) => v.toLowerCase().contains(q));
    if (_category.isNotEmpty) return e.category == _category && e.bookName.isEmpty;
    return e.category.isEmpty && e.bookName.isEmpty;
  }).toList();

  Future<void> _setScope(String value) async {
    setState(() { _scope = value; _category = ''; _bookName = ''; _categories = []; });
    final cats = await WorldbookStore.loadCategories(value);
    if (mounted) setState(() => _categories = cats);
  }

  Future<void> _save(WorldbookEntry entry) async {
    final all = await WorldbookStore.loadEntries();
    final i = all.indexWhere((e) => e.id == entry.id);
    if (i < 0) { all.add(entry); } else { all[i] = entry; }
    await WorldbookStore.saveEntries(all);
    await _load();
  }

  Future<void> _edit([WorldbookEntry? entry]) async {
    final cats = await WorldbookStore.loadCategories(entry?.scope ?? _scope);
    final contacts = await ContactStore.load();
    if (!mounted) return;
    final value = await showModalBottomSheet<WorldbookEntry>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => WorldbookEditorSheet(entry: entry, scope: _scope, categories: cats, contacts: contacts),
    );
    if (value != null) await _save(value);
  }

  Future<void> _delete(WorldbookEntry entry) async {
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('删除世界书'), content: Text('确定删除「${entry.title}」吗？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除', style: TextStyle(color: Colors.red))),
      ],
    ));
    if (yes != true) return;
    final all = await WorldbookStore.loadEntries()..removeWhere((e) => e.id == entry.id);
    await WorldbookStore.saveEntries(all);
    await _load();
  }

  Future<void> _toggleLibrary(bool value) async {
    final prefs = ChatPreferenceStore.value.value;
    await ChatPreferenceStore.update(prefs.copyWith(worldbookEnabled: value));
    if (mounted) setState(() {});
  }

  Future<void> _categoryDialog() async {
    final controller = TextEditingController(text: _category);
    final action = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(_category.isEmpty ? '新建分类' : '管理分类'),
      content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: '分类名称')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'cancel'), child: const Text('取消')),
        if (_category.isNotEmpty) TextButton(onPressed: () => Navigator.pop(context, 'delete'), child: const Text('删除分类', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('保存')),
      ],
    ));
    final name = controller.text.trim();
    controller.dispose();
    if (action == 'save' && name.isNotEmpty) {
      if (_category.isEmpty) { await WorldbookStore.addCategory(_scope, name); }
      else { await WorldbookStore.renameCategory(_scope, _category, name); }
      setState(() => _category = name);
      await _load();
    } else if (action == 'delete') {
      await WorldbookStore.deleteCategory(_scope, _category);
      setState(() => _category = '');
      await _load();
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final f = picked.files.single;
      final bytes = f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty || bytes.length > 4 * 1024 * 1024) throw Exception('文件为空或超过 4 MB');
      final fallbackName = f.name.replaceFirst(RegExp(r'\.json$', caseSensitive: false), '').trim();
      await WorldbookStore.importJson(utf8.decode(bytes), fallbackBookName: fallbackName);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('世界书导入成功')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Future<void> _export() async {
    try {
      final raw = await WorldbookStore.exportJson();
      await FilePicker.platform.saveFile(
        dialogTitle: '导出世界书', fileName: 'xiaowo_worldbook.json',
        bytes: Uint8List.fromList(utf8.encode(raw)),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  void _menu() => showModalBottomSheet<void>(
    context: context, backgroundColor: Colors.transparent,
    builder: (context) => _ActionSheet(children: [
      _Action(icon: Icons.add_box_outlined, label: '新增世界书', onTap: () => _edit()),
      _Action(icon: Icons.create_new_folder_outlined, label: '新建分类', onTap: _categoryDialog),
      _Action(icon: Icons.file_upload_outlined, label: '导入世界书 JSON', onTap: _import),
      _Action(icon: Icons.file_download_outlined, label: '导出世界书', onTap: _export),
      if (_category.isNotEmpty) _Action(icon: Icons.more_horiz_rounded, label: '管理当前分类', onTap: _categoryDialog),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final prefs = ChatPreferenceStore.value.value;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      drawer: const AppSideDrawer(active: 'worldbook'),
      body: SafeArea(child: Stack(children: [
        Column(children: [
          SizedBox(height: 80, child: Padding(padding: const EdgeInsets.fromLTRB(24, 8, 20, 5), child: Row(children: [
            const Expanded(child: Center(child: Text('世界书', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)))),
            IconButton(onPressed: _menu, icon: const Icon(Icons.more_horiz_rounded, size: 25, color: _ink)),
          ]))),
          if (_searching) Container(
            margin: const EdgeInsets.fromLTRB(22, 0, 22, 8), padding: const EdgeInsets.symmetric(horizontal: 12), height: 45,
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(15)),
            child: Row(children: [
              const Icon(Icons.search_rounded, color: _muted, size: 19), const SizedBox(width: 8),
              Expanded(child: TextField(controller: _search, autofocus: true, decoration: const InputDecoration(hintText: '搜索已加入的世界书', border: InputBorder.none, isDense: true))),
              IconButton(onPressed: () { _search.clear(); setState(() => _searching = false); }, icon: const Icon(Icons.close_rounded, size: 18, color: _muted)),
            ]),
          ),
          Expanded(child: _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) :
            ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 130), children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('YOUR LIBRARY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2.2, color: _muted)),
                  SizedBox(height: 8), Text('设定资料库', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
                  SizedBox(height: 5), Text('世界观、人物关系、地点与故事规则', style: TextStyle(fontSize: 11, color: _muted)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  const Text('聊天注入', style: TextStyle(fontSize: 10, color: _muted)),
                  Switch.adaptive(value: prefs.worldbookEnabled, onChanged: (v) => _toggleLibrary(v), activeColor: _ink),
                ]),
              ]),
              const SizedBox(height: 22),
              if (_query.isEmpty && _category.isEmpty && _bookName.isEmpty) ...[
                ..._scoped.map((e) => e.bookName.trim()).where((name) => name.isNotEmpty).toSet().map((name) =>
                  _Folder(name: name, count: _scoped.where((e) => e.bookName == name).length,
                    onTap: () => setState(() { _bookName = name; _category = ''; }),
                    onLongPress: () => setState(() { _bookName = name; _category = ''; }))),
                if (_scoped.any((e) => e.bookName.trim().isNotEmpty))
                  const Padding(padding: EdgeInsets.fromLTRB(2, 15, 0, 8),
                    child: Text('分类', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted))),
                for (final name in _categories)
                  _Folder(name: name, count: _scoped.where((e) => e.category == name && e.bookName.isEmpty).length,
                    onTap: () => setState(() => _category = name),
                    onLongPress: () { setState(() => _category = name); _categoryDialog(); }),
                if (_scoped.any((e) => e.category.isEmpty && e.bookName.isEmpty)) ...[
                  const Padding(padding: EdgeInsets.fromLTRB(2, 15, 0, 8), child: Text('未分类', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted))),
                  for (final e in _scoped.where((e) => e.category.isEmpty && e.bookName.isEmpty)) _EntryTile(entry: e, onTap: () => _edit(e), onToggle: (v) => _save(e.copyWith(enabled: v)), onLongPress: () => _delete(e)),
                ],
              ] else ...[
                if (_bookName.isNotEmpty || _category.isNotEmpty) Row(children: [
                  TextButton.icon(onPressed: () => setState(() { _category = ''; _bookName = ''; }), icon: const Icon(Icons.chevron_left_rounded), label: const Text('全部')),
                  Expanded(child: Text(_bookName.isNotEmpty ? _bookName : _category, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink))),
                  if (_category.isNotEmpty) IconButton(onPressed: _categoryDialog, icon: const Icon(Icons.more_horiz_rounded, color: _muted)),
                ]),
                for (final e in _visible) _EntryTile(entry: e, onTap: () => _edit(e), onToggle: (v) => _save(e.copyWith(enabled: v)), onLongPress: () => _delete(e)),
                if (_visible.isEmpty) const Padding(padding: EdgeInsets.only(top: 42), child: Text('这里还没有匹配的世界书', style: TextStyle(fontSize: 13, color: _muted))),
              ],
              if (_query.isEmpty && _category.isEmpty && _bookName.isEmpty && _scoped.isEmpty && _categories.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 42), child: Text('这里还没有世界书，点击右上角 ··· 导入、新增或新建分类。', style: TextStyle(fontSize: 13, color: _muted))),
            ])),
        ]),
        Positioned(left: 22, right: 22, bottom: 12, child: Row(children: [
          Expanded(child: Container(height: 62, padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .93), borderRadius: BorderRadius.circular(34),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .09), blurRadius: 28, offset: const Offset(0, 6))]),
            child: Row(children: [
              Expanded(child: _ScopeButton(label: '全局世界书', selected: _scope == 'global', onTap: () => _setScope('global'))),
              Expanded(child: _ScopeButton(label: '局部世界书', selected: _scope == 'contact', onTap: () => _setScope('contact'))),
            ]),
          )),
          const SizedBox(width: 12),
          Material(color: Colors.white, shape: const CircleBorder(), elevation: 3,
            child: IconButton(onPressed: () { setState(() => _searching = !_searching); if (!_searching) _search.clear(); },
              icon: const Icon(Icons.search_rounded, size: 24, color: _ink))),
        ])),
      ])),
    );
  }
}

class WorldbookEditorSheet extends StatefulWidget {
  const WorldbookEditorSheet({super.key, this.entry, required this.scope, required this.categories, required this.contacts});
  final WorldbookEntry? entry; final String scope; final List<String> categories; final List<ContactRecord> contacts;
  @override
  State<WorldbookEditorSheet> createState() => _WorldbookEditorSheetState();
}
class _WorldbookEditorSheetState extends State<WorldbookEditorSheet> {
  late final TextEditingController _title, _content, _keys, _secondary;
  late String _scope, _trigger, _position, _category;
  late bool _enabled;
  late Set<String> _selected;
  late List<String> _editorCategories;
  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _title = TextEditingController(text: e?.title ?? '');
    _content = TextEditingController(text: e?.content ?? '');
    _keys = TextEditingController(text: e?.keys ?? '');
    _secondary = TextEditingController(text: e?.secondaryKeys ?? '');
    _scope = e?.scope ?? widget.scope; _trigger = e?.trigger ?? 'always';
    _position = e?.position ?? 'after'; _category = e?.category ?? '';
    _enabled = e?.enabled ?? true; _selected = (e?.contacts ?? const <String>[]).toSet();
    _editorCategories = List<String>.from(widget.categories);
  }
  @override
  void dispose() { _title.dispose(); _content.dispose(); _keys.dispose(); _secondary.dispose(); super.dispose(); }

  void _save() {
    if (_title.text.trim().isEmpty || _content.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('标题和世界书内容都需要填写'))); return;
    }
    if (_scope == 'contact' && _selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('局部世界书至少选择一个联系人'))); return;
    }
    final old = widget.entry;
    Navigator.pop(context, WorldbookEntry(
      id: old?.id ?? 'world_${DateTime.now().microsecondsSinceEpoch}',
      title: _title.text.trim(), content: _content.text.trim(), keys: _keys.text.trim(),
      secondaryKeys: _secondary.text.trim(), scope: _scope, trigger: _trigger,
      position: _position, enabled: _enabled, contacts: _scope == 'contact' ? _selected.toList() : const [],
      category: _category, bookName: old?.bookName ?? '', raw: old?.raw ?? const {},
    ));
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Padding(padding: EdgeInsets.only(top: 28, bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
        decoration: const BoxDecoration(color: Color(0xFFFAFAFA), borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 12), child: Row(children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消', style: TextStyle(color: _muted))),
            Expanded(child: Center(child: Text(e == null ? '新建世界书' : '编辑世界书', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)))),
            TextButton(onPressed: _save, child: const Text('保存', style: TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          ])),
          const Divider(height: 1, color: _line),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 28), children: [
            _EditorCard(children: [
              const _EditorLabel('标题'), TextField(controller: _title, decoration: const InputDecoration(hintText: '给这本世界书起个名字')),
              const Divider(height: 24, color: _line), const _EditorLabel('世界书内容'),
              TextField(controller: _content, minLines: 7, maxLines: 15, decoration: const InputDecoration(hintText: '写下世界背景、人物关系或故事规则……')),
            ]),
            const _EditorHeading('注入设置'),
            _EditorCard(children: [
              const _EditorLabel('注入范围'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'global', label: Text('全局')), ButtonSegment(value: 'contact', label: Text('局部'))],
                selected: {_scope}, onSelectionChanged: (v) async {
                  final nextScope = v.first;
                  final cats = await WorldbookStore.loadCategories(nextScope);
                  if (mounted) setState(() { _scope = nextScope; _category = ''; _editorCategories = cats; });
                }, showSelectedIcon: false),
              const Divider(height: 24, color: _line), const _EditorLabel('分类'),
              DropdownButtonFormField<String>(
                value: _editorCategories.contains(_category) ? _category : '',
                decoration: const InputDecoration(isDense: true),
                items: [const DropdownMenuItem(value: '', child: Text('未分类')), ..._editorCategories.map((n) => DropdownMenuItem(value: n, child: Text(n)))],
                onChanged: (v) => setState(() => _category = v ?? ''),
              ),
              if (_scope == 'contact') ...[
                const Divider(height: 24, color: _line), const _EditorLabel('选择联系人'),
                if (widget.contacts.isEmpty) const Text('请先添加联系人', style: TextStyle(fontSize: 12, color: _muted)),
                for (final c in widget.contacts) CheckboxListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  title: Text(c.name, style: const TextStyle(fontSize: 13, color: _ink)),
                  value: _selected.contains(c.id),
                  onChanged: (v) => setState(() { if (v == true) { _selected.add(c.id); } else { _selected.remove(c.id); } }),
                ),
              ],
              const Divider(height: 24, color: _line), const _EditorLabel('触发方式'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'always', label: Text('常驻注入')), ButtonSegment(value: 'keyword', label: Text('关键词触发'))],
                selected: {_trigger}, onSelectionChanged: (v) => setState(() => _trigger = v.first), showSelectedIcon: false),
              if (_trigger == 'keyword') ...[
                const SizedBox(height: 12), const _EditorLabel('触发关键词'),
                TextField(controller: _keys, decoration: const InputDecoration(hintText: '多个关键词用逗号分隔')),
                const SizedBox(height: 10), const _EditorLabel('次级关键词（可选）'),
                TextField(controller: _secondary, decoration: const InputDecoration(hintText: '设置后需同时命中次级关键词')),
              ],
              const Divider(height: 24, color: _line), const _EditorLabel('注入位置'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'before', label: Text('角色设定之前')), ButtonSegment(value: 'after', label: Text('角色设定之后'))],
                selected: {_position}, onSelectionChanged: (v) => setState(() => _position = v.first), showSelectedIcon: false),
              const Divider(height: 24, color: _line),
              SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, title: const Text('启用这本世界书', style: TextStyle(fontSize: 13, color: _ink)),
                value: _enabled, onChanged: (v) => setState(() => _enabled = v), activeColor: _ink),
            ]),
          ])),
        ]),
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: _line)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
}
class _EditorLabel extends StatelessWidget {
  const _EditorLabel(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 8),
    child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)));
}
class _EditorHeading extends StatelessWidget {
  const _EditorHeading(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(3, 19, 3, 9),
    child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _muted)));
}
class _Folder extends StatelessWidget {
  const _Folder({required this.name, required this.count, required this.onTap, required this.onLongPress});
  final String name; final int count; final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(
    color: Colors.white, borderRadius: BorderRadius.circular(20),
    child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: BorderRadius.circular(20),
      child: Container(constraints: const BoxConstraints(minHeight: 82), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .045), blurRadius: 20, offset: const Offset(0, 5))]),
        child: Row(children: [
          Container(width: 51, height: 48, decoration: BoxDecoration(color: const Color(0xFFE8EEF5), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.folder_open_rounded, size: 27, color: Color(0xFF53677E))),
          const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 5), Text('$count 本世界书', style: const TextStyle(fontSize: 11, color: _muted)),
          ])),
          const Icon(Icons.chevron_right_rounded, size: 24, color: Color(0xFFA4A8AE)),
        ]),
      ),
    ),
  ));
}
class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap, required this.onToggle, required this.onLongPress});
  final WorldbookEntry entry; final VoidCallback onTap, onLongPress; final ValueChanged<bool> onToggle;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 11), child: Material(
    color: Colors.white, borderRadius: BorderRadius.circular(20),
    child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: BorderRadius.circular(20),
      child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 10, 13), child: Row(children: [
        Container(width: 45, height: 53, decoration: const BoxDecoration(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(12)),
          gradient: LinearGradient(colors: [Color(0xFFE5EDF5), Color(0xFFB8CADD)])),
          child: const Icon(Icons.menu_book_rounded, color: Color(0xFF50647B), size: 23)),
        const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry.title.isEmpty ? '未命名世界书' : entry.title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 5),
          Text('${entry.scope == 'contact' ? '局部' : '全局'} · ${entry.trigger == 'keyword' ? '关键词触发' : '常驻注入'} · ${entry.enabled ? '已启用' : '已停用'}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
          if (entry.content.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5),
            child: Text(entry.content, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF737A83), height: 1.45))),
        ])),
        const SizedBox(width: 5), Switch.adaptive(value: entry.enabled, onChanged: onToggle, activeColor: _ink),
      ])),
    ),
  ));
}
class _ScopeButton extends StatelessWidget {
  const _ScopeButton({required this.label, required this.selected, required this.onTap});
  final String label; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: selected ? _soft : Colors.transparent, borderRadius: BorderRadius.circular(28),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(28),
      child: Center(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? _ink : _muted)))));
}
class _ActionSheet extends StatelessWidget {
  const _ActionSheet({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(margin: const EdgeInsets.all(8), padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .97), borderRadius: BorderRadius.circular(20)),
    child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: children)));
}
class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap});
  final IconData icon; final String label; final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(onTap: () { Navigator.pop(context); onTap?.call(); },
    leading: Icon(icon, color: _ink), title: Text(label, style: const TextStyle(fontSize: 14, color: _ink)));
}
, caseSensitive: false), '').trim();\n      await WorldbookStore.importJson(utf8.decode(bytes), fallbackBookName: fallbackName);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('世界书导入成功')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Future<void> _export() async {
    try {
      final raw = await WorldbookStore.exportJson();
      await FilePicker.platform.saveFile(
        dialogTitle: '导出世界书', fileName: 'xiaowo_worldbook.json',
        bytes: Uint8List.fromList(utf8.encode(raw)),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  void _menu() => showModalBottomSheet<void>(
    context: context, backgroundColor: Colors.transparent,
    builder: (context) => _ActionSheet(children: [
      _Action(icon: Icons.add_box_outlined, label: '新增世界书', onTap: () => _edit()),
      _Action(icon: Icons.create_new_folder_outlined, label: '新建分类', onTap: _categoryDialog),
      _Action(icon: Icons.file_upload_outlined, label: '导入世界书 JSON', onTap: _import),
      _Action(icon: Icons.file_download_outlined, label: '导出世界书', onTap: _export),
      if (_category.isNotEmpty) _Action(icon: Icons.more_horiz_rounded, label: '管理当前分类', onTap: _categoryDialog),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final prefs = ChatPreferenceStore.value.value;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      drawer: const AppSideDrawer(active: 'worldbook'),
      body: SafeArea(child: Stack(children: [
        Column(children: [
          SizedBox(height: 80, child: Padding(padding: const EdgeInsets.fromLTRB(24, 8, 20, 5), child: Row(children: [
            const Expanded(child: Center(child: Text('世界书', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)))),
            IconButton(onPressed: _menu, icon: const Icon(Icons.more_horiz_rounded, size: 25, color: _ink)),
          ]))),
          if (_searching) Container(
            margin: const EdgeInsets.fromLTRB(22, 0, 22, 8), padding: const EdgeInsets.symmetric(horizontal: 12), height: 45,
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(15)),
            child: Row(children: [
              const Icon(Icons.search_rounded, color: _muted, size: 19), const SizedBox(width: 8),
              Expanded(child: TextField(controller: _search, autofocus: true, decoration: const InputDecoration(hintText: '搜索已加入的世界书', border: InputBorder.none, isDense: true))),
              IconButton(onPressed: () { _search.clear(); setState(() => _searching = false); }, icon: const Icon(Icons.close_rounded, size: 18, color: _muted)),
            ]),
          ),
          Expanded(child: _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) :
            ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 130), children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('YOUR LIBRARY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2.2, color: _muted)),
                  SizedBox(height: 8), Text('设定资料库', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
                  SizedBox(height: 5), Text('世界观、人物关系、地点与故事规则', style: TextStyle(fontSize: 11, color: _muted)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  const Text('聊天注入', style: TextStyle(fontSize: 10, color: _muted)),
                  Switch.adaptive(value: prefs.worldbookEnabled, onChanged: (v) => _toggleLibrary(v), activeColor: _ink),
                ]),
              ]),
              const SizedBox(height: 22),
              if (_query.isEmpty && _category.isEmpty) ...[
                for (final name in _categories)
                  _Folder(name: name, count: _scoped.where((e) => e.category == name && e.bookName.isEmpty).length,
                    onTap: () => setState(() => _category = name),
                    onLongPress: () { setState(() => _category = name); _categoryDialog(); }),
                if (_scoped.any((e) => e.category.isEmpty && e.bookName.isEmpty)) ...[
                  const Padding(padding: EdgeInsets.fromLTRB(2, 15, 0, 8), child: Text('未分类', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted))),
                  for (final e in _scoped.where((e) => e.category.isEmpty && e.bookName.isEmpty)) _EntryTile(entry: e, onTap: () => _edit(e), onToggle: (v) => _save(e.copyWith(enabled: v)), onLongPress: () => _delete(e)),
                ],
              ] else ...[
                if (_bookName.isNotEmpty || _category.isNotEmpty) Row(children: [
                  TextButton.icon(onPressed: () => setState(() { _category = ''; _bookName = ''; }), icon: const Icon(Icons.chevron_left_rounded), label: const Text('全部')),
                  Expanded(child: Text(_bookName.isNotEmpty ? _bookName : _category, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink))),
                  if (_category.isNotEmpty) IconButton(onPressed: _categoryDialog, icon: const Icon(Icons.more_horiz_rounded, color: _muted)),
                ]),
                for (final e in _visible) _EntryTile(entry: e, onTap: () => _edit(e), onToggle: (v) => _save(e.copyWith(enabled: v)), onLongPress: () => _delete(e)),
                if (_visible.isEmpty) const Padding(padding: EdgeInsets.only(top: 42), child: Text('这里还没有匹配的世界书', style: TextStyle(fontSize: 13, color: _muted))),
              ],
              if (_query.isEmpty && _category.isEmpty && _bookName.isEmpty && _scoped.isEmpty && _categories.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 42), child: Text('这里还没有世界书，点击右上角 ··· 导入、新增或新建分类。', style: TextStyle(fontSize: 13, color: _muted))),
            ])),
        ]),
        Positioned(left: 22, right: 22, bottom: 12, child: Row(children: [
          Expanded(child: Container(height: 62, padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .93), borderRadius: BorderRadius.circular(34),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .09), blurRadius: 28, offset: const Offset(0, 6))]),
            child: Row(children: [
              Expanded(child: _ScopeButton(label: '全局世界书', selected: _scope == 'global', onTap: () => _setScope('global'))),
              Expanded(child: _ScopeButton(label: '局部世界书', selected: _scope == 'contact', onTap: () => _setScope('contact'))),
            ]),
          )),
          const SizedBox(width: 12),
          Material(color: Colors.white, shape: const CircleBorder(), elevation: 3,
            child: IconButton(onPressed: () { setState(() => _searching = !_searching); if (!_searching) _search.clear(); },
              icon: const Icon(Icons.search_rounded, size: 24, color: _ink))),
        ])),
      ])),
    );
  }
}

class WorldbookEditorSheet extends StatefulWidget {
  const WorldbookEditorSheet({super.key, this.entry, required this.scope, required this.categories, required this.contacts});
  final WorldbookEntry? entry; final String scope; final List<String> categories; final List<ContactRecord> contacts;
  @override
  State<WorldbookEditorSheet> createState() => _WorldbookEditorSheetState();
}
class _WorldbookEditorSheetState extends State<WorldbookEditorSheet> {
  late final TextEditingController _title, _content, _keys, _secondary;
  late String _scope, _trigger, _position, _category;
  late bool _enabled;
  late Set<String> _selected;
  late List<String> _editorCategories;
  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _title = TextEditingController(text: e?.title ?? '');
    _content = TextEditingController(text: e?.content ?? '');
    _keys = TextEditingController(text: e?.keys ?? '');
    _secondary = TextEditingController(text: e?.secondaryKeys ?? '');
    _scope = e?.scope ?? widget.scope; _trigger = e?.trigger ?? 'always';
    _position = e?.position ?? 'after'; _category = e?.category ?? '';
    _enabled = e?.enabled ?? true; _selected = (e?.contacts ?? const <String>[]).toSet();
    _editorCategories = List<String>.from(widget.categories);
  }
  @override
  void dispose() { _title.dispose(); _content.dispose(); _keys.dispose(); _secondary.dispose(); super.dispose(); }

  void _save() {
    if (_title.text.trim().isEmpty || _content.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('标题和世界书内容都需要填写'))); return;
    }
    if (_scope == 'contact' && _selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('局部世界书至少选择一个联系人'))); return;
    }
    final old = widget.entry;
    Navigator.pop(context, WorldbookEntry(
      id: old?.id ?? 'world_${DateTime.now().microsecondsSinceEpoch}',
      title: _title.text.trim(), content: _content.text.trim(), keys: _keys.text.trim(),
      secondaryKeys: _secondary.text.trim(), scope: _scope, trigger: _trigger,
      position: _position, enabled: _enabled, contacts: _scope == 'contact' ? _selected.toList() : const [],
      category: _category, raw: old?.raw ?? const {},
    ));
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Padding(padding: EdgeInsets.only(top: 28, bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
        decoration: const BoxDecoration(color: Color(0xFFFAFAFA), borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 12), child: Row(children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消', style: TextStyle(color: _muted))),
            Expanded(child: Center(child: Text(e == null ? '新建世界书' : '编辑世界书', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)))),
            TextButton(onPressed: _save, child: const Text('保存', style: TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          ])),
          const Divider(height: 1, color: _line),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 28), children: [
            _EditorCard(children: [
              const _EditorLabel('标题'), TextField(controller: _title, decoration: const InputDecoration(hintText: '给这本世界书起个名字')),
              const Divider(height: 24, color: _line), const _EditorLabel('世界书内容'),
              TextField(controller: _content, minLines: 7, maxLines: 15, decoration: const InputDecoration(hintText: '写下世界背景、人物关系或故事规则……')),
            ]),
            const _EditorHeading('注入设置'),
            _EditorCard(children: [
              const _EditorLabel('注入范围'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'global', label: Text('全局')), ButtonSegment(value: 'contact', label: Text('局部'))],
                selected: {_scope}, onSelectionChanged: (v) async {
                  final nextScope = v.first;
                  final cats = await WorldbookStore.loadCategories(nextScope);
                  if (mounted) setState(() { _scope = nextScope; _category = ''; _editorCategories = cats; });
                }, showSelectedIcon: false),
              const Divider(height: 24, color: _line), const _EditorLabel('分类'),
              DropdownButtonFormField<String>(
                value: _editorCategories.contains(_category) ? _category : '',
                decoration: const InputDecoration(isDense: true),
                items: [const DropdownMenuItem(value: '', child: Text('未分类')), ..._editorCategories.map((n) => DropdownMenuItem(value: n, child: Text(n)))],
                onChanged: (v) => setState(() => _category = v ?? ''),
              ),
              if (_scope == 'contact') ...[
                const Divider(height: 24, color: _line), const _EditorLabel('选择联系人'),
                if (widget.contacts.isEmpty) const Text('请先添加联系人', style: TextStyle(fontSize: 12, color: _muted)),
                for (final c in widget.contacts) CheckboxListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  title: Text(c.name, style: const TextStyle(fontSize: 13, color: _ink)),
                  value: _selected.contains(c.id),
                  onChanged: (v) => setState(() { if (v == true) { _selected.add(c.id); } else { _selected.remove(c.id); } }),
                ),
              ],
              const Divider(height: 24, color: _line), const _EditorLabel('触发方式'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'always', label: Text('常驻注入')), ButtonSegment(value: 'keyword', label: Text('关键词触发'))],
                selected: {_trigger}, onSelectionChanged: (v) => setState(() => _trigger = v.first), showSelectedIcon: false),
              if (_trigger == 'keyword') ...[
                const SizedBox(height: 12), const _EditorLabel('触发关键词'),
                TextField(controller: _keys, decoration: const InputDecoration(hintText: '多个关键词用逗号分隔')),
                const SizedBox(height: 10), const _EditorLabel('次级关键词（可选）'),
                TextField(controller: _secondary, decoration: const InputDecoration(hintText: '设置后需同时命中次级关键词')),
              ],
              const Divider(height: 24, color: _line), const _EditorLabel('注入位置'),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'before', label: Text('角色设定之前')), ButtonSegment(value: 'after', label: Text('角色设定之后'))],
                selected: {_position}, onSelectionChanged: (v) => setState(() => _position = v.first), showSelectedIcon: false),
              const Divider(height: 24, color: _line),
              SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, title: const Text('启用这本世界书', style: TextStyle(fontSize: 13, color: _ink)),
                value: _enabled, onChanged: (v) => setState(() => _enabled = v), activeColor: _ink),
            ]),
          ])),
        ]),
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: _line)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
}
class _EditorLabel extends StatelessWidget {
  const _EditorLabel(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 8),
    child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)));
}
class _EditorHeading extends StatelessWidget {
  const _EditorHeading(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(3, 19, 3, 9),
    child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _muted)));
}
class _Folder extends StatelessWidget {
  const _Folder({required this.name, required this.count, required this.onTap, required this.onLongPress});
  final String name; final int count; final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(
    color: Colors.white, borderRadius: BorderRadius.circular(20),
    child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: BorderRadius.circular(20),
      child: Container(constraints: const BoxConstraints(minHeight: 82), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .045), blurRadius: 20, offset: const Offset(0, 5))]),
        child: Row(children: [
          Container(width: 51, height: 48, decoration: BoxDecoration(color: const Color(0xFFE8EEF5), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.folder_open_rounded, size: 27, color: Color(0xFF53677E))),
          const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 5), Text('$count 本世界书', style: const TextStyle(fontSize: 11, color: _muted)),
          ])),
          const Icon(Icons.chevron_right_rounded, size: 24, color: Color(0xFFA4A8AE)),
        ]),
      ),
    ),
  ));
}
class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap, required this.onToggle, required this.onLongPress});
  final WorldbookEntry entry; final VoidCallback onTap, onLongPress; final ValueChanged<bool> onToggle;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 11), child: Material(
    color: Colors.white, borderRadius: BorderRadius.circular(20),
    child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: BorderRadius.circular(20),
      child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 10, 13), child: Row(children: [
        Container(width: 45, height: 53, decoration: const BoxDecoration(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(12)),
          gradient: LinearGradient(colors: [Color(0xFFE5EDF5), Color(0xFFB8CADD)])),
          child: const Icon(Icons.menu_book_rounded, color: Color(0xFF50647B), size: 23)),
        const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry.title.isEmpty ? '未命名世界书' : entry.title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 5),
          Text('${entry.scope == 'contact' ? '局部' : '全局'} · ${entry.trigger == 'keyword' ? '关键词触发' : '常驻注入'} · ${entry.enabled ? '已启用' : '已停用'}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
          if (entry.content.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5),
            child: Text(entry.content, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF737A83), height: 1.45))),
        ])),
        const SizedBox(width: 5), Switch.adaptive(value: entry.enabled, onChanged: onToggle, activeColor: _ink),
      ])),
    ),
  ));
}
class _ScopeButton extends StatelessWidget {
  const _ScopeButton({required this.label, required this.selected, required this.onTap});
  final String label; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: selected ? _soft : Colors.transparent, borderRadius: BorderRadius.circular(28),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(28),
      child: Center(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? _ink : _muted)))));
}
class _ActionSheet extends StatelessWidget {
  const _ActionSheet({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(margin: const EdgeInsets.all(8), padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .97), borderRadius: BorderRadius.circular(20)),
    child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: children)));
}
class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap});
  final IconData icon; final String label; final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(onTap: () { Navigator.pop(context); onTap?.call(); },
    leading: Icon(icon, color: _ink), title: Text(label, style: const TextStyle(fontSize: 14, color: _ink)));
}
