import 'dart:ui';

import 'package:flutter/material.dart';

import '../../app/app_settings.dart';

const _ink = Color(0xFF1C1C1E);
const _muted = Color(0xFF9C9C9A);
const _paper = Color(0xFFF6F6F4);
const _soft = Color(0xFFF0EFEC);

class UiBeautifyPage extends StatelessWidget {
  const UiBeautifyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: ValueListenableBuilder<AppSettings>(
          valueListenable: AppSettingsStore.value,
          builder: (context, settings, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 30),
                  children: [
                    _previewCard(settings),
                    const SizedBox(height: 22),
                    _sectionTitle('界面材质', '全站卡片、弹层、侧栏都跟着变'),
                    _materialTile(context, settings, UiMaterial.plain, '纯白', '纯白卡片 + 极淡阴影，干净耐看'),
                    _materialTile(context, settings, UiMaterial.glass, '磨砂玻璃', '半透明白 + 背景模糊，通透有层次'),
                    _materialTile(context, settings, UiMaterial.matte, '雾面', '低饱和浅灰 + 细阴影，柔和安静'),
                    const SizedBox(height: 22),
                    _sectionTitle('磨砂强度', '仅磨砂玻璃生效，越大越朦胧'),
                    _options(
                      labels: const ['轻', '标准', '重'],
                      values: const [10.0, 18.0, 26.0],
                      current: settings.glassBlur,
                      onPick: (v) => AppSettingsStore.update(settings.copyWith(glassBlur: v)),
                    ),
                    const SizedBox(height: 22),
                    _sectionTitle('圆角', '卡片和弹层的圆角大小'),
                    _options(
                      labels: const ['小', '中', '大'],
                      values: const [12.0, 18.0, 24.0],
                      current: settings.cornerRadius,
                      onPick: (v) => AppSettingsStore.update(settings.copyWith(cornerRadius: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(13, 8, 18, 12),
        child: Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 28, color: _ink),
            ),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('UI MATERIAL', style: TextStyle(fontSize: 9, letterSpacing: 1.8, fontWeight: FontWeight.w700, color: _muted)),
                  SizedBox(height: 4),
                  Text('美化', style: TextStyle(fontSize: 21, height: 1.1, fontWeight: FontWeight.w600, color: _ink)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _sectionTitle(String title, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 3),
            Text(hint, style: const TextStyle(fontSize: 11, color: _muted)),
          ],
        ),
      );

  Widget _previewCard(AppSettings settings) {
    return Container(
      height: 172,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDE6EC), Color(0xFFF1E4DF), Color(0xFFE8E4E0)],
        ),
      ),
      child: Center(
        child: _surface(settings, const SizedBox(width: 168, height: 78)),
      ),
    );
  }

  Widget _surface(AppSettings settings, Widget child) {
    final radius = BorderRadius.circular(settings.cornerRadius);
    switch (settings.uiMaterial) {
      case UiMaterial.glass:
        return ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: settings.glassBlur, sigmaY: settings.glassBlur),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.42),
                borderRadius: radius,
                border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
              ),
              child: child,
            ),
          ),
        );
      case UiMaterial.matte:
        return Container(
          decoration: BoxDecoration(
            color: _soft,
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1C1C1E).withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: child,
        );
      default:
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1C1C1E).withValues(alpha: 0.06),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        );
    }
  }

  Widget _materialTile(
    BuildContext context,
    AppSettings settings,
    String value,
    String title,
    String subtitle,
  ) {
    final selected = settings.uiMaterial == value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? Colors.white : const Color(0xFFEDECEA),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => AppSettingsStore.update(settings.copyWith(uiMaterial: value)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? _ink : const Color(0xFFE2E1DF)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
                      const SizedBox(height: 3),
                      Text(subtitle, style: const TextStyle(fontSize: 11, color: _muted)),
                    ],
                  ),
                ),
                if (selected) const Icon(Icons.check_circle_rounded, size: 20, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _options({
    required List<String> labels,
    required List<double> values,
    required double current,
    required ValueChanged<double> onPick,
  }) =>
      Row(
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == values.length - 1 ? 0 : 8),
                child: _OptionChip(
                  label: labels[i],
                  selected: (current - values[i]).abs() < 0.5,
                  onTap: () => onPick(values[i]),
                ),
              ),
            ),
        ],
      );
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? _ink : Colors.white,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Container(
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: selected ? _ink : const Color(0xFFE2E1DF)),
            ),
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: selected ? Colors.white : _ink),
            ),
          ),
        ),
      );
}
