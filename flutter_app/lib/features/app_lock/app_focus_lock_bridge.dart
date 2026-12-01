import 'package:flutter/services.dart';

class FocusLockInstalledApp {
  const FocusLockInstalledApp({required this.name, required this.packageName});
  final String name;
  final String packageName;

  factory FocusLockInstalledApp.fromMap(Map<dynamic, dynamic> map) =>
      FocusLockInstalledApp(
        name: map['name']?.toString() ?? map['packageName']?.toString() ?? '',
        packageName: map['packageName']?.toString() ?? '',
      );
}

abstract final class AppFocusLockBridge {
  static const MethodChannel _channel = MethodChannel('com.water1014.xiaowo/device_control');

  static Future<List<FocusLockInstalledApp>> listLaunchableApps() async {
    final values = await _channel.invokeListMethod<dynamic>('listLaunchableApps') ?? const [];
    return values.whereType<Map>().map(FocusLockInstalledApp.fromMap)
        .where((app) => app.packageName.isNotEmpty).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  static Future<void> openAccessibilitySettings() =>
      _channel.invokeMethod<void>('openAccessibilitySettings');

  static Future<bool> isFocusLockServiceEnabled() async =>
      await _channel.invokeMethod<bool>('isFocusLockServiceEnabled') ?? false;
}
