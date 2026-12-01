import 'package:flutter/services.dart';

class XiaowoDeviceControlBridge {
  static const MethodChannel _channel = MethodChannel('com.water1014.xiaowo/device_control');

  static Future<Map<String, dynamic>> deviceInfo() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('getDeviceInfo');
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> batteryStatus() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('getBatteryStatus');
    return value ?? <String, dynamic>{};
  }

  static Future<List<Map<String, dynamic>>> installedApps() async {
    final values = await _channel.invokeListMethod<dynamic>('listLaunchableApps') ?? const [];
    return values.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  static Future<bool> openApp(String packageName) async =>
      await _channel.invokeMethod<bool>('openApp', {'packageName': packageName}) ?? false;

  static Future<Map<String, dynamic>> soundState() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('getSoundState');
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> setSound({
    String? mode,
    String? stream,
    int? level,
    String? dnd,
  }) async {
    final value = await _channel.invokeMapMethod<String, dynamic>('setSound', {
      if (mode != null) 'mode': mode,
      if (stream != null) 'stream': stream,
      if (level != null) 'level': level,
      if (dnd != null) 'dnd': dnd,
    });
    return value ?? <String, dynamic>{'success': false, 'message': '系统没有返回操作结果'};
  }

  static Future<void> setSystemAlarm({
    required int hour,
    required int minute,
    required String message,
    List<int>? days,
  }) async {
    await _channel.invokeMethod<void>('setSystemAlarm', {
      'hour': hour,
      'minute': minute,
      'message': message,
      if (days != null && days.isNotEmpty) 'days': days,
    });
  }

  static Future<void> openNotificationPolicySettings() =>
      _channel.invokeMethod<void>('openNotificationPolicySettings');

  static Future<Map<String, dynamic>> currentApp() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('getCurrentApp');
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> openAccessibilitySettings() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('openAccessibilitySettings');
    return value ?? <String, dynamic>{'opened': false};
  }

  static Future<bool> accessibilityStatus() async =>
      await _channel.invokeMethod<bool>('isFocusLockServiceEnabled') ?? false;

  static Future<Map<String, dynamic>> notificationAccessStatus() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('getNotificationAccessStatus');
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> openNotificationListenerSettings() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('openNotificationListenerSettings');
    return value ?? <String, dynamic>{'opened': false};
  }

  static Future<List<Map<String, dynamic>>> readNotifications({
    String scope = 'current',
    String? packageName,
    int limit = 30,
  }) async {
    final values = await _channel.invokeListMethod<dynamic>('readNotifications', {
      'scope': scope,
      if (packageName != null && packageName.isNotEmpty) 'packageName': packageName,
      'limit': limit,
    }) ?? const [];
    return values.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }
}
