import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ink = Color(0xFF202124);
const _muted = Color(0xFF858A92);
const _line = Color(0xFFE7E8EC);
const _channel = MethodChannel('com.water1014.xiaowo/device_control');
const _key = 'xiaowo.app_icon.custom_path';

class AppIconSettingsPage extends StatefulWidget {
  const AppIconSettingsPage({super.key});
  @override
  State<AppIconSettingsPage> createState() => _AppIconSettingsPageState();
}
class _AppIconSettingsPageState extends State<AppIconSettingsPage> {
  final _picker = ImagePicker();
  String? _path;
  bool _loading = true, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _recoverLostPickerData();
  }

  Future<void> _recoverLostPickerData() async {
    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty || !mounted) return;
      final files = response.files;
      if (files == null || files.isEmpty) {
        final error = response.exception;
        if (error != null) _toast('相册选择中断：${error.message ?? error.code}');
        return;
      }
      await _processPicked(files.first);
    } catch (error) {
      if (mounted) _toast('恢复图片失败：$error');
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_key);
    if (!mounted) return;
    setState(() { _path = value != null && File(value).existsSync() ? value : null; _loading = false; });
  }

  Future<void> _choose() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (picked == null || !mounted) return;
      await _processPicked(picked, alreadyBusy: true);
    } catch (e) {
      if (mounted) _toast('选择图片失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _processPicked(XFile picked, {bool alreadyBusy = false}) async {
    if (!mounted) return;
    if (!alreadyBusy) setState(() => _busy = true);
    try {
      final source = File(picked.path);
      if (!await source.exists()) throw Exception('找不到所选图片文件');
      final length = await source.length();
      if (length <= 0 || length > 25 * 1024 * 1024) {
        throw Exception('图片为空或超过 25 MB，请换一张较小的图片');
      }
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        compressFormat: ImageCompressFormat.png,
        compressQuality: 88,
        maxWidth: 1024,
        maxHeight: 1024,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: '裁剪桌面图标',
            toolbarColor: Colors.white,
            toolbarWidgetColor: _ink,
            activeControlsWidgetColor: _ink,
            backgroundColor: Colors.white,
            lockAspectRatio: true,
            hideBottomControls: false,
          ),
          IOSUiSettings(title: '裁剪桌面图标', aspectRatioLockEnabled: true),
        ],
      );
      if (cropped == null || !mounted) return;
      final croppedFile = File(cropped.path);
      if (!await croppedFile.exists()) throw Exception('裁剪结果不存在');
      final root = await getApplicationDocumentsDirectory();
      final dir = Directory('${root.path}/app_icon');
      await dir.create(recursive: true);
      final target = File('${dir.path}/custom_launcher.png');
      await croppedFile.copy(target.path);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, target.path);
      if (!mounted) return;
      setState(() => _path = target.path);
      try {
        final pinned = await _channel.invokeMethod<bool>(
          'pinCustomAppShortcut',
          {'imagePath': target.path},
        );
        if (mounted) {
          _toast(pinned == true
            ? '图片已保存，已请求系统更新桌面快捷图标。'
            : '图片已保存，但系统暂不支持固定自定义快捷图标。');
        }
      } on PlatformException catch (error) {
        if (mounted) _toast('图片已保存，但桌面快捷图标更新失败：${error.message ?? error.code}');
      } on MissingPluginException {
        if (mounted) _toast('图片已保存，但当前安装包未包含快捷图标功能，请更新小窝。');
      }
    } catch (e) {
      if (mounted) _toast('处理图片失败：$e');
    } finally {
      if (mounted && !alreadyBusy) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || _path == null) return;
    setState(() => _busy = true);
    try {
      final old = _path!;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      final file = File(old);
      if (await file.exists()) await file.delete();
      if (!mounted) return;
      setState(() => _path = null);
      _toast('已删除小窝内的自定义图片。桌面上已有的快捷图标需长按手动移除。');
    } catch (e) { if (mounted) _toast('删除失败：$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF2F2F7),
    appBar: AppBar(backgroundColor: const Color(0xFFF2F2F7),
      surfaceTintColor: Colors.transparent, elevation: 0, centerTitle: true,
      title: const Text('自定义 App 图标', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink))),
    body: _loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
      : ListView(padding: const EdgeInsets.all(16), children: [
        Container(padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
          child: Column(children: [
            const Align(alignment: Alignment.centerLeft, child: Text('桌面图标', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink))),
            const SizedBox(height: 8),
            const Text('从相册选择图片，在裁剪框中调整为正方形。保存后，小窝会请求系统更新桌面快捷图标。',
              style: TextStyle(fontSize: 11, height: 1.65, color: _muted)),
            const SizedBox(height: 24),
            Container(width: 124, height: 124,
              decoration: BoxDecoration(color: const Color(0xFFF7F7F8), borderRadius: BorderRadius.circular(27),
                border: Border.all(color: _line),
                image: _path == null ? null : DecorationImage(image: FileImage(File(_path!)), fit: BoxFit.cover)),
              child: _path == null ? const Icon(Icons.add_photo_alternate_outlined, size: 38, color: _muted) : null),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _busy ? null : _choose,
              icon: Icon(_path == null ? Icons.upload_outlined : Icons.crop_rounded, size: 18),
              label: Text(_busy ? '正在处理…' : _path == null ? '上传并裁剪图片' : '更换并裁剪图片'),
              style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11))))),
            if (_path != null) TextButton.icon(onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded, size: 17), label: const Text('删除自定义图标'),
              style: TextButton.styleFrom(foregroundColor: const Color(0xFF777B82))),
          ])),
        const SizedBox(height: 14),
        Container(padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
          child: const Text('Android 系统限制说明\n自定义图片通过系统“固定快捷方式”机制添加到桌面，不能直接改写 APK 内的安装图标。系统可能弹出添加确认；删除图片不会自动移除已放到桌面的快捷方式。',
            style: TextStyle(fontSize: 11, height: 1.7, color: _muted))),
      ]),
  );
}
