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
  const CurtainStrand({
    required this.zh,
    required this.en,
    this.drops = const [],
    this.awaitingRain = false,
  });
  final String zh;
  final String en;
  final List<MemoryItem> drops;
  final bool awaitingRain;
}

class MemoryCurtainPage extends StatelessWidget {
  const MemoryCurtainPage({
    super.key,
    required this.records,
    required this.onOpenMemory,
    required this.onAddPeople,
  });

  final List<ChatMemoryRecord> records;
  final ValueChanged<String> onOpenMemory;
  final VoidCallback onAddPeople;

  List<CurtainStrand> _strands() {
    List<MemoryItem> select(bool Function(ChatMemoryRecord) test) {
      return records.where(test).map((record) {
        final date = record.sourceCreatedAt;
        final dateText = record.sourceConversationId.isEmpty
            ? '手动收藏'
            : '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
        return MemoryItem(
          id: record.id,
          title: record.content.replaceAll('\n', ' ').trim(),
          meta: '${record.pending ? '待确认 · ' : ''}${record.category} · $dateText',
        );
      }).toList();
    }

    return [
      CurtainStrand(zh: '约定', en: 'PROMISES', drops: select((r) => r.category == '重要约定')),
      CurtainStrand(zh: '偏好', en: 'PREFERENCES', drops: select((r) => r.category == '偏好习惯')),
      CurtainStrand(zh: '日常', en: 'MOMENTS', drops: select((r) => r.category == '共同回忆')),
      CurtainStrand(zh: '沉淀', en: 'KEEPSAKES', drops: select((r) => r.category == '重要记忆' || r.pending)),
      CurtainStrand(zh: '关于你', en: 'ABOUT YOU', drops: select((r) => r.category == '个人信息'), awaitingRain: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final total = records.length;
    final confirmed = records.where((record) => !record.pending).length;
    final pending = records.where((record) => record.pending).length;
    return Scaffold(
      backgroundColor: const Color(0xFF080F17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF080F17),
        foregroundColor: const Color(0xFFE7F0F1),
        elevation: 0,
        title: const Text(
          '记忆水帘',
          style: TextStyle(fontSize: 16, letterSpacing: 1.5, fontWeight: FontWeight.w500),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: MemoryCurtain(
          strands: _strands(),
          total: total,
          confirmed: confirmed,
          pending: pending,
          onMemoryTap: onOpenMemory,
          onAddPeople: onAddPeople,
        ),
      ),
    );
  }
}

class _CurtainDrop {
  const _CurtainDrop({
    required this.item,
    required this.x,
    required this.y,
    required this.strand,
  });
  final MemoryItem item;
  final double x;
  final double y;
  final int strand;
}

class MemoryCurtain extends StatefulWidget {
  const MemoryCurtain({
    super.key,
    required this.strands,
    required this.total,
    required this.confirmed,
    required this.pending,
    required this.onMemoryTap,
    required this.onAddPeople,
  });

  final List<CurtainStrand> strands;
  final int total;
  final int confirmed;
  final int pending;
  final ValueChanged<String> onMemoryTap;
  final VoidCallback onAddPeople;

  @override
  State<MemoryCurtain> createState() => _MemoryCurtainState();
}

class _MemoryCurtainState extends State<MemoryCurtain>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;

  static const _ink = Color(0xFFE8F1F1);
  static const _muted = Color(0xFF91A4AA);
  static const _accent = Color(0xFF9BCBC9);

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  List<_CurtainDrop> _drops(double stageWidth) {
    final result = <_CurtainDrop>[];
    final columnWidth = stageWidth / widget.strands.length;
    for (var strandIndex = 0; strandIndex < widget.strands.length; strandIndex++) {
      final strand = widget.strands[strandIndex];
      final x = columnWidth * (strandIndex + .5);
      for (var dropIndex = 0; dropIndex < strand.drops.length && dropIndex < 4; dropIndex++) {
        result.add(_CurtainDrop(
          item: strand.drops[dropIndex],
          x: x,
          y: 84 + dropIndex * 45.0,
          strand: strandIndex,
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final stageWidth = (width - 36).clamp(240.0, 720.0).toDouble();
      final stageHeight = (stageWidth * .9).clamp(270.0, 340.0).toDouble();
      final columnWidth = stageWidth / widget.strands.length;
      final drops = _drops(stageWidth);
      return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 34),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A QUIET PLACE TO KEEP',
              style: TextStyle(
                color: Color(0xFF8DA8AC),
                fontSize: 9,
                letterSpacing: 2.8,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '那些被记住的，\n会在这里慢慢发光。',
              style: TextStyle(
                color: _ink,
                fontSize: 25,
                height: 1.45,
                fontWeight: FontWeight.w400,
                letterSpacing: .3,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '${widget.total} 颗记忆水滴',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(width: 12),
                Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFF56777D), shape: BoxShape.circle)),
                const SizedBox(width: 12),
                Text('${widget.confirmed} 已收藏', style: const TextStyle(color: _muted, fontSize: 11)),
                const SizedBox(width: 10),
                Text('${widget.pending} 待确认', style: const TextStyle(color: Color(0xFFC6A982), fontSize: 11)),
              ],
            ),
            const SizedBox(height: 22),
            Container(
              height: stageHeight,
              width: stageWidth,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: const Color(0x263B6870)),
                boxShadow: const [
                  BoxShadow(color: Color(0x22000000), blurRadius: 28, offset: Offset(0, 16)),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _animation,
                      builder: (context, _) => CustomPaint(
                        painter: _WaterCurtainPainter(phase: _animation.value),
                      ),
                    ),
                  ),
                  for (var i = 0; i < widget.strands.length; i++)
                    Positioned(
                      top: 17,
                      left: columnWidth * i,
                      width: columnWidth,
                      child: Column(
                        children: [
                          Text(
                            widget.strands[i].zh,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFD8E5E3),
                              fontSize: 9,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.strands[i].en,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0x718DA8AC),
                              fontSize: 5.5,
                              letterSpacing: .8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final drop in drops)
                    Positioned(
                      left: drop.x - 16,
                      top: drop.y - 16,
                      width: 32,
                      height: 38,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onMemoryTap(drop.item.id),
                        child: Tooltip(
                          message: drop.item.title,
                          child: AnimatedBuilder(
                            animation: _animation,
                            builder: (context, _) => Transform.translate(
                              offset: Offset(
                                math.sin(_animation.value * math.pi * 2 + drop.strand) * 2,
                                math.cos(_animation.value * math.pi * 2 + drop.strand * .7) * 2,
                              ),
                              child: CustomPaint(
                                painter: _WaterDropPainter(
                                  phase: _animation.value,
                                  tint: drop.strand == 3
                                      ? const Color(0xFFC6A982)
                                      : const Color(0xFF9BCBC9),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  for (var i = 0; i < widget.strands.length; i++)
                    if (widget.strands[i].awaitingRain && widget.strands[i].drops.isEmpty)
                      Positioned(
                        left: columnWidth * (i + .5) - 17,
                        top: stageHeight * .69,
                        width: 34,
                        height: 42,
                        child: GestureDetector(
                          onTap: widget.onAddPeople,
                          child: CustomPaint(
                            painter: _WaterDropPainter(
                              phase: _animation.value,
                              tint: const Color(0xFFC6A982),
                              plus: true,
                            ),
                          ),
                        ),
                      ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 13,
                    child: Text(
                      'TOUCH A DROP TO RETURN',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: const Color(0xFFB5C9C8).withValues(alpha: .48),
                        fontSize: 7,
                        letterSpacing: 2.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            const Row(
              children: [
                Text(
                  '水滴收藏',
                  style: TextStyle(color: _ink, fontSize: 16, fontWeight: FontWeight.w500),
                ),
                Spacer(),
                Text(
                  'MEMORY NOTES',
                  style: TextStyle(color: Color(0xFF71878D), fontSize: 8, letterSpacing: 1.8),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < widget.strands.length; i++)
              _buildStrandNotes(widget.strands[i], i),
          ],
        ),
      );
    });
  }

  Widget _buildStrandNotes(CurtainStrand strand, int index) {
    if (strand.drops.isEmpty && !strand.awaitingRain) return const SizedBox.shrink();
    final tint = index == 3 ? const Color(0xFFC6A982) : _accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle, boxShadow: [BoxShadow(color: tint.withValues(alpha: .45), blurRadius: 7)]),
              ),
              const SizedBox(width: 9),
              Text(strand.zh, style: const TextStyle(color: _ink, fontSize: 12, fontWeight: FontWeight.w500)),
              const SizedBox(width: 8),
              Text(strand.en, style: const TextStyle(color: Color(0xFF71878D), fontSize: 8, letterSpacing: 1.3)),
              const Spacer(),
              Text('${strand.drops.length}', style: const TextStyle(color: Color(0xFF71878D), fontSize: 10)),
            ],
          ),
          const SizedBox(height: 9),
          if (strand.drops.isEmpty && strand.awaitingRain)
            InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: widget.onAddPeople,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                decoration: BoxDecoration(
                  color: const Color(0xFF101D26),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0x335B777B)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.add_rounded, color: Color(0xFFC6A982), size: 17),
                    SizedBox(width: 9),
                    Text('添加关于你的信息', style: TextStyle(color: Color(0xFFB8C7C7), fontSize: 11)),
                    Spacer(),
                    Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF60757A), size: 11),
                  ],
                ),
              ),
            )
          else
            ...strand.drops.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Material(
                color: const Color(0xFF101A23),
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => widget.onMemoryTap(item.id),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0x222D5960)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tint.withValues(alpha: .10),
                            border: Border.all(color: tint.withValues(alpha: .24)),
                          ),
                          child: Icon(Icons.water_drop_rounded, size: 12, color: tint),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title.isEmpty ? '未命名记忆' : item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFDCE6E5), fontSize: 11, height: 1.5),
                              ),
                              const SizedBox(height: 4),
                              Text(item.meta, style: const TextStyle(color: Color(0xFF71878D), fontSize: 9)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF627A80), size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            )),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }
}

class _WaterCurtainPainter extends CustomPainter {
  const _WaterCurtainPainter({required this.phase});
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF142630),
            Color(0xFF0D1A24),
            Color(0xFF09131D),
          ],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(.48, .24),
          radius: .9,
          colors: [
            Color(0x334D8D91),
            Color(0x0C4D8D91),
            Color(0x004D8D91),
          ],
        ).createShader(rect),
    );

    final topGlow = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0x5577B9B7),
          Color(0x1177B9B7),
          Color(0x0077B9B7),
        ],
      ).createShader(Rect.fromCircle(
        center: Offset(size.width * .5, 0),
        radius: size.width * .62,
      ));
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * .5, 2), width: size.width * 1.2, height: 42),
      topGlow,
    );
    canvas.drawLine(
      const Offset(0, 39),
      Offset(size.width, 39),
      Paint()
        ..color = const Color(0x557DB4B4)
        ..strokeWidth = 1,
    );

    final strandCount = (size.width / 5.2).round().clamp(38, 90).toInt();
    for (var i = 0; i < strandCount; i++) {
      final x = size.width * i / (strandCount - 1);
      final t = i / strandCount;
      final sway = math.sin(phase * math.pi * 2 + i * .29);
      final path = Path()
        ..moveTo(x, 40)
        ..cubicTo(
          x + sway * 5 + math.sin(i * .6) * 3,
          size.height * .28,
          x - sway * 8 + math.cos(i * .31) * 4,
          size.height * .68,
          x + math.sin(phase * math.pi * 2 + i * .17) * 5,
          size.height - 18,
        );
      final alpha = (0.12 + (math.sin(i * .41) + 1) * .07).clamp(.08, .28).toDouble();
      final color = i % 7 == 0 ? const Color(0xFFB9C9B6) : const Color(0xFF80BFC0);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = i % 5 == 0 ? 1.15 : .55
          ..color = color.withValues(alpha: alpha)
          ..strokeCap = StrokeCap.round,
      );
      if (i % 6 == 0) {
        final glintY = size.height * (.34 + (i % 4) * .11);
        final glintX = x + sway * 3;
        canvas.drawCircle(
          Offset(glintX, glintY),
          1.1,
          Paint()..color = const Color(0x99D4E9E1).withValues(alpha: .28 + t * .1),
        );
      }
    }

    final bottom = Rect.fromCenter(
      center: Offset(size.width * .5, size.height - 2),
      width: size.width * .95,
      height: 54,
    );
    canvas.drawOval(
      bottom,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x335C999B),
            Color(0x115C999B),
            Color(0x005C999B),
          ],
        ).createShader(bottom),
    );
    for (var i = 0; i < 4; i++) {
      final y = size.height - 12 + i * 4.0;
      final wave = Path()
        ..moveTo(0, y)
        ..quadraticBezierTo(size.width * .5, y - 5 + math.sin(phase * math.pi * 2 + i) * 2, size.width, y);
      canvas.drawPath(
        wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65
          ..color = const Color(0x337DB4B4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaterCurtainPainter oldDelegate) => oldDelegate.phase != phase;
}

class _WaterDropPainter extends CustomPainter {
  const _WaterDropPainter({
    required this.phase,
    required this.tint,
    this.plus = false,
  });

  final double phase;
  final Color tint;
  final bool plus;

  @override
  void paint(Canvas canvas, Size size) {
    final pulse = .92 + math.sin(phase * math.pi * 2) * .06;
    final path = Path()
      ..moveTo(size.width * .5, size.height * .06)
      ..cubicTo(size.width * .42, size.height * .22, size.width * .12, size.height * .48, size.width * .16, size.height * .68)
      ..cubicTo(size.width * .19, size.height * .91, size.width * .36, size.height, size.width * .5, size.height)
      ..cubicTo(size.width * .68, size.height, size.width * .86, size.height * .86, size.width * .85, size.height * .67)
      ..cubicTo(size.width * .84, size.height * .47, size.width * .58, size.height * .21, size.width * .5, size.height * .06)
      ..close();
    canvas.save();
    canvas.translate(size.width * (1 - pulse) / 2, size.height * (1 - pulse) / 2);
    canvas.scale(pulse);
    canvas.drawPath(
      path,
      Paint()
        ..color = tint.withValues(alpha: .13)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFE7F4ED).withValues(alpha: .92),
            tint.withValues(alpha: .8),
            tint.withValues(alpha: .28),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = const Color(0xBFE8F4EC),
    );
    canvas.drawCircle(
      Offset(size.width * .39, size.height * .35),
      2,
      Paint()..color = Colors.white.withValues(alpha: .82),
    );
    if (plus) {
      final plusPaint = Paint()
        ..color = const Color(0xFF263D40)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(size.width * .5, size.height * .57),
        Offset(size.width * .5, size.height * .78),
        plusPaint,
      );
      canvas.drawLine(
        Offset(size.width * .34, size.height * .675),
        Offset(size.width * .66, size.height * .675),
        plusPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WaterDropPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.tint != tint || oldDelegate.plus != plus;
}
