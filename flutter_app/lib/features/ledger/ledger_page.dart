import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key});

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  static const _storageKey = 'xiaowo.ledger.entries.v1';
  static const _openingKey = 'xiaowo.ledger.opening_balance.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF929292);
  static const _soft = Color(0xFFF4F4F4);
  static const _green = Color(0xFF299B67);
  static const _red = Color(0xFFDB6666);

  static const _expenseCategories = ['餐饮', '购物', '交通', '日用', '住房', '娱乐', '医疗', '学习', '人情', '其他'];
  static const _incomeCategories = ['工资', '奖金', '兼职', '理财', '红包', '报销', '其他'];

  List<_LedgerEntry> _entries = [];
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _tab = 0;
  String _filter = '全部';
  double _openingBalance = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
  String _money(double n) => n.abs().toStringAsFixed(2).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  String _dateLabel(DateTime d) => '${d.month}月${d.day}日';
  String _monthLabel(DateTime d) => '${d.year}年${d.month}月';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final list = <_LedgerEntry>[];
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                final entry = _LedgerEntry.fromJson(Map<String, dynamic>.from(item));
                if (entry != null) list.add(entry);
              }
            }
          }
        } catch (_) {
          // Ignore malformed legacy rows while keeping valid records readable.
        }
      }
      list.sort((a, b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() {
        _entries = list;
        _openingBalance = prefs.getDouble(_openingKey) ?? 0;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('记账数据暂时无法读取：$error')),
      );
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final previousEntries = prefs.getString(_storageKey);
    final previousOpening = prefs.getDouble(_openingKey);
    try {
      final savedEntries = await prefs.setString(
        _storageKey,
        jsonEncode(_entries.map((e) => e.toJson()).toList()),
      );
      if (!savedEntries) throw StateError('账目记录写入失败');
      final savedOpening = await prefs.setDouble(_openingKey, _openingBalance);
      if (!savedOpening) throw StateError('期初余额写入失败');
    } catch (_) {
      // SharedPreferences has no multi-key transaction. Restore both old
      // values if either write fails, so a partial save cannot corrupt state.
      if (previousEntries == null) {
        await prefs.remove(_storageKey);
      } else {
        await prefs.setString(_storageKey, previousEntries);
      }
      if (previousOpening == null) {
        await prefs.remove(_openingKey);
      } else {
        await prefs.setDouble(_openingKey, previousOpening);
      }
      rethrow;
    }
  }

  List<_LedgerEntry> get _monthEntries => _entries.where((e) => _monthKey(e.date) == _monthKey(_month)).toList();
  double _sum(Iterable<_LedgerEntry> list, String type) => list.where((e) => e.type == type).fold(0.0, (a, e) => a + e.amount);
  double get _income => _sum(_monthEntries, '收入');
  double get _expense => _sum(_monthEntries, '支出');
  double get _balance => _openingBalance + _entries.fold(0.0, (a, e) => a + (e.type == '收入' ? e.amount : -e.amount));

  Future<void> _changeOpeningBalance() async {
    final value = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _OpeningBalanceEditor(initialValue: _openingBalance),
    );
    if (value == null || !mounted) return;
    final previous = _openingBalance;
    setState(() => _openingBalance = value);
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _openingBalance = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('期初余额保存失败：$error')),
      );
    }
  }

  Future<void> _editEntry([_LedgerEntry? old]) async {
    final result = await showModalBottomSheet<_LedgerEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _EntryEditor(entry: old),
    );
    if (result == null || !mounted) return;
    final previousEntries = List<_LedgerEntry>.of(_entries);
    final previousMonth = _month;
    setState(() {
      final index = _entries.indexWhere((e) => e.id == result.id);
      if (index < 0) {
        _entries.add(result);
      } else {
        _entries[index] = result;
      }
      _entries.sort((a, b) => b.date.compareTo(a.date));
      _month = DateTime(result.date.year, result.date.month);
    });
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _entries = previousEntries;
        _month = previousMonth;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('账目保存失败，已恢复原数据：$error')),
      );
    }
  }

  Future<void> _delete(_LedgerEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这笔记录？'),
        content: const Text('删除后无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    final previousEntries = List<_LedgerEntry>.of(_entries);
    setState(() => _entries.removeWhere((e) => e.id == entry.id));
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _entries = previousEntries);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除未能保存，原账目已恢复：$error')),
      );
    }
  }

  List<_LedgerEntry> get _visibleEntries {
    final list = _monthEntries;
    if (_filter == '全部') return list;
    return list.where((e) => e.type == _filter).toList();
  }

  Map<String, List<_LedgerEntry>> get _groupedEntries {
    final map = <String, List<_LedgerEntry>>{};
    for (final entry in _visibleEntries) {
      map.putIfAbsent(_dayKey(entry.date), () => []).add(entry);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: const AppSideDrawer(active: 'ledger'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(context).openDrawer())),
        title: const Text('记账', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [IconButton(onPressed: _changeOpeningBalance, tooltip: '期初余额', icon: const Icon(Icons.tune_rounded, size: 20))],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _editEntry(),
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        elevation: 2,
        child: const Icon(Icons.add_rounded, size: 27),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 5, 18, 13),
                child: Row(children: [
                  _monthButton(Icons.chevron_left_rounded, () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
                  Expanded(child: Center(child: Text(_monthLabel(_month), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)))),
                  _monthButton(Icons.chevron_right_rounded, () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
                  const SizedBox(width: 4),
                  TextButton(onPressed: () => setState(() => _month = DateTime(DateTime.now().year, DateTime.now().month)), child: const Text('本月', style: TextStyle(fontSize: 12, color: _muted))),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(19, 18, 19, 17),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF303035), Color(0xFF111114)]),
                    borderRadius: BorderRadius.circular(21),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Text('当前余额', style: TextStyle(color: Colors.white70, fontSize: 12)),
                      const Spacer(),
                      GestureDetector(onTap: _changeOpeningBalance, child: const Row(children: [Icon(Icons.edit_outlined, size: 13, color: Colors.white70), SizedBox(width: 4), Text('期初设置', style: TextStyle(color: Colors.white70, fontSize: 11))])),
                    ]),
                    const SizedBox(height: 5),
                    Text('${_balance < 0 ? '- ' : ''}¥ ${_money(_balance)}', style: const TextStyle(color: Colors.white, fontSize: 31, fontWeight: FontWeight.w700, letterSpacing: -.5)),
                    const SizedBox(height: 17),
                    Row(children: [
                      Expanded(child: _summaryValue('本月收入', _income)),
                      Container(width: 1, height: 32, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 12)),
                      Expanded(child: _summaryValue('本月支出', _expense)),
                      Container(width: 1, height: 32, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 12)),
                      Expanded(child: _summaryValue('本月结余', _income - _expense)),
                    ]),
                  ]),
                ),
              ),
              const SizedBox(height: 17),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    _tabButton('总览', 0),
                    _tabButton('账单', 1),
                    _tabButton('统计', 2),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(child: IndexedStack(index: _tab, children: [_overview(), _bills(), _statistics()])),
            ]),
    );
  }

  Widget _monthButton(IconData icon, VoidCallback onTap) => IconButton(onPressed: onTap, visualDensity: VisualDensity.compact, icon: Icon(icon, size: 20, color: _muted));
  Widget _tabButton(String title, int index) => Expanded(child: GestureDetector(
    onTap: () => setState(() => _tab = index),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(color: _tab == index ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(9), boxShadow: _tab == index ? [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 4, offset: const Offset(0, 1))] : []),
      child: Center(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: _tab == index ? FontWeight.w600 : FontWeight.w400, color: _tab == index ? _ink : _muted))),
    ),
  ));

  Widget _summaryValue(String label, double value) {
    final sign = label == '本月支出' ? '-' : value > 0 ? '+' : value < 0 ? '-' : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.white60)),
      const SizedBox(height: 5),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text('$sign¥${_money(value)}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    ]);
  }

  Widget _overview() {
    final latest = _monthEntries.take(5).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 90), children: [
      Row(children: [const Expanded(child: Text('最近记录', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))), TextButton(onPressed: () => setState(() => _tab = 1), child: const Text('全部账单', style: TextStyle(fontSize: 11, color: _muted)))]),
      if (latest.isEmpty) _empty('这个月还没有记账记录', '点右下角的 +，记下第一笔收支')
      else ...latest.map(_entryTile),
      const SizedBox(height: 12),
      const Text('本月收支', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      _miniBar('收入', _income, _income + _expense == 0 ? 0 : _income / (_income + _expense), _green),
      const SizedBox(height: 10),
      _miniBar('支出', _expense, _income + _expense == 0 ? 0 : _expense / (_income + _expense), _red),
    ]);
  }

  Widget _bills() {
    final groups = _groupedEntries;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 9),
        child: Row(children: [
          for (final f in ['全部', '收入', '支出'])
            Padding(padding: const EdgeInsets.only(right: 7), child: ChoiceChip(
              label: Text(f, style: const TextStyle(fontSize: 11)),
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
              selectedColor: const Color(0xFFE7E7E7),
              backgroundColor: _soft,
              side: BorderSide.none,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 7),
            )),
          const Spacer(),
          Text('${_visibleEntries.length} 笔', style: const TextStyle(fontSize: 11, color: _muted)),
        ]),
      ),
      Expanded(child: groups.isEmpty ? _empty('还没有账单', '换个月份看看，或添加一笔记录') : ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 90),
        children: groups.entries.map((group) {
          final day = DateTime.parse(group.key);
          final inc = _sum(group.value, '收入');
          final exp = _sum(group.value, '支出');
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 8), child: Row(children: [
              Expanded(child: Text('${_dateLabel(day)}  ·  ${_weekday(day)}', style: const TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600))),
              Text('收 ¥${_money(inc)}  支 ¥${_money(exp)}', style: const TextStyle(fontSize: 10, color: _muted)),
            ])),
            Container(decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(15)), child: Column(children: [
              for (var i = 0; i < group.value.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 62, color: Color(0xFFE8E8E8)),
                _entryTile(group.value[i]),
              ],
            ])),
          ]);
        }).toList(),
      )),
    ]);
  }

  String _weekday(DateTime d) => ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][d.weekday - 1];

  Widget _entryTile(_LedgerEntry entry) => InkWell(
    onTap: () => _editEntry(entry),
    onLongPress: () => _delete(entry),
    borderRadius: BorderRadius.circular(13),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11), child: Row(children: [
      Container(width: 36, height: 36, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Icon(_categoryIcon(entry.category), size: 17, color: _ink)),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(entry.category, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(entry.note.isEmpty ? entry.type : entry.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
      ])),
      Text('${entry.type == '收入' ? '+' : '-'}¥${_money(entry.amount)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: entry.type == '收入' ? _green : _ink)),
      PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        iconSize: 18,
        onSelected: (v) => v == 'edit' ? _editEntry(entry) : _delete(entry),
        itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('编辑')), PopupMenuItem(value: 'delete', child: Text('删除'))],
      ),
    ])),
  );

  IconData _categoryIcon(String category) {
    if (['餐饮', '日用'].contains(category)) return Icons.restaurant_outlined;
    if (['购物'].contains(category)) return Icons.shopping_bag_outlined;
    if (category == '交通') return Icons.directions_bus_outlined;
    if (category == '住房') return Icons.home_outlined;
    if (category == '医疗') return Icons.medical_services_outlined;
    if (category == '学习') return Icons.menu_book_outlined;
    if (category == '工资' || category == '兼职') return Icons.payments_outlined;
    return Icons.receipt_long_outlined;
  }

  Widget _statistics() {
    final expenseGroups = <String, double>{};
    final incomeGroups = <String, double>{};
    for (final e in _monthEntries) {
      final target = e.type == '支出' ? expenseGroups : incomeGroups;
      target[e.category] = (target[e.category] ?? 0) + e.amount;
    }
    final maxExpense = expenseGroups.values.fold(0.0, (a, b) => a > b ? a : b);
    final maxIncome = incomeGroups.values.fold(0.0, (a, b) => a > b ? a : b);
    final sortedExpense = expenseGroups.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final sortedIncome = incomeGroups.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 90), children: [
      const Text('收支概况', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _statCard('收入', _income, _green)),
        const SizedBox(width: 10),
        Expanded(child: _statCard('支出', _expense, _red)),
      ]),
      const SizedBox(height: 22),
      const Text('支出分类', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 12),
      if (sortedExpense.isEmpty) _empty('还没有支出', '记录几笔支出后，这里会出现分类统计'),
      ...sortedExpense.map((e) => _miniBar(e.key, e.value, maxExpense == 0 ? 0 : e.value / maxExpense, _red)),
      const SizedBox(height: 20),
      const Text('收入分类', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 12),
      if (sortedIncome.isEmpty) _empty('还没有收入', '记录收入后，这里会展示来源占比'),
      ...sortedIncome.map((e) => _miniBar(e.key, e.value, maxIncome == 0 ? 0 : e.value / maxIncome, _green)),
    ]);
  }

  Widget _statCard(String title, double value, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(15)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 11, color: _muted)),
      const SizedBox(height: 7),
      FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text('¥${_money(value)}', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: color))),
    ]),
  );

  Widget _miniBar(String label, double value, double ratio, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(children: [
      SizedBox(width: 52, child: Text(label, style: const TextStyle(fontSize: 11, color: _muted))),
      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: ratio.clamp(0, 1), minHeight: 7, backgroundColor: _soft, color: color))),
      const SizedBox(width: 10),
      SizedBox(width: 90, child: Text('¥${_money(value)}', textAlign: TextAlign.end, style: const TextStyle(fontSize: 10, color: _muted))),
    ]),
  );

  Widget _empty(String title, String subtitle) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 30),
    child: Column(children: [
      const Icon(Icons.receipt_long_outlined, size: 30, color: Color(0xFFBDBDBD)),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontSize: 12, color: _muted)),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(fontSize: 10, color: _muted)),
    ]),
  );


}

class _OpeningBalanceEditor extends StatefulWidget {
  const _OpeningBalanceEditor({required this.initialValue});

  final double initialValue;

  @override
  State<_OpeningBalanceEditor> createState() => _OpeningBalanceEditorState();
}

class _OpeningBalanceEditorState extends State<_OpeningBalanceEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: _SheetFrame(
      title: '设置期初余额',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('这是开始记账前已有的余额，之后会自动加上所有收入并减去支出。', style: TextStyle(color: _LedgerPageState._muted, fontSize: 12, height: 1.5)),
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: '¥ ', hintText: '0.00'),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              final value = double.tryParse(_controller.text.trim());
              if (value == null || !value.isFinite || value < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('请输入有效的非负余额')),
                );
                return;
              }
              Navigator.pop(context, value);
            },
            style: FilledButton.styleFrom(backgroundColor: _LedgerPageState._ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13)),
            child: const Text('保存余额', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    ),
  );
}

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({this.entry});
  final _LedgerEntry? entry;
  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  static const _ink = Color(0xFF202020);
  static const _soft = Color(0xFFF4F4F4);
  static const _incomeCategories = _LedgerPageState._incomeCategories;
  static const _expenseCategories = _LedgerPageState._expenseCategories;

  late String _type;
  late String _category;
  late DateTime _date;
  late TextEditingController _amount;
  late TextEditingController _note;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _type = e?.type ?? '支出';
    _category = e?.category ?? '餐饮';
    _date = e?.date ?? DateTime.now();
    _amount = TextEditingController(text: e == null ? '' : e.amount.toStringAsFixed(2));
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = _type == '收入' ? _incomeCategories : _expenseCategories;
    if (!categories.contains(_category)) _category = categories.first;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _SheetFrame(
        title: widget.entry == null ? '记一笔' : '编辑记录',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              _typeButton('支出'),
              _typeButton('收入'),
            ]),
          ),
          const SizedBox(height: 17),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: _ink),
            decoration: const InputDecoration(prefixText: '¥ ', hintText: '0.00', border: InputBorder.none, hintStyle: TextStyle(color: Color(0xFFCCCCCC))),
          ),
          const Divider(height: 1),
          const SizedBox(height: 15),
          const Text('分类', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 9),
          Wrap(spacing: 7, runSpacing: 7, children: categories.map((c) => ChoiceChip(
            label: Text(c, style: const TextStyle(fontSize: 11)),
            selected: c == _category,
            onSelected: (_) => setState(() => _category = c),
            selectedColor: const Color(0xFFE3E3E3),
            backgroundColor: _soft,
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
          )).toList()),
          const SizedBox(height: 15),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.calendar_today_outlined, size: 18),
            title: const Text('日期', style: TextStyle(fontSize: 12)),
            trailing: Text('${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 12, color: Color(0xFF777777))),
            onTap: () async {
              final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100), builder: (context, child) => Theme(data: Theme.of(context).copyWith(colorScheme: const ColorScheme.light(primary: _ink, onPrimary: Colors.white)), child: child!));
              if (picked != null) setState(() => _date = picked);
            },
          ),
          TextField(
            controller: _note,
            maxLength: 80,
            decoration: const InputDecoration(hintText: '备注（可选）', counterText: '', filled: true, fillColor: _soft, border: OutlineInputBorder(borderSide: BorderSide.none)),
          ),
          const SizedBox(height: 13),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: () {
              final amount = double.tryParse(_amount.text.trim());
              if (amount == null || amount <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入大于 0 的金额')));
                return;
              }
              final now = DateTime.now();
              Navigator.pop(context, _LedgerEntry(
                id: widget.entry?.id ?? now.microsecondsSinceEpoch.toString(),
                type: _type,
                category: _category,
                amount: (amount * 100).round() / 100,
                date: DateTime(_date.year, _date.month, _date.day, now.hour, now.minute),
                note: _note.text.trim(),
              ));
            },
            style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13)),
            child: const Text('保存记录', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          )),
        ]),
      ),
    );
  }

  Widget _typeButton(String value) => Expanded(child: GestureDetector(
    onTap: () => setState(() {
      _type = value;
      _category = value == '收入' ? _incomeCategories.first : _expenseCategories.first;
    }),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(color: _type == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(9)),
      child: Center(child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _type == value ? _ink : const Color(0xFF929292)))),
    ),
  ));
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 17, 20, 22),
    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    child: SafeArea(top: false, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, size: 19, color: Color(0xFF888888))),
      ]),
      const SizedBox(height: 5),
      child,
    ]))),
  );
}

class _LedgerEntry {
  const _LedgerEntry({required this.id, required this.type, required this.category, required this.amount, required this.date, required this.note});
  final String id;
  final String type;
  final String category;
  final double amount;
  final DateTime date;
  final String note;

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'category': category, 'amount': amount, 'date': date.toIso8601String(), 'note': note};

  static _LedgerEntry? fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num?)?.toDouble();
    final date = DateTime.tryParse(json['date']?.toString() ?? '');
    if (amount == null || amount <= 0 || date == null) return null;
    return _LedgerEntry(
      id: json['id']?.toString() ?? date.microsecondsSinceEpoch.toString(),
      type: json['type'] == '收入' ? '收入' : '支出',
      category: json['category']?.toString() ?? '其他',
      amount: amount,
      date: date,
      note: json['note']?.toString() ?? '',
    );
  }
}
