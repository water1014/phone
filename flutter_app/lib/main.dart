import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/xiaowo_app.dart';
import 'app/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppSettingsStore.load();
  runApp(const ProviderScope(child: XiaowoApp()));
}
