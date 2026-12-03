import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class FavoriteItem {
  const FavoriteItem({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.createdAt,
    this.isLink = false,
  });

  final String id;
  final String title;
  final String content;
  final String category;
  final DateTime createdAt;
  final bool isLink;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'category': category,
        'createdAt': createdAt.toIso8601String(),
        'isLink': isLink,
      };

  static FavoriteItem? fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final title = json['title']?.toString() ?? '';
    final content = json['content']?.toString() ?? '';
    final date = DateTime.tryParse(json['createdAt']?.toString() ?? '');
    if (id.isEmpty || content.isEmpty || date == null) return null;
    return FavoriteItem(
      id: id,
      title: title.isEmpty ? '未命名收藏' : title,
      content: content,
      category: json['category']?.toString() ?? '其他',
      createdAt: date,
      isLink: json['isLink'] == true,
    );
  }
}

class FavoritePage extends StatefulWidget {
  const FavoritePage({super.key});

  @override
  State<FavoritePage> createState() => _FavoritePageState();
}

class _FavoritePageState extends State<FavoritePage> {
  static const _storageKey = 'xiaowo.favorite.items.v1';
  static const _categories = ['全部', '文字', '链接', '灵感', '生活', '其他'];
  static const _ink = Color(0xFF242424);
  static const _muted = Color(0xFF929292);
  static const _soft = Color(0xFFF5F5F5);
  static const _line = Color(0xFFEAEAEA);

  List<FavoriteItem> _items = [];
  String _category = '全部';
  String _query = '';
  bool _loading = true;

  List<FavoriteItem> get _visibleItems {
    final q = _query.trim().toLowerCase();
    return _items.where((item) {
      final categoryMatch = _category == '全部' ||
          item.category == _category ||
          (_category == '链接' && item.isLink) ||
          (_category == '文字' && !item.isLink);
      final queryMatch = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.content.toLowerCase().contains(q);
      return categoryMatch && queryMatch;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final result = <FavoriteItem>[];
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final row in decoded) {
            if (row is Map) {
              final item =
                  FavoriteItem.fromJson(Map<String, dynamic>.from(row));
              if (item != null) result.add(item);
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _items = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('收藏读取失败：$error')),
      );
    }
  }

  Future<void> _persist(List<FavoriteItem> next) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(
      _storageKey,
      jsonEncode(next.map((item) => item.toJson()).toList()),
    );
    if (!ok) throw StateError('本地存储未能确认写入');
  }

  Future<void> _addOrEdit([FavoriteItem? old]) async {
    final result = await showModalBottomSheet<FavoriteItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _FavoriteEditor(initial: old),
    );
    if (result == null || !mounted) return;
    final previous = List<FavoriteItem>.of(_items);
    final next = List<FavoriteItem>.of(_items);
    final index = next.indexWhere((item) => item.id == result.id);
    if (index < 0) {
      next.add(result);
    } else {
      next[index] = result;
    }
    setState(() => _items = next);
    try {
      await _persist(next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _items = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败，已恢复原收藏：$error')),
      );
    }
  }

  Future<void> _delete(FavoriteItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除这条收藏？'),
        content: const Text('移除后不会影响原始内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = List<FavoriteItem>.of(_items);
    final next = _items.where((entry) => entry.id != item.id).toList();
    setState(() => _items = next);
    try {
      await _persist(next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _items = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('移除失败，已恢复：$error')),
      );
    }
  }

  Future<void> _copy(FavoriteItem item) async {
    await Clipboard.setData(ClipboardData(text: item.content));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制到剪贴板'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _date(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        drawer: const AppSideDrawer(active: 'favorite'),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          title: const Text(
            '收藏',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: '添加收藏',
              onPressed: () => _addOrEdit(),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _addOrEdit(),
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          child: const Icon(Icons.add_rounded),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 5, 18, 15),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF222226),
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'KEEP WHAT MATTERS',
                                  style: TextStyle(
                                    color: Colors.white60,
                                    fontSize: 9,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                                SizedBox(height: 7),
                                Text(
                                  '把喜欢的东西，留在这里。',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${_items.length}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                '条收藏',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: TextField(
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: '搜索标题或内容',
                        hintStyle:
                            const TextStyle(fontSize: 12, color: _muted),
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () => setState(() => _query = ''),
                                icon: const Icon(Icons.close_rounded, size: 17),
                              ),
                        filled: true,
                        fillColor: _soft,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 9, 18, 4),
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final category in _categories)
                          Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: Text(category,
                                  style: const TextStyle(fontSize: 10)),
                              selected: _category == category,
                              onSelected: (_) =>
                                  setState(() => _category = category),
                              selectedColor: const Color(0xFFE8E8E8),
                              backgroundColor: _soft,
                              side: BorderSide.none,
                              visualDensity: VisualDensity.compact,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 7),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _visibleItems.isEmpty
                        ? _empty()
                        : ListView.separated(
                            padding:
                                const EdgeInsets.fromLTRB(18, 7, 18, 90),
                            itemCount: _visibleItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 9),
                            itemBuilder: (context, index) =>
                                _tile(_visibleItems[index]),
                          ),
                  ),
                ],
              ),
      );

  Widget _tile(FavoriteItem item) => Material(
        color: _soft,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _addOrEdit(item),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 9, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 31,
                      height: 31,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item.isLink
                            ? Icons.link_rounded
                            : Icons.bookmark_border_rounded,
                        size: 16,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      onSelected: (value) {
                        if (value == 'edit') _addOrEdit(item);
                        if (value == 'copy') _copy(item);
                        if (value == 'delete') _delete(item);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'copy', child: Text('复制内容')),
                        PopupMenuItem(value: 'delete', child: Text('移除收藏')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  item.content,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.55,
                    color: Color(0xFF5F5F5F),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        item.category,
                        style: const TextStyle(fontSize: 9, color: _muted),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _date(item.createdAt),
                      style: const TextStyle(fontSize: 9, color: _muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.bookmark_border_rounded,
                  size: 34, color: Color(0xFFBDBDBD)),
              const SizedBox(height: 10),
              Text(
                _query.isEmpty ? '这里还空空的' : '没有找到相关收藏',
                style: const TextStyle(fontSize: 13, color: _muted),
              ),
              const SizedBox(height: 5),
              const Text(
                '保存文字、链接或灵感，之后再慢慢翻看',
                style: TextStyle(fontSize: 10, color: _muted),
              ),
              const SizedBox(height: 13),
              OutlinedButton(
                onPressed: () => _addOrEdit(),
                child: const Text('添加第一条收藏',
                    style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
      );
}

class _FavoriteEditor extends StatefulWidget {
  const _FavoriteEditor({this.initial});
  final FavoriteItem? initial;

  @override
  State<_FavoriteEditor> createState() => _FavoriteEditorState();
}

class _FavoriteEditorState extends State<_FavoriteEditor> {
  late final TextEditingController _title;
  late final TextEditingController _content;
  late String _category;
  late bool _isLink;

  @override
  void initState() {
    super.initState();
    final item = widget.initial;
    _title = TextEditingController(text: item?.title ?? '');
    _content = TextEditingController(text: item?.content ?? '');
    _category = item?.category ?? '灵感';
    _isLink = item?.isLink ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(19, 16, 19, 22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.initial == null ? '添加收藏' : '编辑收藏',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _title,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: '标题',
                      hintText: '给这条收藏起个名字',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _content,
                    maxLength: 5000,
                    minLines: 4,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      labelText: '内容或链接',
                      hintText: '粘贴文字、网址，或记下一段灵感',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: Color(0xFFF5F5F5),
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('分类', style: TextStyle(fontSize: 11, color: Color(0xFF777777))),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: ['文字', '链接', '灵感', '生活', '其他']
                        .map((category) => ChoiceChip(
                              label: Text(category,
                                  style: const TextStyle(fontSize: 10)),
                              selected: _category == category,
                              onSelected: (_) => setState(() {
                                _category = category;
                                _isLink = category == '链接';
                              }),
                              selectedColor: const Color(0xFFE8E8E8),
                              backgroundColor: const Color(0xFFF5F5F5),
                              side: BorderSide.none,
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 17),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final content = _content.text.trim();
                        if (content.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('先填写要收藏的内容')),
                          );
                          return;
                        }
                        final title = _title.text.trim();
                        final detectedLink = Uri.tryParse(content)?.hasScheme == true &&
                            (content.startsWith('http://') ||
                                content.startsWith('https://'));
                        Navigator.pop(
                          context,
                          FavoriteItem(
                            id: widget.initial?.id ??
                                DateTime.now().microsecondsSinceEpoch.toString(),
                            title: title.isEmpty ? '未命名收藏' : title,
                            content: content,
                            category: _category,
                            createdAt: widget.initial?.createdAt ?? DateTime.now(),
                            isLink: _isLink || detectedLink,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF222222),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('保存收藏',
                          style: TextStyle(fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
