import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Starts Android media-session setup once, without holding up the first frame.
/// Music screens and tool actions can await the same initialization future.
abstract final class AudioBackgroundBootstrap {
  static Future<void>? _initialization;

  static Future<void> ensureInitialized() =>
      _initialization ??= _initialize();

  static Future<void> _initialize() async {
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.water1014.xiaowo.audio',
        androidNotificationChannelName: '小窝音乐播放',
        androidNotificationOngoing: true,
      ).timeout(const Duration(seconds: 8));
    } catch (error, stackTrace) {
      debugPrint('Audio background service initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
