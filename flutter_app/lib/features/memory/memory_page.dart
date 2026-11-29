import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../chat/chat_memory_store.dart';
import '../chat/chat_conversation_store.dart';
import '../../app/widgets/app_side_drawer.dart';

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  static const _categories = ['全部', '待确认', '个人信息', '偏好习惯', '重要约定', '共同回忆', '重要记忆'];
  List<ChatMemoryRecord> _records = [];
  final Map<String, List<ChatMemoryRelation>> _reviewRelations = {};
  final Map<String, String> _conversationTitles = {};
  String _category = '全部';
  String _query = '';
  bool _loading = true;
  bool _oldestFirst = false;
  bool _searchingOriginals = false;
  int _searchRevision = 0;
  List<ChatHistoryMatch> _historyMatches = [];
  ChatMemorySettings _settings = const ChatMemorySettings();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await ChatMemoryStore.backfillFromArchive();
      final records = await ChatMemoryStore.load();
      final settings = await ChatMemoryStore.loadSettings();
      final conversations = await ChatConversationStore.loadConversations();
      if (!mounted) return;
      final relations = <String, List<ChatMemoryRelation>>{};
      for (final record in records) {
        final hints = ChatMemoryStore.reviewRelations(record, records);
        if (hints.isNotEmpty) relations[record.id] = hints;
      }
      if (!mounted) return;
      setState(() {
        _records = records;
        _settings = settings;
        _conversationTitles
          ..clear()
          ..addEntries(conversations.map((item) => MapEntry(item.id, item.title)));
        _reviewRelations
          ..clear()
          ..addAll(relations);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onQueryChanged(String value) async {
    final revision = ++_searchRevision;
    setState(() => _query = value);
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _historyMatches = [];
        _searchingOriginals = false;
      });
      return;
    }
    setState(() => _searchingOriginals = true);
    try {
      final matches = await ChatMemoryStore.searchOriginalMessages(
        query: query,
        activeConversationId: '',
        recentMessageKeys: const <String>{},
        limit: 12,
      );
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _historyMatches = matches;
        _searchingOriginals = false;
      });
    } catch (_) {
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _historyMatches = [];
        _searchingOriginals = false;
      });
    }
  }

  List<ChatMemoryRecord> get _visible {
    final query = _query.trim().toLowerCase();
    return _records.where((item) {
      final categoryMatch = _category == '全部' ||
          (_category == '待确认' ? item.pending : !item.pending && item.category == _category);
      final queryMatch = query.isEmpty ||
          item.content.toLowerCase().contains(query) ||
          item.sourceText.toLowerCase().contains(query);
      return categoryMatch && queryMatch;
    }).toList();
  }

  Future<void> _editMemorySettings() async {
    var draft = _settings;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('记忆整理规则'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动提出记忆建议'),
                  subtitle: const Text('识别偏好、习惯、约定等稳定信息，并放入“待确认”，不会直接参与长期记忆。'),
                  value: draft.autoSuggest,
                  onChanged: (value) => setDialogState(
                    () => draft = draft.copyWith(autoSuggest: value),
                  ),
                ),
                const Divider(height: 18),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('明确要求记住时直接收录'),
                  subtitle: const Text('开启后，说“记住这件事”会直接加入正式记忆；关闭后仍会保存为待确认。'),
                  value: draft.explicitRequestsAutoApprove,
                  onChanged: (value) => setDialogState(
                    () => draft = draft.copyWith(explicitRequestsAutoApprove: value),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F7F5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    '保护规则：锁定的记忆不会被自动删除；重复或矛盾只会显示核对提示。任何记忆整理都不会改写原始聊天。',
                    style: TextStyle(fontSize: 11, height: 1.5, color: Color(0xFF777777)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('保存设置'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await ChatMemoryStore.saveSettings(draft);
      if (mounted) setState(() => _settings = draft);
      await _load();
    }
  }

  Future<void> _edit([ChatMemoryRecord? record]) async {
    final content = TextEditingController(text: record?.content ?? '');
    final categories = _categories.skip(1).toList();
    var category = record?.category ?? '重要记忆';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(record == null ? '添加一条记忆' : '编辑记忆'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: content,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: '写下希望宋祁长期记住的内容…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: categories.contains(category) ? category : '重要记忆',
                  decoration: const InputDecoration(labelText: '记忆分类', border: OutlineInputBorder()),
                  items: categories.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => category = value);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('保存')),
          ],
        ),
      ),
    );
    if (result == true && content.text.trim().isNotEmpty) {
      if (record == null) {
        await ChatMemoryStore.addManual(content: content.text, category: category);
      } else {
        await ChatMemoryStore.update(record.copyWith(content: content.text.trim(), category: category));
      }
      await _load();
    }
    content.dispose();
  }

  void _openHistoryMatch(ChatHistoryMatch match) {
    context.push('/chat', extra: {
      'conversationId': match.conversationId,
      'messageText': match.text,
      'messageTime': match.createdAt.toIso8601String(),
    });
  }

  void _openSource(ChatMemoryRecord record) {
    if (record.sourceConversationId.isEmpty || record.sourceText.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('这条记忆没有可定位的原始聊天来源')),
      );
      return;
    }
    context.push('/chat', extra: {
      'conversationId': record.sourceConversationId,
      'messageText': record.sourceText,
      'messageTime': record.sourceCreatedAt.toIso8601String(),
    });
  }

  Future<void> _showDetail(ChatMemoryRecord record) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _MemoryDetailSheet(
        record: record,
        relations: _reviewRelations[record.id] ?? const [],
        sourceTitle: _conversationTitles[record.sourceConversationId] ?? '',
        onEdit: () {
          Navigator.pop(sheetContext);
          _edit(record);
        },
        onLock: () async {
          Navigator.pop(sheetContext);
          await _toggleLock(record);
        },
        onApprove: () async {
          Navigator.pop(sheetContext);
          await _approve(record);
        },
        onDelete: () async {
          Navigator.pop(sheetContext);
          await _delete(record);
        },
        onOpenSource: () {
          Navigator.pop(sheetContext);
          _openSource(record);
        },
      ),
    );
  }

  Future<void> _approve(ChatMemoryRecord record) async {
    await ChatMemoryStore.update(record.copyWith(pending: false));
    await _load();
  }

  Future<void> _toggleLock(ChatMemoryRecord record) async {
    await ChatMemoryStore.update(record.copyWith(locked: !record.locked));
    await _load();
  }

  Future<void> _delete(ChatMemoryRecord record) async {
    if (record.locked) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条记忆？'),
        content: const Text('只会删除独立记忆卡片，不会删除它对应的原始聊天记录。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirm == true) {
      await ChatMemoryStore.delete(record.id);
      await _load();
    }
  }

  List<Widget> _buildTimeline(List<ChatMemoryRecord> records) {
    final sorted = [...records]
      ..sort((a, b) => _oldestFirst
          ? a.sourceCreatedAt.compareTo(b.sourceCreatedAt)
          : b.sourceCreatedAt.compareTo(a.sourceCreatedAt));
    final grouped = <String, List<ChatMemoryRecord>>{};
    for (final record in sorted) {
      final date = record.sourceCreatedAt;
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      (grouped[key] ??= <ChatMemoryRecord>[]).add(record);
    }

    final widgets = <Widget>[];
    String? lastYear;
    for (final entry in grouped.entries) {
      final parts = entry.key.split('-');
      final year = parts.first;
      final month = int.tryParse(parts.last) ?? 1;
      if (lastYear != year) {
        if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 8));
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 7),
            child: Row(children: [
              Text(
                year,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 1.1,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(child: Divider(color: Color(0xFFE7E7E7), height: 1)),
            ]),
          ),
        );
        lastYear = year;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 5, bottom: 10),
          child: Row(children: [
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: Color(0xFF999999),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${month.toString().padLeft(2, '0')} 月',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF777777),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${entry.value.length} 条片段',
              style: const TextStyle(fontSize: 10, color: Color(0xFFAAAAAA)),
            ),
          ]),
        ),
      );
      for (final record in entry.value) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _MemoryCard(
              record: record,
              relations: _reviewRelations[record.id] ?? const [],
              onEdit: () => _edit(record),
              onLock: () => _toggleLock(record),
              onDelete: () => _delete(record),
              onApprove: () => _approve(record),
              onOpenSource: () => _openSource(record),
              onOpenDetail: () => _showDetail(record),
            ),
          ),
        );
      }
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final confirmed = _records.where((r) => !r.pending).length;
    final pending = _records.where((r) => r.pending).length;
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAFAFA),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('记忆', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF111111))),
        centerTitle: true,
        leading: Builder(builder: (context) => IconButton(
          tooltip: '打开导航',
          icon: const Icon(Icons.menu_rounded, size: 20, color: Color(0xFF222222)),
          onPressed: () => Scaffold.of(context).openDrawer(),
        )),
        actions: [
          IconButton(onPressed: _editMemorySettings, tooltip: '记忆规则', icon: const Icon(Icons.tune_rounded, size: 19)),
          IconButton(onPressed: _load, tooltip: '刷新', icon: const Icon(Icons.refresh_rounded, size: 19)),
          const SizedBox(width: 5),
        ],
      ),
      drawer: const AppSideDrawer(active: 'memory'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF171717),
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('写下一条记忆'),
      ),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFF222222)))
          : Column(children: [
            Expanded(child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
              children: [
                _MemoryArchiveCover(
                  total: _records.length,
                  confirmed: confirmed,
                  pending: pending,
                  onRules: _editMemorySettings,
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: _onQueryChanged,
                  decoration: InputDecoration(
                    hintText: '寻找一段记忆，或搜索当时说过的话',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFAAAAAA)),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF777777)),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: Color(0xFFEAEAEA)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: Color(0xFFEAEAEA)),
                    ),
                  ),
                ),
                const SizedBox(height: 17),
                Row(children: [
                  const Text('记忆索引', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
                  const SizedBox(width: 7),
                  const Text('INDEX', style: TextStyle(fontSize: 8, letterSpacing: 1.2, color: Color(0xFFAAAAAA))),
                  const Spacer(),
                  Text('${visible.length} 条记录', style: const TextStyle(fontSize: 10, color: Color(0xFF999999))),
                ]),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: _categories.map((item) {
                    final count = item == '全部'
                        ? _records.length
                        : item == '待确认'
                            ? pending
                            : _records.where((record) => !record.pending && record.category == item).length;
                    final selected = _category == item;
                    return Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: GestureDetector(
                        onTap: () => setState(() => _category = item),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFF171717) : Colors.white,
                            border: Border.all(color: selected ? const Color(0xFF171717) : const Color(0xFFE8E8E8)),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(item, style: TextStyle(fontSize: 11, color: selected ? Colors.white : const Color(0xFF777777))),
                            const SizedBox(width: 6),
                            Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 9,
                                color: selected ? const Color(0xFFD8D8D8) : const Color(0xFFAAAAAA),
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ]),
                        ),
                      ),
                    );
                  }).toList()),
                ),
                const SizedBox(height: 13),
                if (_query.trim().length >= 2) ...[
                  Row(children: [
                    const Text('原始聊天档案', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                    const SizedBox(width: 7),
                    const Text('ORIGINAL ARCHIVE', style: TextStyle(fontSize: 8, letterSpacing: 1.0, color: Color(0xFFAAAAAA))),
                    const Spacer(),
                    Text(
                      _searchingOriginals ? '检索中…' : '${_historyMatches.length} 条原文命中',
                      style: const TextStyle(fontSize: 10, color: Color(0xFF999999)),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (_searchingOriginals && _historyMatches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 1.5))),
                    )
                  else if (_historyMatches.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFEAEAEA))),
                      child: const Text('原始聊天中暂时没有找到匹配内容。聊天原文仍完整保留。', style: TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF999999))),
                    )
                  else
                    ..._historyMatches.map((match) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openHistoryMatch(match),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFEAEAEA))),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.chat_bubble_outline_rounded, size: 15, color: Color(0xFF888888))),
                              const SizedBox(width: 9),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: Text(match.conversationTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF555555)))),
                                  Text('${match.createdAt.month}/${match.createdAt.day}', style: const TextStyle(fontSize: 9, color: Color(0xFFAAAAAA))),
                                ]),
                                const SizedBox(height: 5),
                                Text(match.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.55, color: Color(0xFF777777))),
                              ])),
                              const SizedBox(width: 5),
                              const Icon(Icons.chevron_right_rounded, size: 17, color: Color(0xFFAAAAAA)),
                            ]),
                          ),
                        ),
                      ),
                    )),
                  const SizedBox(height: 14),
                ],
                if (visible.isEmpty)
                  SizedBox(height: 250, child: _EmptyMemory(onAdd: () => _edit(), hasAny: _records.isNotEmpty))
                else ...[
                  Row(children: [
                    Container(width: 3, height: 15, decoration: BoxDecoration(color: const Color(0xFF222222), borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('收藏的片段', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
                    GestureDetector(
                      onTap: () => setState(() => _oldestFirst = !_oldestFirst),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(
                            _oldestFirst ? Icons.south_rounded : Icons.north_rounded,
                            size: 12,
                            color: const Color(0xFF777777),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _oldestFirst ? '从最早开始' : '从最近开始',
                            style: const TextStyle(fontSize: 10, color: Color(0xFF888888)),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 9),
                  ..._buildTimeline(visible),
                ],
                const SizedBox(height: 12),
                const Center(child: Text('每一段被认真留下的日子，都有它的位置。', style: TextStyle(fontSize: 10, color: Color(0xFFB0B0B0), letterSpacing: .3))),
              ],
            )),
          ]),
      ),
    );
  }
}


class _MemoryArchiveCover extends StatelessWidget {
  const _MemoryArchiveCover({
    required this.total,
    required this.confirmed,
    required this.pending,
    required this.onRules,
  });

  final int total;
  final int confirmed;
  final int pending;
  final VoidCallback onRules;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: const Color(0xFF202326),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .09),
          blurRadius: 22,
          offset: const Offset(0, 9),
        ),
      ],
    ),
    child: Stack(children: [
      const Positioned.fill(child: CustomPaint(painter: _ArchiveCoverPainter())),
      Positioned(
        right: 18,
        top: 24,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: .14)),
          ),
          child: Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: .22)),
              ),
              child: const Icon(Icons.auto_awesome_rounded, size: 20, color: Color(0xFFE8EAEB)),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(19, 18, 19, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: Color(0xFFD8E0E2), shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            const Text(
              'PERSONAL MEMORY ARCHIVE',
              style: TextStyle(
                fontSize: 8,
                letterSpacing: 1.55,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB8C0C3),
              ),
            ),
            const Spacer(),
            Text(
              'NO. 001',
              style: TextStyle(
                fontSize: 8,
                letterSpacing: 1.1,
                color: Colors.white.withValues(alpha: .45),
              ),
            ),
          ]),
          const SizedBox(height: 22),
          const Text(
            '一起记住的事',
            style: TextStyle(
              fontSize: 22,
              height: 1.2,
              letterSpacing: .5,
              fontWeight: FontWeight.w500,
              color: Color(0xFFF5F6F6),
            ),
          ),
          const SizedBox(height: 7),
          const SizedBox(
            width: 235,
            child: Text(
              '重要的约定、熟悉的小习惯，和那些不想遗忘的共同片段。',
              style: TextStyle(fontSize: 10, height: 1.65, color: Color(0xFFB4BABC)),
            ),
          ),
          const SizedBox(height: 20),
          Row(children: [
            _ArchiveCount(value: total.toString().padLeft(2, '0'), label: '全部收藏'),
            const SizedBox(width: 21),
            _ArchiveCount(value: confirmed.toString().padLeft(2, '0'), label: '已确认'),
            const SizedBox(width: 21),
            _ArchiveCount(value: pending.toString().padLeft(2, '0'), label: '待整理'),
            const Spacer(),
            IconButton(
              onPressed: onRules,
              tooltip: '记忆整理规则',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.tune_rounded, size: 17, color: Color(0xFFD5DADB)),
            ),
          ]),
        ]),
      ),
    ]),
  );
}

class _ArchiveCount extends StatelessWidget {
  const _ArchiveCount({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: const TextStyle(fontSize: 18, height: 1.1, fontWeight: FontWeight.w300, color: Color(0xFFF5F6F6))),
      const SizedBox(height: 4),
      Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFFADB6B9))),
    ],
  );
}

class _ArchiveCoverPainter extends CustomPainter {
  const _ArchiveCoverPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xFF697478).withValues(alpha: .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    for (var i = 0; i < 5; i++) {
      final inset = 18.0 + i * 13;
      canvas.drawArc(
        Rect.fromLTWH(size.width - 126 + inset * .18, -55 + inset, 190, 190),
        .2,
        4.9,
        false,
        line,
      );
    }
    final glow = Paint()..color = const Color(0xFF87979B).withValues(alpha: .08);
    canvas.drawCircle(Offset(size.width - 20, size.height + 16), 118, glow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.record, required this.relations, required this.onEdit, required this.onLock, required this.onDelete, required this.onApprove, required this.onOpenSource, required this.onOpenDetail});
  final ChatMemoryRecord record;
  final List<ChatMemoryRelation> relations;
  final VoidCallback onEdit, onLock, onDelete, onApprove, onOpenSource, onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final date = record.sourceCreatedAt;
    final hasSource = record.sourceText.trim().isNotEmpty;
    final dateText = record.sourceConversationId.isEmpty
      ? '手动收藏'
      : '${date.year} / ${date.month.toString().padLeft(2, '0')} / ${date.day.toString().padLeft(2, '0')}';
    final categoryColor = record.pending
      ? const Color(0xFF9A7441)
      : record.category == '共同回忆'
        ? const Color(0xFF667E83)
        : record.category == '重要约定'
          ? const Color(0xFF82765E)
          : record.category == '个人信息'
            ? const Color(0xFF687B70)
            : record.category == '偏好习惯'
              ? const Color(0xFF77728A)
              : const Color(0xFF777777);
    final categoryIcon = record.category == '共同回忆'
      ? Icons.favorite_border_rounded
      : record.category == '重要约定'
        ? Icons.bookmark_border_rounded
        : record.category == '个人信息'
          ? Icons.person_outline_rounded
          : record.category == '偏好习惯'
            ? Icons.spa_outlined
            : Icons.auto_awesome_outlined;
    return Container(
      margin: const EdgeInsets.only(left: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(3), right: Radius.circular(13)),
        border: Border.all(color: const Color(0xFFEAEAEA)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .035), blurRadius: 16, offset: const Offset(0, 5))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _MemoryPaperPainter()))),
        Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 3, color: categoryColor.withValues(alpha: .72))),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 15, 13, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: categoryColor.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(categoryIcon, size: 12, color: categoryColor),
                  const SizedBox(width: 5),
                  Text(
                    record.category,
                    style: TextStyle(fontSize: 10, color: categoryColor, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
              const SizedBox(width: 7),
              Expanded(child: Text(dateText, style: const TextStyle(fontSize: 10, color: Color(0xFF999999)))),
              if (record.pending) const Text('待确认', style: TextStyle(fontSize: 10, color: Color(0xFF9A7441))),
              if (record.locked) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock_outline_rounded, size: 14, color: Color(0xFF777777))),
              PopupMenuButton<String>(
                tooltip: '更多操作',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
                icon: const Icon(Icons.more_horiz_rounded, size: 19, color: Color(0xFF888888)),
                onSelected: (value) {
                  if (value == 'approve') onApprove();
                  if (value == 'edit') onEdit();
                  if (value == 'lock') onLock();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => [
                  if (record.pending) const PopupMenuItem(value: 'approve', child: Text('确认收录')),
                  const PopupMenuItem(value: 'edit', child: Text('编辑记忆')),
                  PopupMenuItem(value: 'lock', child: Text(record.locked ? '解除锁定' : '锁定记忆')),
                  if (!record.locked) const PopupMenuItem(value: 'delete', child: Text('删除记忆')),
                ],
              ),
            ]),
            const SizedBox(height: 10),
            Text(record.content, style: const TextStyle(fontSize: 14, height: 1.85, color: Color(0xFF292929))),
            if (record.pending) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
                onPressed: onApprove,
                icon: const Icon(Icons.check_rounded, size: 15),
                label: const Text('确认收进记忆册', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF333333), side: const BorderSide(color: Color(0xFFE3E3E3)), visualDensity: VisualDensity.compact),
              )),
            ],
            if (relations.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFAF8F3), border: Border.all(color: const Color(0xFFECE7DC)), borderRadius: BorderRadius.circular(7)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.bookmark_border_rounded, size: 14, color: Color(0xFF8A7652)),
                    SizedBox(width: 5),
                    Text('翻阅时的小提示', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF80643F))),
                  ]),
                  const SizedBox(height: 6),
                  ...relations.map((relation) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${relation.kind == 'conflict' ? '可能与另一条记忆有出入' : '可能和另一条记忆是同一件事'}：${relation.record.content}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF756B5D)),
                    ),
                  )),
                  const SizedBox(height: 4),
                  const Text('这里只作提醒，不会自动改动任何记录。', style: TextStyle(fontSize: 9, color: Color(0xFF9A8B77))),
                ]),
              ),
            ],
            if (hasSource) ...[
              const SizedBox(height: 13),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 8),
                decoration: BoxDecoration(color: const Color(0xFFF8F8F7), borderRadius: BorderRadius.circular(7)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.format_quote_rounded, size: 15, color: Color(0xFF999999)),
                    SizedBox(width: 5),
                    Text('那时说过的话', style: TextStyle(fontSize: 10, color: Color(0xFF888888), fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 6),
                  Text(record.sourceText, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.7, color: Color(0xFF777777))),
                  if (record.sourceConversationId.isNotEmpty)
                    Align(alignment: Alignment.centerRight, child: TextButton.icon(
                      onPressed: onOpenSource,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 13),
                      label: const Text('回到那段聊天', style: TextStyle(fontSize: 10)),
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFF555555), visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 4)),
                    )),
                ]),
              ),
            ],
            const SizedBox(height: 9),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onOpenDetail,
                icon: const Icon(Icons.open_in_new_rounded, size: 13),
                label: const Text('打开完整档案', style: TextStyle(fontSize: 10)),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF555555),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _MemoryDetailSheet extends StatelessWidget {
  const _MemoryDetailSheet({
    required this.record,
    required this.relations,
    required this.sourceTitle,
    required this.onEdit,
    required this.onLock,
    required this.onApprove,
    required this.onDelete,
    required this.onOpenSource,
  });

  final ChatMemoryRecord record;
  final List<ChatMemoryRelation> relations;
  final String sourceTitle;
  final VoidCallback onEdit, onLock, onApprove, onDelete, onOpenSource;

  @override
  Widget build(BuildContext context) {
    final date = record.sourceCreatedAt;
    final dateLabel = record.sourceConversationId.isEmpty
        ? '手动收藏'
        : '${date.year}年${date.month}月${date.day}日';
    final timeLabel = '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return DraggableScrollableSheet(
      initialChildSize: .82,
      minChildSize: .55,
      maxChildSize: .96,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFAFAF8),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(21, 12, 21, 34),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFFD8D8D5), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 22),
            Row(children: [
              const Text('MEMORY RECORD', style: TextStyle(fontSize: 9, letterSpacing: 1.7, color: Color(0xFF999999), fontWeight: FontWeight.w600)),
              const Spacer(),
              if (record.locked) const Icon(Icons.lock_rounded, size: 14, color: Color(0xFF777777)),
              if (record.pending) const Text('  待确认', style: TextStyle(fontSize: 10, color: Color(0xFF9A7441))),
            ]),
            const SizedBox(height: 12),
            Text(record.category, style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
            const SizedBox(height: 8),
            Text(record.content, style: const TextStyle(fontSize: 19, height: 1.75, fontWeight: FontWeight.w500, color: Color(0xFF252525))),
            const SizedBox(height: 17),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: const BoxDecoration(
                border: Border.symmetric(horizontal: BorderSide(color: Color(0xFFE9E8E4))),
              ),
              child: Row(children: [
                const Icon(Icons.calendar_today_outlined, size: 13, color: Color(0xFF999999)),
                const SizedBox(width: 8),
                Text(dateLabel, style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
                const Spacer(),
                Text(record.locked ? '已锁定' : '可整理', style: const TextStyle(fontSize: 10, color: Color(0xFF999999))),
              ]),
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F1ED),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE9E7E1)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('来源档案 · SOURCE', style: TextStyle(fontSize: 9, letterSpacing: 1.1, color: Color(0xFF99958C), fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.forum_outlined, size: 15, color: Color(0xFF88857E)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                    record.sourceConversationId.isEmpty
                        ? '手动添加的记忆'
                        : (sourceTitle.isEmpty ? '原始聊天记录' : sourceTitle),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF45433F), fontWeight: FontWeight.w500),
                  )),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFF99958C)),
                  const SizedBox(width: 8),
                  Text(
                    record.sourceConversationId.isEmpty ? '没有关联聊天来源' : '$dateLabel · $timeLabel',
                    style: const TextStyle(fontSize: 10, color: Color(0xFF858179)),
                  ),
                ]),
                if (record.sourceConversationId.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    '来源会话 ${record.sourceConversationId.length > 12 ? '${record.sourceConversationId.substring(0, 12)}…' : record.sourceConversationId}',
                    style: const TextStyle(fontSize: 9, color: Color(0xFFAAA69D), letterSpacing: .2),
                  ),
                ],
              ]),
            ),
            if (record.sourceConversationId.isNotEmpty) ...[
              const SizedBox(height: 2),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onOpenSource,
                  icon: const Icon(Icons.near_me_outlined, size: 14),
                  label: const Text('定位到这段原始聊天', style: TextStyle(fontSize: 11)),
                ),
              ),
            ],
            if (relations.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text('关联记忆 · RELATED RECORDS', style: TextStyle(fontSize: 10, letterSpacing: .7, color: Color(0xFF777777), fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              ...relations.map((relation) => Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF2F0EA), borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(relation.kind == 'conflict' ? '可能存在信息出入' : '可能是相近的记忆', style: const TextStyle(fontSize: 10, color: Color(0xFF80643F), fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  Text(relation.record.content, style: const TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF55514A))),
                ]),
              )),
              const Text('以上只是核对线索，不会自动合并或覆盖。', style: TextStyle(fontSize: 10, color: Color(0xFF999184))),
            ],
            if (record.sourceText.trim().isNotEmpty) ...[
              const SizedBox(height: 24),
              const Text('原始聊天摘录 · ORIGINAL WORDS', style: TextStyle(fontSize: 10, letterSpacing: .7, color: Color(0xFF777777), fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFEAE9E5)),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(record.sourceText, style: const TextStyle(fontSize: 12, height: 1.8, color: Color(0xFF666666))),
              ),
              if (record.sourceConversationId.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: onOpenSource,
                    icon: const Icon(Icons.forum_outlined, size: 14),
                    label: const Text('回到原始聊天', style: TextStyle(fontSize: 11)),
                  ),
                ),
            ],
            const SizedBox(height: 23),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 15), label: const Text('编辑')),
              OutlinedButton.icon(onPressed: onLock, icon: Icon(record.locked ? Icons.lock_open_rounded : Icons.lock_outline_rounded, size: 15), label: Text(record.locked ? '解除锁定' : '锁定')),
              if (record.pending)
                FilledButton.tonalIcon(onPressed: onApprove, icon: const Icon(Icons.check_rounded, size: 15), label: const Text('确认收录')),
              if (!record.locked)
                TextButton.icon(onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded, size: 15), label: const Text('删除')),
            ]),
          ],
        ),
      ),
    );
  }
}

class _MemoryPaperPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = const Color(0xFFEDEDED);
    for (double y = 9; y < size.height; y += 14) {
      for (double x = 9; x < size.width; x += 14) {
        canvas.drawCircle(Offset(x, y), .55, dot);
      }
    }
    final hole = Paint()..color = const Color(0xFFF1F1F1);
    final edge = Paint()..color = const Color(0xFFE5E5E5)..style = PaintingStyle.stroke..strokeWidth = .8;
    for (double y = 24; y < size.height; y += 54) {
      canvas.drawCircle(Offset(1, y), 5, hole);
      canvas.drawCircle(Offset(1, y), 5, edge);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
class _EmptyMemory extends StatelessWidget {
  const _EmptyMemory({required this.onAdd, required this.hasAny});
  final VoidCallback onAdd;
  final bool hasAny;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.auto_awesome_outlined, size: 38, color: Color(0xFFB7B2A9)),
        const SizedBox(height: 12),
        Text(hasAny ? '没有找到符合条件的记忆' : '这里还没有记忆', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(hasAny ? '试试其他关键词或分类' : '你可以手动添加，也可以在聊天中告诉宋祁“记住这件事”', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Color(0xFF888888), height: 1.5)),
        if (!hasAny) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_rounded), label: const Text('添加第一条记忆')),
        ],
      ]),
    ),
  );
}
