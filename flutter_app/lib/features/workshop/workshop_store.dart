import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WorkshopProject {
  const WorkshopProject({
    required this.id,
    required this.name,
    required this.description,
    required this.files,
    required this.published,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final List<String> files;
  final bool published;
  final DateTime updatedAt;

  factory WorkshopProject.fromJson(Map<String, dynamic> json) => WorkshopProject(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? '未命名应用',
    description: json['description']?.toString() ?? '',
    files: (json['files'] as List? ?? const []).map((value) => value.toString()).toList(),
    published: json['published'] == true,
    updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'files': files,
    'published': published,
    'updatedAt': updatedAt.toIso8601String(),
  };

  WorkshopProject copyWith({
    String? name,
    String? description,
    List<String>? files,
    bool? published,
    DateTime? updatedAt,
  }) => WorkshopProject(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    files: files ?? this.files,
    published: published ?? this.published,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

class WorkshopStore {
  WorkshopStore._();

  static final ValueNotifier<List<WorkshopProject>> publishedProjects = ValueNotifier(const []);
  static final ValueNotifier<String?> appDataChanged = ValueNotifier(null);

  static Future<void> refreshPublished() async {
    try {
      publishedProjects.value = await listProjects(publishedOnly: true);
    } catch (_) {
      publishedProjects.value = const [];
    }
  }

  static Future<Directory> _root() async {
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}/xiaowo_workshop/projects');
    if (!await root.exists()) await root.create(recursive: true);
    return root;
  }

  static Future<Directory> _projectDirectory(String id) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id)) {
      throw ArgumentError('无效的项目编号');
    }
    final root = await _root();
    return Directory('${root.path}/$id');
  }

  static String validateFileName(String input) {
    final name = input.trim();
    if (name.isEmpty || name.length > 80 || name.contains('..') ||
        name.startsWith('/') || name.startsWith('.') ||
        !RegExp(r'^[a-zA-Z0-9_-]+\.[a-zA-Z0-9]{1,10}$').hasMatch(name)) {
      throw ArgumentError('文件名只支持英文、数字、下划线和短横线，例如 index.html');
    }
    return name;
  }

  static Future<List<WorkshopProject>> listProjects({bool publishedOnly = false}) async {
    final root = await _root();
    final projects = <WorkshopProject>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final metadata = File('${entity.path}/project.json');
      if (!await metadata.exists()) continue;
      try {
        final decoded = jsonDecode(await metadata.readAsString());
        if (decoded is! Map) continue;
        final project = WorkshopProject.fromJson(Map<String, dynamic>.from(decoded));
        if (project.id.isEmpty || (publishedOnly && !project.published)) continue;
        projects.add(project);
      } catch (_) {
        // Ignore one damaged project metadata file without hiding other projects.
      }
    }
    projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return projects;
  }

  static Future<WorkshopProject?> getProject(String id) async {
    final directory = await _projectDirectory(id);
    final metadata = File('${directory.path}/project.json');
    if (!await metadata.exists()) return null;
    final decoded = jsonDecode(await metadata.readAsString());
    if (decoded is! Map) return null;
    return WorkshopProject.fromJson(Map<String, dynamic>.from(decoded));
  }

  static Future<WorkshopProject> createProject({
    required String name,
    String description = '',
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw ArgumentError('应用名称需要为 1 到 32 个字符');
    }
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final safeHtmlName = cleanName
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
    final directory = await _projectDirectory(id);
    await directory.create(recursive: true);
    final files = <String, String>{
      'index.html': '''<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="theme-color" content="#fafafa">
  <title>$safeHtmlName</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <main class="app">
    <p class="eyebrow">MY MINI APP</p>
    <h1>$safeHtmlName</h1>
    <p>从这里开始，搭建你的第一个小应用。</p>
    <button id="action">点我试试</button>
    <p id="result" aria-live="polite"></p>
  </main>
  <script src="app.js"></script>
</body>
</html>
''',
      'style.css': '''* { box-sizing: border-box; }
body {
  margin: 0;
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 24px;
  background: #f5f5f5;
  color: #242424;
  font-family: system-ui, sans-serif;
}
.app {
  width: min(100%, 440px);
  padding: 30px;
  border: 1px solid #e8e8e8;
  border-radius: 24px;
  background: white;
  box-shadow: 0 12px 40px #0000000a;
}
.eyebrow { color: #999; font-size: 11px; letter-spacing: 2px; }
h1 { margin: 12px 0; font-size: 28px; }
p { line-height: 1.7; color: #777; }
button {
  border: 0; border-radius: 12px; padding: 12px 18px;
  background: #242424; color: white; font-size: 14px;
}
''',
      'app.js': '''document.querySelector('#action')?.addEventListener('click', () => {
  const result = document.querySelector('#result');
  if (result) result.textContent = '你的第一个小应用已经运行起来了。';
});
''',
    };
    for (final entry in files.entries) {
      await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
    }
    final project = WorkshopProject(
      id: id,
      name: cleanName,
      description: description.trim(),
      files: files.keys.toList(),
      published: false,
      updatedAt: DateTime.now(),
    );
    await _writeMetadata(directory, project);
    return project;
  }

  static Future<String> readFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/$safeName');
    if (!await file.exists()) throw FileSystemException('项目文件不存在', file.path);
    return file.readAsString();
  }

  static Future<Map<String, dynamic>> readAppData(String id) async {
    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/data.json');
    if (!await file.exists()) return <String, dynamic>{};
    final stat = await file.stat();
    if (stat.size > 256 * 1024) throw StateError('应用数据超过 256 KB，暂不支持通过聊天读取');
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) throw StateError('应用数据必须是 JSON 对象');
    return Map<String, dynamic>.from(decoded);
  }

  static Future<WorkshopProject> writeAppData(String id, Map<String, dynamic> data) async {
    final encoded = jsonEncode(data);
    if (utf8.encode(encoded).length > 256 * 1024) {
      throw StateError('应用数据不能超过 256 KB');
    }
    final updated = await writeFile(id, 'data.json', encoded);
    appDataChanged.value = id;
    return updated;
  }

  static Future<WorkshopProject> saveAppActions(String id, String content) async {
    if (utf8.encode(content).length > 64 * 1024) throw StateError('动作配置不能超过 64 KB');
    final decoded = jsonDecode(content);
    final rawActions = decoded is List ? decoded : decoded is Map ? decoded['actions'] : null;
    if (rawActions is! List) throw StateError('配置需要包含 actions 数组');
    final previous = await readFile(id, 'actions.json').catchError((_) => '');
    await writeFile(id, 'actions.json', content);
    try {
      await readAppActions(id);
      return (await getProject(id))!;
    } catch (_) {
      await writeFile(id, 'actions.json', previous.isEmpty ? '{"actions":[]}' : previous);
      rethrow;
    }
  }

  static Future<List<Map<String, dynamic>>> readAppActions(String id) async {
    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/actions.json');
    if (!await file.exists()) return const [];
    if (await file.length() > 64 * 1024) throw StateError('actions.json 不能超过 64 KB');
    final decoded = jsonDecode(await file.readAsString());
    final rawActions = decoded is List ? decoded : decoded is Map ? decoded['actions'] : null;
    if (rawActions is! List) throw StateError('actions.json 需要包含 actions 数组');
    if (rawActions.length > 30) throw StateError('一个应用最多定义 30 个动作');
    final result = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (final raw in rawActions) {
      if (raw is! Map) throw StateError('每个动作都必须是 JSON 对象');
      final action = Map<String, dynamic>.from(raw);
      final actionId = (action['id'] ?? '').toString();
      final name = (action['name'] ?? '').toString();
      final operation = (action['operation'] ?? '').toString();
      final path = (action['path'] ?? '').toString();
      if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}
    final project = await getProject(id);
    if (project == null) throw StateError('找不到这个工坊应用');
    final output = <String, dynamic>{
      'app': {'id': project.id, 'name': project.name, 'description': project.description, 'published': project.published},
      'files': <Map<String, dynamic>>[],
      'data': await readAppData(id),
      'actions': await readAppActions(id),
      'actions': await readAppActions(id),
    };
    var remaining = 12000;
    for (final name in project.files.where((name) => const {'html', 'htm', 'css', 'js', 'json', 'md', 'txt'}.contains(name.split('.').last.toLowerCase()))) {
      if (remaining <= 0) break;
      final file = File('${(await _projectDirectory(id)).path}/$name');
      if (!await file.exists()) continue;
      final content = await file.readAsString();
      final excerpt = content.length > remaining ? content.substring(0, remaining) : content;
      (output['files'] as List).add({'name': name, 'content': excerpt, 'truncated': excerpt.length < content.length});
      remaining -= excerpt.length;
    }
    return jsonEncode(output);
  }

  static const String _assistantPermissionsKey = 'xiaowo.workshop.assistant.permissions.v1';

  static Future<Map<String, bool>> assistantPermissions(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    try {
      final all = raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final item = all[id] is Map ? Map<String, dynamic>.from(all[id] as Map) : <String, dynamic>{};
      return {'read': item['read'] as bool? ?? true, 'write': item['write'] as bool? ?? false};
    } catch (_) {
      return {'read': true, 'write': false};
    }
  }

  static Future<void> setAssistantPermissions(String id, {required bool read, required bool write}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    final all = <String, dynamic>{};
    try {
      if (raw != null) all.addAll(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
    all[id] = {'read': read, 'write': write};
    await prefs.setString(_assistantPermissionsKey, jsonEncode(all));
  }

  static const int maxProjectFiles = 100;
  static const int maxProjectBytes = 25 * 1024 * 1024;

  static Future<WorkshopProject> writeFile(String id, String fileName, String content) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final isNew = !project.files.contains(safeName);
    if (isNew && project.files.length >= maxProjectFiles) {
      throw StateError('一个应用最多支持 $maxProjectFiles 个文件');
    }
    final bytes = utf8.encode(content);
    if (bytes.length > maxProjectBytes) throw StateError('单个文件不能超过 25 MB');
    final directory = await _projectDirectory(id);
    var otherBytes = 0;
    for (final name in project.files) {
      if (name == safeName) continue;
      final file = File('${directory.path}/$name');
      if (await file.exists()) otherBytes += await file.length();
      if (otherBytes + bytes.length > maxProjectBytes) {
        throw StateError('项目全部文件不能超过 25 MB');
      }
    }
    final target = File('${directory.path}/$safeName');
    final existed = await target.exists();
    final previousBytes = existed ? await target.readAsBytes() : null;
    final temporary = File('${directory.path}/.$safeName.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    try {
      if (existed) await target.delete();
      await temporary.rename(target.path);
      final files = [...project.files];
      if (!files.contains(safeName)) files.add(safeName);
      final updated = project.copyWith(files: files, updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (previousBytes != null) {
        await target.writeAsBytes(previousBytes, flush: true);
      } else if (await target.exists()) {
        await target.delete();
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> duplicateProject(String id) async {
    final source = await getProject(id);
    if (source == null) throw StateError('项目不存在');
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    final sourceDirectory = await _projectDirectory(id);
    final targetDirectory = await _projectDirectory(newId);
    await targetDirectory.create(recursive: true);
    try {
      for (final name in source.files) {
        final safeName = validateFileName(name);
        final sourceFile = File('${sourceDirectory.path}/$safeName');
        if (!await sourceFile.exists()) throw StateError('项目文件缺失：$safeName');
        await sourceFile.copy('${targetDirectory.path}/$safeName');
      }
      final copy = WorkshopProject(
        id: newId,
        name: source.name.length > 29 ? '${source.name.substring(0, 29)} 副本' : '${source.name} 副本',
        description: source.description,
        files: List<String>.from(source.files),
        published: false,
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(targetDirectory, copy);
      return copy;
    } catch (_) {
      if (await targetDirectory.exists()) await targetDirectory.delete(recursive: true);
      rethrow;
    }
  }

  static Future<WorkshopProject> deleteFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    if (safeName == 'index.html') {
      throw StateError('不能删除应用入口 index.html');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(safeName)) throw StateError('项目中没有这个文件');
    if (project.files.length <= 1) throw StateError('项目至少需要保留一个文件');

    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/$safeName');
    if (!await file.exists()) throw StateError('项目文件已丢失，无法安全删除');

    // Move the file aside first. If metadata persistence fails, restore it.
    final tombstone = File('${directory.path}/.delete-${DateTime.now().microsecondsSinceEpoch}');
    await file.rename(tombstone.path);
    try {
      final updated = project.copyWith(
        files: project.files.where((name) => name != safeName).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      try {
        await tombstone.delete();
      } catch (_) {
        // Metadata no longer references this file; a leftover tombstone is
        // harmless and can be cleaned up on a later maintenance pass.
      }
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await tombstone.exists() && !await file.exists()) {
        await tombstone.rename(file.path);
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> renameFile(
    String id,
    String oldName,
    String newName,
  ) async {
    final oldSafe = validateFileName(oldName);
    final newSafe = validateFileName(newName);
    if (oldSafe == 'index.html') throw StateError('不能重命名应用入口 index.html');
    if (newSafe == 'index.html') throw StateError('不能覆盖应用入口 index.html');
    if (oldSafe == newSafe) {
      final unchanged = await getProject(id);
      if (unchanged == null) throw StateError('项目不存在');
      return unchanged;
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(oldSafe)) throw StateError('原文件不存在');
    if (project.files.contains(newSafe)) throw StateError('目标文件名已存在');

    final directory = await _projectDirectory(id);
    final oldFile = File('${directory.path}/$oldSafe');
    final newFile = File('${directory.path}/$newSafe');
    if (!await oldFile.exists()) throw StateError('原文件已丢失');

    // Update references in project text files so HTML/CSS/JS resources keep working.
    final textExtensions = {'.html', '.htm', '.css', '.js', '.mjs', '.json', '.svg', '.xml', '.txt'};
    final originalContents = <String, String>{};
    final changedContents = <String, String>{};
    for (final name in project.files) {
      if (name == oldSafe) continue;
      final dot = name.lastIndexOf('.');
      final extension = dot >= 0 ? name.substring(dot).toLowerCase() : '';
      if (!textExtensions.contains(extension)) continue;
      final file = File('${directory.path}/$name');
      if (!await file.exists()) continue;
      final original = await file.readAsString();
      var updatedText = original;
      updatedText = updatedText
          .replaceAll('"$oldSafe"', '"$newSafe"')
          .replaceAll("'$oldSafe'", "'$newSafe'")
          .replaceAll('($oldSafe)', '($newSafe)')
          .replaceAll('=$oldSafe', '=$newSafe');
      if (updatedText != original) {
        originalContents[name] = original;
        changedContents[name] = updatedText;
      }
    }

    var renamed = false;
    try {
      await oldFile.rename(newFile.path);
      renamed = true;
      for (final entry in changedContents.entries) {
        await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
      }
      final updated = project.copyWith(
        files: project.files.map((name) => name == oldSafe ? newSafe : name).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      for (final entry in originalContents.entries) {
        try {
          await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
        } catch (_) {}
      }
      if (renamed && await newFile.exists() && !await oldFile.exists()) {
        try {
          await newFile.rename(oldFile.path);
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> addFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (project.files.contains(safeName)) throw StateError('这个文件已经存在');
    return writeFile(id, safeName, '');
  }

  static Future<WorkshopProject> updateProjectDetails({
    required String id,
    required String name,
    required String description,
  }) async {
    final cleanName = name.trim();
    final cleanDescription = description.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw ArgumentError('应用名称需要为 1 到 32 个字符');
    }
    if (cleanDescription.length > 200) {
      throw ArgumentError('用途描述不能超过 200 个字符');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(
      name: cleanName,
      description: cleanDescription,
      updatedAt: DateTime.now(),
    );
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<WorkshopProject> setPublished(String id, bool published) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(published: published, updatedAt: DateTime.now());
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<void> deleteProject(String id) async {
    final directory = await _projectDirectory(id);
    if (await directory.exists()) await directory.delete(recursive: true);
    await refreshPublished();
  }

  static Future<Uint8List> exportProjectZip(String id) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains('index.html')) {
      throw StateError('项目入口 index.html 缺失，无法导出');
    }
    final directory = await _projectDirectory(id);
    final archive = Archive();
    for (final name in project.files) {
      final safeName = validateFileName(name);
      final file = File('${directory.path}/$safeName');
      if (!await file.exists()) {
        throw StateError('项目文件缺失：$safeName。请先修复项目后再导出');
      }
      final bytes = await file.readAsBytes();
      archive.addFile(ArchiveFile(safeName, bytes.length, bytes));
    }
    final metadata = utf8.encode(const JsonEncoder.withIndent('  ').convert(project.toJson()));
    archive.addFile(ArchiveFile('project.json', metadata.length, metadata));
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('压缩项目失败');
    return Uint8List.fromList(encoded);
  }

  static Future<WorkshopProject> importProjectZip({
    required Uint8List bytes,
    required String name,
  }) async {
    if (bytes.isEmpty || bytes.length > 25 * 1024 * 1024) {
      throw ArgumentError('ZIP 文件为空或超过 25 MB');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final fileEntries = archive.where((entry) => entry.isFile).toList();
    if (fileEntries.isEmpty) throw ArgumentError('ZIP 中没有可导入的文件');

    final normalizedPaths = <List<String>>[];
    for (final entry in fileEntries) {
      final path = entry.name.replaceAll(String.fromCharCode(92), '/');
      final segments = path.split('/');
      if (path.startsWith('/') ||
          segments.any((segment) => segment.isEmpty || segment == '..' || segment == '.') ||
          segments.length > 2) {
        throw ArgumentError('ZIP 中包含不安全或暂不支持的文件路径：$path');
      }
      normalizedPaths.add(segments);
    }

    // Accept either root-level files or one consistent wrapper folder.
    // Reject mixed roots and multiple wrappers rather than flattening
    // unrelated paths into colliding filenames.
    final hasRootFiles = normalizedPaths.any((segments) => segments.length == 1);
    final wrapperNames = normalizedPaths
        .where((segments) => segments.length == 2)
        .map((segments) => segments.first)
        .toSet();
    if ((hasRootFiles && wrapperNames.isNotEmpty) || wrapperNames.length > 1) {
      throw ArgumentError('ZIP 目录结构不一致，请将项目文件放在根目录或统一的单层文件夹中');
    }

    if (fileEntries.length > 101) throw ArgumentError('项目文件不能超过 100 个');
    final entries = <String, List<int>>{};
    Map<String, dynamic>? importedMetadata;
    var totalBytes = 0;
    for (var index = 0; index < fileEntries.length; index++) {
      final entry = fileEntries[index];
      final archiveName = normalizedPaths[index].last;
      final declaredSize = entry.size;
      if (declaredSize < 0 ||
          declaredSize > 25 * 1024 * 1024 ||
          totalBytes + declaredSize > 25 * 1024 * 1024) {
        throw ArgumentError('解压后的项目超过 25 MB，已取消导入');
      }
      if (archiveName == 'project.json' && declaredSize > 64 * 1024) {
        throw ArgumentError('项目资料文件异常，已取消导入');
      }
      final data = entry.content;
      if (data is! List<int> || data.length != declaredSize) {
        throw FormatException('ZIP 文件内容不完整：$archiveName');
      }
      totalBytes += data.length;
      if (archiveName == 'project.json') {
        if (importedMetadata != null) throw ArgumentError('ZIP 中存在重复的项目资料文件');
        try {
          final decoded = jsonDecode(utf8.decode(data));
          if (decoded is Map) importedMetadata = Map<String, dynamic>.from(decoded);
        } catch (_) {
          throw const FormatException('ZIP 中的项目资料文件无法读取');
        }
        continue;
      }
      String safeName;
      try {
        safeName = validateFileName(archiveName);
      } catch (_) {
        throw ArgumentError('ZIP 中包含不支持的文件名：$archiveName');
      }
      if (entries.length >= 100) throw ArgumentError('项目文件不能超过 100 个');
      if (entries.containsKey(safeName)) {
        throw ArgumentError('ZIP 中存在重复文件名：$safeName');
      }
      entries[safeName] = List<int>.from(data);
    }
    if (entries.isEmpty || !entries.containsKey('index.html')) {
      throw ArgumentError('ZIP 中没有找到有效的 index.html 项目入口');
    }
    final metadataName = importedMetadata?['name']?.toString().trim() ?? '';
    final metadataDescription = importedMetadata?['description']?.toString().trim() ?? '';
    final importedName = metadataName.isNotEmpty && metadataName.length <= 32 ? metadataName : name;
    final importedDescription = metadataDescription.length <= 200 ? metadataDescription : '';
    final project = await createProject(name: importedName, description: importedDescription);
    try {
      final directory = await _projectDirectory(project.id);
      for (final entry in entries.entries) {
        await File('${directory.path}/${entry.key}').writeAsBytes(entry.value, flush: true);
      }
      final updated = project.copyWith(files: entries.keys.toList(), updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      return updated;
    } catch (_) {
      await deleteProject(project.id);
      rethrow;
    }
  }

  static Future<void> _writeMetadata(Directory directory, WorkshopProject project) async {
    final target = File('${directory.path}/project.json');
    final temporary = File('${directory.path}/.project.json.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(project.toJson()),
      flush: true,
    );
    if (await target.exists()) await target.delete();
    await temporary.rename(target.path);
  }
}
).hasMatch(actionId) || !ids.add(actionId)) {
        throw StateError('动作编号无效或重复：$actionId');
      }
      if (name.isEmpty || name.length > 40) throw StateError('动作名称需要为 1 到 40 个字符');
      if (!const {'append', 'set', 'increment', 'toggle', 'remove_by_id', 'update_by_id'}.contains(operation)) {
        throw StateError('不支持的动作类型：$operation');
      }
      if (path.isEmpty || path.split('.').any((part) => !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}
    final project = await getProject(id);
    if (project == null) throw StateError('找不到这个工坊应用');
    final output = <String, dynamic>{
      'app': {'id': project.id, 'name': project.name, 'description': project.description, 'published': project.published},
      'files': <Map<String, dynamic>>[],
      'data': await readAppData(id),
    };
    var remaining = 12000;
    for (final name in project.files.where((name) => const {'html', 'htm', 'css', 'js', 'json', 'md', 'txt'}.contains(name.split('.').last.toLowerCase()))) {
      if (remaining <= 0) break;
      final file = File('${(await _projectDirectory(id)).path}/$name');
      if (!await file.exists()) continue;
      final content = await file.readAsString();
      final excerpt = content.length > remaining ? content.substring(0, remaining) : content;
      (output['files'] as List).add({'name': name, 'content': excerpt, 'truncated': excerpt.length < content.length});
      remaining -= excerpt.length;
    }
    return jsonEncode(output);
  }

  static const String _assistantPermissionsKey = 'xiaowo.workshop.assistant.permissions.v1';

  static Future<Map<String, bool>> assistantPermissions(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    try {
      final all = raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final item = all[id] is Map ? Map<String, dynamic>.from(all[id] as Map) : <String, dynamic>{};
      return {'read': item['read'] as bool? ?? true, 'write': item['write'] as bool? ?? false};
    } catch (_) {
      return {'read': true, 'write': false};
    }
  }

  static Future<void> setAssistantPermissions(String id, {required bool read, required bool write}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    final all = <String, dynamic>{};
    try {
      if (raw != null) all.addAll(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
    all[id] = {'read': read, 'write': write};
    await prefs.setString(_assistantPermissionsKey, jsonEncode(all));
  }

  static const int maxProjectFiles = 100;
  static const int maxProjectBytes = 25 * 1024 * 1024;

  static Future<WorkshopProject> writeFile(String id, String fileName, String content) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final isNew = !project.files.contains(safeName);
    if (isNew && project.files.length >= maxProjectFiles) {
      throw StateError('一个应用最多支持 $maxProjectFiles 个文件');
    }
    final bytes = utf8.encode(content);
    if (bytes.length > maxProjectBytes) throw StateError('单个文件不能超过 25 MB');
    final directory = await _projectDirectory(id);
    var otherBytes = 0;
    for (final name in project.files) {
      if (name == safeName) continue;
      final file = File('${directory.path}/$name');
      if (await file.exists()) otherBytes += await file.length();
      if (otherBytes + bytes.length > maxProjectBytes) {
        throw StateError('项目全部文件不能超过 25 MB');
      }
    }
    final target = File('${directory.path}/$safeName');
    final existed = await target.exists();
    final previousBytes = existed ? await target.readAsBytes() : null;
    final temporary = File('${directory.path}/.$safeName.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    try {
      if (existed) await target.delete();
      await temporary.rename(target.path);
      final files = [...project.files];
      if (!files.contains(safeName)) files.add(safeName);
      final updated = project.copyWith(files: files, updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (previousBytes != null) {
        await target.writeAsBytes(previousBytes, flush: true);
      } else if (await target.exists()) {
        await target.delete();
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> duplicateProject(String id) async {
    final source = await getProject(id);
    if (source == null) throw StateError('项目不存在');
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    final sourceDirectory = await _projectDirectory(id);
    final targetDirectory = await _projectDirectory(newId);
    await targetDirectory.create(recursive: true);
    try {
      for (final name in source.files) {
        final safeName = validateFileName(name);
        final sourceFile = File('${sourceDirectory.path}/$safeName');
        if (!await sourceFile.exists()) throw StateError('项目文件缺失：$safeName');
        await sourceFile.copy('${targetDirectory.path}/$safeName');
      }
      final copy = WorkshopProject(
        id: newId,
        name: source.name.length > 29 ? '${source.name.substring(0, 29)} 副本' : '${source.name} 副本',
        description: source.description,
        files: List<String>.from(source.files),
        published: false,
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(targetDirectory, copy);
      return copy;
    } catch (_) {
      if (await targetDirectory.exists()) await targetDirectory.delete(recursive: true);
      rethrow;
    }
  }

  static Future<WorkshopProject> deleteFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    if (safeName == 'index.html') {
      throw StateError('不能删除应用入口 index.html');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(safeName)) throw StateError('项目中没有这个文件');
    if (project.files.length <= 1) throw StateError('项目至少需要保留一个文件');

    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/$safeName');
    if (!await file.exists()) throw StateError('项目文件已丢失，无法安全删除');

    // Move the file aside first. If metadata persistence fails, restore it.
    final tombstone = File('${directory.path}/.delete-${DateTime.now().microsecondsSinceEpoch}');
    await file.rename(tombstone.path);
    try {
      final updated = project.copyWith(
        files: project.files.where((name) => name != safeName).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      try {
        await tombstone.delete();
      } catch (_) {
        // Metadata no longer references this file; a leftover tombstone is
        // harmless and can be cleaned up on a later maintenance pass.
      }
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await tombstone.exists() && !await file.exists()) {
        await tombstone.rename(file.path);
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> renameFile(
    String id,
    String oldName,
    String newName,
  ) async {
    final oldSafe = validateFileName(oldName);
    final newSafe = validateFileName(newName);
    if (oldSafe == 'index.html') throw StateError('不能重命名应用入口 index.html');
    if (newSafe == 'index.html') throw StateError('不能覆盖应用入口 index.html');
    if (oldSafe == newSafe) {
      final unchanged = await getProject(id);
      if (unchanged == null) throw StateError('项目不存在');
      return unchanged;
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(oldSafe)) throw StateError('原文件不存在');
    if (project.files.contains(newSafe)) throw StateError('目标文件名已存在');

    final directory = await _projectDirectory(id);
    final oldFile = File('${directory.path}/$oldSafe');
    final newFile = File('${directory.path}/$newSafe');
    if (!await oldFile.exists()) throw StateError('原文件已丢失');

    // Update references in project text files so HTML/CSS/JS resources keep working.
    final textExtensions = {'.html', '.htm', '.css', '.js', '.mjs', '.json', '.svg', '.xml', '.txt'};
    final originalContents = <String, String>{};
    final changedContents = <String, String>{};
    for (final name in project.files) {
      if (name == oldSafe) continue;
      final dot = name.lastIndexOf('.');
      final extension = dot >= 0 ? name.substring(dot).toLowerCase() : '';
      if (!textExtensions.contains(extension)) continue;
      final file = File('${directory.path}/$name');
      if (!await file.exists()) continue;
      final original = await file.readAsString();
      var updatedText = original;
      updatedText = updatedText
          .replaceAll('"$oldSafe"', '"$newSafe"')
          .replaceAll("'$oldSafe'", "'$newSafe'")
          .replaceAll('($oldSafe)', '($newSafe)')
          .replaceAll('=$oldSafe', '=$newSafe');
      if (updatedText != original) {
        originalContents[name] = original;
        changedContents[name] = updatedText;
      }
    }

    var renamed = false;
    try {
      await oldFile.rename(newFile.path);
      renamed = true;
      for (final entry in changedContents.entries) {
        await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
      }
      final updated = project.copyWith(
        files: project.files.map((name) => name == oldSafe ? newSafe : name).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      for (final entry in originalContents.entries) {
        try {
          await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
        } catch (_) {}
      }
      if (renamed && await newFile.exists() && !await oldFile.exists()) {
        try {
          await newFile.rename(oldFile.path);
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> addFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (project.files.contains(safeName)) throw StateError('这个文件已经存在');
    return writeFile(id, safeName, '');
  }

  static Future<WorkshopProject> updateProjectDetails({
    required String id,
    required String name,
    required String description,
  }) async {
    final cleanName = name.trim();
    final cleanDescription = description.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw ArgumentError('应用名称需要为 1 到 32 个字符');
    }
    if (cleanDescription.length > 200) {
      throw ArgumentError('用途描述不能超过 200 个字符');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(
      name: cleanName,
      description: cleanDescription,
      updatedAt: DateTime.now(),
    );
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<WorkshopProject> setPublished(String id, bool published) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(published: published, updatedAt: DateTime.now());
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<void> deleteProject(String id) async {
    final directory = await _projectDirectory(id);
    if (await directory.exists()) await directory.delete(recursive: true);
    await refreshPublished();
  }

  static Future<Uint8List> exportProjectZip(String id) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains('index.html')) {
      throw StateError('项目入口 index.html 缺失，无法导出');
    }
    final directory = await _projectDirectory(id);
    final archive = Archive();
    for (final name in project.files) {
      final safeName = validateFileName(name);
      final file = File('${directory.path}/$safeName');
      if (!await file.exists()) {
        throw StateError('项目文件缺失：$safeName。请先修复项目后再导出');
      }
      final bytes = await file.readAsBytes();
      archive.addFile(ArchiveFile(safeName, bytes.length, bytes));
    }
    final metadata = utf8.encode(const JsonEncoder.withIndent('  ').convert(project.toJson()));
    archive.addFile(ArchiveFile('project.json', metadata.length, metadata));
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('压缩项目失败');
    return Uint8List.fromList(encoded);
  }

  static Future<WorkshopProject> importProjectZip({
    required Uint8List bytes,
    required String name,
  }) async {
    if (bytes.isEmpty || bytes.length > 25 * 1024 * 1024) {
      throw ArgumentError('ZIP 文件为空或超过 25 MB');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final fileEntries = archive.where((entry) => entry.isFile).toList();
    if (fileEntries.isEmpty) throw ArgumentError('ZIP 中没有可导入的文件');

    final normalizedPaths = <List<String>>[];
    for (final entry in fileEntries) {
      final path = entry.name.replaceAll(String.fromCharCode(92), '/');
      final segments = path.split('/');
      if (path.startsWith('/') ||
          segments.any((segment) => segment.isEmpty || segment == '..' || segment == '.') ||
          segments.length > 2) {
        throw ArgumentError('ZIP 中包含不安全或暂不支持的文件路径：$path');
      }
      normalizedPaths.add(segments);
    }

    // Accept either root-level files or one consistent wrapper folder.
    // Reject mixed roots and multiple wrappers rather than flattening
    // unrelated paths into colliding filenames.
    final hasRootFiles = normalizedPaths.any((segments) => segments.length == 1);
    final wrapperNames = normalizedPaths
        .where((segments) => segments.length == 2)
        .map((segments) => segments.first)
        .toSet();
    if ((hasRootFiles && wrapperNames.isNotEmpty) || wrapperNames.length > 1) {
      throw ArgumentError('ZIP 目录结构不一致，请将项目文件放在根目录或统一的单层文件夹中');
    }

    if (fileEntries.length > 101) throw ArgumentError('项目文件不能超过 100 个');
    final entries = <String, List<int>>{};
    Map<String, dynamic>? importedMetadata;
    var totalBytes = 0;
    for (var index = 0; index < fileEntries.length; index++) {
      final entry = fileEntries[index];
      final archiveName = normalizedPaths[index].last;
      final declaredSize = entry.size;
      if (declaredSize < 0 ||
          declaredSize > 25 * 1024 * 1024 ||
          totalBytes + declaredSize > 25 * 1024 * 1024) {
        throw ArgumentError('解压后的项目超过 25 MB，已取消导入');
      }
      if (archiveName == 'project.json' && declaredSize > 64 * 1024) {
        throw ArgumentError('项目资料文件异常，已取消导入');
      }
      final data = entry.content;
      if (data is! List<int> || data.length != declaredSize) {
        throw FormatException('ZIP 文件内容不完整：$archiveName');
      }
      totalBytes += data.length;
      if (archiveName == 'project.json') {
        if (importedMetadata != null) throw ArgumentError('ZIP 中存在重复的项目资料文件');
        try {
          final decoded = jsonDecode(utf8.decode(data));
          if (decoded is Map) importedMetadata = Map<String, dynamic>.from(decoded);
        } catch (_) {
          throw const FormatException('ZIP 中的项目资料文件无法读取');
        }
        continue;
      }
      String safeName;
      try {
        safeName = validateFileName(archiveName);
      } catch (_) {
        throw ArgumentError('ZIP 中包含不支持的文件名：$archiveName');
      }
      if (entries.length >= 100) throw ArgumentError('项目文件不能超过 100 个');
      if (entries.containsKey(safeName)) {
        throw ArgumentError('ZIP 中存在重复文件名：$safeName');
      }
      entries[safeName] = List<int>.from(data);
    }
    if (entries.isEmpty || !entries.containsKey('index.html')) {
      throw ArgumentError('ZIP 中没有找到有效的 index.html 项目入口');
    }
    final metadataName = importedMetadata?['name']?.toString().trim() ?? '';
    final metadataDescription = importedMetadata?['description']?.toString().trim() ?? '';
    final importedName = metadataName.isNotEmpty && metadataName.length <= 32 ? metadataName : name;
    final importedDescription = metadataDescription.length <= 200 ? metadataDescription : '';
    final project = await createProject(name: importedName, description: importedDescription);
    try {
      final directory = await _projectDirectory(project.id);
      for (final entry in entries.entries) {
        await File('${directory.path}/${entry.key}').writeAsBytes(entry.value, flush: true);
      }
      final updated = project.copyWith(files: entries.keys.toList(), updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      return updated;
    } catch (_) {
      await deleteProject(project.id);
      rethrow;
    }
  }

  static Future<void> _writeMetadata(Directory directory, WorkshopProject project) async {
    final target = File('${directory.path}/project.json');
    final temporary = File('${directory.path}/.project.json.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(project.toJson()),
      flush: true,
    );
    if (await target.exists()) await target.delete();
    await temporary.rename(target.path);
  }
}
).hasMatch(part) || const {'__proto__', 'prototype', 'constructor'}.contains(part))) {
        throw StateError('动作数据路径无效：$path');
      }
      result.add(action);
    }
    return result;
  }

  static dynamic _readActionPath(Map<String, dynamic> data, String path) {
    dynamic current = data;
    for (final part in path.split('.')) {
      if (current is! Map || !current.containsKey(part)) throw StateError('数据路径不存在：$path');
      current = current[part];
    }
    return current;
  }

  static Map<String, dynamic> _actionParent(Map<String, dynamic> data, String path) {
    final parts = path.split('.');
    dynamic current = data;
    for (final part in parts.take(parts.length - 1)) {
      if (current is! Map || current[part] is! Map) throw StateError('数据路径不存在：$path');
      current = current[part];
    }
    if (current is! Map) throw StateError('数据路径无效：$path');
    return Map<String, dynamic>.from(current);
  }

  static Future<Map<String, dynamic>> executeAppAction(
    String id,
    String actionId,
    Map<String, dynamic> payload,
  ) async {
    final project = await getProject(id);
    if (project == null || !project.published) throw StateError('应用不存在或尚未发布');
    final permissions = await assistantPermissions(id);
    if (permissions['write'] != true) throw StateError('这个应用尚未授权宋祁执行动作');
    final actions = await readAppActions(id);
    final matches = actions.where((item) => item['id'] == actionId);
    if (matches.isEmpty) throw StateError('应用没有定义这个动作：$actionId');
    final action = matches.first;
    final operation = action['operation'].toString();
    final path = action['path'].toString();
    final data = await readAppData(id);
    dynamic result;
    switch (operation) {
      case 'append':
        final list = _readActionPath(data, path);
        if (list is! List) throw StateError('动作目标不是列表：$path');
        final fields = action['fields'];
        Map<String, dynamic> item;
        if (fields is Map) {
          item = <String, dynamic>{};
          for (final entry in fields.entries) {
            final inputKey = entry.value.toString();
            if (!payload.containsKey(inputKey)) throw StateError('缺少动作参数：$inputKey');
            item[entry.key.toString()] = payload[inputKey];
          }
        } else if (payload['item'] is Map) {
          item = Map<String, dynamic>.from(payload['item'] as Map);
        } else {
          throw StateError('append 动作需要 fields 映射或 item 对象');
        }
        list.add(item);
        result = item;
        break;
      case 'set':
        final parent = _actionParent(data, path);
        final key = path.split('.').last;
        if (!payload.containsKey('value')) throw StateError('set 动作缺少 value 参数');
        parent[key] = payload['value'];
        _writeActionParent(data, path, parent);
        result = payload['value'];
        break;
      case 'increment':
        final parent = _actionParent(data, path);
        final key = path.split('.').last;
        final oldValue = parent[key];
        if (oldValue is! num) throw StateError('increment 目标必须是数字');
        final amount = payload['amount'] as num? ?? 1;
        parent[key] = oldValue + amount;
        _writeActionParent(data, path, parent);
        result = parent[key];
        break;
      case 'toggle':
        final parent = _actionParent(data, path);
        final key = path.split('.').last;
        if (parent[key] is! bool) throw StateError('toggle 目标必须是布尔值');
        parent[key] = !(parent[key] as bool);
        _writeActionParent(data, path, parent);
        result = parent[key];
        break;
      case 'remove_by_id':
      case 'update_by_id':
        final list = _readActionPath(data, path);
        if (list is! List) throw StateError('动作目标不是列表：$path');
        final idField = (action['id_field'] ?? 'id').toString();
        final recordId = payload[idField] ?? payload['id'];
        if (recordId == null) throw StateError('缺少记录编号：$idField');
        final index = list.indexWhere((item) => item is Map && item[idField]?.toString() == recordId.toString());
        if (index < 0) throw StateError('没有找到编号为 $recordId 的记录');
        if (operation == 'remove_by_id') {
          result = list.removeAt(index);
        } else {
          final fields = action['fields'];
          if (fields is! Map) throw StateError('update_by_id 动作需要 fields 映射');
          final record = Map<String, dynamic>.from(list[index] as Map);
          for (final entry in fields.entries) {
            final inputKey = entry.value.toString();
            if (payload.containsKey(inputKey)) record[entry.key.toString()] = payload[inputKey];
          }
          list[index] = record;
          result = record;
        }
        break;
    }
    await writeAppData(id, data);
    return {'success': true, 'app': project.name, 'action': action['name'], 'result': result, 'data': data};
  }

  static void _writeActionParent(Map<String, dynamic> data, String path, Map<String, dynamic> parent) {
    final parts = path.split('.');
    dynamic current = data;
    for (final part in parts.take(parts.length - 1)) {
      current = (current as Map)[part];
    }
    (current as Map)[parts.last] = parent[parts.last];
  }

  static Future<String> readAppContext(String id) async {
    final project = await getProject(id);
    if (project == null) throw StateError('找不到这个工坊应用');
    final output = <String, dynamic>{
      'app': {'id': project.id, 'name': project.name, 'description': project.description, 'published': project.published},
      'files': <Map<String, dynamic>>[],
      'data': await readAppData(id),
      'actions': await readAppActions(id),
    };
    var remaining = 12000;
    for (final name in project.files.where((name) => const {'html', 'htm', 'css', 'js', 'json', 'md', 'txt'}.contains(name.split('.').last.toLowerCase()))) {
      if (remaining <= 0) break;
      final file = File('${(await _projectDirectory(id)).path}/$name');
      if (!await file.exists()) continue;
      final content = await file.readAsString();
      final excerpt = content.length > remaining ? content.substring(0, remaining) : content;
      (output['files'] as List).add({'name': name, 'content': excerpt, 'truncated': excerpt.length < content.length});
      remaining -= excerpt.length;
    }
    return jsonEncode(output);
  }

  static const String _assistantPermissionsKey = 'xiaowo.workshop.assistant.permissions.v1';

  static Future<Map<String, bool>> assistantPermissions(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    try {
      final all = raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final item = all[id] is Map ? Map<String, dynamic>.from(all[id] as Map) : <String, dynamic>{};
      return {'read': item['read'] as bool? ?? true, 'write': item['write'] as bool? ?? false};
    } catch (_) {
      return {'read': true, 'write': false};
    }
  }

  static Future<void> setAssistantPermissions(String id, {required bool read, required bool write}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_assistantPermissionsKey);
    final all = <String, dynamic>{};
    try {
      if (raw != null) all.addAll(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
    all[id] = {'read': read, 'write': write};
    await prefs.setString(_assistantPermissionsKey, jsonEncode(all));
  }

  static const int maxProjectFiles = 100;
  static const int maxProjectBytes = 25 * 1024 * 1024;

  static Future<WorkshopProject> writeFile(String id, String fileName, String content) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final isNew = !project.files.contains(safeName);
    if (isNew && project.files.length >= maxProjectFiles) {
      throw StateError('一个应用最多支持 $maxProjectFiles 个文件');
    }
    final bytes = utf8.encode(content);
    if (bytes.length > maxProjectBytes) throw StateError('单个文件不能超过 25 MB');
    final directory = await _projectDirectory(id);
    var otherBytes = 0;
    for (final name in project.files) {
      if (name == safeName) continue;
      final file = File('${directory.path}/$name');
      if (await file.exists()) otherBytes += await file.length();
      if (otherBytes + bytes.length > maxProjectBytes) {
        throw StateError('项目全部文件不能超过 25 MB');
      }
    }
    final target = File('${directory.path}/$safeName');
    final existed = await target.exists();
    final previousBytes = existed ? await target.readAsBytes() : null;
    final temporary = File('${directory.path}/.$safeName.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    try {
      if (existed) await target.delete();
      await temporary.rename(target.path);
      final files = [...project.files];
      if (!files.contains(safeName)) files.add(safeName);
      final updated = project.copyWith(files: files, updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (previousBytes != null) {
        await target.writeAsBytes(previousBytes, flush: true);
      } else if (await target.exists()) {
        await target.delete();
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> duplicateProject(String id) async {
    final source = await getProject(id);
    if (source == null) throw StateError('项目不存在');
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    final sourceDirectory = await _projectDirectory(id);
    final targetDirectory = await _projectDirectory(newId);
    await targetDirectory.create(recursive: true);
    try {
      for (final name in source.files) {
        final safeName = validateFileName(name);
        final sourceFile = File('${sourceDirectory.path}/$safeName');
        if (!await sourceFile.exists()) throw StateError('项目文件缺失：$safeName');
        await sourceFile.copy('${targetDirectory.path}/$safeName');
      }
      final copy = WorkshopProject(
        id: newId,
        name: source.name.length > 29 ? '${source.name.substring(0, 29)} 副本' : '${source.name} 副本',
        description: source.description,
        files: List<String>.from(source.files),
        published: false,
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(targetDirectory, copy);
      return copy;
    } catch (_) {
      if (await targetDirectory.exists()) await targetDirectory.delete(recursive: true);
      rethrow;
    }
  }

  static Future<WorkshopProject> deleteFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    if (safeName == 'index.html') {
      throw StateError('不能删除应用入口 index.html');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(safeName)) throw StateError('项目中没有这个文件');
    if (project.files.length <= 1) throw StateError('项目至少需要保留一个文件');

    final directory = await _projectDirectory(id);
    final file = File('${directory.path}/$safeName');
    if (!await file.exists()) throw StateError('项目文件已丢失，无法安全删除');

    // Move the file aside first. If metadata persistence fails, restore it.
    final tombstone = File('${directory.path}/.delete-${DateTime.now().microsecondsSinceEpoch}');
    await file.rename(tombstone.path);
    try {
      final updated = project.copyWith(
        files: project.files.where((name) => name != safeName).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      try {
        await tombstone.delete();
      } catch (_) {
        // Metadata no longer references this file; a leftover tombstone is
        // harmless and can be cleaned up on a later maintenance pass.
      }
      await refreshPublished();
      return updated;
    } catch (_) {
      if (await tombstone.exists() && !await file.exists()) {
        await tombstone.rename(file.path);
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> renameFile(
    String id,
    String oldName,
    String newName,
  ) async {
    final oldSafe = validateFileName(oldName);
    final newSafe = validateFileName(newName);
    if (oldSafe == 'index.html') throw StateError('不能重命名应用入口 index.html');
    if (newSafe == 'index.html') throw StateError('不能覆盖应用入口 index.html');
    if (oldSafe == newSafe) {
      final unchanged = await getProject(id);
      if (unchanged == null) throw StateError('项目不存在');
      return unchanged;
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains(oldSafe)) throw StateError('原文件不存在');
    if (project.files.contains(newSafe)) throw StateError('目标文件名已存在');

    final directory = await _projectDirectory(id);
    final oldFile = File('${directory.path}/$oldSafe');
    final newFile = File('${directory.path}/$newSafe');
    if (!await oldFile.exists()) throw StateError('原文件已丢失');

    // Update references in project text files so HTML/CSS/JS resources keep working.
    final textExtensions = {'.html', '.htm', '.css', '.js', '.mjs', '.json', '.svg', '.xml', '.txt'};
    final originalContents = <String, String>{};
    final changedContents = <String, String>{};
    for (final name in project.files) {
      if (name == oldSafe) continue;
      final dot = name.lastIndexOf('.');
      final extension = dot >= 0 ? name.substring(dot).toLowerCase() : '';
      if (!textExtensions.contains(extension)) continue;
      final file = File('${directory.path}/$name');
      if (!await file.exists()) continue;
      final original = await file.readAsString();
      var updatedText = original;
      updatedText = updatedText
          .replaceAll('"$oldSafe"', '"$newSafe"')
          .replaceAll("'$oldSafe'", "'$newSafe'")
          .replaceAll('($oldSafe)', '($newSafe)')
          .replaceAll('=$oldSafe', '=$newSafe');
      if (updatedText != original) {
        originalContents[name] = original;
        changedContents[name] = updatedText;
      }
    }

    var renamed = false;
    try {
      await oldFile.rename(newFile.path);
      renamed = true;
      for (final entry in changedContents.entries) {
        await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
      }
      final updated = project.copyWith(
        files: project.files.map((name) => name == oldSafe ? newSafe : name).toList(),
        updatedAt: DateTime.now(),
      );
      await _writeMetadata(directory, updated);
      await refreshPublished();
      return updated;
    } catch (_) {
      for (final entry in originalContents.entries) {
        try {
          await File('${directory.path}/${entry.key}').writeAsString(entry.value, flush: true);
        } catch (_) {}
      }
      if (renamed && await newFile.exists() && !await oldFile.exists()) {
        try {
          await newFile.rename(oldFile.path);
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<WorkshopProject> addFile(String id, String fileName) async {
    final safeName = validateFileName(fileName);
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (project.files.contains(safeName)) throw StateError('这个文件已经存在');
    return writeFile(id, safeName, '');
  }

  static Future<WorkshopProject> updateProjectDetails({
    required String id,
    required String name,
    required String description,
  }) async {
    final cleanName = name.trim();
    final cleanDescription = description.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw ArgumentError('应用名称需要为 1 到 32 个字符');
    }
    if (cleanDescription.length > 200) {
      throw ArgumentError('用途描述不能超过 200 个字符');
    }
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(
      name: cleanName,
      description: cleanDescription,
      updatedAt: DateTime.now(),
    );
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<WorkshopProject> setPublished(String id, bool published) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    final directory = await _projectDirectory(id);
    final updated = project.copyWith(published: published, updatedAt: DateTime.now());
    await _writeMetadata(directory, updated);
    await refreshPublished();
    return updated;
  }

  static Future<void> deleteProject(String id) async {
    final directory = await _projectDirectory(id);
    if (await directory.exists()) await directory.delete(recursive: true);
    await refreshPublished();
  }

  static Future<Uint8List> exportProjectZip(String id) async {
    final project = await getProject(id);
    if (project == null) throw StateError('项目不存在');
    if (!project.files.contains('index.html')) {
      throw StateError('项目入口 index.html 缺失，无法导出');
    }
    final directory = await _projectDirectory(id);
    final archive = Archive();
    for (final name in project.files) {
      final safeName = validateFileName(name);
      final file = File('${directory.path}/$safeName');
      if (!await file.exists()) {
        throw StateError('项目文件缺失：$safeName。请先修复项目后再导出');
      }
      final bytes = await file.readAsBytes();
      archive.addFile(ArchiveFile(safeName, bytes.length, bytes));
    }
    final metadata = utf8.encode(const JsonEncoder.withIndent('  ').convert(project.toJson()));
    archive.addFile(ArchiveFile('project.json', metadata.length, metadata));
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('压缩项目失败');
    return Uint8List.fromList(encoded);
  }

  static Future<WorkshopProject> importProjectZip({
    required Uint8List bytes,
    required String name,
  }) async {
    if (bytes.isEmpty || bytes.length > 25 * 1024 * 1024) {
      throw ArgumentError('ZIP 文件为空或超过 25 MB');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final fileEntries = archive.where((entry) => entry.isFile).toList();
    if (fileEntries.isEmpty) throw ArgumentError('ZIP 中没有可导入的文件');

    final normalizedPaths = <List<String>>[];
    for (final entry in fileEntries) {
      final path = entry.name.replaceAll(String.fromCharCode(92), '/');
      final segments = path.split('/');
      if (path.startsWith('/') ||
          segments.any((segment) => segment.isEmpty || segment == '..' || segment == '.') ||
          segments.length > 2) {
        throw ArgumentError('ZIP 中包含不安全或暂不支持的文件路径：$path');
      }
      normalizedPaths.add(segments);
    }

    // Accept either root-level files or one consistent wrapper folder.
    // Reject mixed roots and multiple wrappers rather than flattening
    // unrelated paths into colliding filenames.
    final hasRootFiles = normalizedPaths.any((segments) => segments.length == 1);
    final wrapperNames = normalizedPaths
        .where((segments) => segments.length == 2)
        .map((segments) => segments.first)
        .toSet();
    if ((hasRootFiles && wrapperNames.isNotEmpty) || wrapperNames.length > 1) {
      throw ArgumentError('ZIP 目录结构不一致，请将项目文件放在根目录或统一的单层文件夹中');
    }

    if (fileEntries.length > 101) throw ArgumentError('项目文件不能超过 100 个');
    final entries = <String, List<int>>{};
    Map<String, dynamic>? importedMetadata;
    var totalBytes = 0;
    for (var index = 0; index < fileEntries.length; index++) {
      final entry = fileEntries[index];
      final archiveName = normalizedPaths[index].last;
      final declaredSize = entry.size;
      if (declaredSize < 0 ||
          declaredSize > 25 * 1024 * 1024 ||
          totalBytes + declaredSize > 25 * 1024 * 1024) {
        throw ArgumentError('解压后的项目超过 25 MB，已取消导入');
      }
      if (archiveName == 'project.json' && declaredSize > 64 * 1024) {
        throw ArgumentError('项目资料文件异常，已取消导入');
      }
      final data = entry.content;
      if (data is! List<int> || data.length != declaredSize) {
        throw FormatException('ZIP 文件内容不完整：$archiveName');
      }
      totalBytes += data.length;
      if (archiveName == 'project.json') {
        if (importedMetadata != null) throw ArgumentError('ZIP 中存在重复的项目资料文件');
        try {
          final decoded = jsonDecode(utf8.decode(data));
          if (decoded is Map) importedMetadata = Map<String, dynamic>.from(decoded);
        } catch (_) {
          throw const FormatException('ZIP 中的项目资料文件无法读取');
        }
        continue;
      }
      String safeName;
      try {
        safeName = validateFileName(archiveName);
      } catch (_) {
        throw ArgumentError('ZIP 中包含不支持的文件名：$archiveName');
      }
      if (entries.length >= 100) throw ArgumentError('项目文件不能超过 100 个');
      if (entries.containsKey(safeName)) {
        throw ArgumentError('ZIP 中存在重复文件名：$safeName');
      }
      entries[safeName] = List<int>.from(data);
    }
    if (entries.isEmpty || !entries.containsKey('index.html')) {
      throw ArgumentError('ZIP 中没有找到有效的 index.html 项目入口');
    }
    final metadataName = importedMetadata?['name']?.toString().trim() ?? '';
    final metadataDescription = importedMetadata?['description']?.toString().trim() ?? '';
    final importedName = metadataName.isNotEmpty && metadataName.length <= 32 ? metadataName : name;
    final importedDescription = metadataDescription.length <= 200 ? metadataDescription : '';
    final project = await createProject(name: importedName, description: importedDescription);
    try {
      final directory = await _projectDirectory(project.id);
      for (final entry in entries.entries) {
        await File('${directory.path}/${entry.key}').writeAsBytes(entry.value, flush: true);
      }
      final updated = project.copyWith(files: entries.keys.toList(), updatedAt: DateTime.now());
      await _writeMetadata(directory, updated);
      return updated;
    } catch (_) {
      await deleteProject(project.id);
      rethrow;
    }
  }

  static Future<void> _writeMetadata(Directory directory, WorkshopProject project) async {
    final target = File('${directory.path}/project.json');
    final temporary = File('${directory.path}/.project.json.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(project.toJson()),
      flush: true,
    );
    if (await target.exists()) await target.delete();
    await temporary.rename(target.path);
  }
}
