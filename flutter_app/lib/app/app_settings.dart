import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class AppSettings {
  const AppSettings({this.themeMode = 'system', this.fontScale = 1.0});

  final String themeMode;
  final double fontScale;

  AppSettings copyWith({String? themeMode, double? fontScale}) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    fontScale: fontScale ?? this.fontScale,
  );
}

abstract final class AppSettingsStore {
  static final ValueNotifier<AppSettings> value = ValueNotifier(const AppSettings());

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value.value = AppSettings(
      themeMode: prefs.getString('app.themeMode') ?? 'system',
      fontScale: (prefs.getDouble('app.fontScale') ?? 1.0).clamp(.85, 1.2).toDouble(),
    );
  }

  static Future<void> update(AppSettings settings) async {
    final safe = settings.copyWith(fontScale: settings.fontScale.clamp(.85, 1.2).toDouble());
    value.value = safe;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app.themeMode', safe.themeMode);
    await prefs.setDouble('app.fontScale', safe.fontScale);
  }
}
