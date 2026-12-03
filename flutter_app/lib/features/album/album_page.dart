import 'dart:convert';
import 'dart:io';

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

  String _date(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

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

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        drawer: const AppSideDrawer(active: 'album'),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          title: const Text('相册',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          centerTitle: true,
          actions: [
            IconButton(
              onPressed: _importing ? null : _importPhotos,
              icon: const Icon(Icons.add_photo_alternate_outlined),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: _importing ? null : _importPhotos,
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          child: _importing
              ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.add_rounded),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 5, 18, 16),
                      child: Container(
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                          color: const Color(0xFF222226),
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'LITTLE MOMENTS',
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 9,
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                  SizedBox(height: 7),
                                  Text(
                                    '把想留下的瞬间，放进相册。',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${_photos.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 27,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_photos.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _empty(),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 7,
                          mainAxisSpacing: 7,
                          childAspectRatio: .82,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final photo = _photos[index];
                            return GestureDetector(
                              onTap: () => _openPhoto(photo),
                              onLongPress: () => _delete(photo),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(photo.path),
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(
                                        color: _soft,
                                        child: const Icon(
                                          Icons.broken_image_outlined,
                                          color: _muted,
                                        ),
                                      ),
                                    ),
                                    if (photo.caption.isNotEmpty)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          padding: const EdgeInsets.fromLTRB(
                                              6, 14, 6, 6),
                                          decoration: const BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.transparent,
                                                Color(0x99000000),
                                              ],
                                            ),
                                          ),
                                          child: Text(
                                            photo.caption,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                          childCount: _photos.length,
                        ),
                      ),
                    ),
                ],
              ),
      );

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
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            photo.caption.isEmpty ? '照片' : photo.caption,
            style: const TextStyle(fontSize: 14),
          ),
          actions: [
            IconButton(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: .7,
            maxScale: 5,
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
      );
}
