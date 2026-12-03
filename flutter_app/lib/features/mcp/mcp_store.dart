import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class XiaowoToolDefinition {
  const XiaowoToolDefinition({
    required this.name,
    required this.title,
    required this.description,
    required this.inputSchema,
    this.write = false,
    this.defaultEnabled = true,
  });

  final String name;
  final String title;
  final String description;
  final Map<String, dynamic> inputSchema;
  final bool write;
  final bool defaultEnabled;

  Map<String, dynamic> toOpenAiTool() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': inputSchema,
    },
  };
}

const xiaowoBuiltInTools = <XiaowoToolDefinition>[
  XiaowoToolDefinition(
    name: 'create_workshop_app',
    title: '创建工坊 App',
    description: '在工坊中创建一个独立的网页 App 项目并返回 project_id。小型页面可在 files 对象中一次性提交完整文件；大型网站或长 HTML 不要把整份代码塞进一次工具调用，应先只创建项目，再通过 write_workshop_file 分段保存并使用 expected_length 防重复。完成后再次 list_workshop_files 核对文件。不要只把代码发在聊天里。修改已有 App 时不要新建项目，先 list_workshop_projects 找项目，再读取原文件并按原文件名覆盖。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'name': {'type': 'string', 'description': 'App 名称，1 到 32 个字符'},
        'description': {'type': 'string', 'description': 'App 用途和功能简介'},
        'files': {'type': 'object', 'description': '可选：一次性写入的项目文件，键为文件名、值为完整文本内容。建议包含 index.html、style.css、app.js。'},
        'force_new': {'type': 'boolean', 'description': '是否强制新建同名项目，默认 false；重试时不要设为 true'},
      },
      'required': ['name'],
    },
  ),
  XiaowoToolDefinition(
    name: 'list_workshop_projects',
    title: '查看工坊项目',
    description: '列出工坊中的全部项目，包括草稿和已发布项目。先调用此工具找到要修改的项目编号。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'list_workshop_files',
    title: '查看项目文件',
    description: '列出指定工坊项目中的文件名。修改或删除前先确认项目和文件。',
    inputSchema: {
      'type': 'object',
      'properties': {'project_id': {'type': 'string', 'description': '工坊项目编号'}},
      'required': ['project_id'],
    },
  ),
  XiaowoToolDefinition(
    name: 'read_workshop_file',
    title: '读取项目文件',
    description: '读取工坊中指定文件的文本内容。支持 start_offset 和 max_chars 分段读取，也支持 tail_chars 只读取文件末尾；长文件续写时优先读取末尾，不要反复读取整份文件。修改现有文件前必须先读取原文件。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'project_id': {'type': 'string', 'description': '工坊项目编号'},
        'file_name': {'type': 'string', 'description': '项目中的原始文件名'},
        'start_offset': {'type': 'integer', 'description': '从第几个字符开始读取，默认 0'},
        'max_chars': {'type': 'integer', 'description': '最多读取多少字符，默认 24000，最大 60000'},
        'tail_chars': {'type': 'integer', 'description': '只读取文件末尾指定字符数，优先级高于 start_offset'},
      },
      'required': ['project_id', 'file_name'],
    },
  ),
  XiaowoToolDefinition(
    name: 'write_workshop_file',
    title: '创建或修改项目文件',
    description: '将文本内容写入工坊指定文件。默认覆盖原文件；append=true 时将本次内容追加到文件末尾，适合长 HTML 分段续写，不能重新发送前面已写入的内容。修改现有文件前先读取原内容，并保留原文件名。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'project_id': {'type': 'string', 'description': '工坊项目编号'},
        'file_name': {'type': 'string', 'description': '要创建或覆盖的文件名，必须保留扩展名'},
        'content': {'type': 'string', 'description': '本次要写入的文本；追加模式下仅提供新增片段'},
        'append': {'type': 'boolean', 'description': '是否追加到现有文件末尾，默认 false'},
        'expected_length': {'type': 'integer', 'description': '追加前文件的预期字符长度，必须使用上一次写入工具返回的 content_length，防止网络重试时重复追加'},
      },
      'required': ['project_id', 'file_name', 'content'],
    },
  ),
  XiaowoToolDefinition(
    name: 'delete_workshop_file',
    title: '删除项目文件',
    description: '删除工坊项目中的指定文件。执行前会请求用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'project_id': {'type': 'string', 'description': '工坊项目编号'},
        'file_name': {'type': 'string', 'description': '要删除的文件名'},
      },
      'required': ['project_id', 'file_name'],
    },
  ),
  XiaowoToolDefinition(
    name: 'list_workshop_apps',
    title: '查看工坊应用',
    description: '列出小窝工坊中已发布的应用及其用途。用于判断哪个应用能完成用户要求。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_workshop_app',
    title: '读取工坊应用',
    description: '读取指定工坊应用的介绍、网页源码摘要和持久化数据。只读，不会修改内容。',
    inputSchema: {
      'type': 'object',
      'properties': {'app_id': {'type': 'string', 'description': '工坊应用编号'}},
      'required': ['app_id'],
    },
  ),
  XiaowoToolDefinition(
    name: 'write_workshop_app_data',
    title: '操作工坊应用数据',
    description: '向指定工坊应用的持久化数据写入 JSON 对象。应用可通过 window.Xiaowo.getData()/setData() 读取和更新；写入前需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'app_id': {'type': 'string', 'description': '工坊应用编号'},
        'data': {'type': 'object', 'description': '要保存的完整 JSON 数据对象'},
      },
      'required': ['app_id', 'data'],
    },
  ),

  XiaowoToolDefinition(
    name: 'call_workshop_app_action',
    title: '执行工坊应用动作',
    description: '执行已发布工坊应用在 actions.json 中定义的具体操作，例如新增待办、更新记录、删除项目。先读取应用定义的动作和参数，再调用。需要用户确认，并且应用必须开启宋祁写入权限。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'app_id': {'type': 'string', 'description': '工坊应用编号'},
        'action_id': {'type': 'string', 'description': 'actions.json 中定义的动作编号'},
        'payload': {'type': 'object', 'description': '动作参数对象'},
      },
      'required': ['app_id', 'action_id', 'payload'],
    },
  ),
  XiaowoToolDefinition(
    name: 'search_memories',
    title: '搜索长期记忆',
    description: '在小窝独立长期记忆库中搜索已确认的记忆。不会修改记忆。',
    inputSchema: {
      'type': 'object',
      'properties': {'query': {'type': 'string', 'description': '要搜索的主题或关键词'}},
      'required': ['query'],
    },
  ),
  XiaowoToolDefinition(
    name: 'search_chat_history',
    title: '搜索原始聊天',
    description: '在小窝完整聊天档案中检索原始消息。不会压缩、改写或修改聊天记录。',
    inputSchema: {
      'type': 'object',
      'properties': {'query': {'type': 'string', 'description': '要查找的内容'}},
      'required': ['query'],
    },
  ),
  XiaowoToolDefinition(
    name: 'list_diary_entries',
    title: '查看日记',
    description: '读取小窝日记中的近期记录，可按类型筛选。不会修改日记。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'type': {'type': 'string', 'enum': ['all', 'long', 'note', 'polaroid']},
        'limit': {'type': 'integer', 'description': '最多返回多少条，1 到 20'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'list_stickers',
    title: '查看表情包',
    description: '读取小窝已收藏的表情包分类和图片来源。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_music_account_status',
    title: '查看网易云登录状态',
    description: '验证当前保存的网易云 MUSIC_U 登录凭据并返回账号昵称与用户编号；不会读取或输出 Cookie。',
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'search_music',
    title: '搜索歌曲',
    description: '使用小窝的网易云音乐模块搜索歌曲，只返回匹配结果，不会播放。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': '歌曲名、歌手或关键词'},
        'limit': {'type': 'integer', 'description': '返回数量，1 到 10'},
      },
      'required': ['query'],
    },
  ),
  XiaowoToolDefinition(
    name: 'play_music',
    title: '播放歌曲',
    description: '在小窝音乐播放器中搜索并播放歌曲。播放会改变当前播放状态，执行前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': '歌曲名或歌手'},
        'index': {'type': 'integer', 'description': '搜索结果序号，从 1 开始，默认播放第一首'},
      },
      'required': ['query'],
    },
  ),

  XiaowoToolDefinition(
    name: 'pause_music',
    title: '暂停音乐',
    description: '暂停小窝当前播放的音乐。执行前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'resume_music',
    title: '继续播放音乐',
    description: '继续播放小窝当前歌曲。执行前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'next_music',
    title: '切换下一首',
    description: '切换到小窝当前播放队列的下一首歌曲。执行前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'list_music_queue',
    title: '查看播放队列',
    description: '读取小窝音乐播放器当前歌曲和播放队列，不会改变播放状态。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'search_workspace_files',
    title: '搜索仓库文件',
    description: '搜索聊天生成仓库和工坊「AI生成文件」项目中的文件名称、类型、大小和项目编号。修改前先搜索并读取原文件。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': '文件名关键词，可为空以列出最近文件'},
        'limit': {'type': 'integer', 'description': '最多返回多少条，1 到 30'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'read_workspace_text_file',
    title: '读取仓库文本文件',
    description: '读取聊天生成仓库或工坊「AI生成文件」项目中的原文件内容。修改文件前先搜索并读取，随后使用原文件名覆盖，不要另起新文件。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'filename': {'type': 'string', 'description': '完整原文件名，不包含路径'},
        'project_id': {'type': 'string', 'description': '搜索结果中的工坊项目编号；读取 chat_generated 文件时可省略'},
      },
      'required': ['filename'],
    },
  ),
  XiaowoToolDefinition(
    name: 'write_workspace_text_file',
    title: '修改或保存仓库文件',
    description: '按原文件名保存文本文件。用户要求修改已有文件时，必须先 search_workspace_files 和 read_workspace_text_file，然后用完全相同的 filename 覆盖原文件；不得因为修改而新建副本或增加编号。未指定 project_id 时自动更新聊天仓库与工坊 AI生成文件项目。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'filename': {'type': 'string', 'description': '要保存的完整文件名，修改时必须与原文件名完全相同'},
        'content': {'type': 'string', 'description': '修改后的完整文件内容'},
        'project_id': {'type': 'string', 'description': '可选，搜索结果返回的工坊项目编号'},
      },
      'required': ['filename', 'content'],
    },
  ),
  XiaowoToolDefinition(
    name: 'delete_workspace_file',
    title: '删除仓库文件',
    description: '删除聊天生成仓库或工坊「AI生成文件」项目中的指定文件。必须先搜索并确认文件名，删除前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'filename': {'type': 'string', 'description': '需要删除的完整文件名'},
        'project_id': {'type': 'string', 'description': '可选，搜索结果返回的工坊项目编号'},
      },
      'required': ['filename'],
    },
  ),
  XiaowoToolDefinition(
    name: 'rename_workspace_file',
    title: '重命名仓库文件',
    description: '重命名聊天生成仓库或工坊中的文件并保留扩展名。必须先搜索文件；重命名前需要用户确认。',
    write: true,
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'filename': {'type': 'string', 'description': '原文件完整名称'},
        'new_filename': {'type': 'string', 'description': '新的完整文件名称'},
        'project_id': {'type': 'string', 'description': '可选，搜索结果返回的工坊项目编号'},
      },
      'required': ['filename', 'new_filename'],
    },
  ),
  XiaowoToolDefinition(
    name: 'save_memory',
    title: '保存长期记忆',
    description: '将用户明确要求保存的内容写入小窝长期记忆。执行前需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'content': {'type': 'string', 'description': '需要保存的记忆原文或整理后的内容'},
        'category': {'type': 'string', 'enum': ['个人信息', '偏好习惯', '重要约定', '共同回忆', '重要记忆']},
      },
      'required': ['content'],
    },
  ),
  XiaowoToolDefinition(
    name: 'list_contacts',
    title: '查看联系人',
    description: '列出小窝联系人和角色的名称、简介、分组及当前聊天对象，不修改联系人。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_contact_profile',
    title: '读取角色设定',
    description: '读取指定联系人的人设提示词、外貌描述、生图正向与负向提示词及开场白。',
    inputSchema: {'type': 'object', 'properties': {'contact_id': {'type': 'string'}}, 'required': ['contact_id']},
  ),
  XiaowoToolDefinition(
    name: 'search_worldbook',
    title: '搜索世界书',
    description: '按关键词搜索小窝世界书条目，返回标题、正文、触发词、分类和启用状态。',
    inputSchema: {'type': 'object', 'properties': {'query': {'type': 'string'}, 'limit': {'type': 'integer'}}, 'required': ['query']},
  ),
  XiaowoToolDefinition(
    name: 'list_ledger_entries',
    title: '查看账本',
    description: '读取小窝收支明细、分类、金额和日期，可按月份筛选。只读。',
    inputSchema: {'type': 'object', 'properties': {'month': {'type': 'string', 'description': 'YYYY-MM，可省略'}, 'limit': {'type': 'integer'} }},
  ),
  XiaowoToolDefinition(
    name: 'read_mood_history',
    title: '查看心情记录',
    description: '读取小窝心情日记中的心情、日期和备注。只读。',
    inputSchema: {'type': 'object', 'properties': {'limit': {'type': 'integer'}}},
  ),
  XiaowoToolDefinition(
    name: 'list_moments',
    title: '查看朋友圈动态',
    description: '读取小窝朋友圈动态、点赞数和评论。只读。',
    inputSchema: {'type': 'object', 'properties': {'limit': {'type': 'integer'}}},
  ),
  XiaowoToolDefinition(
    name: 'read_wakeup_state',
    title: '查看主动状态',
    description: '读取主动状态 Drive、Tone、Drift、暂停状态和最近操作记录。不会启动后台调度。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'list_workflows',
    title: '查看工作流',
    description: '读取已保存的工作流名称、目标和步骤。只读，不会自动运行。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_current_app',
    title: '识别当前前台应用',
    description: '读取当前正在前台显示的应用名称和包名。需要你主动开启小窝的无障碍服务；未授权时只提示权限状态，不会自行开启。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'open_accessibility_settings',
    title: '打开无障碍权限设置',
    description: '打开 Android 无障碍设置；不要求小窝先获得无障碍权限，若设备不支持快捷入口会回退到系统设置。',
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_notification_access_status',
    title: '查看通知读取权限',
    description: '检查你是否已在 Android 系统中授予小窝通知读取权限，不读取通知内容。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_notifications',
    title: '读取手机通知',
    description: '在你主动授予 Android 通知使用权并手动启用此工具后，读取当前通知或最近通知的来源应用、标题和文字。默认关闭；可按应用包名过滤。通知可能包含私人信息，只读取完成当前请求所需的内容。',
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'scope': {'type': 'string', 'enum': ['current', 'recent'], 'description': 'current 当前仍显示的通知；recent 最近收到的通知历史'},
        'package_name': {'type': 'string', 'description': '可选，按应用包名过滤'},
        'limit': {'type': 'integer', 'description': '最多返回多少条，1 到 50，默认 30'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'open_notification_listener_settings',
    title: '打开通知读取权限设置',
    description: '打开 Android 通知使用权设置；不要求小窝先获得通知权限，若设备不支持快捷入口会回退到系统设置。',
    defaultEnabled: true,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_device_info',
    title: '读取手机设备信息',
    description: '读取当前手机品牌、型号和 Android 系统版本。只读，不访问个人文件。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'read_battery',
    title: '读取手机电量',
    description: '读取当前电量百分比、是否正在充电和供电来源。只读。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'list_installed_apps',
    title: '查看手机应用',
    description: '列出手机上可从桌面启动的应用名称和包名。不会读取应用内部数据。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'open_app',
    title: '打开手机应用',
    description: '用户要求打开某个应用时直接执行。优先使用应用名称 app_name 自动匹配已安装应用，也可使用 package_name。打开应用不需要无障碍或通知读取权限。',
    defaultEnabled: true,
    inputSchema: {
      'type': 'object',
      'properties': {
        'app_name': {'type': 'string', 'description': '手机桌面显示的应用名称，例如微信、设置'},
        'package_name': {'type': 'string', 'description': '可选，Android 应用包名'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'read_sound_state',
    title: '读取手机声音状态',
    description: '读取铃声模式、勿扰状态以及媒体、铃声、通知和闹钟音量。只读。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'set_sound_state',
    title: '调整手机声音',
    description: '调整手机铃声模式、勿扰状态或指定音频通道音量。执行前需要用户确认；勿扰权限不足时会明确提示，不会绕过系统授权。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'mode': {'type': 'string', 'enum': ['normal', 'vibrate', 'silent']},
        'dnd': {'type': 'string', 'enum': ['on', 'off']},
        'stream': {'type': 'string', 'enum': ['music', 'ring', 'notification', 'alarm']},
        'level': {'type': 'integer', 'description': '目标音量百分比 0 到 100'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'open_notification_policy_settings',
    title: '打开勿扰权限设置',
    description: '打开 Android 系统的勿扰访问权限页面，用户可自行决定是否授权。',
    write: true,
    defaultEnabled: false,
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'list_schedules',
    title: '查看日程安排',
    description: '读取小窝日程记录，可查询指定时间范围。返回日期、标题、提醒和完成状态。',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'integer', 'description': '开始时间，Unix 毫秒时间戳，可省略'},
        'to': {'type': 'integer', 'description': '结束时间，Unix 毫秒时间戳，可省略'},
      },
    },
  ),
  XiaowoToolDefinition(
    name: 'add_schedule',
    title: '添加日程安排',
    description: '在小窝日程中新增事项，可设置提醒。时间使用 13 位 Unix 毫秒时间戳。写入前需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'title': {'type': 'string', 'description': '日程标题'},
        'timestamp': {'type': 'integer', 'description': '日程开始时间，Unix 毫秒时间戳'},
        'note': {'type': 'string', 'description': '补充说明，可省略'},
        'remind': {'type': 'boolean', 'description': '是否在日程时间到达时发送本地提醒，默认 false'},
      },
      'required': ['title', 'timestamp'],
    },
  ),
  XiaowoToolDefinition(
    name: 'change_schedule',
    title: '修改或删除日程',
    description: '按日程 ID 修改标题、时间、说明或提醒；设置 delete=true 可删除。写入前需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'id': {'type': 'string', 'description': '日程 ID'},
        'title': {'type': 'string'},
        'timestamp': {'type': 'integer', 'description': 'Unix 毫秒时间戳'},
        'note': {'type': 'string'},
        'remind': {'type': 'boolean'},
        'done': {'type': 'boolean'},
        'delete': {'type': 'boolean'},
      },
      'required': ['id'],
    },
  ),
  XiaowoToolDefinition(
    name: 'add_alarm',
    title: '设置手机闹钟',
    description: '通过 Android 系统时钟设置闹钟，支持重复星期。会跳转系统时钟由用户确认保存。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'hour': {'type': 'integer', 'description': '小时 0 到 23'},
        'minute': {'type': 'integer', 'description': '分钟 0 到 59'},
        'message': {'type': 'string', 'description': '闹钟名称，可省略'},
        'days': {'type': 'array', 'items': {'type': 'integer', 'minimum': 1, 'maximum': 7}, 'description': '重复星期，1 周一到 7 周日；省略为仅一次'},
      },
      'required': ['hour', 'minute'],
    },
  ),
  XiaowoToolDefinition(
    name: 'list_locked_apps',
    title: '查看专注锁列表',
    description: '读取小窝当前配置的应用专注锁及到期时间。只读操作。',
    inputSchema: {'type': 'object', 'properties': {}},
  ),
  XiaowoToolDefinition(
    name: 'lock_app',
    title: '锁定手机应用',
    description: '将指定 Android 应用加入小窝专注锁列表，支持锁定分钟数。需要用户确认；必须提供准确包名。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'package_name': {'type': 'string', 'description': 'Android 应用包名'},
        'app_name': {'type': 'string', 'description': '应用显示名称'},
        'minutes': {'type': 'integer', 'description': '锁定分钟数，15 到 1440'},
        'mode': {'type': 'string', 'enum': ['normal', 'strict'], 'description': 'normal 普通专注锁；strict 严格锁，提前解除需经过 5 分钟冷静期'},
      },
      'required': ['package_name', 'app_name', 'minutes'],
    },
  ),
  XiaowoToolDefinition(
    name: 'unlock_app',
    title: '解除手机应用专注锁',
    description: '从小窝专注锁列表移除指定应用。需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {'package_name': {'type': 'string', 'description': 'Android 应用包名'}},
      'required': ['package_name'],
    },
  ),
  XiaowoToolDefinition(
    name: 'create_diary_entry',
    title: '写入日记',
    description: '在小窝日记中新增一条长日记或留言。执行前需要用户确认。',
    write: true,
    defaultEnabled: false,
    inputSchema: {
      'type': 'object',
      'properties': {
        'title': {'type': 'string'},
        'content': {'type': 'string'},
        'type': {'type': 'string', 'enum': ['long', 'note']},
      },
      'required': ['content'],
    },
  ),
];

class McpServerRecord {
  const McpServerRecord({
    required this.id,
    required this.name,
    required this.url,
    this.enabled = true,
    this.tools = const [],
    this.lastConnectedAt,
    this.lastError = '',
    this.protocolVersion = '2025-03-26',
  });

  final String id;
  final String name;
  final String url;
  final bool enabled;
  final List<Map<String, dynamic>> tools;
  final DateTime? lastConnectedAt;
  final String lastError;
  final String protocolVersion;

  McpServerRecord copyWith({
    String? name,
    String? url,
    bool? enabled,
    List<Map<String, dynamic>>? tools,
    DateTime? lastConnectedAt,
    String? lastError,
    String? protocolVersion,
  }) => McpServerRecord(
    id: id,
    name: name ?? this.name,
    url: url ?? this.url,
    enabled: enabled ?? this.enabled,
    tools: tools ?? this.tools,
    lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    lastError: lastError ?? this.lastError,
    protocolVersion: protocolVersion ?? this.protocolVersion,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'enabled': enabled,
    'tools': tools,
    'lastConnectedAt': lastConnectedAt?.toIso8601String(),
    'lastError': lastError,
    'protocolVersion': protocolVersion,
  };

  factory McpServerRecord.fromJson(Map<String, dynamic> json) => McpServerRecord(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? 'MCP 服务',
    url: json['url']?.toString() ?? '',
    enabled: json['enabled'] as bool? ?? true,
    tools: (json['tools'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(),
    lastConnectedAt: DateTime.tryParse(json['lastConnectedAt']?.toString() ?? ''),
    lastError: json['lastError']?.toString() ?? '',
    protocolVersion: json['protocolVersion']?.toString() ?? '2025-03-26',
  );
}

class McpCallRecord {
  const McpCallRecord({
    required this.name,
    required this.title,
    required this.arguments,
    required this.result,
    required this.time,
    required this.success,
  });

  final String name;
  final String title;
  final String arguments;
  final String result;
  final DateTime time;
  final bool success;

  Map<String, dynamic> toJson() => {
    'name': name,
    'title': title,
    'arguments': arguments,
    'result': result,
    'time': time.toIso8601String(),
    'success': success,
  };

  factory McpCallRecord.fromJson(Map<String, dynamic> json) => McpCallRecord(
    name: json['name']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    arguments: json['arguments']?.toString() ?? '',
    result: json['result']?.toString() ?? '',
    time: DateTime.tryParse(json['time']?.toString() ?? '') ?? DateTime.now(),
    success: json['success'] as bool? ?? false,
  );
}

abstract final class McpStore {
  static const _serversKey = 'xiaowo.mcp.servers.v1';
  static const _toolsKey = 'xiaowo.mcp.tools.v1';
  static const _approvalKey = 'xiaowo.mcp.confirmWrites.v1';
  static const _callsKey = 'xiaowo.mcp.calls.v1';
  static const _secure = FlutterSecureStorage();
  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 12),
  ));

  static Future<List<McpServerRecord>> loadServers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_serversKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => McpServerRecord.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveServers(List<McpServerRecord> servers) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serversKey, jsonEncode(servers.map((item) => item.toJson()).toList()));
  }

  static Future<Map<String, bool>> loadToolSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_toolsKey);
    try {
      return raw == null ? {} : Map<String, bool>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> setToolEnabled(String name, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final values = await loadToolSettings();
    values[name] = enabled;
    await prefs.setString(_toolsKey, jsonEncode(values));
  }

  static Future<bool> isToolEnabled(String name) async {
    final settings = await loadToolSettings();
    final prefs = await SharedPreferences.getInstance();
    const migrationKey = 'xiaowo.mcp.deviceToolsEnabledMigration.v1';
    if (prefs.getBool(migrationKey) != true) {
      for (final toolName in const {
        'open_app',
        'open_accessibility_settings',
        'open_notification_listener_settings',
      }) {
        if (settings[toolName] == false) settings[toolName] = true;
      }
      await prefs.setString(_toolsKey, jsonEncode(settings));
      await prefs.setBool(migrationKey, true);
    }
    final matches = xiaowoBuiltInTools.where((item) => item.name == name);
    final fallback = matches.isEmpty ? false : matches.first.defaultEnabled;
    return settings[name] ?? fallback;
  }

  static Future<bool> confirmWrites() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_approvalKey) ?? true;
  }

  static Future<void> setConfirmWrites(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_approvalKey, value);
  }

  static Future<List<McpCallRecord>> loadCalls() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_callsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => McpCallRecord.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> recordCall(McpCallRecord record) async {
    final calls = await loadCalls();
    calls.insert(0, record);
    if (calls.length > 100) calls.removeRange(100, calls.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_callsKey, jsonEncode(calls.map((item) => item.toJson()).toList()));
  }

  static Future<void> clearCalls() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_callsKey);
  }

  static Future<void> saveServerSecret(String id, String secret) async {
    if (secret.trim().isEmpty) return;
    await _secure.write(key: 'xiaowo.mcp.server.$id.secret', value: secret.trim());
  }

  static Future<String> loadServerSecret(String id) async =>
      await _secure.read(key: 'xiaowo.mcp.server.$id.secret') ?? '';

  static Future<void> deleteServerSecret(String id) async {
    await _secure.delete(key: 'xiaowo.mcp.server.$id.secret');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('xiaowo.mcp.server.$id.session');
  }

  static Future<Map<String, dynamic>> _rpc(
    McpServerRecord server,
    String method, {
    Map<String, dynamic>? params,
    required int id,
  }) async {
    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      'Accept': 'application/json, text/event-stream',
    };
    // The initialize body performs version negotiation. The protocol-version
    // header is required on subsequent requests using the negotiated version.
    if (method != 'initialize') {
      headers['MCP-Protocol-Version'] = server.protocolVersion;
    }
    final secret = await loadServerSecret(server.id);
    if (secret.isNotEmpty) headers['Authorization'] = 'Bearer $secret';
    final prefs = await SharedPreferences.getInstance();
    final sessionId = prefs.getString('xiaowo.mcp.server.${server.id}.session');
    if (sessionId != null && sessionId.isNotEmpty) headers['Mcp-Session-Id'] = sessionId;
    late final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        server.url,
        data: {
          'jsonrpc': '2.0',
          if (id >= 0) 'id': id,
          'method': method,
          if (params != null) 'params': params,
        },
        options: Options(
          headers: headers,
          responseType: ResponseType.plain,
          validateStatus: (status) => status != null && status >= 200 && status < 300,
        ),
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final rawBody = error.response?.data?.toString().trim() ?? '';
      final body = rawBody.isEmpty
          ? ''
          : '：${rawBody.length > 360 ? rawBody.substring(0, 360) : rawBody}';
      if (status != null) {
        throw Exception('MCP HTTP $status$body');
      }
      final reason = switch (error.type) {
        DioExceptionType.connectionTimeout => '连接超时',
        DioExceptionType.sendTimeout => '请求发送超时',
        DioExceptionType.receiveTimeout => '等待 MCP 响应超时',
        DioExceptionType.connectionError => '无法连接到 MCP 主机，请检查地址、网络或 HTTPS 证书',
        DioExceptionType.badCertificate => 'MCP HTTPS 证书验证失败',
        _ => error.message ?? '网络请求失败',
      };
      throw Exception('MCP $reason');
    }
    final returnedSession = response.headers.value('Mcp-Session-Id');
    if (returnedSession != null && returnedSession.isNotEmpty) {
      await prefs.setString('xiaowo.mcp.server.${server.id}.session', returnedSession);
    }
    final raw = response.data?.toString() ?? '';
    if (raw.trim().isEmpty) return {};
    return decodeRpcResponse(raw);
  }

  /// Parses JSON and Streamable HTTP SSE JSON-RPC responses.
  /// SSE notifications/progress events are ignored until the matching
  /// request response (result or error) arrives.
  static Map<String, dynamic> decodeRpcResponse(String raw) {
    final candidates = <String>[];
    if (raw.contains('data:')) {
      final eventData = <String>[];
      void flushEvent() {
        if (eventData.isNotEmpty) {
          final payload = eventData.join('\n').trim();
          if (payload.isNotEmpty && payload != '[DONE]') candidates.add(payload);
          eventData.clear();
        }
      }

      for (final line in raw.split(RegExp(r'\r?\n'))) {
        if (line.isEmpty) {
          flushEvent();
          continue;
        }
        if (line.startsWith(':')) continue;
        final colon = line.indexOf(':');
        final field = colon < 0 ? line : line.substring(0, colon);
        if (field != 'data') continue;
        var value = colon < 0 ? '' : line.substring(colon + 1);
        if (value.startsWith(' ')) value = value.substring(1);
        eventData.add(value);
      }
      flushEvent();
    } else {
      candidates.add(raw.trim());
    }

    for (final candidate in candidates) {
      dynamic decoded;
      try {
        decoded = jsonDecode(candidate);
      } on FormatException {
        continue;
      }
      if (decoded is! Map) continue;
      final response = Map<String, dynamic>.from(decoded);
      final error = response['error'];
      if (error != null) {
        final message = error is Map
            ? (error['message'] ?? error['code'] ?? 'MCP 请求失败').toString()
            : error.toString();
        throw Exception(message);
      }
      // A progress notification has no result/error and is not the answer
      // to the outstanding request.
      if (response.containsKey('result')) return response;
    }
    throw const FormatException('MCP 服务未返回有效的 JSON-RPC 响应');
  }

  static Future<McpServerRecord> connect(McpServerRecord server) async {
    // A previous app session may have expired on the remote host. Start a
    // fresh MCP session instead of repeatedly sending a stale session ID.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('xiaowo.mcp.server.${server.id}.session');
    final init = await _rpc(server, 'initialize', id: 1, params: {
      'protocolVersion': '2025-03-26',
      'capabilities': <String, dynamic>{},
      'clientInfo': {'name': 'Xiaowo', 'version': '1.1.1'},
    });
    final initResult = init['result'];
    if (initResult is! Map) throw Exception('MCP 初始化响应缺少 result');
    final negotiatedVersion = (initResult['protocolVersion'] ?? '2025-03-26').toString();
    if (negotiatedVersion.isEmpty) throw Exception('MCP 服务没有协商出有效的协议版本');
    final negotiatedServer = server.copyWith(protocolVersion: negotiatedVersion);
    await _rpc(negotiatedServer, 'notifications/initialized', id: -1, params: {});

    final allTools = <Map<String, dynamic>>[];
    final seenCursors = <String>{};
    String? cursor;
    for (var page = 0; page < 100; page++) {
      final params = <String, dynamic>{};
      if (cursor != null) params['cursor'] = cursor;
      final listed = await _rpc(negotiatedServer, 'tools/list', id: 3 + page, params: params);
      final result = listed['result'];
      if (result is! Map || result['tools'] is! List) {
        throw const FormatException('MCP 服务未返回有效工具列表');
      }
      allTools.addAll(
        (result['tools'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)),
      );
      final next = result['nextCursor']?.toString();
      if (next == null || next.isEmpty || !seenCursors.add(next)) break;
      cursor = next;
    }
    return negotiatedServer.copyWith(
      tools: allTools,
      lastConnectedAt: DateTime.now(),
      lastError: '',
    );
  }

  static Future<String> callRemoteTool(
    McpServerRecord server,
    String toolName,
    Map<String, dynamic> arguments,
  ) async {
    final response = await _rpc(server, 'tools/call', id: DateTime.now().microsecondsSinceEpoch % 1000000000, params: {
      'name': toolName,
      'arguments': arguments,
    });
    final result = response['result'];
    if (result == null) {
      throw const FormatException('MCP 工具响应缺少 result');
    }
    if (result is Map) {
      final content = result['content'];
      final text = content is List
          ? content.map((item) => item is Map ? (item['text'] ?? item['type'] ?? '').toString() : item.toString()).join('\n')
          : '';
      if (result['isError'] == true) {
        throw Exception(text.isEmpty ? '远程 MCP 工具执行失败' : text);
      }
      if (text.isNotEmpty) return text;
      return jsonEncode(result);
    }
    return jsonEncode(response);
  }
}
