import 'package:flutter/material.dart';

/// phone 黑白主题：以纯白、墨黑和中性灰构成层次。
/// 视觉基调：韩系黑白极简 + 纯白卡片淡阴影，去掉硬边框的原生感。
abstract final class AppColors {
  static const paper = Color(0xFFF6F6F4);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFEDEDEB);
  static const fill = Color(0xFFF1F1EF);
  static const ink = Color(0xFF1C1C1E);
  static const secondary = Color(0xFF616161);
  static const muted = Color(0xFF9C9C9A);
  static const accent = Color(0xFF1C1C1E);
  static const accentSoft = Color(0xFFEBEBE9);
  static const bubbleMe = Color(0xFFEFEFED);
  static const bubblePartner = Color(0xFFFFFFFF);
  static const blush = Color(0xFFF3F3F1);
  static const sky = Color(0xFFF1F1EF);
}

abstract final class AppRadii {
  static const small = 10.0;
  static const medium = 16.0;
  static const card = 20.0;
  static const hero = 24.0;
  static const pill = 999.0;
}

abstract final class AppSpace {
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 18.0;
  static const x5 = 24.0;
  static const x6 = 32.0;
}

abstract final class AppTheme {
  static ThemeData get light => _build(
        brightness: Brightness.light,
        scaffold: AppColors.paper,
        surface: AppColors.card,
        foreground: AppColors.ink,
      );

  static ThemeData get dark => _build(
        brightness: Brightness.dark,
        scaffold: const Color(0xFF111112),
        surface: const Color(0xFF1C1C1E),
        foreground: const Color(0xFFF3F3F1),
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color scaffold,
    required Color surface,
    required Color foreground,
  }) {
    final isLight = brightness == Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: brightness,
      surface: surface,
    ).copyWith(
      primary: isLight ? const Color(0xFF1C1C1E) : const Color(0xFFF1F1EF),
      onPrimary: isLight ? Colors.white : const Color(0xFF171717),
      secondary: isLight ? const Color(0xFF616161) : const Color(0xFFBDBDBC),
      outline: isLight ? AppColors.line : const Color(0xFF3B3B3D),
    );

    // 卡片：纯白 + 极淡阴影，不描边，去掉原生 Material 的硬边框味。
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.card),
    );
    final shadow = isLight
        ? [
            BoxShadow(
              color: const Color(0xFF1C1C1E).withValues(alpha: 0.05),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ]
        : <BoxShadow>[];

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      fontFamily: 'sans-serif',
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dividerColor: isLight ? AppColors.line : const Color(0xFF363638),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        foregroundColor: foreground,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: foreground, fontSize: 17, fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      iconTheme: IconThemeData(color: foreground),
      textTheme: (isLight ? Typography.blackCupertino : Typography.whiteCupertino)
          .apply(bodyColor: foreground, displayColor: foreground),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight ? AppColors.fill : const Color(0xFF29292B),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.hero),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.hero),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.hero),
          borderSide: BorderSide(
            color: isLight ? AppColors.accent : const Color(0xFFBDBDBC),
            width: 1,
          ),
        ),
      ),
    );
  }
}
