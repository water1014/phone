import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/widgets/app_side_drawer.dart';
import '../chat/chat_preferences.dart';
import 'contact_store.dart';

const _ink = Color(0xFF17191D);
const _muted = Color(0xFF858B94);
const _line = Color(0xFFE9EBEE);
const _soft = Color(0xFFF4F5F6);
const _blue = Color(0xFF3478F6);

class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});
  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  final _search = TextEditingController();
  final _listScroll = ScrollController();
  final Map<String, GlobalKey> _groupKeys = {};
  List<ContactRecord> _contacts = [];
  String _activeId = '';
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() => setState(() => _query = _search.text));
  }

  @override
  void dispose() { _search.dispose(); _listScroll.dispose(); super.dispose(); }

  Future<void> _load() async {
    await ChatPreferenceStore.load();
    final contacts = await ContactStore.load();
    final active = await ContactStore.activeId();
    if (!mounted) return;
    setState(() { _contacts = contacts; _activeId = active; _loading = false; });
  }

  String _indexLabel(String value) {
    final text = value.trim();
    if (text.isEmpty) return '#';
    final first = text.characters.first.toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(first) ? first : '#';
  }

  Map<String, List<ContactRecord>> _grouped() {
    final query = _query.trim().toLowerCase();
    final visible = _contacts.where((item) => query.isEmpty ||
      [item.name, item.handle, item.bio, item.group].any((value) => value.toLowerCase().contains(query))).toList()
      ..sort((a, b) {
        final group = a.group.compareTo(b.group);
        return group != 0 ? group : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final result = <String, List<ContactRecord>>{};
    for (final contact in visible) {
      final label = contact.kind == 'npc' ? 'NPC' :
        contact.group.trim().isNotEmpty ? contact.group.trim() : _indexLabel(contact.name);
      (result[label] ??= []).add(contact);
    }
    return result;
  }

  Future<void> _add(String kind) async {
    final record = await showModalBottomSheet<ContactRecord>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => ContactEditorSheet(kind: kind),
    );
    if (record == null) return;
    await ContactStore.upsert(record);
    await _load();
  }

  Future<void> _edit(ContactRecord record) async {
    final updated = await showModalBottomSheet<ContactRecord>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => ContactEditorSheet(contact: record),
    );
    if (updated == null) return;
    await ContactStore.upsert(updated);
    await _load();
  }

  Future<void> _select(ContactRecord record) async {
    await ContactStore.setActive(record.id);
    if (!mounted) return;
    setState(() => _activeId = record.id);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已将「${record.name}」设为当前聊天对象')));
    context.push('/chat');
  }

  Future<void> _delete(ContactRecord record) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除联系人'),
        content: Text('确定删除「${record.name}」吗？已保存的聊天记录不会在这里被主动删除。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (yes != true) return;
    await ContactStore.delete(record.id);
    await _load();
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null || bytes.length > 4 * 1024 * 1024) throw Exception('文件为空或超过 4 MB');
      await ContactStore.importJson(utf8.decode(bytes));
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('联系人资料已导入')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入失败：$error')));
    }
  }

  Future<void> _export() async {
    try {
      final data = {'app': 'xiaowo-contacts', 'version': 1, 'contacts': _contacts.map((item) => item.toJson()).toList()};
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
      await FilePicker.platform.saveFile(dialogTitle: '导出联系人资料', fileName: 'xiaowo_contacts.json', bytes: bytes);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$error')));
    }
  }

  void _actionSheet(List<Widget> children) {
    showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent,
      builder: (context) => _ActionSheet(children: children),
    );
  }

  void _showMore() => _actionSheet([
    _ActionItem(icon: Icons.file_upload_outlined, title: '导入联系人 / 人设包', onTap: _import),
    _ActionItem(icon: Icons.file_download_outlined, title: '导出联系人', onTap: _export),
  ]);

  void _detail(ContactRecord contact) {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (context) => _ContactDetailSheet(
        contact: contact, active: contact.id == _activeId,
        onChat: () => _select(contact), onEdit: () => _edit(contact), onDelete: () => _delete(contact),
      ),
    );
  }

  void _showAddMenu() => _actionSheet([
    _ActionItem(icon: Icons.person_add_alt_1_rounded, title: '添加联系人', onTap: () => _add('contact')),
    _ActionItem(icon: Icons.face_retouching_natural_rounded, title: '新增 NPC', onTap: () => _add('npc')),
    _ActionItem(icon: Icons.file_upload_outlined, title: '导入人设包', onTap: _import),
  ]);

  void _contactActions(ContactRecord contact) => _actionSheet([
    _ActionItem(icon: Icons.chat_bubble_outline_rounded, title: '设为当前聊天对象', onTap: () => _select(contact)),
    _ActionItem(icon: Icons.edit_outlined, title: '编辑资料', onTap: () => _edit(contact)),
    _ActionItem(icon: Icons.delete_outline_rounded, title: '删除联系人', destructive: true, onTap: () => _delete(contact)),
  ]);

  @override
  Widget build(BuildContext context) {
    final groups = _grouped();
    final prefs = ChatPreferenceStore.value.value;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      drawer: const AppSideDrawer(active: 'contacts'),
      body: SafeArea(
        child: Stack(children: [
          Column(children: [
            SizedBox(height: 58, child: Stack(alignment: Alignment.center, children: [
              const Text('联系人', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink, letterSpacing: .4)),
              Positioned(left: 10, child: IconButton(tooltip: '返回', onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left_rounded, size: 28, color: _ink))),
              Positioned(right: 12, child: IconButton(tooltip: '更多', onPressed: _showMore, icon: const Icon(Icons.more_horiz_rounded, color: _ink))),
            ])),
            Expanded(child: _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) :
              ListView(controller: _listScroll, padding: const EdgeInsets.fromLTRB(12, 6, 25, 112), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _actionSheet([
                      _ActionItem(icon: Icons.person_outline_rounded, title: '我的名片', subtitle: prefs.myName),
                      _ActionItem(icon: Icons.tune_rounded, title: '编辑个人资料', onTap: () => context.push('/chat/settings')),
                    ]),
                    child: Row(children: [
                      _Avatar(path: prefs.myAvatarPath ?? '', name: prefs.myName, size: 46),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(prefs.myName.trim().isEmpty ? '我' : prefs.myName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
                        const SizedBox(height: 3),
                        const Text('我的名片', style: TextStyle(fontSize: 12, color: _muted)),
                      ])),
                      const Icon(Icons.chevron_right_rounded, color: Color(0xFFB5BAC1)),
                    ]),
                  ),
                ),
                const Padding(padding: EdgeInsets.fromLTRB(18, 10, 18, 8), child: Text('联系人', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted))),
                for (final entry in groups.entries) ...[
                  Padding(key: _groupKeys.putIfAbsent(entry.key, () => GlobalKey()), padding: const EdgeInsets.fromLTRB(8, 19, 8, 7), child: Text(entry.key, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _muted))),
                  for (final contact in entry.value)
                    _ContactRow(contact: contact, active: contact.id == _activeId, onTap: () => _detail(contact), onLongPress: () => _contactActions(contact)),
                ],
                if (groups.isEmpty)
                  const Padding(padding: EdgeInsets.only(top: 70), child: Center(child: Text('还没有联系人，点击右下角 + 添加', style: TextStyle(fontSize: 13, color: _muted)))),
              ])),
          ]),
          if (!_loading && _query.isEmpty && groups.length > 1)
            Positioned(
              right: 2, top: 88, bottom: 132, width: 18,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final label in groups.keys.take(18))
                  Expanded(child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final target = _groupKeys[label]?.currentContext;
                      if (target != null) {
                        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 220), alignment: .05);
                      }
                    },
                    child: Center(child: Text(label.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: _blue))),
                  )),
              ]),
            ),
          Positioned(left: 25, right: 24, bottom: 13, child: Row(children: [
            Expanded(child: Container(
              height: 49, padding: const EdgeInsets.symmetric(horizontal: 15),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .88), borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.white),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .10), blurRadius: 22, offset: const Offset(0, 5))]),
              child: Row(children: [
                const Icon(Icons.search_rounded, size: 20, color: _muted), const SizedBox(width: 9),
                Expanded(child: TextField(controller: _search, decoration: const InputDecoration(hintText: '搜索', border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero), style: const TextStyle(fontSize: 14, color: _ink))),
              ]),
            )),
            const SizedBox(width: 12),
            Material(color: Colors.white.withValues(alpha: .9), shape: const CircleBorder(), elevation: 3,
              child: IconButton(tooltip: '添加联系人', onPressed: _showAddMenu, icon: const Icon(Icons.add_rounded, color: _ink, size: 25))),
          ])),
        ]),
      ),
    );
  }
}

class ContactEditorSheet extends StatefulWidget {
  const ContactEditorSheet({super.key, this.contact, this.kind = 'contact'});
  final ContactRecord? contact;
  final String kind;
  @override
  State<ContactEditorSheet> createState() => _ContactEditorSheetState();
}

class _ContactEditorSheetState extends State<ContactEditorSheet> {
  late final TextEditingController _name, _handle, _bio, _prompt, _appearance, _imagePrompt, _negativePrompt, _greeting, _group;
  late String _avatar, _kind;

  @override
  void initState() {
    super.initState();
    final c = widget.contact;
    _name = TextEditingController(text: c?.name ?? '');
    _handle = TextEditingController(text: c?.handle ?? '');
    _bio = TextEditingController(text: c?.bio ?? '');
    _prompt = TextEditingController(text: c?.prompt ?? '');
    _appearance = TextEditingController(text: c?.appearancePrompt ?? '');
    _imagePrompt = TextEditingController(text: c?.imagePrompt ?? '');
    _negativePrompt = TextEditingController(text: c?.negativeImagePrompt ?? '');
    _greeting = TextEditingController(text: c?.greeting ?? '');
    _group = TextEditingController(text: c?.group ?? '');
    _avatar = c?.avatarPath ?? '';
    _kind = c?.kind ?? widget.kind;
  }

  @override
  void dispose() {
    _name.dispose(); _handle.dispose(); _bio.dispose(); _prompt.dispose(); _appearance.dispose(); _imagePrompt.dispose(); _negativePrompt.dispose(); _greeting.dispose(); _group.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1200);
    if (picked == null) return;
    final path = await ContactStore.storeAvatar(File(picked.path));
    if (mounted) setState(() => _avatar = path);
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('先填写联系人名字')));
      return;
    }
    final old = widget.contact;
    Navigator.of(context).pop(ContactRecord(
      id: old?.id ?? 'contact_${DateTime.now().microsecondsSinceEpoch}',
      name: _name.text.trim(), handle: _handle.text.trim(), bio: _bio.text.trim(),
      prompt: _prompt.text.trim(), appearancePrompt: _appearance.text.trim(),
      imagePrompt: _imagePrompt.text.trim(), negativeImagePrompt: _negativePrompt.text.trim(),
      greeting: _greeting.text.trim(), avatarPath: _avatar,
      group: _group.text.trim(), kind: _kind,
      boundContactId: old?.boundContactId ?? '', faceReferencePath: old?.faceReferencePath ?? '',
      createdAt: old?.createdAt ?? DateTime.now(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final editing = widget.contact != null;
    return Padding(
      padding: EdgeInsets.only(top: 35, bottom: bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 15, 18, 12), child: Row(children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消', style: TextStyle(color: _muted))),
            Expanded(child: Center(child: Text(editing ? '编辑联系人' : '添加联系人', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)))),
            TextButton(onPressed: _save, child: const Text('保存', style: TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          ])),
          const Divider(height: 1, color: _line),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 28), children: [
            Center(child: Column(children: [
              InkWell(onTap: _pickAvatar, borderRadius: BorderRadius.circular(36), child: Stack(children: [
                _Avatar(path: _avatar, name: _name.text, size: 76),
                Positioned(right: 0, bottom: 0, child: Container(width: 25, height: 25,
                  decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white, width: 2)),
                  child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white))),
              ])),
              const SizedBox(height: 8), const Text('点击头像更换', style: TextStyle(fontSize: 11, color: _muted)),
            ])),
            const SizedBox(height: 20),
            if (!editing) _FieldLabel('类型', child: SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'contact', label: Text('联系人')), ButtonSegment(value: 'npc', label: Text('NPC'))],
              selected: {_kind}, onSelectionChanged: (value) => setState(() => _kind = value.first), showSelectedIcon: false,
            )),
            _FieldLabel('名字', child: TextField(controller: _name, decoration: const InputDecoration(hintText: '输入名字'))),
            _FieldLabel('账号（@）', child: TextField(controller: _handle, decoration: const InputDecoration(hintText: '选填'))),
            _FieldLabel(_kind == 'npc' ? '身份简介' : '简介', child: TextField(controller: _bio, maxLines: 2, decoration: const InputDecoration(hintText: '一句话介绍这个人'))),
            _FieldLabel('分组', child: TextField(controller: _group, decoration: const InputDecoration(hintText: '例如：朋友、家人、同事'))),
            _FieldLabel('开场白', child: TextField(controller: _greeting, maxLines: 3, decoration: const InputDecoration(hintText: '初次聊天时的开场内容'))),
            _FieldLabel(_kind == 'npc' ? '聊天人设提示词' : '聊天人设提示词', child: TextField(controller: _prompt, minLines: 4, maxLines: 8, decoration: const InputDecoration(hintText: '性格、经历、关系、说话方式、行为边界……'))),
            const SizedBox(height: 5),
            Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF2F2F7), borderRadius: BorderRadius.circular(12)), child: const Text('下面是专门给图片生成使用的设定，不会混进聊天人设。', style: TextStyle(fontSize: 11, color: _muted, height: 1.5))),
            const SizedBox(height: 12),
            _FieldLabel('外貌描述', child: TextField(controller: _appearance, minLines: 3, maxLines: 6, decoration: const InputDecoration(hintText: '固定发色、发型、眼睛、脸型、身高体态、辨识特征……'))),
            _FieldLabel('生图正向提示词', child: TextField(controller: _imagePrompt, minLines: 3, maxLines: 7, decoration: const InputDecoration(hintText: '可写英文标签或完整提示词，用于生成角色形象……'))),
            _FieldLabel('生图反向提示词', child: TextField(controller: _negativePrompt, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: '不希望出现在图片里的内容，例如错误发色、畸形手指等'))),
            const SizedBox(height: 8),
            const Text('聊天人设只影响对话；外貌描述和生图提示词单独保存，供生图功能调用。', style: TextStyle(fontSize: 11, color: _muted, height: 1.5)),
          ])),
        ]),
      ),
    );
  }
}

class _ContactDetailSheet extends StatelessWidget {
  const _ContactDetailSheet({required this.contact, required this.active, required this.onChat, required this.onEdit, required this.onDelete});
  final ContactRecord contact; final bool active;
  final VoidCallback onChat, onEdit, onDelete;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(22, 18, 22, 24 + MediaQuery.viewInsetsOf(context).bottom),
    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 38, height: 4, decoration: BoxDecoration(color: const Color(0xFFD8DADF), borderRadius: BorderRadius.circular(4))),
      const SizedBox(height: 22), _Avatar(path: contact.avatarPath, name: contact.name, size: 82),
      const SizedBox(height: 12), Text(contact.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: _ink)),
      if (contact.handle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('@${contact.handle}', style: const TextStyle(fontSize: 12, color: _muted))),
      if (contact.bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 13), child: Text(contact.bio, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFF5F6670), height: 1.6))),
      const SizedBox(height: 20),
      if (contact.prompt.isNotEmpty) _DetailBlock(title: '聊天人设', value: contact.prompt),
      if (contact.appearancePrompt.isNotEmpty) _DetailBlock(title: '外貌描述', value: contact.appearancePrompt),
      if (contact.imagePrompt.isNotEmpty) _DetailBlock(title: '生图提示词', value: contact.imagePrompt),
      if (contact.greeting.isNotEmpty) _DetailBlock(title: '开场白', value: contact.greeting),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined), label: const Text('编辑资料'))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton.icon(onPressed: onChat, icon: const Icon(Icons.chat_bubble_outline_rounded), label: Text(active ? '进入聊天' : '开始聊天'))),
      ]),
      TextButton(onPressed: onDelete, child: const Text('删除联系人', style: TextStyle(color: Colors.red))),
    ])),
  );
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({required this.title, required this.value});
  final String title, value;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity, margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(13)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6), Text(value, style: const TextStyle(fontSize: 12, height: 1.6, color: _ink)),
    ]),
  );
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.active, required this.onTap, required this.onLongPress});
  final ContactRecord contact; final bool active; final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap, onLongPress: onLongPress,
    child: SizedBox(height: 61, child: Padding(padding: const EdgeInsets.fromLTRB(18, 0, 13, 0), child: Row(children: [
      _Avatar(path: contact.avatarPath, name: contact.name, size: 41), const SizedBox(width: 11),
      Expanded(child: Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: _ink))),
      if (contact.handle.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Text(contact.handle, style: const TextStyle(fontSize: 11, color: _muted))),
      if (active) const Icon(Icons.check_circle_rounded, size: 17, color: _blue) else const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFFB8BDC4)),
    ]))),
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.path, required this.name, this.size = 42});
  final String path, name; final double size;
  @override
  Widget build(BuildContext context) {
    ImageProvider? provider;
    try {
      if (path.startsWith('http://') || path.startsWith('https://')) {
        provider = NetworkImage(path);
      } else if (path.startsWith('data:image') && path.contains(',')) {
        provider = MemoryImage(base64Decode(path.substring(path.indexOf(',') + 1)));
      } else if (path.isNotEmpty && File(path).existsSync()) {
        provider = FileImage(File(path));
      }
    } catch (_) {}
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE3E7ED),
        image: provider == null ? null : DecorationImage(image: provider, fit: BoxFit.cover)),
      alignment: Alignment.center,
      child: provider != null ? null : Text(name.trim().isEmpty ? '?' : name.trim().characters.first,
        style: TextStyle(fontSize: size * .42, fontWeight: FontWeight.w600, color: const Color(0xFF59677A))),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label, {required this.child});
  final String label; final Widget child;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 7), child: Text(label, style: const TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600))),
      child,
    ],
  ));
}

class _ActionSheet extends StatelessWidget {
  const _ActionSheet({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(8), padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .97), borderRadius: BorderRadius.circular(20)),
    child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: children)),
  );
}

class _ActionItem extends StatelessWidget {
  const _ActionItem({required this.icon, required this.title, this.subtitle, this.onTap, this.destructive = false});
  final IconData icon; final String title; final String? subtitle; final VoidCallback? onTap; final bool destructive;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: () { Navigator.pop(context); onTap?.call(); },
    leading: Icon(icon, color: destructive ? Colors.red : _ink),
    title: Text(title, style: TextStyle(fontSize: 14, color: destructive ? Colors.red : _ink)),
    subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 11, color: _muted)),
  );
}
