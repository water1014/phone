import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Starts Android media-session setup once, without holding up the first frame.
/// A timeout keeps the original initialization future so a later page entry can
/// wait for it instead of racing a second platform initialization.
abstract final class AudioBackgroundBootstrap {
  static Future<void>? _platformInitialization;
  static bool _ready = false;
  static String? _lastError;

  static bool get isReady => _ready;
  static String? get lastError => _lastError;

  static Future<bool> ensureInitialized() async {
    if (_ready) return true;

    final initialization = _platformInitialization ??=
        JustAudioBackground.init(
      androidNotificationChannelId: 'com.water1014.xiaowo.audio',
      androidNotificationChannelName: '小窝音乐播放',
      androidNotificationOngoing: true,
    );

    try {
      await initialization.timeout(const Duration(seconds: 25));
      _ready = true;
      _lastError = null;
      return true;
    } on TimeoutException catch (error, stackTrace) {
      // Do not clear the underlying future: timeout does not cancel the native
      // initialization. A later call can continue waiting on the same attempt.
      _lastError = '系统音乐服务初始化超过 25 秒仍未响应。请保持小窝在前台，再点一次重新连接。';
      debugPrint('Audio background service initialization is still pending: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    } catch (error, stackTrace) {
      // AudioService may partially initialize its singleton cache manager
      // before throwing. Retrying JustAudioBackground.init in the same
      // process then trips audio_service's cache-manager assertion.
      // Keep the failed future for this process so callers never initialize twice.
      _lastError = '音乐服务初始化失败：$error。请完全退出小窝后重新打开，再尝试连接。';
      debugPrint('Audio background service initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}
