import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WakeupPage extends StatefulWidget {
  const WakeupPage({super.key});
  @override
  State<WakeupPage> createState() => _WakeupPageState();
}

class _WakeupPageState extends State<WakeupPage> {
  static const _stateKey = 'xiaowo.wakeup.state.v1';
  static const _eventsKey = 'xiaowo.wakeup.events.v1';
  double _drive = .45, _tone = .5, _drift = .2;
  int _startHour = 8, _endHour = 23, _minInterval = 90, _dailyLimit = 3;
  bool _paused = true, _loading = true;
  List<Map<String, dynamic>> _events = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final state = jsonDecode(prefs.getString(_stateKey) ?? '{}') as Map;
      final events = jsonDecode(prefs.getString(_eventsKey) ?? '[]') as List;
      _drive = (state['drive'] as num?)?.toDouble() ?? .45;
      _tone = (state['tone'] as num?)?.toDouble() ?? .5;
      _drift = (state['drift'] as num?)?.toDouble() ?? .2;
      _paused = state['paused'] as bool? ?? true;
      _startHour = ((state['startHour'] as num?)?.toInt() ?? 8).clamp(0, 23).toInt();
      _endHour = ((state['endHour'] as num?)?.toInt() ?? 23).clamp(0, 23).toInt();
      _minInterval = ((state['minIntervalMinutes'] as num?)?.toInt() ?? 90).clamp(15, 720).toInt();
      _dailyLimit = ((state['dailyLimit'] as num?)?.toInt() ?? 3).clamp(1, 20).toInt();
      _events = events.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).take(80).toList();
    } catch (_) { _events = []; }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save(String title, String detail) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_stateKey, jsonEncode({
      'drive': _drive, 'tone': _tone, 'drift': _drift, 'paused': _paused,
      'startHour': _startHour, 'endHour': _endHour,
      'minIntervalMinutes': _minInterval, 'dailyLimit': _dailyLimit,
      'updatedAt': DateTime.now().toIso8601String(),
    }));
    _events.insert(0, {
      'time': DateTime.now().toIso8601String(), 'title': title, 'detail': detail,
    });
    if (_events.length > 80) _events = _events.take(80).toList();
    await prefs.setString(_eventsKey, jsonEncode(_events));
  }

  Future<void> _toggle() async {
    setState(() => _paused = !_paused);
    await _save(_paused ? '主动状态已暂停' : '主动状态已恢复',
      _paused ? '已暂停唤醒配置' : '已恢复配置，Android 后台调度尚未接入');
  }

  Future<void> _setValue(String key, double value) async {
    setState(() {
      if (key == 'Drive') _drive = value;
      if (key == 'Tone') _tone = value;
      if (key == 'Drift') _drift = value;
    });
    await _save('调整$key', '当前值 ${(value * 100).round()}%');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F4F6),
    appBar: AppBar(title: const Text('主动状态'), centerTitle: true,
      backgroundColor: const Color(0xFFF4F4F6), surfaceTintColor: Colors.transparent),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE6E7EA))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('唤醒状态', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              Text(_paused ? '已暂停' : '配置已开启 · 等待后台调度接入',
                style: TextStyle(fontSize: 11, color: _paused ? Colors.black54 : const Color(0xFF39734A))),
            ]),
            const SizedBox(height: 8),
            const Text('Drive 是短期驱动力，Tone 是近期活跃底色，Drift 是带惯性的随机波动。它们影响唤醒倾向，不会强迫宋祁一定发消息。',
              style: TextStyle(fontSize: 12, height: 1.65, color: Color(0xFF777B83))),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _toggle,
              icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
              label: Text(_paused ? '恢复主动状态' : '暂停主动状态'),
            )),
          ]),
        ),
        const SizedBox(height: 14),
        _control('Drive', '短期激活驱动力', _drive),
        _control('Tone', '近期活跃底色', _tone),
        _control('Drift', '惯性随机波动', _drift),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFFE6E7EA))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('后台唤醒规则', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            const Text('先在这里设定宋祁可以主动活动的时间和频率。真正的 Android 定时任务与主动消息执行器仍需接入，当前修改只保存规则，不会在后台自动发消息。',
              style: TextStyle(fontSize: 11, height: 1.55, color: Color(0xFF858A92))),
            const SizedBox(height: 14),
            Row(children: [
              const Expanded(child: Text('允许活动时段', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
              DropdownButton<int>(
                value: _startHour,
                underline: const SizedBox.shrink(),
                items: List.generate(24, (hour) => DropdownMenuItem(value: hour, child: Text('${hour.toString().padLeft(2, '0')}:00'))),
                onChanged: (value) => value == null ? null : _updateRule(() => _startHour = value, '调整允许活动开始时间'),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 5), child: Text('至', style: TextStyle(fontSize: 11, color: Color(0xFF858A92)))),
              DropdownButton<int>(
                value: _endHour,
                underline: const SizedBox.shrink(),
                items: List.generate(24, (hour) => DropdownMenuItem(value: hour, child: Text('${hour.toString().padLeft(2, '0')}:00'))),
                onChanged: (value) => value == null ? null : _updateRule(() => _endHour = value, '调整允许活动结束时间'),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(child: Text('最短唤醒间隔', style: TextStyle(fontSize: 12))),
              Text(_intervalLabel(_minInterval), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
            Slider(
              value: _minInterval.toDouble(), min: 15, max: 720, divisions: 47,
              onChanged: (value) => setState(() => _minInterval = value.round()),
              onChangeEnd: (_) => _save('调整最短唤醒间隔', '最短间隔：${_intervalLabel(_minInterval)}'),
            ),
            Row(children: [
              const Expanded(child: Text('每日主动次数上限', style: TextStyle(fontSize: 12))),
              Text('$_dailyLimit 次', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
            Slider(
              value: _dailyLimit.toDouble(), min: 1, max: 20, divisions: 19,
              onChanged: (value) => setState(() => _dailyLimit = value.round()),
              onChangeEnd: (_) => _save('调整每日主动次数上限', '每日最多 $_dailyLimit 次'),
            ),
            Align(alignment: Alignment.centerRight, child: TextButton(
              onPressed: () => _save('保存后台唤醒规则', '时段 ${_startHour.toString().padLeft(2, '0')}:00 至 ${_endHour.toString().padLeft(2, '0')}:00；间隔 ${_intervalLabel(_minInterval)}；每日上限 $_dailyLimit 次'),
              child: const Text('保存规则'),
            )),
          ]),
        ),
        const SizedBox(height: 15),
        Row(children: [
          const Text('唤醒与行动记录', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text('${_events.length} 条', style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
        ]),
        const SizedBox(height: 8),
        if (_events.isEmpty)
          Container(padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: const Text('还没有记录。状态调整和暂停操作会保存在这里。',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Color(0xFF92969D)))),
        for (final event in _events)
          Container(
            margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
            child: Row(children: [
              const Icon(Icons.circle, size: 7, color: Color(0xFF777D87)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(event['title']?.toString() ?? '状态记录',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                if ((event['detail']?.toString() ?? '').isNotEmpty)
                  Text(event['detail'].toString(), style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
              ])),
              Text((event['time']?.toString() ?? '').replaceFirst('T', ' ').substring(0,
                (event['time']?.toString() ?? '').length >= 16 ? 16 : (event['time']?.toString() ?? '').length),
                style: const TextStyle(fontSize: 9, color: Color(0xFF999DA4))),
            ]),
          ),
        const SizedBox(height: 8),
        const Text('当前先保存状态和操作记录。真正的后台唤醒调度、随机门槛 Θ、自动行动及通知还需接入 Android 后台任务，不能仅靠页面定时器保证。',
          style: TextStyle(fontSize: 11, height: 1.6, color: Color(0xFF92969D))),
      ],
    ),
  );

  Future<void> _updateRule(VoidCallback update, String title) async {
    setState(update);
    await _save(title, '允许时段 ${_startHour.toString().padLeft(2, '0')}:00 至 ${_endHour.toString().padLeft(2, '0')}:00');
  }

  String _intervalLabel(int minutes) {
    if (minutes < 60) return '$minutes 分钟';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours 小时' : '$hours 小时 $rest 分钟';
  }

  Widget _control(String name, String description, double value) => Container(
    margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
    child: Column(children: [
      Row(children: [
        Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Text(description, style: const TextStyle(fontSize: 11, color: Color(0xFF858A92))),
        const Spacer(),
        Text('${(value * 100).round()}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
      Slider(value: value.clamp(0, 1).toDouble(),
        onChanged: (v) => setState(() {
          if (name == 'Drive') _drive = v;
          if (name == 'Tone') _tone = v;
          if (name == 'Drift') _drift = v;
        }),
        onChangeEnd: (v) => _setValue(name, v)),
    ]),
  );
}
