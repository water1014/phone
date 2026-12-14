import 'dart:ui';

import 'package:flutter/material.dart';

import '../../app/app_settings.dart';

const _ink = Color(0xFF1C1C1E);
const _muted = Color(0xFF9C9C9A);
const _paper = Color(0xFFF6F6F4);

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
              Padding(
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
                          Text('界面材质', style: TextStyle(fontSize: 21, height: 1.1, fontWeight: FontWeight.w600, color: _ink)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    _previewCard(settings.uiMaterial),
                    const SizedBox(height: 20),
                    const Text('选择全站 UI 材质', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
                    const SizedBox(height: 6),
                    const Text('首页、卡片、弹层都会跟随变化', style: TextStyle(fontSize: 11, color: _muted)),
                    const SizedBox(height: 12),
                    _materialTile(context, settings, UiMaterial.plain, '纯白', '纯白卡片 + 极淡阴影，干净耐看'),
                    _materialTile(context, settings, UiMaterial.glass, '磨砂玻璃', '半透明白 + 背景模糊，通透有层次'),
                    _materialTile(context, settings, UiMaterial.matte, '雾面', '低饱和浅灰 + 细阴影，柔和安静'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewCard(String material) {
    return Container(
      height: 190,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDE6EC), Color(0xFFF1E4DF), Color(0xFFE8E4E0)],
        ),
      ),
      child: Center(
        child: _materialSurface(material, const SizedBox(width: 150, height: 76)),
      ),
    );
  }

  Widget _materialSurface(String material, Widget child) {
    switch (material) {
      case UiMaterial.glass:
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
              ),
              child: child,
            ),
          ),
        );
      case UiMaterial.matte:
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF0EFEC),
            borderRadius: BorderRadius.circular(18),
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
            borderRadius: BorderRadius.circular(18),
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
                if (selected)
                  const Icon(Icons.check_circle_rounded, size: 20, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
