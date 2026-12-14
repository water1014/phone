import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 全局 UI 材质：
/// - plain：纯白卡片 + 淡阴影
/// - glass：磨砂玻璃（半透明白 + 背景模糊）
/// - matte：雾面（低饱和浅灰 + 细阴影）
abstract final class UiMaterial {
  static const plain = 'plain';
  static const glass = 'glass';
  static const matte = 'matte';
  static const values = [plain, glass, matte];
}

@immutable
class AppSettings {
  const AppSettings({this.themeMode = 'system', this.fontScale = 1.0, this.uiMaterial = UiMaterial.plain});

  final String themeMode;
  final double fontScale;
  final String uiMaterial;

  AppSettings copyWith({String? themeMode, double? fontScale, String? uiMaterial}) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    fontScale: fontScale ?? this.fontScale,
    uiMaterial: uiMaterial ?? this.uiMaterial,
  );
}

abstract final class AppSettingsStore {
  static final ValueNotifier<AppSettings> value = ValueNotifier(const AppSettings());

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value.value = AppSettings(
      themeMode: prefs.getString('app.themeMode') ?? 'system',
      fontScale: (prefs.getDouble('app.fontScale') ?? 1.0).clamp(.85, 1.2).toDouble(),
      uiMaterial: prefs.getString('app.uiMaterial') ?? UiMaterial.plain,
    );
  }

  static Future<void> update(AppSettings settings) async {
    final safe = settings.copyWith(fontScale: settings.fontScale.clamp(.85, 1.2).toDouble());
    value.value = safe;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app.themeMode', safe.themeMode);
    await prefs.setDouble('app.fontScale', safe.fontScale);
    await prefs.setString('app.uiMaterial', safe.uiMaterial);
  }
}
