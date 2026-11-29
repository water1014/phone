import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'contact_store.dart';

const _ink = Color(0xFF17191D);
const _muted = Color(0xFF858B94);
const _line = Color(0xFFE5E5EA);
const _page = Color(0xFFF2F2F7);

class PersonaSettingsPage extends StatefulWidget {
  const PersonaSettingsPage({super.key});

  @override
  State<PersonaSettingsPage> createState() => _PersonaSettingsPageState();
}

class _PersonaSettingsPageState extends State<PersonaSettingsPage> {
  List<ContactRecord> _contacts = [];
  String _selectedId = '';
  bool _loading = true;
  bool _saving = false;
  late final TextEditingController _bio;
  late final TextEditingController _persona;
  late final TextEditingController _appearance;
  late final TextEditingController _imagePrompt;
  late final TextEditingController _negativePrompt;

  @override
  void initState() {
    super.initState();
    _bio = TextEditingController();
    _persona = TextEditingController();
    _appearance = TextEditingController();
    _imagePrompt = TextEditingController();
    _negativePrompt = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _bio.dispose();
    _persona.dispose();
    _appearance.dispose();
    _imagePrompt.dispose();
    _negativePrompt.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final contacts = await ContactStore.load();
    final activeId = await ContactStore.activeId();
    if (!mounted) return;
    final selected = contacts.any((item) => item.id == _selectedId)
        ? _selectedId
        : activeId;
    setState(() {
      _contacts = contacts;
      _selectedId = selected.isNotEmpty ? selected : (contacts.isEmpty ? '' : contacts.first.id);
      _loading = false;
    });
    _syncControllers();
  }

  ContactRecord? get _selected {
    for (final item in _contacts) {
      if (item.id == _selectedId) return item;
    }
    return null;
  }

  void _syncControllers() {
    final item = _selected;
    _bio.text = item?.bio ?? '';
    _persona.text = item?.prompt ?? '';
    _appearance.text = item?.appearancePrompt ?? '';
    _imagePrompt.text = item?.imagePrompt ?? '';
    _negativePrompt.text = item?.negativeImagePrompt ?? '';
  }

  Future<void> _select(String? id) async {
    if (id == null || id == _selectedId) return;
    await _save(showNotice: false);
    if (!mounted) return;
    setState(() => _selectedId = id);
    _syncControllers();
  }

  Future<void> _save({bool showNotice = true}) async {
    final selected = _selected;
    if (selected == null || _saving) return;
    setState(() => _saving = true);
    final updated = selected.copyWith(
      bio: _bio.text.trim(),
      prompt: _persona.text.trim(),
      appearancePrompt: _appearance.text.trim(),
      imagePrompt: _imagePrompt.text.trim(),
      negativeImagePrompt: _negativePrompt.text.trim(),
    );
    await ContactStore.upsert(updated);
    if (!mounted) return;
    setState(() {
      _contacts = _contacts.map((item) => item.id == updated.id ? updated : item).toList();
      _saving = false;
    });
    if (showNotice) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('角色设定已保存')));
    }
  }

  Widget _section(String title, String subtitle, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(15, 14, 15, 13),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFF0F0F2)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(fontSize: 11, height: 1.45, color: _muted)),
      const SizedBox(height: 13),
      ...children,
    ]),
  );

  Widget _editor(String label, TextEditingController controller, String hint,
      {int minLines = 3, int maxLines = 7}) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink)),
      const SizedBox(height: 7),
      TextField(
        controller: controller,
        minLines: minLines,
        maxLines: maxLines,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFB2B5BB)),
          filled: true,
          fillColor: const Color(0xFFF7F7F9),
          contentPadding: const EdgeInsets.all(12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFF0F0F2))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFB7BAC0))),
        ),
        style: const TextStyle(fontSize: 13, height: 1.55, color: _ink),
      ),
    ]),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _page,
    appBar: AppBar(
      backgroundColor: _page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      title: const Text('角色设定', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
      actions: [
        TextButton(
          onPressed: _loading || _saving || _selected == null ? null : _save,
          child: Text(_saving ? '保存中' : '保存', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
        ),
        const SizedBox(width: 6),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : _contacts.isEmpty
            ? const Center(child: Text('请先添加一个联系人', style: TextStyle(fontSize: 13, color: _muted)))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('正在编辑', style: TextStyle(fontSize: 11, color: _muted)),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _selectedId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF7F7F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                        items: _contacts.map((item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.name, style: const TextStyle(fontSize: 13)),
                        )).toList(),
                        onChanged: _select,
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  _section('角色基础资料', '简介会作为角色背景的一部分提供给聊天模型。', [
                    _editor('角色简介', _bio, '身份、职业、生活背景等', minLines: 2, maxLines: 4),
                  ]),
                  _section('聊天人设提示词', '只影响聊天表达与角色行为，不会把生图标签混进对话。', [
                    _editor('人设 / System Prompt', _persona, '性格、价值观、经历、关系、说话习惯、行为边界……', minLines: 5, maxLines: 10),
                  ]),
                  _section('生图外貌设定', '为角色建立稳定的视觉档案，后续生图可读取这些内容。', [
                    _editor('固定外貌描述', _appearance, '例如：年龄感、发色、发型、眼睛、脸型、身高体态、标志性特征……', minLines: 3, maxLines: 7),
                    _editor('正向生图提示词', _imagePrompt, '建议写具体可视化特征，可使用英文标签或完整提示词……', minLines: 3, maxLines: 8),
                    _editor('反向生图提示词', _negativePrompt, '不希望出现的特征，例如错误发色、错误瞳色、畸形手指、低清晰度……', minLines: 2, maxLines: 5),
                  ]),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Text('提示：每个联系人都有独立设定。切换聊天对象不会覆盖其他角色的设定。', style: TextStyle(fontSize: 11, height: 1.5, color: _muted)),
                  ),
                ],
              ),
  );
}
