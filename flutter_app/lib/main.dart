import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/xiaowo_app.dart';
import 'app/app_settings.dart';
import 'app/audio_background_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppSettingsStore.load();
  runApp(const ProviderScope(child: XiaowoApp()));
  // Do not block the first frame on Android media-service startup.
  unawaited(AudioBackgroundBootstrap.ensureInitialized().then<void>((_) {}));
}
