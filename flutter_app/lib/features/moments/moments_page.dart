import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/widgets/app_side_drawer.dart';
import '../chat/chat_preferences.dart';

class MomentsPage extends StatefulWidget {
  const MomentsPage({super.key});
  @override
  State<MomentsPage> createState() => _MomentsPageState();
}

class _MomentsPageState extends State<MomentsPage> {
  static const _key = 'xiaowo.moments.posts.v1';
  static const _ink = Color(0xFF202020);
  static const _muted = Color(0xFF8A8A8A);
  final _picker = ImagePicker();
  final _composer = TextEditingController();
  List<_MomentPost> _posts = [];
  bool _loading = true;
  String? _draftImage;

  @override
  void initState() {
    super.initState();
    _load();
    unawaited(ChatPreferenceStore.load());
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final loaded = <_MomentPost>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final post = _MomentPost.fromJson(Map<String, dynamic>.from(item));
              if (post != null) loaded.add(post);
            }
          }
        }
      }
      loaded.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!mounted) return;
      setState(() { _posts = loaded; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('动态暂时无法读取：$error')));
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_posts.map((post) => post.toJson()).toList()));
  }

  Future<void> _pickImage() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 88);
      if (picked == null) return;
      final root = await getApplicationDocumentsDirectory();
      final directory = Directory('${root.path}/moments_images');
      if (!await directory.exists()) await directory.create(recursive: true);
      final extension = picked.path.contains('.') ? picked.path.split('.').last.toLowerCase() : 'jpg';
      final target = File('${directory.path}/${DateTime.now().microsecondsSinceEpoch}.$extension');
      await File(picked.path).copy(target.path);
      if (mounted) setState(() => _draftImage = target.path);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('图片添加失败：$error')));
    }
  }

  Future<void> _publish() async {
    final text = _composer.text.trim();
    if (text.isEmpty && _draftImage == null) return;
    final prefs = ChatPreferenceStore.value.value;
    final post = _MomentPost(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      imagePath: _draftImage ?? '',
      createdAt: DateTime.now(),
      author: prefs.myName.trim().isEmpty ? '我' : prefs.myName.trim(),
      liked: false,
      comments: const [],
    );
    setState(() { _posts.insert(0, post); _composer.clear(); _draftImage = null; });
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _posts.removeWhere((item) => item.id == post.id));
      _composer.text = text;
      _draftImage = post.imagePath.isEmpty ? null : post.imagePath;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('发布失败，内容已恢复：$error')));
    }
  }

  Future<void> _toggleLike(_MomentPost post) async {
    final previous = List<_MomentPost>.of(_posts);
    setState(() {
      final index = _posts.indexWhere((item) => item.id == post.id);
      if (index >= 0) {
        final current = _posts[index];
        _posts[index] = current.copyWith(liked: !current.liked);
      }
    });
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _posts = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存互动失败，已恢复原内容：$error')),
      );
    }
  }

  Future<void> _addComment(_MomentPost post) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('写评论', style: TextStyle(fontSize: 16)),
        content: TextField(controller: controller, autofocus: true, maxLines: 3, decoration: const InputDecoration(hintText: '说点什么…', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('发送')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty || !mounted) return;
    final previous = List<_MomentPost>.of(_posts);
    setState(() {
      final index = _posts.indexWhere((item) => item.id == post.id);
      if (index >= 0) {
        final current = _posts[index];
        _posts[index] = current.copyWith(comments: [...current.comments, value]);
      }
    });
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _posts = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('评论保存失败，已恢复原内容：$error')),
      );
    }
  }

  Future<void> _delete(_MomentPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这条动态？'),
        content: const Text('删除后无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final previous = List<_MomentPost>.of(_posts);
    setState(() => _posts.removeWhere((item) => item.id == post.id));
    try {
      await _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() => _posts = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除未能保存，已恢复动态：$error')),
      );
    }
  }

  String _timeLabel(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year && date.month == now.month && date.day == now.day) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${date.month}月${date.day}日';
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ChatPreferences>(
    valueListenable: ChatPreferenceStore.value,
    builder: (context, prefs, _) => Scaffold(
      backgroundColor: Colors.white,
      drawer: const AppSideDrawer(active: 'moments'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(context).openDrawer())),
        title: const Text('动态', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [IconButton(tooltip: '选择图片', onPressed: _pickImage, icon: const Icon(Icons.camera_alt_outlined, size: 21))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                _cover(prefs),
                Padding(
                  padding: const EdgeInsets.fromLTRB(17, 18, 17, 12),
                  child: Row(children: [
                    const Expanded(child: Text('朋友圈', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: _ink))),
                    Text('${_posts.length} 条动态', style: const TextStyle(fontSize: 10, color: _muted)),
                  ]),
                ),
                _composerView(prefs),
                const Divider(height: 1, indent: 17, endIndent: 17, color: Color(0xFFEDEDED)),
                if (_posts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 45),
                    child: Column(children: [
                      Icon(Icons.photo_library_outlined, size: 30, color: Color(0xFFCCCCCC)),
                      SizedBox(height: 10),
                      Text('这里还很安静', style: TextStyle(fontSize: 13, color: _muted)),
                      SizedBox(height: 5),
                      Text('写下今天，留住生活里的小片段', style: TextStyle(fontSize: 10, color: _muted)),
                    ]),
                  )
                else
                  ..._posts.map((post) => _postTile(post, prefs)),
                const SizedBox(height: 40),
              ],
            ),
    ),
  );

  Widget _cover(ChatPreferences prefs) => SizedBox(
    height: 190,
    child: Stack(fit: StackFit.expand, children: [
      Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE8E8E8), Color(0xFFCFCFCF), Color(0xFFB8B8B8)])),
        child: const Center(child: Icon(Icons.wb_cloudy_outlined, size: 48, color: Color(0x77FFFFFF))),
      ),
      Positioned(
        right: 18, bottom: -19,
        child: Row(children: [
          Text(prefs.myName.trim().isEmpty ? '我' : prefs.myName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(width: 10),
          _avatar(prefs.myAvatarPath ?? '', prefs.myName, 58),
        ]),
      ),
    ]),
  );

  Widget _composerView(ChatPreferences prefs) => Padding(
    padding: const EdgeInsets.fromLTRB(17, 22, 17, 15),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _avatar(prefs.myAvatarPath ?? '', prefs.myName, 38),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: _composer,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(hintText: '这一刻，想分享什么？', filled: true, fillColor: Color(0xFFF7F7F7), contentPadding: EdgeInsets.all(11), border: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.all(Radius.circular(12)))),
        ),
        if (_draftImage != null) ...[
          const SizedBox(height: 9),
          Stack(children: [
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(_draftImage!), width: 112, height: 92, fit: BoxFit.cover)),
            Positioned(right: 3, top: 3, child: InkWell(onTap: () => setState(() => _draftImage = null), child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 13, color: Colors.white)))),
          ]),
        ],
        const SizedBox(height: 9),
        Row(children: [
          IconButton(onPressed: _pickImage, icon: const Icon(Icons.image_outlined, size: 20), color: _muted, visualDensity: VisualDensity.compact),
          const Spacer(),
          FilledButton(onPressed: _publish, style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9)), child: const Text('发表', style: TextStyle(fontSize: 11))),
        ]),
      ])),
    ]),
  );

  Widget _postTile(_MomentPost post, ChatPreferences prefs) => Padding(
    padding: const EdgeInsets.fromLTRB(17, 15, 17, 14),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _avatar(prefs.myAvatarPath ?? '', post.author, 40),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(post.author, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF52627A))),
        if (post.text.isNotEmpty) ...[const SizedBox(height: 5), Text(post.text, style: const TextStyle(fontSize: 13, height: 1.65, color: _ink))],
        if (post.imagePath.isNotEmpty && File(post.imagePath).existsSync()) ...[
          const SizedBox(height: 9),
          ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.file(File(post.imagePath), width: 205, height: 180, fit: BoxFit.cover)),
        ],
        const SizedBox(height: 9),
        Row(children: [
          Text(_timeLabel(post.createdAt), style: const TextStyle(fontSize: 10, color: _muted)),
          const Spacer(),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 110),
            icon: const Icon(Icons.more_horiz_rounded, size: 19, color: _muted),
            onSelected: (value) {
              if (value == 'like') _toggleLike(post);
              if (value == 'comment') _addComment(post);
              if (value == 'delete') _delete(post);
            },
            itemBuilder: (_) => [PopupMenuItem(value: 'like', child: Text(post.liked ? '取消赞' : '赞')), const PopupMenuItem(value: 'comment', child: Text('评论')), const PopupMenuItem(value: 'delete', child: Text('删除'))],
          ),
        ]),
        if (post.liked || post.comments.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 5),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: const Color(0xFFF6F6F6), borderRadius: BorderRadius.circular(7)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (post.liked) const Row(children: [Icon(Icons.favorite_rounded, size: 12, color: Color(0xFF73849A)), SizedBox(width: 6), Text('我', style: TextStyle(fontSize: 10, color: Color(0xFF52627A)))]),
              for (final comment in post.comments) Padding(padding: const EdgeInsets.only(top: 4), child: Text('我：$comment', style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF52627A)))),
            ]),
          ),
      ])),
    ]),
  );

  Widget _avatar(String path, String name, double size) {
    final exists = path.isNotEmpty && File(path).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: size, height: size, color: const Color(0xFFEAEAEA),
        child: exists ? Image.file(File(path), fit: BoxFit.cover) : Center(child: Text(name.trim().isEmpty ? '我' : name.trim().substring(0, 1), style: TextStyle(fontSize: size * .34, color: _ink, fontWeight: FontWeight.w600))),
      ),
    );
  }
}

class _MomentPost {
  const _MomentPost({required this.id, required this.text, required this.imagePath, required this.createdAt, required this.author, required this.liked, required this.comments});
  final String id;
  final String text;
  final String imagePath;
  final DateTime createdAt;
  final String author;
  final bool liked;
  final List<String> comments;

  _MomentPost copyWith({bool? liked, List<String>? comments}) => _MomentPost(
    id: id, text: text, imagePath: imagePath, createdAt: createdAt, author: author,
    liked: liked ?? this.liked, comments: comments ?? this.comments,
  );

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'imagePath': imagePath, 'createdAt': createdAt.toIso8601String(), 'author': author, 'liked': liked, 'comments': comments};

  static _MomentPost? fromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.tryParse((json['createdAt'] ?? '').toString());
    if (createdAt == null) return null;
    final comments = json['comments'] is List ? (json['comments'] as List).map((item) => item.toString()).toList() : <String>[];
    return _MomentPost(
      id: (json['id'] ?? createdAt.microsecondsSinceEpoch).toString(),
      text: (json['text'] ?? '').toString(),
      imagePath: (json['imagePath'] ?? '').toString(),
      createdAt: createdAt,
      author: (json['author'] ?? '我').toString(),
      liked: json['liked'] == true,
      comments: comments,
    );
  }
}
