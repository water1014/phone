import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ink = Color(0xFF202124);
const _muted = Color(0xFF858A92);
const _line = Color(0xFFE7E8EC);
const _channel = MethodChannel('com.water1014.xiaowo/device_control');
const _key = 'xiaowo.app_icon.selected';

class AppIconSettingsPage extends StatefulWidget {
  const AppIconSettingsPage({super.key});
  @override
  State<AppIconSettingsPage> createState() => _AppIconSettingsPageState();
}

class _AppIconSettingsPageState extends State<AppIconSettingsPage> {
  static const choices = [
    ('bellflower', '铃兰', '自然垂落的花枝', false),
    ('lotus', '荷花', '舒展的东方花形', false),
    ('minimal', '单线花', '几何感极简线稿', false),
    ('dark', '夜色', '黑底白色线稿', true),
  ];
  String selected = 'bellflower';
  bool loading = true;
  bool changing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key) ?? 'bellflower';
    if (!mounted) return;
    setState(() {
      selected = choices.any((item) => item.$1 == saved) ? saved : 'bellflower';
      loading = false;
    });
  }

  Future<void> _select(String id) async {
    if (changing || selected == id) return;
    setState(() => changing = true);
    try {
      if (Platform.isAndroid) {
        final ok = await _channel.invokeMethod<bool>('setAppIcon', {'iconId': id});
        if (ok != true) throw PlatformException(code: 'ICON_CHANGE_FAILED');
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, id);
      if (!mounted) return;
      setState(() => selected = id);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('桌面图标已切换，启动器可能需要片刻刷新'),
        behavior: SnackBarBehavior.floating,
      ));
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('切换失败：' + (e.message ?? e.code))),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$e')),
      );
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF2F2F7),
    appBar: AppBar(
      backgroundColor: const Color(0xFFF2F2F7),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      title: const Text('App 图标', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
    ),
    body: loading
      ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
      : ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: _line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('选择你的桌面图标', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
                const SizedBox(height: 5),
                const Text('选择后会同步切换 Android 桌面启动图标，不会影响聊天记录或本地数据。', style: TextStyle(fontSize: 11, height: 1.6, color: _muted)),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: choices.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .9),
                  itemBuilder: (context, index) {
                    final item = choices[index];
                    final active = selected == item.$1;
                    return InkWell(
                      onTap: changing ? null : () => _select(item.$1),
                      borderRadius: BorderRadius.circular(13),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13), border: Border.all(color: active ? _ink : _line, width: active ? 1.5 : 1)),
                        child: Column(children: [
                          Expanded(child: Center(child: Container(
                            width: 92, height: 92,
                            decoration: BoxDecoration(
                              color: item.$4 ? const Color(0xFF171717) : Colors.white,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: item.$4 ? const Color(0xFF171717) : const Color(0xFFE7E7E7)),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 12, offset: const Offset(0, 4))],
                            ),
                            child: CustomPaint(painter: _MarkPainter(item.$1)),
                          ))),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(child: Text(item.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _ink))),
                            if (active) const Icon(Icons.check_circle_rounded, size: 16, color: _ink),
                          ]),
                          const SizedBox(height: 3),
                          Align(alignment: Alignment.centerLeft, child: Text(item.$3, style: const TextStyle(fontSize: 10, color: _muted))),
                        ]),
                      ),
                    );
                  },
                ),
              ]),
            ),
            const SizedBox(height: 14),
            Text(changing ? '正在切换图标…' : '部分桌面启动器会缓存图标，切换后可能需要返回桌面或稍等片刻。', style: const TextStyle(fontSize: 10, height: 1.6, color: _muted)),
          ],
        ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.kind);
  final String kind;
  @override
  void paint(Canvas canvas, Size size) {
    final color = kind == 'dark' ? Colors.white : const Color(0xFF171717);
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.0..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 108, size.height / 108);
    if (kind == 'bellflower' || kind == 'dark') {
      canvas.drawPath(Path()..moveTo(53,15)..cubicTo(55,34,50,49,44,65)..cubicTo(40,77,35,87,27,94), p);
      canvas.drawPath(Path()..moveTo(45,55)..cubicTo(27,42,17,54,20,73)..cubicTo(31,71,42,64,45,55), p);
      for (final item in [[51.0,35.0,69.0,39.0],[49.0,49.0,76.0,54.0],[44.0,64.0,69.0,70.0]]) {
        canvas.drawPath(Path()..moveTo(item[0],item[1])..quadraticBezierTo(item[2]-4,item[1]+1,item[2],item[3]), p);
        final x=item[2], y=item[3];
        canvas.drawPath(Path()..moveTo(x-7,y-1)..cubicTo(x-11,y+5,x-9,y+13,x,y+15)..cubicTo(x+9,y+13,x+11,y+5,x+7,y-1), p);
      }
    } else if (kind == 'lotus') {
      final path=Path()
        ..moveTo(54,87)..cubicTo(22,69,23,42,54,18)..cubicTo(85,42,86,69,54,87)
        ..moveTo(54,87)..cubicTo(34,60,38,35,54,18)..cubicTo(70,35,74,60,54,87)
        ..moveTo(54,87)..cubicTo(19,86,12,70,19,56)..cubicTo(34,57,47,70,54,87)
        ..moveTo(54,87)..cubicTo(89,86,96,70,89,56)..cubicTo(74,57,61,70,54,87)
        ..moveTo(29,94)..quadraticBezierTo(54,101,79,94);
      canvas.drawPath(path,p);
    } else {
      final path=Path()
        ..moveTo(54,18)..cubicTo(38,28,34,40,54,56)..cubicTo(74,40,70,28,54,18)
        ..moveTo(54,56)..cubicTo(27,43,20,58,31,74)..cubicTo(41,85,51,72,54,56)
        ..moveTo(54,56)..cubicTo(81,43,88,58,77,74)..cubicTo(67,85,57,72,54,56)
        ..moveTo(54,56)..cubicTo(54,72,50,85,42,94);
      canvas.drawPath(path,p);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => oldDelegate.kind != kind;
}
