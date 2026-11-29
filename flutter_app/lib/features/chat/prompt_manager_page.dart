import 'dart:async';

import 'package:flutter/material.dart';

import 'prompt_store.dart';

const _page = Color(0xFFF2F2F7);
const _ink = Color(0xFF202124);
const _muted = Color(0xFF858A92);

class PromptManagerPage extends StatefulWidget {
  const PromptManagerPage({super.key});
  @override
  State<PromptManagerPage> createState() => _PromptManagerPageState();
}

class _PromptManagerPageState extends State<PromptManagerPage> {
  List<ManagedPrompt> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await PromptStore.load();
    if (!mounted) return;
    setState(() { _items = items; _loading = false; });
  }

  Future<void> _persist() => PromptStore.save(_items);

  String _triggerLabel(String trigger) => switch (trigger) {
    'narrator_on' => '旁白开启时',
    'narrator_off' => '旁白关闭时',
    'reply_long' => '完整长段模式',
    'reply_chat' => '聊天分句模式',
    _ => '始终注入',
  };

  Future<void> _editPrompt({ManagedPrompt? existing}) async {
    final titleController = TextEditingController(text: existing?.title ?? '');
    final contentController = TextEditingController(text: existing?.content ?? '');
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(existing == null ? '新增提示词' : '编辑提示词'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: '名称', hintText: '例如：回复语气'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: contentController,
                minLines: 7, maxLines: 14,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  labelText: '提示词内容', hintText: '写下希望模型遵循的规则或指令',
                  alignLabelWithHint: true,
                ),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              final title = titleController.text.trim();
              final content = contentController.text.trim();
              if (title.isEmpty || content.isEmpty) return;
              Navigator.pop(dialogContext, {'title': title, 'content': content});
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    titleController.dispose();
    contentController.dispose();
    if (result == null || !mounted) return;
    setState(() {
      if (existing == null) {
        _items.add(ManagedPrompt(
          id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
          title: result['title']!, content: result['content']!,
          enabled: true, trigger: 'always',
        ));
      } else {
        final index = _items.indexWhere((item) => item.id == existing.id);
        if (index >= 0) {
          _items[index] = existing.copyWith(title: result['title'], content: result['content']);
        }
      }
    });
    await _persist();
  }

  Future<void> _deletePrompt(ManagedPrompt item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这条提示词？'),
        content: Text('「${item.title}」删除后不会再发送给模型。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _items.removeWhere((entry) => entry.id == item.id));
    await _persist();
  }

  Future<void> _togglePrompt(ManagedPrompt item, bool enabled) async {
    final index = _items.indexWhere((entry) => entry.id == item.id);
    if (index < 0) return;
    setState(() => _items[index] = item.copyWith(enabled: enabled));
    await _persist();
  }

  void _reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    setState(() {
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
    unawaited(_persist());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _page,
    appBar: AppBar(
      backgroundColor: _page,
      surfaceTintColor: Colors.transparent,
      title: const Text('提示词管理', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      actions: [
        IconButton(tooltip: '新增提示词', onPressed: () => _editPrompt(), icon: const Icon(Icons.add_rounded)),
        const SizedBox(width: 4),
      ],
    ),
    floatingActionButton: FloatingActionButton(
      onPressed: () => _editPrompt(),
      child: const Icon(Icons.add_rounded),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                child: const Text(
                  '这里管理发送给模型的行为规则。每条提示词都可以单独编辑、启用、删除和排序。关闭的条目不会注入请求，也不会占用这部分输入 Token。世界书和联系人设定仍然独立工作。',
                  style: TextStyle(fontSize: 12, height: 1.55, color: _muted),
                ),
              ),
            ),
            Expanded(
              child: _items.isEmpty
                  ? const Center(child: Text('还没有提示词，点击右下角添加', style: TextStyle(color: _muted, fontSize: 13)))
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
                      itemCount: _items.length,
                      onReorder: _reorder,
                      buildDefaultDragHandles: false,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return Container(
                          key: ValueKey(item.id),
                          margin: const EdgeInsets.only(bottom: 9),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                          child: ListTile(
                            contentPadding: const EdgeInsets.only(left: 5, right: 7, top: 5, bottom: 5),
                            leading: ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_indicator_rounded, color: Color(0xFFB2B5BB), size: 20),
                              ),
                            ),
                            title: Text(
                              item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(_triggerLabel(item.trigger), style: const TextStyle(fontSize: 10, color: _muted)),
                                const SizedBox(height: 4),
                                Text(
                                  item.content, maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10, height: 1.4, color: Color(0xFF777C84)),
                                ),
                              ]),
                            ),
                            trailing: SizedBox(
                              width: 104,
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Switch.adaptive(
                                  value: item.enabled,
                                  onChanged: (value) => _togglePrompt(item, value),
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.more_horiz_rounded, color: _muted),
                                  onSelected: (value) {
                                    if (value == 'edit') _editPrompt(existing: item);
                                    if (value == 'delete') _deletePrompt(item);
                                  },
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                                    PopupMenuItem(value: 'delete', child: Text('删除')),
                                  ],
                                ),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ]),
  );
}
