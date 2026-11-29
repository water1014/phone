import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../chat/chat_memory_store.dart';

class MemoryItem {
  const MemoryItem({required this.id, required this.title, required this.meta});
  final String id;
  final String title;
  final String meta;
}

class CurtainStrand {
  const CurtainStrand({required this.zh, required this.en, this.drops = const [], this.awaitingRain = false});
  final String zh;
  final String en;
  final List<MemoryItem> drops;
  final bool awaitingRain;
}

class MemoryCurtainPage extends StatelessWidget {
  const MemoryCurtainPage({super.key, required this.records, required this.onOpenMemory, required this.onAddPeople});
  final List<ChatMemoryRecord> records;
  final ValueChanged<String> onOpenMemory;
  final VoidCallback onAddPeople;

  List<CurtainStrand> _strands() {
    List<MemoryItem> select(bool Function(ChatMemoryRecord) test) => records.where(test).take(7).map((r) {
      final date = r.sourceCreatedAt;
      final dateText = r.sourceConversationId.isEmpty ? '手动收藏' : '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      return MemoryItem(id: r.id, title: r.content.replaceAll('\n', ' ').trim(), meta: '${r.pending ? '待确认 · ' : ''}${r.category} · $dateText');
    }).toList();
    return [
      CurtainStrand(zh: '核　心', en: 'CORE', drops: select((r) => r.category == '重要约定' || r.category == '偏好习惯')),
      CurtainStrand(zh: '事　实', en: 'FACT', drops: select((r) => r.category == '个人信息')),
      CurtainStrand(zh: '流　水', en: 'FLOW', drops: select((r) => r.category == '共同回忆')),
      CurtainStrand(zh: '沉　淀', en: 'SEDIMENT', drops: select((r) => r.category == '重要记忆' || r.pending)),
      CurtainStrand(zh: '人', en: 'PEOPLE', awaitingRain: true),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF080A0E),
    appBar: AppBar(
      backgroundColor: const Color(0xFF0D0E12),
      foregroundColor: const Color(0xFFECE5D7),
      elevation: 0,
      title: const Text('记忆水帘', style: TextStyle(fontSize: 16, letterSpacing: 2)),
      centerTitle: true,
    ),
    body: SafeArea(
      top: false,
      child: MemoryCurtain(
        strands: _strands(),
        onMemoryTap: onOpenMemory,
        onAddPeople: onAddPeople,
      ),
    ),
  );
}

class _CurtainDrop {
  const _CurtainDrop({required this.item, required this.x, required this.y, required this.strand});
  final MemoryItem item;
  final double x, y;
  final int strand;
}

class MemoryCurtain extends StatefulWidget {
  const MemoryCurtain({super.key, required this.strands, required this.onMemoryTap, required this.onAddPeople});
  final List<CurtainStrand> strands;
  final ValueChanged<String> onMemoryTap;
  final VoidCallback onAddPeople;

  @override
  State<MemoryCurtain> createState() => _MemoryCurtainState();
}

class _MemoryCurtainState extends State<MemoryCurtain> with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  int? _selectedStrand;
  int? _selectedDrop;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  }

  List<_CurtainDrop> _drops() {
    final result = <_CurtainDrop>[];
    for (var s = 0; s < widget.strands.length; s++) {
      final strand = widget.strands[s];
      for (var d = 0; d < strand.drops.length; d++) {
        result.add(_CurtainDrop(item: strand.drops[d], x: 140 + s * 170.0, y: 138 + (d % 5) * 76.0, strand: s));
      }
    }
    return result;
  }

  void _tap(TapUpDetails details, Size size) {
    final x = details.localPosition.dx / size.width * 960;
    final y = details.localPosition.dy / size.height * 560;
    final strands = widget.strands;
    for (var i = 0; i < strands.length; i++) {
      final sx = 140 + i * 170.0;
      if (strands[i].awaitingRain && (x - sx).abs() < 65 && (y - 245).abs() < 90) {
        widget.onAddPeople();
        return;
      }
    }
    for (final drop in _drops()) {
      if ((x - drop.x).abs() < 28 && (y - drop.y).abs() < 30) {
        widget.onMemoryTap(drop.item.id);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final width = constraints.maxWidth;
    final height = width * 560 / 960;
    final size = Size(width, height);
    final total = widget.strands.fold<int>(0, (sum, s) => sum + s.drops.length);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
        child: Row(children: [
          const Text('THE MEMORY CURTAIN', style: TextStyle(fontSize: 9, letterSpacing: 2.4, color: Color(0xFF9B927F))),
          const Spacer(),
          Text('$total 颗水珠', style: const TextStyle(fontSize: 10, color: Color(0xFFB7AD9B))),
        ]),
      ),
      Expanded(child: Center(child: SingleChildScrollView(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _tap(details, size),
          child: SizedBox(
            width: width,
            height: height,
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, _) => CustomPaint(
                painter: _CurtainPainter(strands: widget.strands, drops: _drops(), phase: _animation.value),
              ),
            ),
          ),
        ),
      ))),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Text('轻触一颗水珠，重新打开那段记忆', style: TextStyle(fontSize: 10, color: Color(0xFF8F887A), letterSpacing: .5)),
      ),
    ]);
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }
}

class _CurtainPainter extends CustomPainter {
  const _CurtainPainter({required this.strands, required this.drops, required this.phase});
  final List<CurtainStrand> strands;
  final List<_CurtainDrop> drops;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 960, size.height / 560);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 960, 560), Paint()..shader = const RadialGradient(
      center: Alignment(0, -.2), radius: 1.15,
      colors: [Color(0xFF242019), Color(0xFF101116), Color(0xFF07080C)],
    ).createShader(const Rect.fromLTWH(0, 0, 960, 560)));
    canvas.drawCircle(const Offset(480, 250), 230, Paint()..shader = const RadialGradient(
      colors: [Color(0x30F5C98F), Color(0x0CF5C98F), Color(0x00F5C98F)],
    ).createShader(const Rect.fromCircle(center: Offset(480, 250), radius: 230)));
    canvas.drawLine(const Offset(75, 76), const Offset(885, 76), Paint()..color = const Color(0x44E9DDC7)..strokeWidth = 1);
    _text(canvas, '水帘', 18, const Color(0xFFE9E0D0), const Offset(35, 20), spacing: 7);
    _text(canvas, 'MEMORIES, HELD IN WATER', 8, const Color(0x778F887A), const Offset(37, 49), spacing: 2);
    for (var i = 0; i < strands.length; i++) {
      final x = 140 + i * 170.0;
      final sway = math.sin(phase * math.pi * 2 + i * 1.2) * 4.5;
      canvas.drawLine(Offset(x, 76), Offset(x + sway, 495), Paint()..color = const Color(0x39E9DDC7)..strokeWidth = 1);
      _text(canvas, strands[i].zh, 12, const Color(0xFFD8CFBD), Offset(x - 20, 34), spacing: 2);
      _text(canvas, strands[i].en, 8, const Color(0x778F887A), Offset(x - 18, 55), spacing: 1.4);
      if (strands[i].awaitingRain) {
        final center = Offset(x, 250);
        final paint = Paint()..color = const Color(0x77E9D7B5)..style = PaintingStyle.stroke..strokeWidth = 1;
        canvas.drawCircle(center, 16 + math.sin(phase * math.pi * 2) * 2, paint);
        canvas.drawCircle(center, 25 + math.sin(phase * math.pi * 2) * 3, paint..color = const Color(0x338F887A));
        _text(canvas, '待 雨', 10, const Color(0x99D8CFBD), Offset(x - 14, 282), spacing: 2);
      }
    }
    for (final drop in drops) {
      final sway = math.sin(phase * math.pi * 2 + drop.strand) * 4;
      final center = Offset(drop.x + sway, drop.y);
      canvas.drawCircle(center, 15, Paint()..color = const Color(0x22F5D6A7)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
      canvas.drawCircle(center, 7, Paint()..shader = const RadialGradient(
        center: Alignment(-.35, -.4), colors: [Colors.white, Color(0x99EADFCB), Color(0x6689A0AD)],
      ).createShader(Rect.fromCircle(center: center, radius: 7)));
      canvas.drawCircle(center.translate(-2, -2), 1.5, Paint()..color = Colors.white);
    }
    canvas.drawOval(const Rect.fromCenter(center: Offset(480, 525), width: 650, height: 38), Paint()..shader = const RadialGradient(
      colors: [Color(0x1DF5D6A7), Color(0x00F5D6A7)],
    ).createShader(const Rect.fromCircle(center: Offset(480, 525), radius: 325)));
    canvas.restore();
  }

  void _text(Canvas canvas, String value, double size, Color color, Offset offset, {double spacing = 0}) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: TextStyle(fontSize: size, color: color, letterSpacing: spacing)),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _CurtainPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.strands != strands || oldDelegate.drops != drops;
}
