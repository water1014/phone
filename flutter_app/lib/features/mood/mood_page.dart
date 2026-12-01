// ignore_for_file: prefer_interpolation_to_compose_strings
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class MoodPage extends StatefulWidget {
  const MoodPage({super.key, this.embedded = false});

  final bool embedded;
  @override
  State<MoodPage> createState() => _MoodPageState();
}

class _MoodPageState extends State<MoodPage> {
  static const _key = 'xiaowo.mood.entries.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF929292);
  static const _soft = Color(0xFFF6F6F6);
  static const _moods = [
    _Mood('开心', '😄', Color(0xFFFFE9B8)),
    _Mood('平静', '😌', Color(0xFFDCEDE4)),
    _Mood('普通', '🙂', Color(0xFFEAEAEA)),
    _Mood('低落', '😔', Color(0xFFDCE5F2)),
    _Mood('焦虑', '🥺', Color(0xFFF2DFE5)),
  ];

  final _note = TextEditingController();
  List<_Entry> _entries = [];
  String? _selected;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _day(DateTime date) =>
      date.year.toString() + '-' + date.month.toString().padLeft(2, '0') + '-' +
      date.day.toString().padLeft(2, '0');

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final list = <_Entry>[];
    if (raw != null) {
      try {
        final data = jsonDecode(raw);
        if (data is List) {
          for (final item in data) {
            if (item is Map) {
              final entry = _Entry.fromJson(Map<String, dynamic>.from(item));
              if (entry != null) list.add(entry);
            }
          }
        }
      } catch (_) {}
    }
    list.sort((a, b) => b.created.compareTo(a.created));
    final today = list.where((e) => e.day == _day(DateTime.now())).toList();
    if (!mounted) return;
    setState(() {
      _entries = list;
      _selected = today.isEmpty ? null : today.first.mood;
      _note.text = today.isEmpty ? '' : today.first.note;
      _loading = false;
    });
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_entries.map((e) => e.toJson()).toList()));
  }

  Future<void> _saveToday() async {
    if (_selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('先选一个今天的心情吧')));
      return;
    }
    final now = DateTime.now();
    final day = _day(now);
    final index = _entries.indexWhere((e) => e.day == day);
    final entry = _Entry(
      id: index < 0 ? now.microsecondsSinceEpoch.toString() : _entries[index].id,
      day: day,
      mood: _selected!,
      note: _note.text.trim(),
      created: index < 0 ? now : _entries[index].created,
      updated: now,
    );
    setState(() {
      if (index < 0) {
        _entries.insert(0, entry);
      } else {
        _entries[index] = entry;
      }
      _entries.sort((a, b) => b.created.compareTo(a.created));
    });
    await _persist();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('今天的心情已经收好啦')));
  }

  _Mood _mood(String name) => _moods.firstWhere((m) => m.name == name, orElse: () => _moods[2]);

  Future<void> _edit(_Entry entry) async {
    final note = TextEditingController(text: entry.note);
    var mood = entry.mood;
    final result = await showModalBottomSheet<_Entry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(builder: (context, setSheetState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
          child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(entry.day, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 13),
            Wrap(spacing: 6, children: _moods.map((m) => ChoiceChip(
              label: Text(m.emoji + ' ' + m.name),
              selected: mood == m.name,
              selectedColor: m.tint,
              backgroundColor: _soft,
              side: BorderSide.none,
              onSelected: (_) => setSheetState(() => mood = m.name),
            )).toList()),
            const SizedBox(height: 12),
            TextField(controller: note, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: '补充一点当时的感受…', filled: true, fillColor: _soft, border: OutlineInputBorder(borderSide: BorderSide.none))),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, entry.copyWith(mood: mood, note: note.text.trim(), updated: DateTime.now())),
              child: const Text('保存修改'),
            )),
          ])),
        ),
      )),
    );
    note.dispose();
    if (result == null || !mounted) return;
    setState(() {
      final i = _entries.indexWhere((e) => e.id == result.id);
      if (i >= 0) _entries[i] = result;
      if (result.day == _day(DateTime.now())) {
        _selected = result.mood;
        _note.text = result.note;
      }
    });
    await _persist();
  }

  Future<void> _delete(_Entry entry) async {
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('删除这条心情记录？'),
      content: const Text('删除后无法恢复。'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
      ],
    ));
    if (ok != true) return;
    setState(() {
      _entries.removeWhere((e) => e.id == entry.id);
      if (entry.day == _day(DateTime.now())) {
        _selected = null;
        _note.clear();
      }
    });
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final today = _day(DateTime.now());
    final savedToday = _entries.any((e) => e.day == today);
    final counts = <String, int>{for (final m in _moods) m.name: 0};
    for (final entry in _entries) {
      if (counts.containsKey(entry.mood)) counts[entry.mood] = counts[entry.mood]! + 1;
    }
    final maxCount = _entries.isEmpty ? 1 : _entries.length;
    final moodContent = _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : ListView(
        padding: const EdgeInsets.fromLTRB(19, 8, 19, 32),
        children: [
          const Text('给今天一个表情', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 5),
          const Text('不需要解释太多，真实地记录就好。', style: TextStyle(fontSize: 12, color: _muted)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(17)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('此刻的你', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Row(children: _moods.map((m) => Expanded(child: GestureDetector(
                onTap: () => setState(() => _selected = m.name),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 1),
                  decoration: BoxDecoration(
                    color: _selected == m.name ? m.tint : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _selected == m.name ? _ink : Colors.transparent),
                  ),
                  child: Column(children: [
                    Text(m.emoji, style: const TextStyle(fontSize: 23)),
                    const SizedBox(height: 5),
                    Text(m.name, style: const TextStyle(fontSize: 10, color: _ink)),
                  ]),
                ),
              ))).toList()),
              const SizedBox(height: 13),
              TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: '今天发生了什么？或者只是想说说感受…',
                  hintStyle: const TextStyle(fontSize: 11, color: _muted),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: FilledButton(
                onPressed: _saveToday,
                style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                child: Text(savedToday ? '更新今天的记录' : '保存今天的心情'),
              )),
            ]),
          ),
          const SizedBox(height: 22),
          Row(children: [
            const Expanded(child: Text('心情小统计', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
            Text(_entries.length.toString() + ' 天记录', style: const TextStyle(fontSize: 10, color: _muted)),
          ]),
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFEAEAEA)), borderRadius: BorderRadius.circular(14)),
            child: Column(children: _moods.map((m) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 62, child: Text(m.emoji + ' ' + m.name, style: const TextStyle(fontSize: 11))),
                Expanded(child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(value: (counts[m.name] ?? 0) / maxCount, minHeight: 7, backgroundColor: _soft, valueColor: AlwaysStoppedAnimation<Color>(m.tint)),
                )),
                SizedBox(width: 30, child: Text((counts[m.name] ?? 0).toString(), textAlign: TextAlign.end, style: const TextStyle(fontSize: 10, color: _muted))),
              ]),
            )).toList()),
          ),
          const SizedBox(height: 22),
          const Text('最近的心情', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          if (_entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Column(children: [
                Icon(Icons.spa_outlined, size: 29, color: Color(0xFFBBBBBB)),
                SizedBox(height: 9),
                Text('这里还很安静', style: TextStyle(fontSize: 12, color: _muted)),
                SizedBox(height: 4),
                Text('记录几天后，就能看到自己的心情轨迹。', style: TextStyle(fontSize: 10, color: _muted)),
              ]),
            )
          else
            ..._entries.map((entry) {
              final mood = _mood(entry.mood);
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Material(
                  color: _soft,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: () => _edit(entry),
                    onLongPress: () => _delete(entry),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: mood.tint, borderRadius: BorderRadius.circular(13)), child: Text(mood.emoji, style: const TextStyle(fontSize: 22))),
                        const SizedBox(width: 11),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(mood.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(entry.day, style: const TextStyle(fontSize: 10, color: _muted)),
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.more_horiz_rounded, size: 18, color: _muted),
                              onSelected: (v) { if (v == 'edit') _edit(entry); if (v == 'delete') _delete(entry); },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('编辑')),
                                PopupMenuItem(value: 'delete', child: Text('删除')),
                              ],
                            ),
                          ]),
                          if (entry.note.isNotEmpty) Text(entry.note, style: const TextStyle(fontSize: 11, height: 1.6, color: Color(0xFF666666))),
                        ])),
                      ]),
                    ),
                  ),
                ),
              );
            }),
        ],
      );
    if (widget.embedded) return moodContent;
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: const AppSideDrawer(active: 'calendar'),
      drawerEdgeDragWidth: 76,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(context).openDrawer())),
        title: const Text('日历', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
      ),
      body: moodContent,
    );
  }
}

class _Mood {
  const _Mood(this.name, this.emoji, this.tint);
  final String name;
  final String emoji;
  final Color tint;
}

class _Entry {
  const _Entry({required this.id, required this.day, required this.mood, required this.note, required this.created, required this.updated});
  final String id, day, mood, note;
  final DateTime created, updated;

  _Entry copyWith({String? mood, String? note, DateTime? updated}) => _Entry(
    id: id, day: day, mood: mood ?? this.mood, note: note ?? this.note,
    created: created, updated: updated ?? this.updated,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'day': day, 'mood': mood, 'note': note,
    'created': created.toIso8601String(), 'updated': updated.toIso8601String(),
  };

  static _Entry? fromJson(Map<String, dynamic> json) {
    final created = DateTime.tryParse((json['created'] ?? '').toString());
    final day = (json['day'] ?? '').toString();
    final mood = (json['mood'] ?? '').toString();
    if (created == null || day.isEmpty || mood.isEmpty) return null;
    return _Entry(
      id: (json['id'] ?? created.microsecondsSinceEpoch).toString(),
      day: day, mood: mood, note: (json['note'] ?? '').toString(),
      created: created,
      updated: DateTime.tryParse((json['updated'] ?? '').toString()) ?? created,
    );
  }
}
