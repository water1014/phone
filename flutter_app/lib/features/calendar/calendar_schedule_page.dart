import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class CalendarSchedulePage extends StatefulWidget {
  const CalendarSchedulePage({super.key, this.initialSchedule = false});

  final bool initialSchedule;

  @override
  State<CalendarSchedulePage> createState() => _CalendarSchedulePageState();
}

class _CalendarSchedulePageState extends State<CalendarSchedulePage> {
  static const _storageKey = 'xiaowo.calendar.events.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF929292);
  static const _line = Color(0xFFEAEAEA);
  static const _soft = Color(0xFFF6F6F6);

  late DateTime _month;
  late DateTime _selectedDay;
  late bool _scheduleMode;
  List<_CalendarEvent> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
    _scheduleMode = widget.initialSchedule;
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    final loaded = <_CalendarEvent>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final event = _CalendarEvent.fromJson(Map<String, dynamic>.from(item));
              if (event != null) loaded.add(event);
            }
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _events = loaded..sort(_sortEvents);
      _loading = false;
    });
  }

  int _sortEvents(_CalendarEvent a, _CalendarEvent b) {
    final date = a.date.compareTo(b.date);
    if (date != 0) return date;
    return a.time.compareTo(b.time);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_events.map((event) => event.toJson()).toList()),
    );
  }

  List<_CalendarEvent> get _selectedEvents => _events
      .where((event) => _sameDay(event.date, _selectedDay))
      .toList()
    ..sort(_sortEvents);

  List<_CalendarEvent> get _upcomingEvents {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    return _events.where((event) => !event.date.isBefore(start)).toList()
      ..sort(_sortEvents);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dateLabel(DateTime date) =>
      date.year.toString() + '年' + date.month.toString().padLeft(2, '0') +
      '月' + date.day.toString().padLeft(2, '0') + '日';

  String _monthLabel(DateTime date) =>
      date.year.toString() + '年' + date.month.toString() + '月';

  void _changeMonth(int offset) {
    setState(() {
      _month = DateTime(_month.year, _month.month + offset);
      _selectedDay = DateTime(_month.year, _month.month, 1);
    });
  }

  Future<void> _openEditor({_CalendarEvent? existing}) async {
    final result = await showModalBottomSheet<_CalendarEvent>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EventEditor(
        initial: existing,
        initialDate: _selectedDay,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final index = _events.indexWhere((event) => event.id == result.id);
      if (index >= 0) {
        _events[index] = result;
      } else {
        _events.add(result);
      }
      _events.sort(_sortEvents);
      _selectedDay = result.date;
      _month = DateTime(result.date.year, result.date.month);
    });
    await _persist();
  }

  Future<void> _deleteEvent(_CalendarEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条安排？'),
        content: Text('“' + event.title + '”将从日历中移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _events.removeWhere((item) => item.id == event.id));
    await _persist();
  }

  Future<void> _toggleDone(_CalendarEvent event) async {
    setState(() {
      final index = _events.indexWhere((item) => item.id == event.id);
      if (index >= 0) _events[index] = event.copyWith(done: !event.done);
    });
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: AppSideDrawer(active: widget.initialSchedule ? 'schedule' : 'calendar'),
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
        title: const Text('日历与安排', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: '回到今天',
            onPressed: () => setState(() {
              _month = DateTime(today.year, today.month);
              _selectedDay = DateTime(today.year, today.month, today.day);
            }),
            icon: const Icon(Icons.today_outlined, size: 20),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        elevation: 2,
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(13)),
                      child: Row(children: [
                        _ModeButton(label: '日历', selected: !_scheduleMode, onTap: () => setState(() => _scheduleMode = false)),
                        _ModeButton(label: '安排', selected: _scheduleMode, onTap: () => setState(() => _scheduleMode = true)),
                      ]),
                    ),
                  ),
                  if (!_scheduleMode) ...[
                    _buildMonthHeader(),
                    _buildCalendarGrid(),
                    const Divider(height: 1, color: _line),
                    Expanded(child: _buildSelectedDayList()),
                  ] else
                    Expanded(child: _buildScheduleList()),
                ],
              ),
      ),
    );
  }

  Widget _buildMonthHeader() => Padding(
        padding: const EdgeInsets.fromLTRB(21, 0, 21, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_monthLabel(_month), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: _ink)),
              const SizedBox(height: 3),
              Text(_events.where((e) => e.date.year == _month.year && e.date.month == _month.month).length.toString() + ' 条记录', style: const TextStyle(fontSize: 11, color: _muted)),
            ]),
          ),
          IconButton(onPressed: () => _changeMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
          IconButton(onPressed: () => _changeMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
        ]),
      );

  Widget _buildCalendarGrid() {
    final first = DateTime(_month.year, _month.month, 1);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final count = ((offset + days + 6) ~/ 7) * 7;
    final today = DateTime.now();
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
      child: Column(children: [
        Row(
          children: weekdays.map((day) => Expanded(
            child: Center(child: Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Text(day, style: const TextStyle(fontSize: 10, color: _muted)),
            )),
          )).toList(),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 2,
            childAspectRatio: 1.05,
          ),
          itemBuilder: (context, index) {
            final dayNumber = index - offset + 1;
            if (dayNumber < 1 || dayNumber > days) return const SizedBox.shrink();
            final date = DateTime(_month.year, _month.month, dayNumber);
            final selected = _sameDay(date, _selectedDay);
            final isToday = _sameDay(date, today);
            final hasEvents = _events.any((event) => _sameDay(event.date, date));
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _selectedDay = date),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 31,
                  height: 31,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? _ink : Colors.transparent,
                    shape: BoxShape.circle,
                    border: isToday && !selected ? Border.all(color: _ink, width: 1) : null,
                  ),
                  child: Text(dayNumber.toString(), style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected || isToday ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? Colors.white : _ink,
                  )),
                ),
                const SizedBox(height: 3),
                Container(width: 4, height: 4, decoration: BoxDecoration(
                  color: hasEvents ? (selected ? _ink : const Color(0xFF999999)) : Colors.transparent,
                  shape: BoxShape.circle,
                )),
              ]),
            );
          },
        ),
      ]),
    );
  }

  Widget _buildSelectedDayList() {
    final events = _selectedEvents;
    return ListView(
      padding: const EdgeInsets.fromLTRB(19, 16, 19, 90),
      children: [
        Row(children: [
          Expanded(child: Text(_dateLabel(_selectedDay), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _ink))),
          TextButton.icon(
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('添加'),
            style: TextButton.styleFrom(foregroundColor: _ink),
          ),
        ]),
        const SizedBox(height: 7),
        if (events.isEmpty)
          const _EmptyState(title: '这一天还没有安排', subtitle: '把想做的事、约定和重要日期记在这里')
        else
          ...events.map(_eventTile),
      ],
    );
  }

  Widget _buildScheduleList() {
    final events = _upcomingEvents;
    return ListView(
      padding: const EdgeInsets.fromLTRB(19, 3, 19, 90),
      children: [
        const Text('接下来', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 4),
        Text(events.length.toString() + ' 条待查看的安排', style: const TextStyle(fontSize: 11, color: _muted)),
        const SizedBox(height: 18),
        if (events.isEmpty)
          const _EmptyState(title: '暂时没有未来安排', subtitle: '点击右下角，把计划和重要日子记下来')
        else
          ...events.map((event) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_dateLabel(event.date), style: const TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              _eventTile(event),
            ]),
          )),
      ],
    );
  }

  Widget _eventTile(_CalendarEvent event) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Material(
          color: _soft,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => _openEditor(existing: event),
            onLongPress: () => _deleteEvent(event),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 9, 12),
              child: Row(children: [
                GestureDetector(
                  onTap: () => _toggleDone(event),
                  child: Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      color: event.done ? _ink : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: event.done ? _ink : const Color(0xFFBDBDBD)),
                    ),
                    child: event.done ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(event.title, style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: event.done ? _muted : _ink,
                    decoration: event.done ? TextDecoration.lineThrough : null,
                  )),
                  if (event.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(event.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _muted)),
                  ],
                ])),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(event.time.isEmpty ? '全天' : event.time, style: const TextStyle(fontSize: 11, color: _muted)),
                  const SizedBox(height: 4),
                  Text(event.category, style: const TextStyle(fontSize: 9, color: _muted)),
                ]),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_horiz_rounded, size: 19, color: _muted),
                  onSelected: (value) {
                    if (value == 'edit') _openEditor(existing: event);
                    if (value == 'delete') _deleteEvent(event);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                    PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
                ),
              ]),
            ),
          ),
        ),
      );
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected ? [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 5)] : null,
        ),
        child: Text(label, textAlign: TextAlign.center, style: TextStyle(
          fontSize: 12, fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? const Color(0xFF202020) : const Color(0xFF929292),
        )),
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 34),
    child: Column(children: [
      const Icon(Icons.event_note_outlined, size: 27, color: Color(0xFFBDBDBD)),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontSize: 13, color: Color(0xFF555555), fontWeight: FontWeight.w500)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Color(0xFF999999))),
    ]),
  );
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({required this.initial, required this.initialDate});
  final _CalendarEvent? initial;
  final DateTime initialDate;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late DateTime _date;
  late String _time;
  late String _category;

  static const _categories = ['日常', '约会', '工作', '提醒', '纪念日'];

  @override
  void initState() {
    super.initState();
    final event = widget.initial;
    _title = TextEditingController(text: event?.title ?? '');
    _note = TextEditingController(text: event?.note ?? '');
    _date = event?.date ?? widget.initialDate;
    _time = event?.time ?? '';
    _category = event?.category ?? '日常';
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(colorScheme: const ColorScheme.light(primary: Color(0xFF202020))),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final initial = _time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: _time.isEmpty ? TimeOfDay.now() : TimeOfDay(hour: int.tryParse(initial[0]) ?? 9, minute: int.tryParse(initial.length > 1 ? initial[1] : '0') ?? 0),
    );
    if (picked != null) {
      setState(() => _time = picked.hour.toString().padLeft(2, '0') + ':' + picked.minute.toString().padLeft(2, '0'));
    }
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final old = widget.initial;
    Navigator.pop(context, _CalendarEvent(
      id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      note: _note.text.trim(),
      date: DateTime(_date.year, _date.month, _date.day),
      time: _time,
      category: _category,
      done: old?.done ?? false,
    ));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Container(
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 22),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 34, height: 4, decoration: BoxDecoration(color: const Color(0xFFDDDDDD), borderRadius: BorderRadius.circular(9)))),
            const SizedBox(height: 19),
            Text(widget.initial == null ? '新建安排' : '编辑安排', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 17),
            TextField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(labelText: '要做什么？', hintText: '例如：和宋祁一起看电影', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: '备注', hintText: '地点、准备事项或想记住的话', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(_date.year.toString() + '/' + _date.month.toString().padLeft(2, '0') + '/' + _date.day.toString().padLeft(2, '0')),
              )),
              const SizedBox(width: 9),
              Expanded(child: OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.access_time_rounded, size: 16),
                label: Text(_time.isEmpty ? '全天' : _time),
              )),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 7, runSpacing: 7, children: _categories.map((category) => ChoiceChip(
              label: Text(category),
              selected: _category == category,
              onSelected: (_) => setState(() => _category = category),
              selectedColor: const Color(0xFFE7E7E7),
              backgroundColor: const Color(0xFFF7F7F7),
              labelStyle: TextStyle(fontSize: 11, color: _category == category ? const Color(0xFF202020) : const Color(0xFF777777)),
              side: BorderSide.none,
            )).toList()),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13)),
              child: const Text('保存安排'),
            )),
          ],
        )),
      ),
    ),
  );
}

class _CalendarEvent {
  const _CalendarEvent({
    required this.id,
    required this.title,
    required this.note,
    required this.date,
    required this.time,
    required this.category,
    required this.done,
  });

  final String id;
  final String title;
  final String note;
  final DateTime date;
  final String time;
  final String category;
  final bool done;

  _CalendarEvent copyWith({bool? done}) => _CalendarEvent(
    id: id, title: title, note: note, date: date, time: time, category: category,
    done: done ?? this.done,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'note': note, 'date': date.toIso8601String(),
    'time': time, 'category': category, 'done': done,
  };

  static _CalendarEvent? fromJson(Map<String, dynamic> json) {
    final date = DateTime.tryParse((json['date'] ?? '').toString());
    final title = (json['title'] ?? '').toString().trim();
    if (date == null || title.isEmpty) return null;
    return _CalendarEvent(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      title: title,
      note: (json['note'] ?? '').toString(),
      date: date,
      time: (json['time'] ?? '').toString(),
      category: (json['category'] ?? '日常').toString(),
      done: json['done'] == true,
    );
  }
}
