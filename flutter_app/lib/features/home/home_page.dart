import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import '../../app/widgets/global_side_menu.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';

import '../../app/app_settings.dart';
import '../../app/widgets/app_side_drawer.dart';

/// Native Flutter port of the redesigned phone home from
/// feature/complete-frontend (js/xw-desk.js + css/xw-desk.css).
/// Keep this as a single scrolling dashboard, not the legacy four-page grid.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _ink = Color(0xFF1C1C1E);
  static const _body = Color(0xFF3A3A3C);
  static const _muted = Color(0xFF9C9C9A);
  static const _line = Color(0xFFEDEDEB);
  static const _soft = Color(0xFFF1F1EF);
  static const _paper = Color(0xFFF6F6F4);
  static const _sinceDefault = '2026-10-28';

  DateTime get _now => DateTime.now();
  String _bio = '';
  String _quote = '';
  String _since = _sinceDefault;
  String _avatarPath = '';
  String _weather = '--';
  String _weatherDescription = '天气暂不可用';
  String _weatherHumidity = '';
  String _weatherWind = '';
  bool _weatherLoading = false;
  List<_HomeMessage> _messages = const [];
  List<String> _recentPhotoPaths = const [];
  _HomeDiary? _latestDiary;
  int _memoryCount = 0;
  int _diaryCount = 0;
  int _photoCount = 0;

  @override
  void initState() {
    super.initState();
    _loadHomeData();
    _loadWeather();
  }

  Future<void> _loadWeather() async {
    if (_weatherLoading) return;
    setState(() => _weatherLoading = true);
    try {
      final response = await Dio().get(
        'https://wttr.in/?format=j1&lang=zh',
        options: Options(
          responseType: ResponseType.json,
          receiveTimeout: const Duration(seconds: 6),
          sendTimeout: const Duration(seconds: 6),
        ),
      );
      final data = response.data;
      if (data is! Map) return;
      final currentList = data['current_condition'] as List?;
      if (currentList == null || currentList.isEmpty) return;
      final current = currentList.first;
      if (current is! Map) return;
      final temp = (current['temp_C'] ?? '').toString();
      var desc = '天气暂不可用';
      final descList = current['weatherDesc'];
      if (descList is List && descList.isNotEmpty && descList.first is Map) {
        final value = (descList.first as Map)['value'];
        if (value != null && value.toString().trim().isNotEmpty) {
          desc = value.toString();
        }
      }
      final humidity = (current['humidity'] ?? '').toString();
      final wind = (current['windspeedKmph'] ?? '').toString();
      final feels = (current['FeelsLikeC'] ?? '').toString();
      if (!mounted) return;
      setState(() {
        _weather = '$temp°';
        _weatherDescription = desc;
        _weatherHumidity = humidity.isEmpty ? '' : '湿度 $humidity%';
        _weatherWind = wind.isEmpty ? '' : '风 $wind km/h';
        _weatherFeels = feels.isEmpty ? '' : '体感 $feels°';
        _weatherLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _weatherLoading = false);
    }
  }

  String _weatherFeels = '';

  String _dayString(dynamic value) {
    DateTime? dt;
    if (value is num) {
      dt = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    } else {
      dt = DateTime.tryParse(value?.toString() ?? '');
    }
    if (dt == null) return '';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadHomeData() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMessages = prefs.getString('xw_home_messages');
    final savedDiary = prefs.getString('xw_home_latest_diary');

    var bio = prefs.getString('xw_bio') ?? '';
    var quote = prefs.getString('xw_quote') ?? '';
    var since = prefs.getString('xw_loveDate') ?? _sinceDefault;
    var avatarPath = prefs.getString('xw_ava_his') ?? '';

    var memoryCount = prefs.getInt('xw_home_memory_count') ?? 0;
    var diaryCount = prefs.getInt('xw_home_diary_count') ?? 0;
    var photoCount = prefs.getInt('xw_home_photo_count') ?? 0;

    // 相册：读取真实照片路径，照片条与计数都以这里为准。
    var recentPhotos = <String>[];
    final albumRaw = prefs.getString('xiaowo.album.photos.v1');
    if (albumRaw != null) {
      try {
        final decoded = jsonDecode(albumRaw);
        if (decoded is List) {
          recentPhotos = decoded
              .whereType<Map>()
              .map((m) => (m['path'] ?? '').toString())
              .where((p) => p.isNotEmpty && File(p).existsSync())
              .toList();
          photoCount = recentPhotos.length;
        }
      } catch (_) {}
    }

    // 日记：真实条数 + 最近一篇。
    _HomeDiary? latestDiary;
    final diaryRaw = prefs.getString('flutter_diary_entries');
    if (diaryRaw != null) {
      try {
        final decoded = jsonDecode(diaryRaw);
        if (decoded is List) {
          final entries = decoded.whereType<Map>().toList();
          diaryCount = entries.length;
          if (entries.isNotEmpty) {
            Map latest = entries.first;
            var latestTime = DateTime.fromMillisecondsSinceEpoch(0);
            for (final entry in entries) {
              final t = DateTime.tryParse(
                  (entry['time'] ?? entry['date'] ?? '').toString());
              if (t != null && t.isAfter(latestTime)) {
                latestTime = t;
                latest = entry;
              }
            }
            latestDiary = _HomeDiary(
              date: _dayString(latest['date'] ?? latest['time']),
              text: (latest['body'] ??
                      latest['content'] ??
                      latest['title'] ??
                      '')
                  .toString(),
            );
          }
        }
      } catch (_) {}
    }

    // 记忆：真实条数。
    final memoryRaw = prefs.getString('chat.longTermMemories.v1');
    if (memoryRaw != null) {
      try {
        final decoded = jsonDecode(memoryRaw);
        if (decoded is List) memoryCount = decoded.length;
      } catch (_) {}
    }

    // 消息：保留旧版来源，为空时显示空态。
    var messages = <_HomeMessage>[];
    if (savedMessages != null) {
      try {
        messages = (jsonDecode(savedMessages) as List)
            .whereType<Map>()
            .map((m) => _HomeMessage(
                  text: (m['text'] ?? m['content'] ?? '').toString(),
                  time: (m['time'] ?? m['date'] ?? '').toString(),
                ))
            .take(3)
            .toList();
      } catch (_) {}
    }

    // 旧版日记兜底：新日记库为空时才用。
    if (latestDiary == null && savedDiary != null) {
      try {
        final map = jsonDecode(savedDiary) as Map;
        latestDiary = _HomeDiary(
          date: _dayString(map['date'] ?? map['time']),
          text: (map['text'] ?? map['content'] ?? map['body'] ?? '').toString(),
        );
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _bio = bio;
      _quote = quote;
      _since = since;
      _avatarPath = avatarPath;
      _memoryCount = memoryCount;
      _diaryCount = diaryCount;
      _photoCount = photoCount;
      _recentPhotoPaths = recentPhotos.take(3).toList();
      _messages = messages;
      _latestDiary = latestDiary;
    });
  }

  int get _togetherDays {
    final start = DateTime.tryParse(_since);
    if (start == null) return -1;
    return _now.difference(start).inDays.clamp(0, 1000000).toInt();
  }

  Future<void> _editValue(String kind) async {
    final isDate = kind == 'start';
    final initialValue =
        kind == 'bio' ? _bio : kind == 'quote' ? _quote : _since;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _HomeEditDialog(
        initialValue: initialValue,
        title:
            kind == 'bio' ? '写一句介绍' : kind == 'quote' ? '留下一句话' : '相伴起算日',
        hint: isDate ? '2026-10-28' : '写一点想留下的内容',
        maxLines: kind == 'quote' ? 3 : 1,
        keyboardType:
            isDate ? TextInputType.datetime : TextInputType.text,
      ),
    );
    if (value == null || !mounted) return;
    if (isDate && value.isNotEmpty && DateTime.tryParse(value) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('日期格式请使用 2026-10-28')),
      );
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = kind == 'bio'
        ? 'xw_bio'
        : kind == 'quote'
            ? 'xw_quote'
            : 'xw_loveDate';
    if (value.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
    if (!mounted) return;
    setState(() {
      if (kind == 'bio') _bio = value;
      if (kind == 'quote') _quote = value;
      if (isDate) _since = value.isEmpty ? _sinceDefault : value;
    });
  }

  void _open(String id) {
    switch (id) {
      case 'home':
        setState(() {});
        break;
      case 'chat':
        context.push('/chat');
        break;
      case 'diary':
        context.push('/diary');
        break;
      case 'album':
        context.push('/album');
        break;
      case 'settings':
        context.push('/settings');
        break;
      default:
        _showComingSoon(id);
    }
  }

  void _showComingSoon(String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$name入口已保留，正在接入原版功能'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _openWeather() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFAFAFA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD8D8D8),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _weather,
                          style: const TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 52,
                            height: 1,
                            fontWeight: FontWeight.w300,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _weatherDescription,
                          style: const TextStyle(fontSize: 15, color: _body),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _loadWeather();
                    },
                    icon: const Icon(Icons.refresh_rounded, color: _muted),
                    tooltip: '刷新天气',
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_weatherFeels.isNotEmpty) _weatherChip(_weatherFeels),
                  if (_weatherHumidity.isNotEmpty) _weatherChip(_weatherHumidity),
                  if (_weatherWind.isNotEmpty) _weatherChip(_weatherWind),
                  if (_weatherFeels.isEmpty && _weatherHumidity.isEmpty && _weatherWind.isEmpty)
                    const _WeatherChip(text: '暂无更多天气信息'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weatherChip(String text) => _WeatherChip(text: text);

  @override
  Widget build(BuildContext context) {
    final days = _togetherDays;
    return ValueListenableBuilder<AppSettings>(
      valueListenable: AppSettingsStore.value,
      builder: (context, settings, _) => PopScope<Object?>(
        canPop: false,
        child: Scaffold(
        backgroundColor: _paper,
        drawer: const AppSideDrawer(active: 'home'),
        drawerEnableOpenDragGesture: false,
        drawerEdgeDragWidth: 0,
        body: Stack(
          children: [
            if (settings.uiMaterial == UiMaterial.glass)
              const Positioned.fill(child: _HomeGlassBackdrop()),
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 108),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildTopBar(),
                          const SizedBox(height: 18),
                          _buildProfileCard(days),
                          const SizedBox(height: 4),
                          _buildStats(days),
                          const SizedBox(height: 18),
                          _buildWeatherAndMessages(),
                          const SizedBox(height: 12),
                          _buildQuoteAndPhotos(),
                          if (_latestDiary != null) ...[
                            const SizedBox(height: 12),
                            _buildRecentDiary(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildDock(),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildTopBar() => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Builder(
            builder: (context) => InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: GlobalSideMenuController.open,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: _ink.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.menu_rounded, size: 18, color: _ink),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: _HomeClock()),
        ],
      );

  Widget _buildProfileCard(int days) => _HomeCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: _soft,
                shape: BoxShape.circle,
                image: _avatarPath.isNotEmpty && File(_avatarPath).existsSync()
                    ? DecorationImage(
                        image: FileImage(File(_avatarPath)),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: _avatarPath.isEmpty || !File(_avatarPath).existsSync()
                  ? const Icon(Icons.person_outline_rounded,
                      color: Color(0xFFAAAAAA), size: 22)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          '宋祁 & 我',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Container(
                        width: 13,
                        height: 13,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: _ink,
                          shape: BoxShape.circle,
                        ),
                        child: const Text(
                          '✓',
                          style: TextStyle(
                              fontSize: 8,
                              height: 1,
                              color: Colors.white,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  const Text(
                    '@xiaowo',
                    style: TextStyle(
                        fontSize: 12, letterSpacing: .4, color: _muted),
                  ),
                  if (_bio.isNotEmpty)
                    GestureDetector(
                      onTap: () => _editValue('bio'),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _bio,
                          style: const TextStyle(
                              fontSize: 13, height: 1.8, color: _body),
                        ),
                      ),
                    )
                  else
                    _AddTextButton(
                      label: '写一句介绍',
                      onTap: () => _editValue('bio'),
                    ),
                  if (days >= 0)
                    GestureDetector(
                      onTap: () => _editValue('start'),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '第 $days 天  ·  从 $_since 开始',
                          style: const TextStyle(
                              fontSize: 10.5,
                              letterSpacing: .6,
                              color: _muted),
                        ),
                      ),
                    )
                  else
                    _AddTextButton(
                      label: '设一个起算日',
                      onTap: () => _editValue('start'),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildStats(int days) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
        child: Column(
          children: [
            const SizedBox(height: 2),
            Row(
              children: [
                _StatItem(value: days >= 0 ? '$days' : '—', label: '天'),
                _StatItem(value: '$_memoryCount', label: '记忆'),
                _StatItem(value: '$_diaryCount', label: '日记'),
                _StatItem(value: '$_photoCount', label: '照片'),
              ],
            ),
            const SizedBox(height: 14),
            Container(height: 1, color: _line),
          ],
        ),
      );

  Widget _buildWeatherAndMessages() => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _HomeCard(
              height: 132,
              onTap: _openWeather,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Kicker('WEATHER'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _weather,
                          style: const TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 29,
                            height: 1,
                            fontWeight: FontWeight.w300,
                            color: _ink,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFC7C7C5)),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    _weatherDescription,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11, height: 1.55, color: _muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _HomeCard(
              height: 132,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Kicker('MESSAGES'),
                  const SizedBox(height: 4),
                  if (_messages.isEmpty)
                    const Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '还没有消息',
                          style: TextStyle(fontSize: 11.5, color: _muted),
                        ),
                      ),
                    )
                  else
                    ..._messages.take(3).map((message) => _MessagePreview(
                          message: message,
                        )),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _buildQuoteAndPhotos() => _HomeCard(
        padding: const EdgeInsets.fromLTRB(16, 19, 16, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_quote.isNotEmpty)
              GestureDetector(
                onTap: () => _editValue('quote'),
                child: Text(
                  _quote,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: .1,
                    color: _ink,
                  ),
                ),
              )
            else ...[
              const Text(
                '这句话还没写。',
                style: TextStyle(fontSize: 12, height: 1.8, color: _muted),
              ),
              _AddTextButton(
                label: '写一句话',
                onTap: () => _editValue('quote'),
              ),
            ],
            const SizedBox(height: 14),
            if (_recentPhotoPaths.isEmpty)
              Row(
                children: List.generate(
                  3,
                  (index) => Expanded(
                    child: Container(
                      height: 62,
                      margin: EdgeInsets.only(right: index == 2 ? 0 : 8),
                      decoration: BoxDecoration(
                        color: _soft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.photo_outlined,
                          size: 19, color: Color(0xFFC0C0C0)),
                    ),
                  ),
                ),
              )
            else
              Row(
                children: List.generate(
                  _recentPhotoPaths.length,
                  (index) => Expanded(
                    child: GestureDetector(
                      onTap: () => _open('album'),
                      child: Container(
                        height: 62,
                        margin: EdgeInsets.only(
                            right: index == _recentPhotoPaths.length - 1 ? 0 : 8),
                        decoration: BoxDecoration(
                          color: _soft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.file(
                          File(_recentPhotoPaths[index]),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.photo_outlined,
                                  size: 19, color: Color(0xFFC0C0C0)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _buildRecentDiary() => _HomeCard(
        onTap: () => _open('diary'),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_latestDiary!.date}  ·  最近写过',
              style: const TextStyle(
                  fontSize: 9.5, letterSpacing: 1.3, color: _muted),
            ),
            const SizedBox(height: 8),
            Text(
              _latestDiary!.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13, height: 1.9, color: _body),
            ),
          ],
        ),
      );

  Widget _buildDock() => Container(
        height: 64 + MediaQuery.paddingOf(context).bottom,
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        decoration: BoxDecoration(
          color: _paper.withValues(alpha: .98),
          border: const Border(top: BorderSide(color: Color(0xFFEDEDEB))),
        ),
        child: Row(
          children: [
            _DockItem(
                icon: Icons.home_outlined,
                label: '首页',
                selected: true,
                onTap: () => _open('home')),
            _DockItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: '聊天',
                onTap: () => _open('chat')),
            _DockItem(
                icon: Icons.menu_book_outlined,
                label: '日记',
                onTap: () => _open('diary')),
            _DockItem(
                icon: Icons.tune_rounded,
                label: '设置',
                onTap: () => _open('settings')),
          ],
        ),
      );
}

class _HomeGlassBackdrop extends StatelessWidget {
  const _HomeGlassBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE3EBF0),
            Color(0xFFF3E6E1),
            Color(0xFFEDE7E9),
            Color(0xFFE2E8EC),
          ],
        ),
      ),
    );
  }
}

class _WeatherChip extends StatelessWidget {
  const _WeatherChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFEFEFED),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: Color(0xFF3A3A3C)),
      ),
    );
  }
}

class _HomeEditDialog extends StatefulWidget {
  const _HomeEditDialog({
    required this.initialValue,
    required this.title,
    required this.hint,
    required this.maxLines,
    required this.keyboardType,
  });

  final String initialValue;
  final String title;
  final String hint;
  final int maxLines;
  final TextInputType keyboardType;

  @override
  State<_HomeEditDialog> createState() => _HomeEditDialogState();
}

class _HomeEditDialogState extends State<_HomeEditDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 16, color: Color(0xFF1C1C1E)),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: widget.maxLines,
        keyboardType: widget.keyboardType,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle:
              const TextStyle(color: Color(0xFFBBBBBB), fontSize: 13),
          enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFFEDEDEB)),
          ),
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF1C1C1E)),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            '取消',
            style: TextStyle(color: Color(0xFF9C9C9A)),
          ),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(_controller.text.trim()),
          child: const Text(
            '保存',
            style: TextStyle(color: Color(0xFF1C1C1E)),
          ),
        ),
      ],
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.height,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final double? height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsStore.value.value;
    final material = settings.uiMaterial;
    final radius = BorderRadius.circular(settings.cornerRadius);
    final content = Padding(padding: padding, child: child);
    final card = material == UiMaterial.glass
        ? ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: settings.glassBlur, sigmaY: settings.glassBlur),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.42),
                  borderRadius: radius,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
                ),
                child: content,
              ),
            ),
          )
        : Container(
            decoration: BoxDecoration(
              color: material == UiMaterial.matte ? const Color(0xFFF0EFEC) : Colors.white,
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1C1C1E).withValues(alpha: material == UiMaterial.matte ? 0.04 : 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: content,
          );
    return SizedBox(
      width: double.infinity,
      height: height,
      child: onTap == null
          ? card
          : Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: card,
              ),
            ),
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Text(
        label,
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w500,
          letterSpacing: 1.8,
          color: Color(0xFF9C9C9A),
        ),
      );
}

class _StatItem extends StatelessWidget {
  const _StatItem({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Georgia',
                fontSize: 22,
                height: 1.1,
                color: Color(0xFF1C1C1E),
                fontWeight: FontWeight.w400,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9.5,
                letterSpacing: 1.4,
                color: Color(0xFF9C9C9A),
              ),
            ),
          ],
        ),
      );
}

class _AddTextButton extends StatelessWidget {
  const _AddTextButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F1EF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '+  $label',
              style: const TextStyle(fontSize: 11, color: Color(0xFF9C9C9A)),
            ),
          ),
        ),
      );
}

class _MessagePreview extends StatelessWidget {
  const _MessagePreview({required this.message});
  final _HomeMessage message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(
          children: [
            Container(
              width: 19,
              height: 19,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F1EF),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                message.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 11.5, height: 1.5, color: Color(0xFF3A3A3C)),
              ),
            ),
            if (message.time.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(
                message.time.length >= 5
                    ? message.time.substring(message.time.length - 5)
                    : message.time,
                style: const TextStyle(fontSize: 9, color: Color(0xFFC0C0C0)),
              ),
            ],
          ],
        ),
      );
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 21,
                  color: selected ? const Color(0xFF1C1C1E) : const Color(0xFF9C9C9A)),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9.5,
                  color: selected ? const Color(0xFF1C1C1E) : const Color(0xFF9C9C9A),
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
}

class _HomeMessage {
  const _HomeMessage({required this.text, required this.time});
  final String text;
  final String time;
}

class _HomeDiary {
  const _HomeDiary({required this.date, required this.text});
  final String date;
  final String text;
}


class _HomeClock extends StatefulWidget {
  const _HomeClock();

  @override
  State<_HomeClock> createState() => _HomeClockState();
}

class _HomeClockState extends State<_HomeClock> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clock =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final weekday = const [
      '星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'
    ][_now.weekday - 1];
    return Row(
      children: [
        Expanded(
          child: Text(
            clock,
            style: const TextStyle(
              fontFamily: 'Georgia',
              fontSize: 39,
              height: 1,
              fontWeight: FontWeight.w300,
              letterSpacing: -1.2,
              color: Color(0xFF1C1C1E),
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        Text(
          '${_now.year}年${_now.month}月${_now.day}日\n$weekday',
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontSize: 10.5,
            height: 1.65,
            letterSpacing: .7,
            color: Color(0xFF9C9C9A),
          ),
        ),
      ],
    );
  }
}
