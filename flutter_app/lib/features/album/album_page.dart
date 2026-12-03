import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/widgets/app_side_drawer.dart';

class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    required this.path,
    required this.addedAt,
    this.caption = '',
  });

  final String id;
  final String path;
  final DateTime addedAt;
  final String caption;

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'addedAt': addedAt.toIso8601String(),
        'caption': caption,
      };

  static AlbumPhoto? fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final path = json['path']?.toString() ?? '';
    final date = DateTime.tryParse(json['addedAt']?.toString() ?? '');
    if (id.isEmpty || path.isEmpty || date == null) return null;
    return AlbumPhoto(
      id: id,
      path: path,
      addedAt: date,
      caption: json['caption']?.toString() ?? '',
    );
  }
}

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  static const _storageKey = 'xiaowo.album.photos.v1';
  static const _ink = Color(0xFF242424);
  static const _muted = Color(0xFF929292);
  static const _soft = Color(0xFFF5F5F5);

  final ImagePicker _picker = ImagePicker();
  List<AlbumPhoto> _photos = [];
  bool _loading = true;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final result = <AlbumPhoto>[];
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final photo = AlbumPhoto.fromJson(Map<String, dynamic>.from(item));
              if (photo != null && await File(photo.path).exists()) {
                result.add(photo);
              }
            }
          }
        }
      }
      result.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      if (!mounted) return;
      setState(() {
        _photos = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('相册读取失败：$error')),
      );
    }
  }

  Future<void> _persist(List<AlbumPhoto> photos) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(
      _storageKey,
      jsonEncode(photos.map((photo) => photo.toJson()).toList()),
    );
    if (!ok) throw StateError('本地存储未能确认写入');
  }

  Future<void> _importPhotos() async {
    if (_importing) return;
    setState(() => _importing = true);
    final copied = <AlbumPhoto>[];
    try {
      final picked = await _picker.pickMultiImage(imageQuality: 92);
      if (picked.isEmpty) return;
      final root = await getApplicationDocumentsDirectory();
      final albumDir = Directory('${root.path}/xiaowo_album');
      if (!await albumDir.exists()) {
        await albumDir.create(recursive: true);
      }
      for (var index = 0; index < picked.length; index++) {
        final source = picked[index];
        final extension = source.name.contains('.')
            ? source.name.split('.').last.toLowerCase()
            : 'jpg';
        final id = '${DateTime.now().microsecondsSinceEpoch}_$index';
        final destination = File('${albumDir.path}/$id.$extension');
        await File(source.path).copy(destination.path);
        copied.add(AlbumPhoto(
          id: id,
          path: destination.path,
          addedAt: DateTime.now(),
        ));
      }
      final previous = List<AlbumPhoto>.of(_photos);
      final next = [...copied, ..._photos]
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
      if (!mounted) return;
      setState(() => _photos = next);
      try {
        await _persist(next);
      } catch (_) {
        if (mounted) setState(() => _photos = previous);
        rethrow;
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入图片失败：$error')),
        );
      }
    } finally {
      for (final photo in copied) {
        if (!_photos.any((item) => item.id == photo.id)) {
          try {
            await File(photo.path).delete();
          } catch (_) {}
        }
      }
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _delete(AlbumPhoto photo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这张照片？'),
        content: const Text('只会删除小窝相册中的副本，不影响手机原图。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = List<AlbumPhoto>.of(_photos);
    final next = _photos.where((item) => item.id != photo.id).toList();
    setState(() => _photos = next);
    try {
      await _persist(next);
      try {
        await File(photo.path).delete();
      } catch (_) {}
    } catch (error) {
      if (!mounted) return;
      setState(() => _photos = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除失败：$error')),
      );
    }
  }

  Future<void> _editCaption(AlbumPhoto photo) async {
    final controller = TextEditingController(text: photo.caption);
    final caption = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('照片备注'),
        content: TextField(
          controller: controller,
          maxLength: 160,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '写一句想留住的话'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (caption == null || !mounted) return;
    final previous = List<AlbumPhoto>.of(_photos);
    final next = _photos
        .map((item) => item.id == photo.id
            ? AlbumPhoto(
                id: item.id,
                path: item.path,
                addedAt: item.addedAt,
                caption: caption,
              )
            : item)
        .toList();
    setState(() => _photos = next);
    try {
      await _persist(next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _photos = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('备注保存失败：$error')),
      );
    }
  }

  void _openPhoto(AlbumPhoto photo) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _PhotoViewer(
          photo: photo,
          onEdit: () => _editCaption(photo),
          onDelete: () => _delete(photo),
        ),
      ),
    );
  }

  String _dayLabel(DateTime date) {
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '${date.month}月${date.day}日  ${weekdays[date.weekday - 1]}';
  }

  Map<String, List<AlbumPhoto>> _groupByDay() {
    final groups = <String, List<AlbumPhoto>>{};
    for (final photo in _photos) {
      final d = photo.addedAt;
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      groups.putIfAbsent(key, () => []).add(photo);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groupByDay();
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      drawer: const AppSideDrawer(active: 'album'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : CustomScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(19, 9, 17, 15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Builder(builder: (context) => _topButton(icon: Icons.menu_rounded, onTap: () => Scaffold.of(context).openDrawer())),
                              const Spacer(),
                              _topButton(icon: Icons.add_rounded, onTap: _importing ? null : _importPhotos, filled: true),
                            ],
                          ),
                          const SizedBox(height: 22),
                          const Text('图库', style: TextStyle(color: Color(0xFF171717), fontSize: 34, height: 1.05, fontWeight: FontWeight.w700, letterSpacing: -1.1)),
                          const SizedBox(height: 7),
                          Row(children: [
                            Text('${_photos.length} 张照片', style: const TextStyle(color: Color(0xFF858585), fontSize: 12, fontWeight: FontWeight.w500)),
                            const SizedBox(width: 8),
                            Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFFBDBDBD), shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            const Text('所有回忆都在这里', style: TextStyle(color: Color(0xFFAAAAAA), fontSize: 11)),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_photos.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _empty())
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(0, 3, 0, 34),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final key = groups.keys.elementAt(index);
                          final photos = groups[key]!;
                          final date = photos.first.addedAt;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 21),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(19, 8, 19, 10),
                                  child: Row(children: [
                                    Text(_dayLabel(date), style: const TextStyle(color: Color(0xFF262626), fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.25)),
                                    const Spacer(),
                                    Text('${photos.length}', style: const TextStyle(color: Color(0xFFA0A0A0), fontSize: 11, fontFeatures: [FontFeature.tabularFigures()])),
                                  ]),
                                ),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    const columns = 4;
                                    const spacing = 3.0;
                                    final size = (constraints.maxWidth - spacing * (columns - 1)) / columns;
                                    return Wrap(
                                      spacing: spacing,
                                      runSpacing: spacing,
                                      children: [
                                        for (final photo in photos)
                                          GestureDetector(
                                            onTap: () => _openPhoto(photo),
                                            onLongPress: () => _photoActions(photo),
                                            child: SizedBox(
                                              width: size,
                                              height: size,
                                              child: Hero(
                                                tag: 'xiaowo-album-${photo.id}',
                                                child: Image.file(
                                                  File(photo.path),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (context, error, stackTrace) => Container(
                                                    color: const Color(0xFFEDEDED),
                                                    child: const Icon(Icons.image_not_supported_outlined, color: Color(0xFFAAAAAA), size: 19),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                        childCount: groups.length,
                      ),
                    ),
                  ),
              ],
            ),
      floatingActionButton: _photos.isEmpty ? null : Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FloatingActionButton.extended(
          onPressed: _importing ? null : _importPhotos,
          backgroundColor: const Color(0xFF242424),
          foregroundColor: Colors.white,
          elevation: 5,
          icon: _importing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.add_photo_alternate_outlined, size: 17),
          label: const Text('添加照片', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _topButton({required IconData icon, required VoidCallback? onTap, bool filled = false}) {
    return Material(
      color: filled ? const Color(0xFF242424) : Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 39, height: 39, child: Icon(icon, size: 19, color: filled ? Colors.white : const Color(0xFF333333))),
      ),
    );
  }

  Future<void> _photoActions(AlbumPhoto photo) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: const Color(0xFFF9F9F9), borderRadius: BorderRadius.circular(22)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('编辑备注'), onTap: () => Navigator.pop(context, 'edit')),
            ListTile(leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB33A3A)), title: const Text('删除照片', style: TextStyle(color: Color(0xFFB33A3A))), onTap: () => Navigator.pop(context, 'delete')),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') await _editCaption(photo);
    if (action == 'delete') await _delete(photo);
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.photo_library_outlined,
                  size: 37, color: Color(0xFFBDBDBD)),
              const SizedBox(height: 11),
              const Text('相册还没有照片',
                  style: TextStyle(fontSize: 13, color: _muted)),
              const SizedBox(height: 5),
              const Text(
                '从手机中选择照片，导入后会保存在小窝本地',
                style: TextStyle(fontSize: 10, color: _muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 13),
              OutlinedButton.icon(
                onPressed: _importPhotos,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                label: const Text('导入照片', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
      );
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({
    required this.photo,
    required this.onEdit,
    required this.onDelete,
  });

  final AlbumPhoto photo;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: Stack(
          children: [
            Positioned.fill(
              child: Center(
                child: InteractiveViewer(
                  minScale: .7,
                  maxScale: 5,
                  child: Hero(
                    tag: 'xiaowo-album-${photo.id}',
                    child: Image.file(
                      File(photo.path),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                        size: 45,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    _viewerButton(icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
                    const Spacer(),
                    _viewerButton(icon: Icons.edit_outlined, onTap: onEdit),
                    const SizedBox(width: 8),
                    _viewerButton(icon: Icons.delete_outline_rounded, onTap: onDelete),
                  ],
                ),
              ),
            ),
            if (photo.caption.isNotEmpty)
              Positioned(
                left: 22,
                right: 22,
                bottom: 36,
                child: SafeArea(
                  top: false,
                  child: Text(
                    photo.caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 14, shadows: [Shadow(color: Colors.black54, blurRadius: 8)]),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _viewerButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: const Color(0x55000000),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 40, height: 40, child: Icon(icon, color: Colors.white, size: 20)),
      ),
    );
  }
}
