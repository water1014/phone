import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Starts Android media-session setup once, without holding up the first frame.
/// A failed initialization is reported to the music page instead of being
/// mistaken for a ready player.
abstract final class AudioBackgroundBootstrap {
  static Future<bool>? _initialization;
  static bool _ready = false;

  static bool get isReady => _ready;

  static Future<bool> ensureInitialized() {
    if (_ready) return Future<bool>.value(true);
    return _initialization ??= _initialize();
  }

  static Future<bool> _initialize() async {
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.water1014.xiaowo.audio',
        androidNotificationChannelName: '小窝音乐播放',
        androidNotificationOngoing: true,
      ).timeout(const Duration(seconds: 8));
      _ready = true;
      return true;
    } catch (error, stackTrace) {
      debugPrint('Audio background service initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}
