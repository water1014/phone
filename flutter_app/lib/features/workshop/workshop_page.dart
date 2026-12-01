import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  String _searchQuery = '';

  List<WorkshopProject> get _visibleProjects {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _projects;
    return _projects.where((project) => project.name.toLowerCase().contains(query) || project.description.toLowerCase().contains(query)).toList();
  }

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
    try {
      final draft = await showDialog<_WorkshopProjectDraft>(
        context: context,
        builder: (dialogContext) => const _WorkshopCreateDialog(),
      );
      if (draft == null || !mounted) return;
      final project = await WorkshopStore.createProject(
        name: draft.name,
        description: draft.description,
      );
      if (!mounted) return;
      await _openEditor(project.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('创建失败：$error')),
        );
      }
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
      final fileName = picked.name;
      final rawName = fileName.toLowerCase().endsWith('.zip')
          ? fileName.substring(0, fileName.length - 4)
          : fileName;
      final trimmedName = rawName.trim();
      final cleanName = trimmedName.isEmpty
          ? '导入的应用'
          : trimmedName.substring(0, trimmedName.length > 32 ? 32 : trimmedName.length);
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
      final safeName = project.name.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\u4e00-\u9fff]'), '_');
      final path = await FilePicker.platform.saveFile(
        fileName: '${safeName.isEmpty ? 'xiaowo-project' : safeName}.zip',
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

  Future<void> _duplicate(WorkshopProject project) async {
    try {
      final copy = await WorkshopStore.duplicateProject(project.id);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已复制「${copy.name}」')));
      await _openEditor(copy.id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('复制项目失败：$error')));
    }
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
    backgroundColor: const Color(0xFFF7F7F5),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Container(
            height: 49,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE8E8E6)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .025), blurRadius: 12, offset: const Offset(0, 3))]),
            child: Row(children: [
              const SizedBox(width: 13),
              const Icon(Icons.search_rounded, size: 18, color: AppColors.muted),
              const SizedBox(width: 9),
              Expanded(child: TextField(
                onChanged: (value) => setState(() => _searchQuery = value),
                style: const TextStyle(fontSize: 12, color: AppColors.ink),
                decoration: const InputDecoration(
                  hintText: '搜索应用名称或描述',
                  hintStyle: TextStyle(fontSize: 11, color: AppColors.muted),
                  border: InputBorder.none,
                  isDense: true,
                ),
              )),
              if (_searchQuery.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _searchQuery = ''),
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
              const SizedBox(width: 5),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 0, 17, 11),
          child: Row(children: [
            const Text('应用空间', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -.2, color: AppColors.ink)),
            const Spacer(),
            Text('全部 ${_projects.length} 个', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Row(children: [
            Expanded(
              child: _WorkshopSummaryTile(
                icon: Icons.widgets_outlined,
                label: '全部应用',
                value: '${_projects.length}',
                tint: const Color(0xFFECEFEA),
                accent: const Color(0xFF71836F),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _WorkshopSummaryTile(
                icon: Icons.rocket_launch_outlined,
                label: '已发布',
                value: '${_projects.where((project) => project.published).length}',
                tint: const Color(0xFFEDEDF2),
                accent: const Color(0xFF7D829A),
              ),
            ),
          ]),
        ),
        Expanded(
          child: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : _visibleProjects.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 68, height: 68, decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(22)), child: const Icon(Icons.construction_outlined, size: 30, color: AppColors.secondary)),
                    const SizedBox(height: 14),
                    Text(_projects.isEmpty ? '工坊还是空的' : '没有找到匹配的应用', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
                    const SizedBox(height: 6),
                    Text(_projects.isEmpty ? '创建一个应用，先从 HTML、CSS 和 JS 文件开始。' : '换个关键词试试，或者清空搜索。', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, height: 1.6, color: AppColors.muted)),
                    const SizedBox(height: 16),
                    if (_projects.isEmpty) FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded, size: 17), label: const Text('新建第一个应用'))
                    else OutlinedButton(onPressed: () => setState(() => _searchQuery = ''), child: const Text('清空搜索')),
                  ]),
                ))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _visibleProjects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _projectCard(_visibleProjects[index]),
                  ),
                ),
        ),
      ]),
    ),
  );

  Widget _projectCard(WorkshopProject project) {
    const accents = <Color>[
      Color(0xFF8A9B88),
      Color(0xFF8B91AA),
      Color(0xFFB18E79),
      Color(0xFF7899A3),
      Color(0xFFA18BAA),
    ];
    final accent = accents[project.id.hashCode.abs() % accents.length];
    final tint = Color.alphaBlend(accent.withValues(alpha: .09), Colors.white);
    final date = '${project.updatedAt.month.toString().padLeft(2, '0')}/${project.updatedAt.day.toString().padLeft(2, '0')}';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFEAEAE7)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF25251F).withValues(alpha: .045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openEditor(project.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        project.published ? Icons.rocket_launch_rounded : Icons.widgets_rounded,
                        size: 22,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            project.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.2,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            project.description.isEmpty ? '还没有添加应用说明' : project.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      tooltip: '应用管理',
                      icon: const Icon(Icons.more_horiz_rounded, size: 21, color: AppColors.muted),
                      onSelected: (value) {
                        if (value == 'edit') _openEditor(project.id);
                        if (value == 'duplicate') _duplicate(project);
                        if (value == 'export') _exportProjectZip(project);
                        if (value == 'delete') _delete(project);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑应用')),
                        PopupMenuItem(value: 'duplicate', child: Text('复制为新应用')),
                        PopupMenuItem(value: 'export', child: Text('导出 ZIP')),
                        PopupMenuItem(value: 'delete', child: Text('删除应用')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                Container(
                  height: 1,
                  color: const Color(0xFFF0F0ED),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _StatusTag(label: project.published ? '已发布' : '草稿', active: project.published),
                    const SizedBox(width: 9),
                    Icon(Icons.folder_open_outlined, size: 13, color: AppColors.muted.withValues(alpha: .8)),
                    const SizedBox(width: 4),
                    Text(
                      '${project.files.length} 个文件',
                      style: const TextStyle(fontSize: 10, color: AppColors.muted),
                    ),
                    const SizedBox(width: 12),
                    Icon(Icons.schedule_rounded, size: 12, color: AppColors.muted.withValues(alpha: .8)),
                    const SizedBox(width: 4),
                    Text(date, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                    const Spacer(),
                    Icon(Icons.arrow_forward_rounded, size: 16, color: accent.withValues(alpha: .8)),
                    const SizedBox(width: 3),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WorkshopEditorPage extends StatefulWidget {
  const WorkshopEditorPage({super.key, required this.projectId});
  final String projectId;

  @override
  State<WorkshopEditorPage> createState() => _WorkshopEditorPageState();
}

class _WorkshopEditorPageState extends State<WorkshopEditorPage> with WidgetsBindingObserver {
  WorkshopProject? _project;
  String? _selectedFile;
  final TextEditingController _editor = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  Timer? _autoSaveTimer;
  String _saveStatus = '已保存';

  bool _isBinaryFile(String? name) {
    if (name == null || !name.contains('.')) return false;
    return const {'pdf', 'docx', 'pptx', 'xlsx'}.contains(name.split('.').last.toLowerCase());
  }

  String _binaryFileNotice(String name) => '这是一个二进制文件：$name\\n文件已保存在工坊，可通过导出 ZIP 或聊天附件打开。';


  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (_dirty) unawaited(_saveQuietly());
    }
  }

  Future<void> _saveQuietly() async {
    await _save(quiet: true);
  }

  void _markDirty(String value) {
    if (!_dirty) setState(() => _dirty = true);
    setState(() => _saveStatus = '有未保存的修改');
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) unawaited(_saveQuietly());
    });
  }

  Future<void> _saveSnapshot(String projectId, String fileName, String content) async {
    try {
      await WorkshopStore.writeFile(projectId, fileName, content);
    } catch (_) {}
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final project = _project;
    final fileName = _selectedFile;
    if (_dirty && project != null && fileName != null) {
      unawaited(_saveSnapshot(project.id, fileName, _editor.text));
    }
    _editor.dispose();
    super.dispose();
  }

  Future<void> _handleBack() async {
    final saved = await _save(quiet: true);
    if (saved && mounted) Navigator.of(context).pop();
  }

  Future<void> _load() async {
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('项目不存在');
      final selected = project.files.isEmpty
          ? null
          : project.files.contains(_selectedFile)
              ? _selectedFile!
              : project.files.contains('index.html') ? 'index.html' : project.files.first;
      final content = selected == null
          ? ''
          : _isBinaryFile(selected)
              ? _binaryFileNotice(selected)
              : await WorkshopStore.readFile(project.id, selected);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = selected;
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已保存';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('打开项目失败：$error')));
    }
  }

  Future<bool> _save({bool quiet = false}) async {
    final project = _project;
    final fileName = _selectedFile;
    if (project == null || _saving) return false;
    if (fileName == null) return !_dirty;
    if (!_dirty) return true;
    _autoSaveTimer?.cancel();
    final snapshot = _editor.text;
    setState(() {
      _saving = true;
      _saveStatus = '正在保存…';
    });
    try {
      final updated = await WorkshopStore.writeFile(project.id, fileName, snapshot);
      if (!mounted) return false;
      final changedAgain = _editor.text != snapshot;
      setState(() {
        _project = updated;
        _dirty = changedAgain;
        _saveStatus = changedAgain ? '有新的修改待保存' : '已自动保存';
      });
      if (!quiet && !changedAgain) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('文件已保存')));
      }
      if (changedAgain) {
        _autoSaveTimer?.cancel();
        _autoSaveTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) unawaited(_saveQuietly());
        });
      }
      return !changedAgain;
    } catch (error) {
      if (mounted) {
        setState(() => _saveStatus = '保存失败');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败，内容仍保留在编辑器中：$error')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectFile(String name) async {
    if (name == _selectedFile || _saving) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    try {
      final content = _isBinaryFile(name)
          ? _binaryFileNotice(name)
          : await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _selectedFile = name;
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已保存';
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('读取文件失败，当前编辑内容已保留：$error')),
        );
      }
    }
  }

  Future<void> _editProjectDetails() async {
    final project = _project;
    if (project == null || _saving) return;
    final result = await showDialog<_WorkshopProjectDraft>(
      context: context,
      builder: (dialogContext) => _WorkshopCreateDialog(
        title: '编辑项目资料',
        actionLabel: '保存修改',
        initialName: project.name,
        initialDescription: project.description,
      ),
    );
    if (result == null || !mounted) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    try {
      final updated = await WorkshopStore.updateProjectDetails(
        id: project.id,
        name: result.name,
        description: result.description,
      );
      if (!mounted) return;
      setState(() => _project = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('项目资料已更新')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('更新项目资料失败：$error')));
    }
  }

  Future<void> _renameFile(String oldName) async {
    if (_saving || _project == null) return;
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _WorkshopFileNameDialog(
        title: '重命名项目文件',
        actionLabel: '保存名称',
        initialName: oldName,
      ),
    );
    if (newName == null || newName.trim().isEmpty || !mounted) return;
    if (newName.trim() == oldName) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    try {
      final updated = await WorkshopStore.renameFile(widget.projectId, oldName, newName);
      if (!mounted) return;
      setState(() {
        _project = updated;
        if (_selectedFile == oldName) _selectedFile = newName.trim();
        _dirty = false;
        _saveStatus = '已保存';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已重命名为 ${newName.trim()}')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('重命名失败：$error')));
    }
  }

  Future<void> _deleteFile(String name) async {
    if (_saving || _project == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这个文件？'),
        content: Text('「$name」将从项目中删除，此操作无法撤销。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除', style: TextStyle(color: Color(0xFFB54747)))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    try {
      final updated = await WorkshopStore.deleteFile(widget.projectId, name);
      if (!mounted) return;
      final next = updated.files.isEmpty
          ? null
          : updated.files.contains('index.html')
              ? 'index.html'
              : updated.files.first;
      final content = next == null ? '' : await WorkshopStore.readFile(updated.id, next);
      if (!mounted) return;
      setState(() {
        _project = updated;
        if (_selectedFile == name) {
          _selectedFile = next;
          _editor.text = content;
          _dirty = false;
          _saveStatus = '已保存';
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已删除 $name')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('删除文件失败：$error')));
    }
  }

  Future<void> _addFile() async {
    try {
      final name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => const _WorkshopFileNameDialog(),
      );
      if (name == null || name.trim().isEmpty || !mounted) return;
      final saved = _selectedFile == null ? true : await _save(quiet: true);
      if (!saved || !mounted) return;
      final project = await WorkshopStore.addFile(widget.projectId, name);
      final content = await WorkshopStore.readFile(widget.projectId, name);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已保存';
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('添加文件失败：$error')));
    }
  }

  String _importTargetName(String sourceName) {
    // Import keeps the repository's original filename. Making an HTML file
    // the app entry is an explicit action through "设为应用入口".
    return sourceName;
  }

  Future<bool> _confirmReplaceImportedFile(String name, {String? sourceName}) async {
    final project = _project;
    if (project == null || !project.files.contains(name)) return true;
    final importingHtml = name == 'index.html' && sourceName != null && sourceName != 'index.html';
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(importingHtml ? '替换应用入口？' : '替换已有文件？'),
        content: Text(importingHtml
            ? '「$sourceName」将作为应用首页，替换当前的 index.html。原来的其他文件会保留。'
            : '项目中已经有「$name」。继续导入会覆盖当前文件内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('覆盖导入'),
          ),
        ],
      ),
    ) == true;
  }

  Future<void> _setAsEntry(String fileName) async {
    if (_saving || _project == null || fileName == 'index.html') return;
    final lower = fileName.toLowerCase();
    if (!lower.endsWith('.html') && !lower.endsWith('.htm')) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    try {
      final content = await WorkshopStore.readFile(widget.projectId, fileName);
      final updated = await WorkshopStore.writeFile(widget.projectId, 'index.html', content);
      if (!mounted) return;
      setState(() {
        _project = updated;
        _selectedFile = 'index.html';
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已设为应用入口';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('「$fileName」现在是应用首页，预览会打开它')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('设置应用入口失败：$error')));
    }
  }

  Future<void> _importFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['html', 'htm', 'css', 'js', 'json', 'txt', 'md', 'svg', 'pdf', 'docx', 'pptx', 'xlsx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty || !mounted) return;
      final picked = result.files.single;
      if (picked.size > 25 * 1024 * 1024) throw StateError('单个文件不能超过 25 MB');
      final sourceName = WorkshopStore.validateFileName(picked.name);
      final name = _importTargetName(sourceName);
      if (!await _confirmReplaceImportedFile(name, sourceName: sourceName) || !mounted) return;
      final bytes = picked.bytes ??
          (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null) throw StateError('无法读取所选文件');
      if (bytes.length > 25 * 1024 * 1024) throw StateError('单个文件不能超过 25 MB');
      final saved = _selectedFile == null ? true : await _save(quiet: true);
      if (!saved || !mounted) return;
      final isBinary = _isBinaryFile(name);
      final project = isBinary
          ? await WorkshopStore.writeBytesFile(widget.projectId, name, bytes)
          : await WorkshopStore.writeFile(widget.projectId, name, utf8.decode(bytes));
      final content = isBinary ? _binaryFileNotice(name) : utf8.decode(bytes);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已保存';
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入文件失败：$error')));
    }
  }

  Future<void> _editAppActions() async {
    final project = _project;
    if (project == null || _saving) return;
    final existing = await WorkshopStore.readFile(project.id, 'actions.json').catchError((_) => '');
    if (!mounted) return;
    final controller = TextEditingController(
      text: existing.isEmpty
          ? const JsonEncoder.withIndent('  ').convert({
              'actions': [
                {
                  'id': 'add_todo',
                  'name': '新增待办',
                  'description': '向 todos 列表添加一条待办',
                  'operation': 'append',
                  'path': 'todos',
                  'fields': {'id': 'id', 'title': 'title', 'done': 'done'},
                },
              ],
            })
          : existing,
    );
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('应用动作配置'),
        content: SizedBox(
          width: 520,
          height: 360,
          child: Column(children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '定义宋祁可以调用的应用动作。保存后，先发布应用并开启写入权限；聊天中读取应用即可看到动作说明。',
                style: TextStyle(fontSize: 11, height: 1.5, color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(child: TextField(
              controller: controller,
              expands: true,
              minLines: null,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, height: 1.5),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF8F8F8),
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                hintText: '{"actions": []}',
              ),
            )),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('保存配置')),
        ],
      ),
    );
    if (shouldSave != true || !mounted) {
      controller.dispose();
      return;
    }
    try {
      final saved = await _save(quiet: true);
      if (!saved || !mounted) return;
      final updated = await WorkshopStore.saveAppActions(project.id, controller.text);
      if (!mounted) return;
      setState(() => _project = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('应用动作已保存')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('动作配置无效：$error')));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _showAssistantPermissions() async {
    final project = _project;
    if (project == null) return;
    final current = await WorkshopStore.assistantPermissions(project.id);
    if (!mounted) return;
    var readAllowed = current['read'] ?? true;
    var writeAllowed = current['write'] ?? false;
    final result = await showDialog<Map<String, bool>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('宋祁的应用权限'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('允许读取'),
              subtitle: const Text('读取应用介绍、源码摘要和 data.json'),
              value: readAllowed,
              onChanged: (value) => setDialogState(() => readAllowed = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('允许写入'),
              subtitle: const Text('允许宋祁更新应用 data.json，写入仍会经过确认'),
              value: writeAllowed,
              onChanged: (value) => setDialogState(() => writeAllowed = value),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {'read': readAllowed, 'write': writeAllowed}),
              child: const Text('保存权限'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await WorkshopStore.setAssistantPermissions(
      project.id,
      read: result['read'] ?? true,
      write: result['write'] ?? false,
    );
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('宋祁的应用权限已更新')));
  }

  void _showBridgeHelp() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('小窝数据接口'),
        content: const SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('发布应用后，宋祁可以在聊天中读取应用介绍、源码摘要和 data.json，也可以在获得确认后更新应用数据。'),
            SizedBox(height: 12),
            Text('读取数据', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 5),
            SelectableText('const data = await Xiaowo.getData();'),
            SizedBox(height: 12),
            Text('保存数据', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 5),
            SelectableText('await Xiaowo.setData({ todos: [], count: 0 });'),
            SizedBox(height: 12),
            Text('监听宋祁更新的数据', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 5),
            SelectableText('Xiaowo.onDataChange(data => render(data));'),
            SizedBox(height: 12),
            Text('数据保存在本机。setData 会整体替换 data.json，请先读取旧数据再合并，避免覆盖已有字段。'),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('知道了'))],
      ),
    );
  }

  Future<void> _askAiToBuild() async {
    final project = _project;
    if (project == null) return;
    final prompt = '''请帮我制作一个可以在手机上运行的小应用，项目名称是「${project.name}」。
用途和需求：${project.description.isEmpty ? '请先根据应用名称设计一个实用、完整、易用的版本' : project.description}

请输出一个完整、可直接运行的单文件 HTML 应用，文件名必须是 index.html，CSS 和 JavaScript 都内嵌在 HTML 中。
如果需要保存业务数据，请使用小窝桥接接口：await Xiaowo.getData() 读取 JSON 对象，await Xiaowo.setData(newData) 保存完整 JSON 对象，Xiaowo.onDataChange(data => render(data)) 监听宋祁在聊天中写入的数据。首次调用请放在页面加载完成后；保存时先读取并合并旧数据，不要无故覆盖字段。
如果需要让宋祁在聊天中执行应用内具体操作，请额外生成 actions.json，格式为 {"actions":[{"id":"add_todo","name":"新增待办","description":"...","operation":"append","path":"todos","fields":{"id":"id","title":"title","done":"done"}}]}。动作仅支持 append、set、increment、toggle、remove_by_id、update_by_id；data.json 必须初始化对应数据结构。
要求：
1. 适配手机屏幕，交互完整，视觉简洁精致。
2. 不依赖外部 CDN、服务器或第三方在线资源，尽量离线可用。
3. 所有按钮都必须有真实功能，不能只做静态展示。
4. 业务数据以 Xiaowo.getData()/setData() 为唯一持久化来源；localStorage 只用于非关键界面偏好，避免聊天操作与页面数据分叉。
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
        if (entity is File) {
          final name = entity.uri.pathSegments.isEmpty ? '' : Uri.decodeComponent(entity.uri.pathSegments.last);
          final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
          const supported = {
            'html', 'htm', 'css', 'js', 'mjs', 'ts', 'tsx', 'jsx', 'json',
            'txt', 'md', 'markdown', 'csv', 'xml', 'yaml', 'yml', 'log',
            'svg', 'dart', 'py', 'java', 'kt', 'kts', 'swift', 'c', 'h',
            'cpp', 'hpp', 'rs', 'go', 'php', 'rb', 'sh', 'bash', 'sql',
            'toml', 'ini', 'conf', 'properties', 'gradle',
          };
          if (!name.startsWith('.') && !name.endsWith('.source.txt') &&
              !name.contains('.tmp-') && !name.contains('.bak-') &&
              supported.contains(extension)) {
            candidates.add(entity);
          }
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
      final sourceName = WorkshopStore.validateFileName(selected.uri.pathSegments.last);
      final name = _importTargetName(sourceName);
      if (!await _confirmReplaceImportedFile(name, sourceName: sourceName) || !mounted) return;
      final length = await selected.length();
      if (length > 25 * 1024 * 1024) throw StateError('单个文件不能超过 25 MB');
      final bytes = await selected.readAsBytes();
      final saved = _selectedFile == null ? true : await _save(quiet: true);
      if (!saved || !mounted) return;
      final isBinary = _isBinaryFile(name);
      final project = isBinary
          ? await WorkshopStore.writeBytesFile(widget.projectId, name, bytes)
          : await WorkshopStore.writeFile(widget.projectId, name, utf8.decode(bytes));
      final content = isBinary ? _binaryFileNotice(name) : utf8.decode(bytes);
      if (!mounted) return;
      setState(() {
        _project = project;
        _selectedFile = name;
        _editor.text = content;
        _dirty = false;
        _saveStatus = '已保存';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导入 $name')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('从仓库导入失败：$error')));
    }
  }

  Future<void> _publish() async {
    if (_saving) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    final project = _project;
    if (project == null) return;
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
    if (_saving) return;
    final saved = await _save(quiet: true);
    if (!saved || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkshopPreviewPage(projectId: widget.projectId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = _project;
    return PopScope<Object?>(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F7F5),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(tooltip: '返回', onPressed: _handleBack, icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19)),
        titleSpacing: 2,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(project?.name ?? '项目编辑器', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          Text(_saving ? '正在保存…' : _saveStatus, style: TextStyle(fontSize: 9, color: _dirty ? const Color(0xFF9A6B32) : AppColors.muted)),
        ]),
        actions: [
          IconButton(tooltip: '预览应用', onPressed: _preview, icon: const Icon(Icons.play_circle_outline_rounded, size: 23)),
          IconButton(tooltip: '保存', onPressed: _saving ? null : () => _save(), icon: const Icon(Icons.save_outlined, size: 21)),
          PopupMenuButton<String>(
            tooltip: '项目工具',
            onSelected: (value) {
              switch (value) {
                case 'details': _editProjectDetails(); break;
                case 'permissions': _showAssistantPermissions(); break;
                case 'bridge': _showBridgeHelp(); break;
                case 'actions': _editAppActions(); break;
                case 'ai': _askAiToBuild(); break;
                case 'import': _importFile(); break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'ai', child: Row(children: [Icon(Icons.auto_awesome_outlined, size: 19), SizedBox(width: 12), Text('让宋祁帮我制作')])),
              PopupMenuItem(value: 'actions', child: Row(children: [Icon(Icons.bolt_outlined, size: 19), SizedBox(width: 12), Text('应用动作配置')])),
              PopupMenuItem(value: 'permissions', child: Row(children: [Icon(Icons.security_outlined, size: 19), SizedBox(width: 12), Text('宋祁应用权限')])),
              PopupMenuItem(value: 'bridge', child: Row(children: [Icon(Icons.hub_outlined, size: 19), SizedBox(width: 12), Text('小窝数据接口')])),
              PopupMenuItem(value: 'details', child: Row(children: [Icon(Icons.edit_outlined, size: 19), SizedBox(width: 12), Text('项目资料')])),
              PopupMenuItem(value: 'import', child: Row(children: [Icon(Icons.file_upload_outlined, size: 19), SizedBox(width: 12), Text('导入文件')])),
            ],
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : project == null
          ? const Center(child: Text('项目不存在'))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 5, 16, 13),
                child: Row(children: [
                  Expanded(child: Text(project.description.isEmpty ? '项目文件' : project.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.muted))),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: _dirty ? const Color(0xFFFFF3E2) : const Color(0xFFEDEDEB), borderRadius: BorderRadius.circular(20)), child: Text(_saving ? '正在保存…' : _saveStatus, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: _dirty ? const Color(0xFF9A6B32) : AppColors.muted))),
                  const SizedBox(width: 8),
                  _StatusTag(label: project.published ? '已发布' : '未发布', active: project.published),
                ]),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  children: [
                    for (final file in project.files)
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          ChoiceChip(
                            label: Text(file, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                            selected: _selectedFile == file,
                            onSelected: _saving ? null : (_) => _selectFile(file),
                            showCheckmark: false,
                            selectedColor: const Color(0xFFE7E7E4),
                            backgroundColor: Colors.white,
                            side: BorderSide(color: _selectedFile == file ? const Color(0xFFD8D8D4) : const Color(0xFFEAEAE8)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          PopupMenuButton<String>(
                              tooltip: '文件操作',
                              padding: EdgeInsets.zero,
                              iconSize: 17,
                              onSelected: (value) {
                                if (value == 'entry') _setAsEntry(file);
                                if (value == 'rename') _renameFile(file);
                                if (value == 'delete') _deleteFile(file);
                              },
                              itemBuilder: (_) => [
                                if (file != 'index.html' && (file.toLowerCase().endsWith('.html') || file.toLowerCase().endsWith('.htm')))
                                  const PopupMenuItem(value: 'entry', child: Row(children: [Icon(Icons.home_outlined, size: 18), SizedBox(width: 9), Text('设为应用入口')])),
                                const PopupMenuItem(value: 'rename', child: Text('重命名')),
                                const PopupMenuItem(value: 'delete', child: Text('删除文件')),
                              ],
                            ),
                        ]),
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
                  margin: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE8E8E6)), borderRadius: BorderRadius.circular(19), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .025), blurRadius: 16, offset: const Offset(0, 4))]),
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
                    readOnly: _isBinaryFile(_selectedFile),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.65, color: Color(0xFF303030)),
                    readOnly: _selectedFile == null,
                    decoration: InputDecoration(contentPadding: const EdgeInsets.fromLTRB(17, 17, 17, 22), border: InputBorder.none, hintText: _selectedFile == null ? '项目中还没有文件，点击上方「文件」新建' : '在这里编辑文件内容…', hintStyle: const TextStyle(color: Color(0xFFB0B0AC), fontSize: 12)),
                    onChanged: _markDirty,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 15),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: _importFromWorkspace, icon: const Icon(Icons.inventory_2_outlined, size: 16), label: const Text('从仓库导入'))),
                  const SizedBox(width: 7),
                  Expanded(child: OutlinedButton.icon(onPressed: _preview, icon: const Icon(Icons.visibility_outlined, size: 16), label: const Text('预览'))),
                  const SizedBox(width: 7),
                  Expanded(child: FilledButton.icon(onPressed: _saving ? null : _publish, icon: Icon(project.published ? Icons.unpublished_outlined : Icons.rocket_launch_outlined, size: 16), label: Text(project.published ? '取消发布' : '发布'))),
                ]),
              ),
            ]),
      ),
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
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WorkshopStore.appDataChanged.addListener(_onAppDataChanged);
    _prepare();
  }

  void _onAppDataChanged() {
    if (WorkshopStore.appDataChanged.value != widget.projectId || _controller == null) return;
    unawaited(_dispatchLatestData());
  }

  Future<void> _dispatchLatestData() async {
    try {
      final data = await WorkshopStore.readAppData(widget.projectId);
      final encoded = jsonEncode(data);
      await _controller?.runJavaScript("window.dispatchEvent(new CustomEvent('xiaowo:data',{detail:$encoded}));");
    } catch (_) {}
  }

  Future<void> _handleBridgeMessage(JavaScriptMessage message) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      final payload = jsonDecode(message.message);
      if (payload is! Map) return;
      final type = payload['type']?.toString();
      final requestId = jsonEncode(payload['id']?.toString() ?? '');
      if (type == 'getData') {
        final data = await WorkshopStore.readAppData(widget.projectId);
        final encodedData = jsonEncode(data);
        await controller.runJavaScript("window.dispatchEvent(new CustomEvent('xiaowo:response',{detail:{id:$requestId,data:$encodedData}}));");
      } else if (type == 'setData') {
        final data = payload['data'];
        if (data is! Map) throw StateError('数据必须是 JSON 对象');
        await WorkshopStore.writeAppData(widget.projectId, Map<String, dynamic>.from(data));
        await controller.runJavaScript("window.dispatchEvent(new CustomEvent('xiaowo:response',{detail:{id:$requestId,success:true}}));");
      }
    } catch (error) {
      final safeError = jsonEncode(error.toString());
      await controller.runJavaScript("window.dispatchEvent(new CustomEvent('xiaowo:error',{detail:$safeError}));");
    }
  }

  @override
  void dispose() {
    WorkshopStore.appDataChanged.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _prepare() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final project = await WorkshopStore.getProject(widget.projectId);
      if (project == null) throw StateError('找不到这个应用');
      final entryName = project.files.contains('index.html')
          ? 'index.html'
          : project.files.firstWhere(
              (name) => name.toLowerCase().endsWith('.html') || name.toLowerCase().endsWith('.htm'),
              orElse: () => '',
            );
      if (entryName.isEmpty) throw StateError('这个项目没有 HTML 页面，文件仍可在编辑器中查看和管理');
      final docs = await getApplicationDocumentsDirectory();
      final index = File('${docs.path}/xiaowo_workshop/projects/${project.id}/$entryName');
      if (!await index.exists()) throw StateError('项目入口文件不存在：$entryName');
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel('Xiaowo', onMessageReceived: _handleBridgeMessage);
      await controller.setBackgroundColor(const Color(0xFFFAFAFA));
      await controller.setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (!mounted) return;
          unawaited(controller.runJavaScript("""
            (() => {
              const nativeBridge = window.Xiaowo;
              let sequence = 0;
              window.Xiaowo = {
                getData: () => new Promise(resolve => {
                  const id = String(++sequence);
                  const listener = event => {
                    if (event.detail?.id !== id) return;
                    window.removeEventListener('xiaowo:response', listener);
                    resolve(event.detail.data || {});
                  };
                  window.addEventListener('xiaowo:response', listener);
                  nativeBridge.postMessage(JSON.stringify({type: 'getData', id}));
                }),
                setData: data => new Promise(resolve => {
                  const id = String(++sequence);
                  const listener = event => {
                    if (event.detail?.id !== id) return;
                    window.removeEventListener('xiaowo:response', listener);
                    resolve(event.detail.success === true);
                  };
                  window.addEventListener('xiaowo:response', listener);
                  nativeBridge.postMessage(JSON.stringify({type: 'setData', id, data}));
                }),
                onDataChange: callback => window.addEventListener('xiaowo:data', event => callback(event.detail || {}))
              };
            })();
          """));
          setState(() {
            _loading = false;
            _error = null;
          });
        },
        onWebResourceError: (error) {
          if (!mounted || error.isForMainFrame != true) return;
          setState(() {
            _loading = false;
            _error = '预览页面加载失败：${error.description}';
          });
        },
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri == null) return NavigationDecision.prevent;
          if (const {'file', 'about', 'data', 'javascript'}.contains(uri.scheme)) {
            return NavigationDecision.navigate;
          }
          return NavigationDecision.prevent;
        },
      ));
      if (!mounted) return;
      setState(() {
        _project = project;
        _controller = controller;
      });
      await controller.loadFile(index.path);
      // Page completion and main-frame failures are handled by the delegate.
      // Keep this fallback in case the platform does not emit a callback.
      if (!mounted) return;
      if (_loading && _error == null) {
        setState(() => _loading = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '预览加载失败：$error';
        _loading = false;
      });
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
        IconButton(
          tooltip: '重新加载',
          onPressed: _loading ? null : _prepare,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: _error != null
      ? Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 32, color: AppColors.muted),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _prepare,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        )
      : _loading || _controller == null
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : WebViewWidget(controller: _controller!),
  );
}

class _WorkshopSummaryTile extends StatelessWidget {
  const _WorkshopSummaryTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color tint;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: const Color(0xFFEAEAE7)),
    ),
    child: Row(children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, size: 17, color: accent),
      ),
      const SizedBox(width: 9),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 9, color: AppColors.muted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 17, height: 1.1, fontWeight: FontWeight.w700, color: AppColors.ink)),
        ],
      )),
    ]),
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


class _WorkshopProjectDraft {
  const _WorkshopProjectDraft({required this.name, required this.description});

  final String name;
  final String description;
}

class _WorkshopCreateDialog extends StatefulWidget {
  const _WorkshopCreateDialog({
    this.title = '新建应用',
    this.actionLabel = '创建工作区',
    this.initialName = '',
    this.initialDescription = '',
  });

  final String title;
  final String actionLabel;
  final String initialName;
  final String initialDescription;

  @override
  State<_WorkshopCreateDialog> createState() => _WorkshopCreateDialogState();
}

class _WorkshopCreateDialogState extends State<_WorkshopCreateDialog> {
  late final TextEditingController _name;
  late final TextEditingController _description;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    _description = TextEditingController(text: widget.initialDescription);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: '应用名称',
              hintText: '例如：每日心情记录',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _description,
            maxLines: 2,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: '简单描述',
              hintText: '这个小应用可以做什么',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _WorkshopProjectDraft(
              name: _name.text.trim(),
              description: _description.text.trim(),
            ),
          ),
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

class _WorkshopFileNameDialog extends StatefulWidget {
  const _WorkshopFileNameDialog({
    this.title = '添加项目文件',
    this.actionLabel = '添加',
    this.initialName = '',
  });

  final String title;
  final String actionLabel;
  final String initialName;

  @override
  State<_WorkshopFileNameDialog> createState() => _WorkshopFileNameDialogState();
}

class _WorkshopFileNameDialogState extends State<_WorkshopFileNameDialog> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      decoration: const InputDecoration(hintText: '例如：data.json'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
      FilledButton(onPressed: () => Navigator.pop(context, _name.text.trim()), child: Text(widget.actionLabel)),
    ],
  );
}

