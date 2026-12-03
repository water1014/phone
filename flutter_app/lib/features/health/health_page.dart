import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class HealthRecord {
  const HealthRecord({
    required this.date,
    required this.sleepHours,
    required this.waterMl,
    required this.activityMinutes,
    this.note = '',
  });

  final DateTime date;
  final double sleepHours;
  final int waterMl;
  final int activityMinutes;
  final String note;

  String get dayKey =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'date': dayKey,
        'sleepHours': sleepHours,
        'waterMl': waterMl,
        'activityMinutes': activityMinutes,
        'note': note,
      };

  static HealthRecord? fromJson(Map<String, dynamic> json) {
    final date = DateTime.tryParse(json['date']?.toString() ?? '');
    final sleep = (json['sleepHours'] as num?)?.toDouble();
    final water = (json['waterMl'] as num?)?.toInt();
    final activity = (json['activityMinutes'] as num?)?.toInt();
    if (date == null ||
        sleep == null ||
        !sleep.isFinite ||
        sleep < 0 ||
        sleep > 24 ||
        water == null ||
        water < 0 ||
        water > 20000 ||
        activity == null ||
        activity < 0 ||
        activity > 1440) {
      return null;
    }
    return HealthRecord(
      date: DateTime(date.year, date.month, date.day),
      sleepHours: sleep,
      waterMl: water,
      activityMinutes: activity,
      note: json['note']?.toString() ?? '',
    );
  }
}

class HealthPage extends StatefulWidget {
  const HealthPage({super.key});

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  static const _storageKey = 'xiaowo.health.records.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF929292);
  static const _line = Color(0xFFEAEAEA);
  static const _soft = Color(0xFFF5F5F5);

  List<HealthRecord> _records = [];
  DateTime _selectedDate = DateTime.now();
  bool _loading = true;

  String _key(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  HealthRecord? get _todayRecord =>
      _records.where((r) => r.dayKey == _key(_selectedDate)).firstOrNull;

  List<HealthRecord> get _weekRecords {
    final start = DateTime(_selectedDate.year, _selectedDate.month,
        _selectedDate.day - 6);
    return _records
        .where((r) =>
            !r.date.isBefore(start) &&
            !r.date.isAfter(DateTime(
                _selectedDate.year, _selectedDate.month, _selectedDate.day)))
        .toList();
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
      final records = <HealthRecord>[];
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final record =
                  HealthRecord.fromJson(Map<String, dynamic>.from(item));
              if (record != null) records.add(record);
            }
          }
        }
      }
      records.sort((a, b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('健康记录读取失败：$error')),
      );
    }
  }

  Future<void> _save(HealthRecord record) async {
    final previous = List<HealthRecord>.of(_records);
    setState(() {
      _records.removeWhere((item) => item.dayKey == record.dayKey);
      _records.add(record);
      _records.sort((a, b) => b.date.compareTo(a.date));
      _selectedDate = record.date;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(
        _storageKey,
        jsonEncode(_records.map((item) => item.toJson()).toList()),
      );
      if (!ok) throw StateError('本地存储未能确认写入');
    } catch (error) {
      if (!mounted) return;
      setState(() => _records = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败，已恢复原记录：$error')),
      );
    }
  }

  Future<void> _delete(HealthRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这一天的记录？'),
        content: const Text('删除后无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = List<HealthRecord>.of(_records);
    setState(() => _records.removeWhere((item) => item.dayKey == record.dayKey));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_records.map((item) => item.toJson()).toList()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _records = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除失败，记录已恢复：$error')),
      );
    }
  }

  Future<void> _edit([HealthRecord? record]) async {
    final result = await showModalBottomSheet<HealthRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _HealthEditor(
        initial: record ??
            HealthRecord(
              date: _selectedDate,
              sleepHours: 0,
              waterMl: 0,
              activityMinutes: 0,
            ),
      ),
    );
    if (result != null && mounted) await _save(result);
  }

  String _dateLabel(DateTime date) =>
      '${date.year}年${date.month}月${date.day}日';

  double _average(Iterable<double> values) {
    final list = values.toList();
    if (list.isEmpty) return 0;
    return list.reduce((a, b) => a + b) / list.length;
  }

  @override
  Widget build(BuildContext context) {
    final record = _todayRecord;
    final week = _weekRecords;
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: const AppSideDrawer(active: 'health'),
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
        title: const Text('健康', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: '选择日期',
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (date != null && mounted) {
                setState(() => _selectedDate = date);
              }
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 19),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _edit(record),
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        child: Icon(record == null ? Icons.add_rounded : Icons.edit_outlined),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
              children: [
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _selectedDate =
                          _selectedDate.subtract(const Duration(days: 1))),
                      icon: const Icon(Icons.chevron_left_rounded, color: _muted),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          _dateLabel(_selectedDate),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _selectedDate =
                          _selectedDate.add(const Duration(days: 1))),
                      icon: const Icon(Icons.chevron_right_rounded, color: _muted),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedDate = DateTime.now()),
                      child: const Text('今天', style: TextStyle(fontSize: 11, color: _muted)),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(
                    color: const Color(0xFF222226),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('DAILY CHECK-IN', style: TextStyle(fontSize: 9, letterSpacing: 1.6, color: Colors.white60)),
                      const SizedBox(height: 8),
                      Text(
                        record == null ? '今天的状态，留个记录。' : '今天已经记录过啦。',
                        style: const TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 5),
                      const Text('只记录日常数据，不作医疗诊断。', style: TextStyle(fontSize: 10, color: Colors.white54)),
                      const SizedBox(height: 17),
                      Row(
                        children: [
                          _heroMetric('睡眠', record == null ? '—' : '${record.sleepHours.toStringAsFixed(1)}h'),
                          _heroMetric('饮水', record == null ? '—' : '${record.waterMl}ml'),
                          _heroMetric('活动', record == null ? '—' : '${record.activityMinutes}min'),
                        ],
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _edit(record),
                          icon: Icon(record == null ? Icons.add_rounded : Icons.edit_outlined, size: 16),
                          label: Text(record == null ? '记录今天' : '编辑今天的记录'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white30),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const Text('近 7 天概览', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: _soft,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(color: _line),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _weekMetric('平均睡眠', '${_average(week.map((r) => r.sleepHours).where((v) => v > 0)).toStringAsFixed(1)}h'),
                          _weekMetric('平均饮水', '${_average(week.map((r) => r.waterMl.toDouble()).where((v) => v > 0)).round()}ml'),
                          _weekMetric('活动总计', '${week.fold<int>(0, (sum, r) => sum + r.activityMinutes)}min'),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: List.generate(7, (index) {
                          final day = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day - 6 + index);
                          final item = week.where((r) => r.dayKey == _key(day)).firstOrNull;
                          final height = item == null ? 5.0 : (item.sleepHours.clamp(0.0, 12.0) / 12 * 43 + 5);
                          return Expanded(
                            child: Column(
                              children: [
                                Container(
                                  height: height,
                                  width: 13,
                                  decoration: BoxDecoration(
                                    color: item == null ? const Color(0xFFDCDCDC) : _ink,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(['一', '二', '三', '四', '五', '六', '日'][day.weekday - 1], style: const TextStyle(fontSize: 9, color: _muted)),
                              ],
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Expanded(child: Text('记录历史', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    Text('${_records.length} 天', style: const TextStyle(fontSize: 10, color: _muted)),
                  ],
                ),
                const SizedBox(height: 9),
                if (_records.isEmpty)
                  _emptyHistory()
                else
                  ..._records.take(30).map((item) => _historyTile(item)),
              ],
            ),
    );
  }

  Widget _heroMetric(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.white60)),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ],
        ),
      );

  Widget _weekMetric(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 9, color: _muted)),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            ),
          ],
        ),
      );

  Widget _historyTile(HealthRecord record) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: _soft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _selectedDate = record.date),
            onLongPress: () => _delete(record),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.favorite_border_rounded, size: 17, color: _ink),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_dateLabel(record.date), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(
                          '睡眠 ${record.sleepHours}h · 饮水 ${record.waterMl}ml · 活动 ${record.activityMinutes}min',
                          style: const TextStyle(fontSize: 9, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 17, color: _muted),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _emptyHistory() => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _soft,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: _line),
        ),
        child: const Column(
          children: [
            Icon(Icons.favorite_border_rounded, size: 26, color: Color(0xFFBDBDBD)),
            SizedBox(height: 8),
            Text('还没有健康记录', style: TextStyle(fontSize: 12, color: _muted)),
            SizedBox(height: 4),
            Text('从一次简单的每日记录开始', style: TextStyle(fontSize: 10, color: _muted)),
          ],
        ),
      );
}

class _HealthEditor extends StatefulWidget {
  const _HealthEditor({required this.initial});
  final HealthRecord initial;

  @override
  State<_HealthEditor> createState() => _HealthEditorState();
}

class _HealthEditorState extends State<_HealthEditor> {
  late final TextEditingController _sleep;
  late final TextEditingController _water;
  late final TextEditingController _activity;
  late final TextEditingController _note;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _sleep = TextEditingController(text: widget.initial.sleepHours == 0 ? '' : widget.initial.sleepHours.toString());
    _water = TextEditingController(text: widget.initial.waterMl == 0 ? '' : widget.initial.waterMl.toString());
    _activity = TextEditingController(text: widget.initial.activityMinutes == 0 ? '' : widget.initial.activityMinutes.toString());
    _note = TextEditingController(text: widget.initial.note);
    _date = widget.initial.date;
  }

  @override
  void dispose() {
    _sleep.dispose();
    _water.dispose();
    _activity.dispose();
    _note.dispose();
    super.dispose();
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('每日记录', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, size: 19)),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('记录日期', style: TextStyle(fontSize: 12)),
                    trailing: Text('${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (date != null && mounted) setState(() => _date = date);
                    },
                  ),
                  _field('睡眠时长（小时）', _sleep, '例如 7.5', decimal: true),
                  _field('饮水量（毫升）', _water, '例如 1500'),
                  _field('活动时长（分钟）', _activity, '例如 30'),
                  TextField(
                    controller: _note,
                    maxLength: 300,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: '备注（可选）',
                      hintText: '写下今天身体状态或想留意的事情',
                      filled: true,
                      fillColor: Color(0xFFF5F5F5),
                      border: OutlineInputBorder(borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final double? sleep = _sleep.text.trim().isEmpty ? 0.0 : double.tryParse(_sleep.text.trim());
                        final water = _water.text.trim().isEmpty ? 0 : int.tryParse(_water.text.trim());
                        final activity = _activity.text.trim().isEmpty ? 0 : int.tryParse(_activity.text.trim());
                        if (sleep == null || !sleep.isFinite || sleep < 0 || sleep > 24 ||
                            water == null || water < 0 || water > 20000 ||
                            activity == null || activity < 0 || activity > 1440) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('请检查输入：睡眠 0–24 小时、饮水 0–20000 毫升、活动 0–1440 分钟')),
                          );
                          return;
                        }
                        Navigator.pop(
                          context,
                          HealthRecord(
                            date: DateTime(_date.year, _date.month, _date.day),
                            sleepHours: sleep,
                            waterMl: water,
                            activityMinutes: activity,
                            note: _note.text.trim(),
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF202020),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('保存记录', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _field(String label, TextEditingController controller, String hint,
          {bool decimal = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            filled: true,
            fillColor: const Color(0xFFF5F5F5),
            border: const OutlineInputBorder(borderSide: BorderSide.none),
          ),
        ),
      );
}
