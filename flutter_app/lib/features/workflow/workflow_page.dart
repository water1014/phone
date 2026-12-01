import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/widgets/app_side_drawer.dart';

class WorkflowPage extends StatefulWidget {
  const WorkflowPage({super.key});
  @override
  State<WorkflowPage> createState() => _WorkflowPageState();
}

class _WorkflowPageState extends State<WorkflowPage> {
  static const _key = 'xiaowo.workflows.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF888888);
  List<_Workflow> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final loaded = <_Workflow>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final workflow = _Workflow.fromJson(Map<String, dynamic>.from(item));
              if (workflow != null) loaded.add(workflow);
            }
          }
        }
      }
      if (!mounted) return;
      setState(() { _items = loaded; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('工作流读取失败：$error')));
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_items.map((item) => item.toJson()).toList()));
  }

  Future<void> _edit({_Workflow? workflow}) async {
    final result = await showModalBottomSheet<_Workflow>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WorkflowEditor(initial: workflow),
    );
    if (result == null || !mounted) return;
    setState(() {
      final index = _items.indexWhere((item) => item.id == result.id);
      if (index >= 0) {
        _items[index] = result;
      } else {
        _items.insert(0, result);
      }
    });
    await _persist();
  }

  Future<void> _delete(_Workflow workflow) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除工作流？'),
        content: Text('「${workflow.name}」将被删除。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (yes != true) return;
    setState(() => _items.removeWhere((item) => item.id == workflow.id));
    await _persist();
  }

  void _run(_Workflow workflow) {
    final steps = workflow.steps.asMap().entries.map((entry) => '${entry.key + 1}. ${entry.value}').join('\n');
    final prompt = [
      '请执行以下工作流任务。',
      '工作流：${workflow.name}',
      if (workflow.description.trim().isNotEmpty) '目标：${workflow.description.trim()}',
      '执行步骤：\n$steps',
      '执行要求：逐步完成，必要时使用已连接的 MCP 工具；遇到需要我授权的操作先询问；完成后给出结果和文件附件，不要只输出代码。',
      if (workflow.prompt.trim().isNotEmpty) '补充要求：\n${workflow.prompt.trim()}',
    ].join('\n\n');
    context.push('/chat', extra: {'draftText': prompt});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFAFAFA),
    drawer: const AppSideDrawer(active: 'workflow'),
    appBar: AppBar(
      backgroundColor: const Color(0xFFFAFAFA),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(context).openDrawer())),
      title: const Text('工作流', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      centerTitle: true,
      actions: [IconButton(onPressed: () => _edit(), icon: const Icon(Icons.add_rounded))],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : _items.isEmpty
            ? _empty()
            : ListView(
                padding: const EdgeInsets.fromLTRB(17, 8, 17, 35),
                children: [
                  const Text('把重复的事情，整理成可再次运行的步骤。', style: TextStyle(fontSize: 12, color: _muted)),
                  const SizedBox(height: 15),
                  for (final item in _items) _tile(item),
                ],
              ),
    floatingActionButton: FloatingActionButton(
      onPressed: () => _edit(),
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      child: const Icon(Icons.add_rounded),
    ),
  );

  Widget _empty() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.account_tree_outlined, size: 38, color: Color(0xFFBBBBBB)),
        const SizedBox(height: 12),
        const Text('还没有工作流', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 6),
        const Text('创建一个任务流程，把目标和步骤保存下来，之后一键带入聊天执行。', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.6, color: _muted)),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => _edit(), style: FilledButton.styleFrom(backgroundColor: _ink), child: const Text('创建第一个工作流')),
      ]),
    ),
  );

  Widget _tile(_Workflow workflow) => Container(
    margin: const EdgeInsets.only(bottom: 11),
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: const Color(0xFFEAEAEA))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 37, height: 37, decoration: BoxDecoration(color: const Color(0xFFF1F1F1), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.account_tree_outlined, size: 19, color: _ink)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(workflow.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
          if (workflow.description.isNotEmpty) Text(workflow.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
        ])),
        PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') _edit(workflow: workflow);
            if (value == 'delete') _delete(workflow);
          },
          itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('编辑')), PopupMenuItem(value: 'delete', child: Text('删除'))],
        ),
      ]),
      const SizedBox(height: 12),
      for (final step in workflow.steps.take(4))
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle_outline_rounded, size: 13, color: Color(0xFF999999)),
            const SizedBox(width: 7),
            Expanded(child: Text(step, style: const TextStyle(fontSize: 10, height: 1.4, color: Color(0xFF666666)))),
          ]),
        ),
      if (workflow.steps.length > 4) Text('另有 ${workflow.steps.length - 4} 个步骤', style: const TextStyle(fontSize: 10, color: _muted)),
      const SizedBox(height: 9),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: () => _run(workflow),
        icon: const Icon(Icons.play_arrow_rounded, size: 17),
        label: const Text('运行工作流', style: TextStyle(fontSize: 11)),
        style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 10)),
      )),
    ]),
  );
}

class _WorkflowEditor extends StatefulWidget {
  const _WorkflowEditor({this.initial});
  final _Workflow? initial;
  @override
  State<_WorkflowEditor> createState() => _WorkflowEditorState();
}

class _WorkflowEditorState extends State<_WorkflowEditor> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _steps;
  late final TextEditingController _prompt;

  @override
  void initState() {
    super.initState();
    final item = widget.initial;
    _name = TextEditingController(text: item?.name ?? '');
    _description = TextEditingController(text: item?.description ?? '');
    _steps = TextEditingController(text: item?.steps.join('\n') ?? '');
    _prompt = TextEditingController(text: item?.prompt ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _steps.dispose();
    _prompt.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final steps = _steps.text.split('\n').map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
    if (name.isEmpty || steps.isEmpty) return;
    Navigator.pop(context, _Workflow(
      id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      description: _description.text.trim(),
      steps: steps,
      prompt: _prompt.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.initial == null ? '新建工作流' : '编辑工作流', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 15),
            TextField(controller: _name, decoration: const InputDecoration(labelText: '工作流名称', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _description, decoration: const InputDecoration(labelText: '目标说明', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _steps, minLines: 4, maxLines: 8, decoration: const InputDecoration(labelText: '执行步骤（每行一步）', hintText: '收集资料\n整理重点\n生成文档并检查', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _prompt, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: '补充要求（选填）', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020), foregroundColor: Colors.white), child: const Text('保存工作流'))),
          ],
        )),
      ),
    ),
  );
}

class _Workflow {
  const _Workflow({required this.id, required this.name, required this.description, required this.steps, required this.prompt});
  final String id;
  final String name;
  final String description;
  final List<String> steps;
  final String prompt;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'description': description, 'steps': steps, 'prompt': prompt};

  static _Workflow? fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? '').toString().trim();
    final steps = json['steps'] is List ? (json['steps'] as List).map((item) => item.toString()).where((item) => item.trim().isNotEmpty).toList() : <String>[];
    if (name.isEmpty || steps.isEmpty) return null;
    return _Workflow(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      name: name,
      description: (json['description'] ?? '').toString(),
      steps: steps,
      prompt: (json['prompt'] ?? '').toString(),
    );
  }
}
