import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_side_drawer.dart';
import 'workshop_store.dart';

class WorkshopPage extends StatefulWidget {
  const WorkshopPage({super.key});

  @override
  State<WorkshopPage> createState() => _WorkshopPageState();
}

class _WorkshopPageState extends State<WorkshopPage> {
  List<WorkshopProject> _projects = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final projects = await WorkshopStore.listProjects();
      if (!mounted) return;
      setState(() {
        _projects = projects;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('读取工坊项目失败：$error')));
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final description = TextEditingController();
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('新建应用'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, maxLength: 32, decoration: const InputDecoration(labelText: '应用名称', hintText: '例如：每日心情记录')),
            const SizedBox(height: 8),
            TextField(controller: description, maxLines: 2, maxLength: 100, decoration: const InputDecoration(labelText: '简单描述', hintText: '这个小应用可以做什么')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('创建工作区')),
          ],
        ),
      );
      if (result != true || !mounted) return;
      final project = await WorkshopStore.createProject(name: name.text, description: description.text);
      if (!mounted) return;
      await _openEditor(project.id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('创建失败：$error')));
    } finally {
      name.dispose();
      description.dispose();
    }
  }

  Future<void> _importProjectZip() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        withData: true,
      );
      if (result == null || result.files.isEmpty || !mounted) return;
      final picked = result.files.single;
      final bytes = picked.bytes ?? (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null) throw StateError('无法读取 ZIP 文件');
      final rawName = picked.name.replaceFirst(RegExp(r'\\.zip
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkshopEditorPage(projectId: id)));
    if (mounted) await _load();
  }

  Future<void> _delete(WorkshopProject project) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这个项目？'),
        content: Text('“${project.name}”的项目文件和发布入口都会被删除。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirm != true) return;
    await WorkshopStore.deleteProject(project.id);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFAFAFA),
    drawer: const AppSideDrawer(active: 'workshop'),
    drawerEnableOpenDragGesture: false,
    body: SafeArea(
      child: Column(children: [
        Builder(builder: (scaffoldContext) => Padding(
          padding: const EdgeInsets.fromLTRB(13, 9, 15, 14),
          child: Row(children: [
            _WorkshopIconButton(icon: Icons.menu_rounded, onTap: () => Scaffold.of(scaffoldContext).openDrawer()),
            const SizedBox(width: 13),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('工坊', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: AppColors.ink)),
              SizedBox(height: 3),
              Text('把想法做成能运行的小应用', style: TextStyle(fontSize: 10, color: AppColors.muted)),
            ])),
            _WorkshopIconButton(icon: Icons.folder_zip_outlined, onTap: _importProjectZip),
            const SizedBox(width: 7),
            _WorkshopIconButton(icon: Icons.add_rounded, onTap: _create),
          ]),
        )),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFF242424), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 43, height: 43, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.widgets_outlined, color: Colors.white, size: 22)),
              const SizedBox(width: 13),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('你的掌上应用工作室', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                SizedBox(height: 5),
                Text('编辑 HTML、CSS、JS，实时预览，再发布成小窝里的独立功能。', style: TextStyle(fontSize: 10, height: 1.5, color: Color(0xFFCCCCCC))),
              ])),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
          child: Row(children: [
            const Text('我的项目', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const Spacer(),
            Text('${_projects.length} 个', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          ]),
        ),
        Expanded(
          child: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : _projects.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 68, height: 68, decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(22)), child: const Icon(Icons.construction_outlined, size: 30, color: AppColors.secondary)),
                    const SizedBox(height: 14),
                    const Text('工坊还是空的', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
                    const SizedBox(height: 6),
                    const Text('创建一个应用，先从 HTML、CSS 和 JS 文件开始。', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.muted)),
                    const SizedBox(height: 16),
                    FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded, size: 17), label: const Text('新建第一个应用')),
                  ]),
                ))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, index) => _projectCard(_projects[index]),
                  ),
                ),
        ),
      ]),
    ),
  );

  Widget _projectCard(WorkshopProject project) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openEditor(project.id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.web_asset_rounded, size: 23, color: AppColors.secondary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const SizedBox(height: 4),
            Text(project.description.isEmpty ? '${project.files.length} 个文件' : project.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            const SizedBox(height: 6),
            Row(children: [
              _StatusTag(label: project.published ? '已发布为功能' : '编辑中', active: project.published),
              const SizedBox(width: 7),
              Text('${project.files.length} 个文件', style: const TextStyle(fontSize: 9, color: AppColors.muted)),
            ]),
          ])),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'edit') _openEditor(project.id);
              if (value == 'export') _exportProjectZip(project);
              if (value == 'delete') _delete(project);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('编辑项目')),
              PopupMenuItem(value: 'export', child: Text('导出 ZIP 项目')),
              PopupMenuItem(value: 'delete', child: Text('删除项目')),
            ],
          ),
        ]),
      ),
    ),
  );
}

class WorkshopEditorPage extends StatefulWidget {
  const WorkshopEditorPage({super.key, required this.projectId});
  final String projectId;

  @override
  State<WorkshopEditorPage> createState() => _WorkshopEditorPageState();
}

class _WorkshopEditorPageState extends State<WorkshopEditorPage> {
  WorkshopProject? _project;
  String? _selectedFile;
  final TextEditingController _editor = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('项目不存在');
      final selected = project.files.contains(_selectedFile) ? _selectedFile! : project.files.first;
      final content = await WorkshopStore.readFile(project.id, selected);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = selected;
        _editor.text = content;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('打开项目失败：$error')));
    }
  }

  Future<void> _save({bool quiet = false}) async {
    final project = _project;
    final fileName = _selectedFile;
    if (project == null || fileName == null || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await WorkshopStore.writeFile(project.id, fileName, _editor.text);
      if (!mounted) return;
      setState(() => _project = updated);
      if (!quiet) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('文件已保存')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('保存失败：$error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectFile(String name) async {
    if (name == _selectedFile) return;
    await _save(quiet: true);
    try {
      final content = await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('读取文件失败：$error')));
    }
  }

  Future<void> _addFile() async {
    final controller = TextEditingController();
    try {
      final name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('添加项目文件'),
          content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: '例如：data.json')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('添加')),
          ],
        ),
      );
      if (name == null || name.trim().isEmpty || !mounted) return;
      final project = await WorkshopStore.addFile(widget.projectId, name);
      final content = await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('添加文件失败：$error')));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _importFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['html', 'htm', 'css', 'js', 'json', 'txt', 'md', 'svg'],
      );
      if (result == null || result.files.single.path == null || !mounted) return;
      final source = File(result.files.single.path!);
      final name = source.uri.pathSegments.last;
      final content = await source.readAsString();
      final project = await WorkshopStore.writeFile(widget.projectId, name, content);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入文件失败：$error')));
    }
  }

  Future<void> _askAiToBuild() async {
    final project = _project;
    if (project == null) return;
    final prompt = '''请帮我制作一个可以在手机上运行的小应用，项目名称是「${project.name}」。
用途和需求：${project.description.isEmpty ? '请先根据应用名称设计一个实用、完整、易用的版本' : project.description}

请输出一个完整、可直接运行的单文件 HTML 应用，文件名必须是 index.html，CSS 和 JavaScript 都内嵌在 HTML 中。
要求：
1. 适配手机屏幕，交互完整，视觉简洁精致。
2. 不依赖外部 CDN、服务器或第三方在线资源，尽量离线可用。
3. 所有按钮都必须有真实功能，不能只做静态展示。
4. 数据优先保存在本地浏览器存储中。
5. 请把完整 HTML 源码制作成真正的 index.html 文件附件交付，不要只把代码贴在聊天气泡里。
6. 在文件后简短说明功能和如何测试。''';
    await context.push('/chat', extra: {'draftText': prompt});
  }

  Future<void> _importFromWorkspace() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final directory = Directory('${docs.path}/chat_generated');
      if (!await directory.exists()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库里还没有聊天生成的文件')));
        return;
      }
      final candidates = <File>[];
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && const {'html', 'htm', 'css', 'js', 'json', 'txt', 'md', 'svg'}.contains(entity.path.split('.').last.toLowerCase())) {
          candidates.add(entity);
        }
      }
      candidates.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (candidates.isEmpty || !mounted) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库里没有可导入的网页或代码文件')));
        return;
      }
      final selected = await showDialog<File>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('从仓库导入文件'),
          children: [
            for (final file in candidates.take(30))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, file),
                child: Text(file.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      final name = selected.uri.pathSegments.last;
      final content = await selected.readAsString();
      final project = await WorkshopStore.writeFile(widget.projectId, name, content);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导入 $name')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('从仓库导入失败：$error')));
    }
  }

  Future<void> _publish() async {
    await _save(quiet: true);
    final project = _project;
    if (project == null || !mounted) return;
    if (!project.published && !project.files.contains('index.html')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('发布前请先添加 index.html 作为应用入口')));
      return;
    }
    try {
      final updated = await WorkshopStore.setPublished(project.id, !project.published);
      if (!mounted) return;
      setState(() => _project = updated);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(updated.published ? '已发布到侧栏，成为小窝的新功能' : '已从侧栏功能中移除')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('发布失败：$error')));
    }
  }

  Future<void> _preview() async {
    await _save(quiet: true);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkshopPreviewPage(projectId: widget.projectId)));
  }

  @override
  Widget build(BuildContext context) {
    final project = _project;
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAFAFA),
        surfaceTintColor: Colors.transparent,
        title: Text(project?.name ?? '项目编辑器', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        actions: [
          IconButton(tooltip: '让宋祁帮我制作', onPressed: _askAiToBuild, icon: const Icon(Icons.auto_awesome_outlined)),
          IconButton(tooltip: '导入文件', onPressed: _importFile, icon: const Icon(Icons.file_upload_outlined)),
          IconButton(tooltip: '预览应用', onPressed: _preview, icon: const Icon(Icons.play_arrow_rounded)),
          IconButton(tooltip: '保存', onPressed: _saving ? null : () => _save(), icon: const Icon(Icons.save_outlined)),
        ],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : project == null
          ? const Center(child: Text('项目不存在'))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                child: Row(children: [
                  Expanded(child: Text(project.description.isEmpty ? '项目文件' : project.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.muted))),
                  _StatusTag(label: project.published ? '已发布' : '未发布', active: project.published),
                ]),
              ),
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  children: [
                    for (final file in project.files)
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          label: Text(file, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                          selected: _selectedFile == file,
                          onSelected: (_) => _selectFile(file),
                          showCheckmark: false,
                          selectedColor: const Color(0xFFE6E6E6),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFE7E7E7)),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 14),
                      label: const Text('文件', style: TextStyle(fontSize: 10)),
                      onPressed: _addFile,
                      backgroundColor: Colors.white,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE7E7E7)), borderRadius: BorderRadius.circular(16)),
                  clipBehavior: Clip.antiAlias,
                  child: TextField(
                    controller: _editor,
                    expands: true,
                    minLines: null,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textAlignVertical: TextAlignVertical.top,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.55, color: Color(0xFF303030)),
                    decoration: const InputDecoration(contentPadding: EdgeInsets.all(14), border: InputBorder.none, hintText: '在这里编辑文件内容…'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: _importFromWorkspace, icon: const Icon(Icons.inventory_2_outlined, size: 16), label: const Text('从仓库导入'))),
                  const SizedBox(width: 7),
                  Expanded(child: OutlinedButton.icon(onPressed: _preview, icon: const Icon(Icons.visibility_outlined, size: 16), label: const Text('预览'))),
                  const SizedBox(width: 7),
                  Expanded(child: FilledButton.icon(onPressed: _saving ? null : _publish, icon: Icon(project.published ? Icons.unpublished_outlined : Icons.rocket_launch_outlined, size: 16), label: Text(project.published ? '取消发布' : '发布'))),
                ]),
              ),
            ]),
    );
  }
}

class WorkshopPreviewPage extends StatefulWidget {
  const WorkshopPreviewPage({super.key, required this.projectId});
  final String projectId;

  @override
  State<WorkshopPreviewPage> createState() => _WorkshopPreviewPageState();
}

class _WorkshopPreviewPageState extends State<WorkshopPreviewPage> {
  WebViewController? _controller;
  WorkshopProject? _project;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('找不到这个应用');
      if (!project.files.contains('index.html')) throw StateError('项目缺少 index.html');
      final docs = await getApplicationDocumentsDirectory();
      final index = File('${docs.path}/xiaowo_workshop/projects/${project.id}/index.html');
      if (!await index.exists()) throw StateError('index.html 文件不存在');
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || const {'file', 'about', 'data', 'javascript'}.contains(uri.scheme)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ))
        ..loadFile(index.path);
      if (!mounted) return;
      setState(() {
        _project = project;
        _controller = controller;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFAFAFA),
    appBar: AppBar(
      backgroundColor: const Color(0xFFFAFAFA),
      surfaceTintColor: Colors.transparent,
      title: Text(_project?.name ?? '应用预览', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      actions: [
        IconButton(tooltip: '重新加载', onPressed: _controller == null ? null : () async {
          final docs = await getApplicationDocumentsDirectory();
          await _controller!.loadFile('${docs.path}/xiaowo_workshop/projects/${widget.projectId}/index.html');
        }, icon: const Icon(Icons.refresh_rounded)),
      ],
    ),
    body: _error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
      : _controller == null
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : WebViewWidget(controller: _controller!),
  );
}

class _WorkshopIconButton extends StatelessWidget {
  const _WorkshopIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(13),
    child: InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: AppColors.secondary)),
    ),
  );
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label, required this.active});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: active ? const Color(0xFFE9F2EC) : const Color(0xFFF1F1F1), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(fontSize: 9, color: active ? const Color(0xFF477354) : AppColors.muted)),
  );
}
, caseSensitive: false), '');
      final trimmedName = rawName.trim();
      final cleanName = trimmedName.isEmpty ? '导入的应用' : trimmedName.substring(0, trimmedName.length > 32 ? 32 : trimmedName.length);
      final project = await WorkshopStore.importProjectZip(bytes: bytes, name: cleanName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导入「${project.name}」')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入 ZIP 失败：$error')));
    }
  }

  Future<void> _exportProjectZip(WorkshopProject project) async {
    try {
      final bytes = await WorkshopStore.exportProjectZip(project.id);
      final safeName = project.name.replaceAll(RegExp(r'[^a-zA-Z0-9_\\-\\u4e00-\\u9fff]'), '_');
      final path = await FilePicker.platform.saveFile(
        fileName: '${safeName.isEmpty ? 'xiaowo-app' : safeName}.zip',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (!mounted || path == null) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('项目 ZIP 已导出')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出 ZIP 失败：$error')));
    }
  }

  Future<void> _openEditor(String id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkshopEditorPage(projectId: id)));
    if (mounted) await _load();
  }

  Future<void> _delete(WorkshopProject project) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这个项目？'),
        content: Text('“${project.name}”的项目文件和发布入口都会被删除。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirm != true) return;
    await WorkshopStore.deleteProject(project.id);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFAFAFA),
    drawer: const AppSideDrawer(active: 'workshop'),
    drawerEnableOpenDragGesture: false,
    body: SafeArea(
      child: Column(children: [
        Builder(builder: (scaffoldContext) => Padding(
          padding: const EdgeInsets.fromLTRB(13, 9, 15, 14),
          child: Row(children: [
            _WorkshopIconButton(icon: Icons.menu_rounded, onTap: () => Scaffold.of(scaffoldContext).openDrawer()),
            const SizedBox(width: 13),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('工坊', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: AppColors.ink)),
              SizedBox(height: 3),
              Text('把想法做成能运行的小应用', style: TextStyle(fontSize: 10, color: AppColors.muted)),
            ])),
            _WorkshopIconButton(icon: Icons.folder_zip_outlined, onTap: _importProjectZip),
            const SizedBox(width: 7),
            _WorkshopIconButton(icon: Icons.add_rounded, onTap: _create),
          ]),
        )),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFF242424), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 43, height: 43, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.widgets_outlined, color: Colors.white, size: 22)),
              const SizedBox(width: 13),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('你的掌上应用工作室', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                SizedBox(height: 5),
                Text('编辑 HTML、CSS、JS，实时预览，再发布成小窝里的独立功能。', style: TextStyle(fontSize: 10, height: 1.5, color: Color(0xFFCCCCCC))),
              ])),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
          child: Row(children: [
            const Text('我的项目', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const Spacer(),
            Text('${_projects.length} 个', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          ]),
        ),
        Expanded(
          child: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : _projects.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 68, height: 68, decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(22)), child: const Icon(Icons.construction_outlined, size: 30, color: AppColors.secondary)),
                    const SizedBox(height: 14),
                    const Text('工坊还是空的', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
                    const SizedBox(height: 6),
                    const Text('创建一个应用，先从 HTML、CSS 和 JS 文件开始。', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.6, color: AppColors.muted)),
                    const SizedBox(height: 16),
                    FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded, size: 17), label: const Text('新建第一个应用')),
                  ]),
                ))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, index) => _projectCard(_projects[index]),
                  ),
                ),
        ),
      ]),
    ),
  );

  Widget _projectCard(WorkshopProject project) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openEditor(project.id),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.web_asset_rounded, size: 23, color: AppColors.secondary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const SizedBox(height: 4),
            Text(project.description.isEmpty ? '${project.files.length} 个文件' : project.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            const SizedBox(height: 6),
            Row(children: [
              _StatusTag(label: project.published ? '已发布为功能' : '编辑中', active: project.published),
              const SizedBox(width: 7),
              Text('${project.files.length} 个文件', style: const TextStyle(fontSize: 9, color: AppColors.muted)),
            ]),
          ])),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'edit') _openEditor(project.id);
              if (value == 'export') _exportProjectZip(project);
              if (value == 'delete') _delete(project);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('编辑项目')),
              PopupMenuItem(value: 'export', child: Text('导出 ZIP 项目')),
              PopupMenuItem(value: 'delete', child: Text('删除项目')),
            ],
          ),
        ]),
      ),
    ),
  );
}

class WorkshopEditorPage extends StatefulWidget {
  const WorkshopEditorPage({super.key, required this.projectId});
  final String projectId;

  @override
  State<WorkshopEditorPage> createState() => _WorkshopEditorPageState();
}

class _WorkshopEditorPageState extends State<WorkshopEditorPage> {
  WorkshopProject? _project;
  String? _selectedFile;
  final TextEditingController _editor = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('项目不存在');
      final selected = project.files.contains(_selectedFile) ? _selectedFile! : project.files.first;
      final content = await WorkshopStore.readFile(project.id, selected);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = selected;
        _editor.text = content;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('打开项目失败：$error')));
    }
  }

  Future<void> _save({bool quiet = false}) async {
    final project = _project;
    final fileName = _selectedFile;
    if (project == null || fileName == null || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await WorkshopStore.writeFile(project.id, fileName, _editor.text);
      if (!mounted) return;
      setState(() => _project = updated);
      if (!quiet) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('文件已保存')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('保存失败：$error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectFile(String name) async {
    if (name == _selectedFile) return;
    await _save(quiet: true);
    try {
      final content = await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('读取文件失败：$error')));
    }
  }

  Future<void> _addFile() async {
    final controller = TextEditingController();
    try {
      final name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('添加项目文件'),
          content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: '例如：data.json')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('添加')),
          ],
        ),
      );
      if (name == null || name.trim().isEmpty || !mounted) return;
      final project = await WorkshopStore.addFile(widget.projectId, name);
      final content = await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('添加文件失败：$error')));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _importFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['html', 'htm', 'css', 'js', 'json', 'txt', 'md', 'svg'],
      );
      if (result == null || result.files.single.path == null || !mounted) return;
      final source = File(result.files.single.path!);
      final name = source.uri.pathSegments.last;
      final content = await source.readAsString();
      final project = await WorkshopStore.writeFile(widget.projectId, name, content);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入文件失败：$error')));
    }
  }

  Future<void> _askAiToBuild() async {
    final project = _project;
    if (project == null) return;
    final prompt = '''请帮我制作一个可以在手机上运行的小应用，项目名称是「${project.name}」。
用途和需求：${project.description.isEmpty ? '请先根据应用名称设计一个实用、完整、易用的版本' : project.description}

请输出一个完整、可直接运行的单文件 HTML 应用，文件名必须是 index.html，CSS 和 JavaScript 都内嵌在 HTML 中。
要求：
1. 适配手机屏幕，交互完整，视觉简洁精致。
2. 不依赖外部 CDN、服务器或第三方在线资源，尽量离线可用。
3. 所有按钮都必须有真实功能，不能只做静态展示。
4. 数据优先保存在本地浏览器存储中。
5. 请把完整 HTML 源码制作成真正的 index.html 文件附件交付，不要只把代码贴在聊天气泡里。
6. 在文件后简短说明功能和如何测试。''';
    await context.push('/chat', extra: {'draftText': prompt});
  }

  Future<void> _importFromWorkspace() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final directory = Directory('${docs.path}/chat_generated');
      if (!await directory.exists()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库里还没有聊天生成的文件')));
        return;
      }
      final candidates = <File>[];
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && const {'html', 'htm', 'css', 'js', 'json', 'txt', 'md', 'svg'}.contains(entity.path.split('.').last.toLowerCase())) {
          candidates.add(entity);
        }
      }
      candidates.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (candidates.isEmpty || !mounted) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库里没有可导入的网页或代码文件')));
        return;
      }
      final selected = await showDialog<File>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('从仓库导入文件'),
          children: [
            for (final file in candidates.take(30))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, file),
                child: Text(file.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      final name = selected.uri.pathSegments.last;
      final content = await selected.readAsString();
      final project = await WorkshopStore.writeFile(widget.projectId, name, content);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导入 $name')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('从仓库导入失败：$error')));
    }
  }

  Future<void> _publish() async {
    await _save(quiet: true);
    final project = _project;
    if (project == null || !mounted) return;
    if (!project.published && !project.files.contains('index.html')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('发布前请先添加 index.html 作为应用入口')));
      return;
    }
    try {
      final updated = await WorkshopStore.setPublished(project.id, !project.published);
      if (!mounted) return;
      setState(() => _project = updated);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(updated.published ? '已发布到侧栏，成为小窝的新功能' : '已从侧栏功能中移除')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('发布失败：$error')));
    }
  }

  Future<void> _preview() async {
    await _save(quiet: true);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkshopPreviewPage(projectId: widget.projectId)));
  }

  @override
  Widget build(BuildContext context) {
    final project = _project;
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAFAFA),
        surfaceTintColor: Colors.transparent,
        title: Text(project?.name ?? '项目编辑器', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        actions: [
          IconButton(tooltip: '让宋祁帮我制作', onPressed: _askAiToBuild, icon: const Icon(Icons.auto_awesome_outlined)),
          IconButton(tooltip: '导入文件', onPressed: _importFile, icon: const Icon(Icons.file_upload_outlined)),
          IconButton(tooltip: '预览应用', onPressed: _preview, icon: const Icon(Icons.play_arrow_rounded)),
          IconButton(tooltip: '保存', onPressed: _saving ? null : () => _save(), icon: const Icon(Icons.save_outlined)),
        ],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : project == null
          ? const Center(child: Text('项目不存在'))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                child: Row(children: [
                  Expanded(child: Text(project.description.isEmpty ? '项目文件' : project.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.muted))),
                  _StatusTag(label: project.published ? '已发布' : '未发布', active: project.published),
                ]),
              ),
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  children: [
                    for (final file in project.files)
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          label: Text(file, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                          selected: _selectedFile == file,
                          onSelected: (_) => _selectFile(file),
                          showCheckmark: false,
                          selectedColor: const Color(0xFFE6E6E6),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFE7E7E7)),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 14),
                      label: const Text('文件', style: TextStyle(fontSize: 10)),
                      onPressed: _addFile,
                      backgroundColor: Colors.white,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE7E7E7)), borderRadius: BorderRadius.circular(16)),
                  clipBehavior: Clip.antiAlias,
                  child: TextField(
                    controller: _editor,
                    expands: true,
                    minLines: null,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textAlignVertical: TextAlignVertical.top,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.55, color: Color(0xFF303030)),
                    decoration: const InputDecoration(contentPadding: EdgeInsets.all(14), border: InputBorder.none, hintText: '在这里编辑文件内容…'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: _importFromWorkspace, icon: const Icon(Icons.inventory_2_outlined, size: 16), label: const Text('从仓库导入'))),
                  const SizedBox(width: 7),
                  Expanded(child: OutlinedButton.icon(onPressed: _preview, icon: const Icon(Icons.visibility_outlined, size: 16), label: const Text('预览'))),
                  const SizedBox(width: 7),
                  Expanded(child: FilledButton.icon(onPressed: _saving ? null : _publish, icon: Icon(project.published ? Icons.unpublished_outlined : Icons.rocket_launch_outlined, size: 16), label: Text(project.published ? '取消发布' : '发布'))),
                ]),
              ),
            ]),
    );
  }
}

class WorkshopPreviewPage extends StatefulWidget {
  const WorkshopPreviewPage({super.key, required this.projectId});
  final String projectId;

  @override
  State<WorkshopPreviewPage> createState() => _WorkshopPreviewPageState();
}

class _WorkshopPreviewPageState extends State<WorkshopPreviewPage> {
  WebViewController? _controller;
  WorkshopProject? _project;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('找不到这个应用');
      if (!project.files.contains('index.html')) throw StateError('项目缺少 index.html');
      final docs = await getApplicationDocumentsDirectory();
      final index = File('${docs.path}/xiaowo_workshop/projects/${project.id}/index.html');
      if (!await index.exists()) throw StateError('index.html 文件不存在');
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || const {'file', 'about', 'data', 'javascript'}.contains(uri.scheme)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ))
        ..loadFile(index.path);
      if (!mounted) return;
      setState(() {
        _project = project;
        _controller = controller;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFAFAFA),
    appBar: AppBar(
      backgroundColor: const Color(0xFFFAFAFA),
      surfaceTintColor: Colors.transparent,
      title: Text(_project?.name ?? '应用预览', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      actions: [
        IconButton(tooltip: '重新加载', onPressed: _controller == null ? null : () async {
          final docs = await getApplicationDocumentsDirectory();
          await _controller!.loadFile('${docs.path}/xiaowo_workshop/projects/${widget.projectId}/index.html');
        }, icon: const Icon(Icons.refresh_rounded)),
      ],
    ),
    body: _error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
      : _controller == null
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : WebViewWidget(controller: _controller!),
  );
}

class _WorkshopIconButton extends StatelessWidget {
  const _WorkshopIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(13),
    child: InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: AppColors.secondary)),
    ),
  );
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label, required this.active});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: active ? const Color(0xFFE9F2EC) : const Color(0xFFF1F1F1), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(fontSize: 9, color: active ? const Color(0xFF477354) : AppColors.muted)),
  );
}
