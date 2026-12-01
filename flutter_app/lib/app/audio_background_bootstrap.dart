import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Starts Android media-session setup once, without holding up the first frame.
/// A timeout keeps the original initialization future so a later page entry can
/// wait for it instead of racing a second platform initialization.
abstract final class AudioBackgroundBootstrap {
  static Future<void>? _platformInitialization;
  static bool _ready = false;

  static bool get isReady => _ready;

  static Future<bool> ensureInitialized() async {
    if (_ready) return true;

    final initialization = _platformInitialization ??=
        JustAudioBackground.init(
      androidNotificationChannelId: 'com.water1014.xiaowo.audio',
      androidNotificationChannelName: '小窝音乐播放',
      androidNotificationOngoing: true,
    );

    try {
      await initialization.timeout(const Duration(seconds: 8));
      _ready = true;
      return true;
    } on TimeoutException catch (error, stackTrace) {
      // Do not clear the underlying future: timeout does not cancel the native
      // initialization. A later call can continue waiting on the same attempt.
      debugPrint('Audio background service initialization is still pending: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    } catch (error, stackTrace) {
      // A completed failure can be retried on the next explicit entry.
      if (identical(_platformInitialization, initialization)) {
        _platformInitialization = null;
      }
      debugPrint('Audio background service initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}
