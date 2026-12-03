import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatApiConfig {
  const ChatApiConfig({
    this.provider = 'deepseek',
    this.baseUrl = 'https://api.deepseek.com',
    this.model = 'deepseek-chat',
    this.apiKey = '',
    this.customHeaders = '',
  });

  final String provider;
  final String baseUrl;
  final String model;
  final String apiKey;
  final String customHeaders;

  bool get usesOpenCodeSession => provider == 'opencode';

  ChatApiConfig copyWith({
    String? provider,
    String? baseUrl,
    String? model,
    String? apiKey,
    String? customHeaders,
  }) => ChatApiConfig(
    provider: provider ?? this.provider,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    apiKey: apiKey ?? this.apiKey,
    customHeaders: customHeaders ?? this.customHeaders,
  );

  static ChatApiConfig defaultsFor(String provider) {
    switch (provider) {
      case 'opencode':
        return const ChatApiConfig(
          provider: 'opencode',
          baseUrl: 'https://opencode.ai/inference/go',
          model: 'deepseek-v4.1-flash',
        );
      case 'openai':
        return const ChatApiConfig(provider: 'openai', baseUrl: '', model: '');
      default:
        return const ChatApiConfig(model: 'deepseek-reasoner');
    }
  }
}

abstract final class ChatApiConfigStore {
  static const _secure = FlutterSecureStorage();
  static const _providerKey = 'chat.api.provider';
  static const _urlKey = 'chat.api.url';
  static const _modelKey = 'chat.api.model';
  static const _apiKeyKey = 'chat.api.key';
  static const _headersKey = 'chat.api.headers';

  static Future<ChatApiConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final provider = prefs.getString(_providerKey) ?? 'deepseek';
    final defaults = ChatApiConfig.defaultsFor(provider);
    return ChatApiConfig(
      provider: provider,
      baseUrl: prefs.getString(_urlKey) ?? defaults.baseUrl,
      model: prefs.getString(_modelKey) ?? defaults.model,
      apiKey: await _secure.read(key: _apiKeyKey) ?? '',
      customHeaders: await _secure.read(key: _headersKey) ?? '',
    );
  }

  static Future<void> save(ChatApiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_providerKey, config.provider);
    await prefs.setString(_urlKey, config.baseUrl.trim());
    await prefs.setString(_modelKey, config.model.trim());
    await _secure.write(key: _apiKeyKey, value: config.apiKey);
    await _secure.write(key: _headersKey, value: config.customHeaders);
  }
}

class ChatStreamEvent {
  const ChatStreamEvent({
    this.textDelta = '',
    this.reasoningDelta = '',
    this.inputTokens,
    this.outputTokens,
    this.cacheHitTokens,
    this.cacheMissTokens,
    this.cacheCreationTokens,
    this.finished = false,
    this.finishReason,
    this.toolPlanActivity = false,
  });

  final String textDelta;
  final String reasoningDelta;
  final int? inputTokens;
  final int? outputTokens;
  final int? cacheHitTokens;
  final int? cacheMissTokens;
  final int? cacheCreationTokens;
  final bool finished;
  final String? finishReason;
  final bool toolPlanActivity;
}

class ChatToolPlan {
  const ChatToolPlan({
    this.content = '',
    this.reasoning = '',
    this.toolCalls = const [],
    this.inputTokens,
    this.outputTokens,
    this.cacheHitTokens,
    this.cacheMissTokens,
    this.cacheCreationTokens,
    this.finishReason,
  });
  final String content;
  final String reasoning;
  final List<Map<String, dynamic>> toolCalls;
  final int? inputTokens;
  final int? outputTokens;
  final int? cacheHitTokens;
  final int? cacheMissTokens;
  final int? cacheCreationTokens;
  final String? finishReason;
}



class _DsmlPayload {
  const _DsmlPayload({required this.content, required this.toolCalls});
  final String content;
  final List<Map<String, dynamic>> toolCalls;
}

String _decodeDsmlEntities(String value) => value
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

Map<String, String> _dsmlAttributes(String source) {
  final result = <String, String>{};
  final pattern = RegExp(r"""([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')""");
  for (final match in pattern.allMatches(source)) {
    result[match.group(1)!.toLowerCase()] =
        _decodeDsmlEntities(match.group(2) ?? match.group(3) ?? '');
  }
  return result;
}

/// Convert DeepSeek/DSML function-call markup into the same tool-call shape
/// used by OpenAI-compatible endpoints. Keep ordinary assistant prose intact.
_DsmlPayload _parseDsmlPayload(String raw) {
  final invokePattern = RegExp(
    r'<(?:\||｜)DSML(?:\||｜)\s*invoke\b([^>]*)>([\s\S]*?)</(?:\||｜)DSML(?:\||｜)\s*invoke\s*>',
    caseSensitive: false,
  );
  final parameterPattern = RegExp(
    r'<(?:\||｜)DSML(?:\||｜)\s*parameter\b([^>]*)>([\s\S]*?)</(?:\||｜)DSML(?:\||｜)\s*parameter\s*>',
    caseSensitive: false,
  );
  final calls = <Map<String, dynamic>>[];
  for (final invoke in invokePattern.allMatches(raw)) {
    final attributes = _dsmlAttributes(invoke.group(1) ?? '');
    final name = attributes['name']?.trim() ?? '';
    if (name.isEmpty) continue;
    final arguments = <String, dynamic>{};
    final body = invoke.group(2) ?? '';
    for (final parameter in parameterPattern.allMatches(body)) {
      final parameterAttributes = _dsmlAttributes(parameter.group(1) ?? '');
      final key = parameterAttributes['name']?.trim() ?? '';
      if (key.isEmpty) continue;
      final value = _decodeDsmlEntities(parameter.group(2) ?? '').trim();
      dynamic decodedValue = value;
      if (value.isNotEmpty) {
        try {
          decodedValue = jsonDecode(value);
        } catch (_) {
          decodedValue = value;
        }
      }
      arguments[key] = decodedValue;
    }
    calls.add({
      'id': 'dsml_${calls.length}',
      'type': 'function',
      'function': {
        'name': name,
        'arguments': jsonEncode(arguments),
      },
    });
  }

  var visible = raw.replaceAll(
    RegExp(
      r'<(?:\||｜)DSML(?:\||｜)\s*(?:function_calls|calls)\s*>[\s\S]*?</(?:\||｜)DSML(?:\||｜)\s*(?:function_calls|calls)\s*>',
      caseSensitive: false,
    ),
    '',
  );
  // Strip any orphaned protocol tags, but never strip ordinary code or XML.
  visible = visible.replaceAll(
    RegExp(r'</?(?:\||｜)DSML(?:\||｜)\s*[^>]*>', caseSensitive: false),
    '',
  );
  return _DsmlPayload(content: visible, toolCalls: calls);
}

/// Holds only a possible split DSML marker between network chunks. Once a
/// function_calls block begins, its entire payload is withheld from the UI.
class _DsmlStreamFilter {
  static const _openMarkers = ['<｜DSML｜function_calls>', '<｜DSML｜ function_calls>', '<|DSML|function_calls>', '<|DSML| function_calls>', '<｜DSML｜calls>', '<｜DSML｜ calls>', '<|DSML|calls>', '<|DSML| calls>'];
  static const _closeMarkers = ['</｜DSML｜function_calls>', '</｜DSML｜ function_calls>', '</|DSML|function_calls>', '</|DSML| function_calls>', '</｜DSML｜calls>', '</｜DSML｜ calls>', '</|DSML|calls>', '</|DSML| calls>'];
  String _pending = '';
  bool _insideCalls = false;

  int _findMarker(List<String> markers) {
    var found = -1;
    for (final marker in markers) {
      final index = _pending.toLowerCase().indexOf(marker.toLowerCase());
      if (index >= 0 && (found < 0 || index < found)) found = index;
    }
    return found;
  }

  int _partialMarkerSuffix(List<String> markers) {
    var longest = 0;
    for (final marker in markers) {
      final maxLength = _pending.length < marker.length - 1
          ? _pending.length
          : marker.length - 1;
      for (var length = maxLength; length > longest; length--) {
        if (_pending.substring(_pending.length - length).toLowerCase() ==
            marker.substring(0, length).toLowerCase()) {
          longest = length;
          break;
        }
      }
    }
    return longest;
  }

  String add(String chunk) {
    _pending += chunk;
    final visible = StringBuffer();
    while (_pending.isNotEmpty) {
      if (_insideCalls) {
        final closeAt = _findMarker(_closeMarkers);
        if (closeAt < 0) {
          final keep = _partialMarkerSuffix(_closeMarkers);
          _pending = keep == 0 ? '' : _pending.substring(_pending.length - keep);
          break;
        }
        final marker = _closeMarkers.firstWhere(
          (item) => _pending.toLowerCase().indexOf(item.toLowerCase()) == closeAt,
        );
        _pending = _pending.substring(closeAt + marker.length);
        _insideCalls = false;
        continue;
      }
      final openAt = _findMarker(_openMarkers);
      if (openAt >= 0) {
        visible.write(_pending.substring(0, openAt));
        final marker = _openMarkers.firstWhere(
          (item) => _pending.toLowerCase().indexOf(item.toLowerCase()) == openAt,
        );
        _pending = _pending.substring(openAt + marker.length);
        _insideCalls = true;
        continue;
      }
      final keep = _partialMarkerSuffix(_openMarkers);
      final emitLength = _pending.length - keep;
      if (emitLength > 0) {
        visible.write(_pending.substring(0, emitLength));
        _pending = _pending.substring(emitLength);
      }
      break;
    }
    return visible.toString();
  }

  String finish() {
    if (_insideCalls) {
      _pending = '';
      return '';
    }
    final result = _pending;
    _pending = '';
    return result;
  }
}

class ChatApiClient {
  ChatApiClient({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static bool validateHeaders(String source) {
    final decoded = jsonDecode(source);
    return decoded is Map<String, dynamic>;
  }

  /// Accept authentication supplied either through the dedicated API key field
  /// or through a supported authentication header in the custom header JSON.
  static bool hasAuthentication(ChatApiConfig config) {
    if (config.apiKey.trim().isNotEmpty) return true;
    final raw = config.customHeaders.trim();
    if (raw.isEmpty) return false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      const authHeaders = {
        'authorization',
        'x-api-key',
        'api-key',
        'apikey',
        'x-auth-token',
        'x-access-token',
        'x-authentication-token',
        'api_token',
        'token',
        'cookie',
        'anthropic-api-key',
        'x-goog-api-key',
      };
      return decoded.entries.any((entry) =>
          authHeaders.contains(entry.key.toString().toLowerCase()) &&
          entry.value != null &&
          entry.value.toString().trim().isNotEmpty);
    } catch (_) {
      return false;
    }
  }

  int? _usageValue(Map? usage, List<String> keys) {
    if (usage == null) return null;
    int? zeroValue;
    for (final key in keys) {
      final raw = usage[key];
      final value = raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');
      if (value == null) continue;
      // Some gateways emit a zero-valued compatibility field alongside the
      // provider's real cache counter. Prefer an actual positive counter, but
      // preserve zero when it is the only value the API reported.
      if (value > 0) return value;
      zeroValue ??= value;
    }
    return zeroValue;
  }

  /// Normalize provider-specific usage containers without inventing metrics.
  /// Gateways may wrap usage in metadata, response, or the first choice.
  Map? _usageContainer(Map? payload) {
    if (payload == null) return null;
    for (final key in const ['usage', 'usage_metadata', 'token_usage']) {
      final value = payload[key];
      if (value is Map) return value;
    }
    final response = payload['response'];
    if (response is Map) {
      final nested = _usageContainer(response);
      if (nested != null) return nested;
    }
    final choices = payload['choices'];
    if (choices is List && choices.isNotEmpty && choices.first is Map) {
      final nested = _usageContainer(choices.first as Map);
      if (nested != null) return nested;
    }
    // Some compatible gateways put token counters directly on the payload.
    if (_usageValue(payload, const ['prompt_tokens', 'input_tokens', 'inputTokens', 'promptTokens']) != null ||
        _usageValue(payload, const ['completion_tokens', 'output_tokens', 'outputTokens', 'completionTokens']) != null) {
      return payload;
    }
    return null;
  }

  int? _inputTokenCount(Map? usage) => _usageValue(usage, const [
    'prompt_tokens', 'input_tokens', 'inputTokens', 'promptTokens',
  ]);

  int? _outputTokenCount(Map? usage) => _usageValue(usage, const [
    'completion_tokens', 'output_tokens', 'outputTokens', 'completionTokens',
  ]);

  int? _cacheHitTokens(Map? usage) {
    final direct = _usageValue(usage, const [
      'prompt_cache_hit_tokens', 'cache_hit_input_tokens', 'promptCacheHitTokens',
      'cacheReadInputTokens', 'cache_read_input_tokens', 'cache_hit_tokens',
      'cache_read_tokens', 'cache_read_tokens_total', 'cached_tokens',
      'cached_input_tokens', 'cached_prompt_tokens', 'cache_read',
    ]);
    if (direct != null) return direct;

    for (final key in const [
      'prompt_tokens_details', 'input_tokens_details', 'prompt_token_details',
      'cache_usage', 'prompt_cache', 'cache',
    ]) {
      final details = usage?[key];
      if (details is Map) {
        final value = _usageValue(details, const [
          'cached_tokens', 'cache_read_tokens', 'cache_read_input_tokens',
          'cacheReadInputTokens', 'hit_tokens', 'read_tokens',
        ]);
        if (value != null) return value;
      }
    }
    return null;
  }

  int? _cacheMissTokens(Map? usage) {
    final direct = _usageValue(usage, const [
      'prompt_cache_miss_tokens', 'cache_miss_input_tokens',
      'cache_miss_tokens', 'promptCacheMissTokens', 'uncached_tokens',
    ]);
    if (direct != null) return direct;
    for (final key in const [
      'prompt_tokens_details', 'input_tokens_details', 'cache_usage', 'cache',
    ]) {
      final details = usage?[key];
      if (details is Map) {
        final value = _usageValue(details, const [
          'uncached_tokens', 'miss_tokens', 'missed_tokens',
        ]);
        if (value != null) return value;
      }
    }
    final prompt = _inputTokenCount(usage);
    final cached = _cacheHitTokens(usage);
    if (prompt != null && cached != null) return (prompt - cached).clamp(0, prompt).toInt();
    return null;
  }

  int? _cacheCreationTokens(Map? usage) {
    final direct = _usageValue(usage, const [
      'cache_creation_input_tokens', 'cache_write_input_tokens',
      'cache_creation_tokens', 'cache_write_tokens',
      'cacheWriteInputTokens', 'cacheCreationInputTokens',
    ]);
    if (direct != null) return direct;
    for (final key in const ['cache', 'cache_usage', 'prompt_cache']) {
      final details = usage?[key];
      if (details is Map) {
        final value = _usageValue(details, const [
          'creation_tokens', 'write_tokens', 'cache_write_tokens',
        ]);
        if (value != null) return value;
      }
    }
    return null;
  }

  String _base(String url) => url.trim().replaceAll(RegExp(r'/+$'), '')
      .replaceFirst(RegExp(r'/chat/completions$'), '');

  List<String> _completionCandidates(String url) {
    final raw = url.trim().replaceAll(RegExp(r'/+$'), '');
    final base = _base(raw);
    if (base.isEmpty) return const [];
    final candidates = <String>[];
    if (raw.endsWith('/chat/completions')) candidates.add(raw);
    candidates.add('$base/v1/chat/completions');
    candidates.add('$base/chat/completions');
    return candidates.toSet().toList();
  }

  Future<Map<String, dynamic>> _headers(ChatApiConfig config) async {
    final result = <String, dynamic>{
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream, application/json',
    };
    if (config.apiKey.trim().isNotEmpty) {
      result['Authorization'] = 'Bearer ${config.apiKey.trim()}';
    }
    if (config.customHeaders.trim().isNotEmpty) {
      final decoded = jsonDecode(config.customHeaders);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('自定义请求头必须是 JSON 对象');
      }
      decoded.forEach((key, value) {
        if (key.trim().isNotEmpty && value != null) result[key] = value.toString();
      });
    }
    if (config.usesOpenCodeSession &&
        !result.keys.any((key) => key.toLowerCase() == 'x-opencode-session')) {
      final prefs = await SharedPreferences.getInstance();
      var session = prefs.getString('chat.opencode.session');
      if (session == null || session.isEmpty) {
        session = 'xw-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
        await prefs.setString('chat.opencode.session', session);
      }
      result['x-opencode-session'] = session;
    }
    return result;
  }


  Future<ChatToolPlan> requestToolPlan({
    required ChatApiConfig config,
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    CancelToken? cancelToken,
    void Function(ChatStreamEvent event)? onProgress,
  }) async {
    if (!hasAuthentication(config)) {
      throw Exception('请填写 API Key，或在自定义请求头中配置认证信息');
    }
    if (config.baseUrl.trim().isEmpty || config.model.trim().isEmpty) {
      throw Exception('请填写接口地址和模型名称');
    }
    final headers = await _headers(config);
    Object? lastError;
    var receivedToolPlanStreamData = false;
    for (final url in _completionCandidates(config.baseUrl)) {
      try {
        final response = await _dio.post<ResponseBody>(
          url,
          data: {
            'model': config.model.trim(),
            'messages': messages,
            'stream': true,
            if (config.provider == 'deepseek' || config.provider == 'openai' || config.provider == 'opencode')
              'stream_options': {'include_usage': true},
            'tools': tools,
            'tool_choice': 'auto',
          },
          options: Options(
            headers: headers,
            responseType: ResponseType.stream,
            validateStatus: (status) => status != null && status < 500,
            receiveTimeout: const Duration(minutes: 3),
          ),
          cancelToken: cancelToken,
        );
        final status = response.statusCode ?? 0;
        if (status == 404 || status == 405) {
          lastError = Exception('接口路径不存在：$url');
          continue;
        }
        if (status < 200 || status >= 300) {
          final detail = response.data == null
              ? ''
              : await utf8.decoder.bind(response.data!.stream).join();
          throw Exception('HTTP $status${detail.isEmpty ? '' : '：${detail.substring(0, detail.length < 240 ? detail.length : 240)}'}');
        }

        final contentType = response.headers.value('content-type') ?? '';
        if (contentType.contains('application/json')) {
          final raw = await utf8.decoder.bind(response.data!.stream).join();
          final decoded = jsonDecode(raw);
          if (decoded is! Map) throw const FormatException('工具调用响应格式无效');
          final choices = decoded['choices'];
          final choice = choices is List && choices.isNotEmpty ? choices.first : null;
          final message = choice is Map ? choice['message'] : null;
          if (message is! Map) throw const FormatException('接口没有返回 assistant message');
          final finishReason = choice is Map ? choice['finish_reason']?.toString() : null;
          final rawCalls = message['tool_calls'];
          final calls = rawCalls is List
              ? rawCalls.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
              : <Map<String, dynamic>>[];
          final usage = _usageContainer(decoded);
          final rawContent = (message['content'] ?? '').toString();
          final dsml = _parseDsmlPayload(rawContent);
          final content = dsml.content;
          calls.addAll(dsml.toolCalls);
          if (finishReason == 'length' || finishReason == 'max_tokens') calls.clear();
          final reasoning = (message['reasoning_content'] ?? message['reasoning'] ?? message['analysis'] ?? message['thinking'] ?? '').toString();
          if (content.isNotEmpty || reasoning.isNotEmpty) {
            receivedToolPlanStreamData = true;
            onProgress?.call(ChatStreamEvent(textDelta: content, reasoningDelta: reasoning));
          }
          return ChatToolPlan(
            content: content,
            reasoning: reasoning,
            toolCalls: calls,
            inputTokens: _inputTokenCount(usage),
            outputTokens: _outputTokenCount(usage),
            cacheHitTokens: _cacheHitTokens(usage),
            cacheMissTokens: _cacheMissTokens(usage),
            cacheCreationTokens: _cacheCreationTokens(usage),
            finishReason: finishReason,
          );
        }

        final contentBuffer = StringBuffer();
        final reasoningBuffer = StringBuffer();
        final dsmlFilter = _DsmlStreamFilter();
        final toolCalls = <int, Map<String, dynamic>>{};
        int? inputTokens;
        int? outputTokens;
        int? cacheHits;
        int? cacheMisses;
        int? cacheCreations;
        String? toolPlanFinishReason;

        await for (final line in response.data!.stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (!line.startsWith('data:')) continue;
          final data = line.substring(5).trim();
          if (data.isEmpty) continue;
          if (data == '[DONE]') break;
          Map<String, dynamic> decoded;
          try {
            decoded = Map<String, dynamic>.from(jsonDecode(data) as Map);
          } catch (_) {
            continue;
          }
          // Once a streaming response has begun, retrying the same prompt on
          // another candidate URL can duplicate partial text or tool arguments.
          receivedToolPlanStreamData = true;
          onProgress?.call(const ChatStreamEvent(toolPlanActivity: true));
          final choices = decoded['choices'];
          final choice = choices is List && choices.isNotEmpty
              ? choices.first as Map?
              : null;
          final reason = choice?['finish_reason']?.toString();
          if (reason != null && reason != 'null' && reason.isNotEmpty) toolPlanFinishReason = reason;
          final delta = choice?['delta'] as Map? ?? choice?['message'] as Map?;
          final rawContent = delta?['content'];
          final textDelta = rawContent is String
              ? rawContent
              : rawContent is List
                  ? rawContent.map((part) => part is Map ? part['text'] ?? '' : '').join()
                  : '';
          final reasoningDelta = (delta?['reasoning_content'] ?? delta?['reasoning'] ?? delta?['analysis'] ?? delta?['thinking'] ?? '').toString();
          if (textDelta.isNotEmpty) contentBuffer.write(textDelta);
          if (reasoningDelta.isNotEmpty) reasoningBuffer.write(reasoningDelta);
          final visibleTextDelta = dsmlFilter.add(textDelta);

          final rawToolDeltas = delta?['tool_calls'];
          if (rawToolDeltas is List) {
            for (final rawTool in rawToolDeltas.whereType<Map>()) {
              final index = (rawTool['index'] as num?)?.toInt() ?? toolCalls.length;
              final current = toolCalls.putIfAbsent(index, () => {
                'id': '',
                'type': 'function',
                'function': {'name': '', 'arguments': ''},
              });
              final id = rawTool['id'];
              if (id is String && id.isNotEmpty) current['id'] = id;
              final functionDelta = rawTool['function'];
              if (functionDelta is Map) {
                final function = current['function'] as Map<String, dynamic>;
                final name = functionDelta['name'];
                final arguments = functionDelta['arguments'];
                if (name is String) function['name'] = '${function['name']}$name';
                if (arguments is String) function['arguments'] = '${function['arguments']}$arguments';
              }
            }
          }

          final usage = _usageContainer(decoded);
          inputTokens = _inputTokenCount(usage) ?? inputTokens;
          outputTokens = _outputTokenCount(usage) ?? outputTokens;
          cacheHits = _cacheHitTokens(usage) ?? cacheHits;
          cacheMisses = _cacheMissTokens(usage) ?? cacheMisses;
          cacheCreations = _cacheCreationTokens(usage) ?? cacheCreations;

          if (visibleTextDelta.isNotEmpty || reasoningDelta.isNotEmpty) {
            onProgress?.call(ChatStreamEvent(
              textDelta: visibleTextDelta,
              reasoningDelta: reasoningDelta,
            ));
          }
        }

        final trailingVisibleText = dsmlFilter.finish();
        if (trailingVisibleText.isNotEmpty) {
          onProgress?.call(ChatStreamEvent(textDelta: trailingVisibleText));
        }
        final dsml = _parseDsmlPayload(contentBuffer.toString());
        final calls = toolCalls.entries.toList()
          ..sort((left, right) => left.key.compareTo(right.key));
        final normalizedCalls = calls.map((entry) => entry.value).toList()
          ..addAll(dsml.toolCalls);
        if (toolPlanFinishReason == 'length' || toolPlanFinishReason == 'max_tokens') {
          normalizedCalls.clear();
        }
        return ChatToolPlan(
          content: dsml.content,
          reasoning: reasoningBuffer.toString(),
          toolCalls: normalizedCalls,
          inputTokens: inputTokens,
          outputTokens: outputTokens,
          cacheHitTokens: cacheHits,
          cacheMissTokens: cacheMisses,
          cacheCreationTokens: cacheCreations,
          finishReason: toolPlanFinishReason,
        );
      } on DioException catch (error) {
        // A stopped tool-plan request must not silently fall through to a
        // second endpoint and continue network work in the background.
        if (CancelToken.isCancel(error) || cancelToken?.isCancelled == true ||
            receivedToolPlanStreamData) {
          rethrow;
        }
        lastError = error;
      }
    }
    throw Exception('工具调用请求失败：$lastError');
  }

  Stream<ChatStreamEvent> streamReply({
    required ChatApiConfig config,
    required List<Map<String, dynamic>> messages,
    CancelToken? cancelToken,
  }) async* {
    if (!hasAuthentication(config)) {
      throw Exception('请填写 API Key，或在自定义请求头中配置认证信息');
    }
    if (config.baseUrl.trim().isEmpty) {
      throw Exception('请先填写接口地址');
    }
    if (config.model.trim().isEmpty) {
      throw Exception('请先填写模型名称');
    }

    final headers = await _headers(config);
    final candidates = _completionCandidates(config.baseUrl);
    if (candidates.isEmpty) throw Exception('接口地址无效');
    Object? lastError;

    for (final url in candidates) {
      Response<ResponseBody> response;
      try {
        response = await _dio.post<ResponseBody>(
          url,
          data: {
            'model': config.model.trim(),
            'messages': messages,
            'stream': true,
            if (config.provider == 'deepseek' || config.provider == 'openai' || config.provider == 'opencode')
              'stream_options': {'include_usage': true},
          },
          options: Options(
            responseType: ResponseType.stream,
            headers: headers,
            validateStatus: (status) => status != null && status < 500,
            receiveTimeout: const Duration(minutes: 3),
          ),
          cancelToken: cancelToken,
        );
      } on DioException catch (error) {
        // Cancellation is an intentional user action. Never retry another
        // completion URL after the caller has stopped this generation.
        if (CancelToken.isCancel(error) || cancelToken?.isCancelled == true) {
          rethrow;
        }
        lastError = error;
        continue;
      }

      final status = response.statusCode ?? 0;
      if (status == 404 || status == 405) {
        lastError = Exception('接口路径不存在：$url');
        continue;
      }
      if (status < 200 || status >= 300) {
        final detail = response.data == null ? '' : await utf8.decoder.bind(response.data!.stream).join();
        throw Exception('HTTP $status${detail.isEmpty ? '' : '：${detail.substring(0, detail.length < 240 ? detail.length : 240)}'}');
      }

      final contentType = response.headers.value('content-type') ?? '';
      if (contentType.contains('application/json')) {
        final raw = await utf8.decoder.bind(response.data!.stream).join();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final choices = decoded['choices'];
        final choice = choices is List && choices.isNotEmpty ? choices.first as Map? : null;
        final message = choice?['message'] as Map?;
        final content = message?['content'];
        final rawText = content is String
            ? content
            : content is List
                ? content.map((part) => part is Map ? part['text'] ?? '' : '').join()
                : '';
        final text = _parseDsmlPayload(rawText).content;
        final reasoning = message?['reasoning_content'] ?? message?['reasoning'] ?? message?['analysis'] ?? message?['thinking'] ?? '';
        final usage = _usageContainer(decoded);
        yield ChatStreamEvent(
          textDelta: text.toString(),
          reasoningDelta: reasoning.toString(),
          inputTokens: _inputTokenCount(usage),
          outputTokens: _outputTokenCount(usage),
          cacheHitTokens: _cacheHitTokens(usage),
          cacheMissTokens: _cacheMissTokens(usage),
          cacheCreationTokens: _cacheCreationTokens(usage),
        );
        yield ChatStreamEvent(finished: true, finishReason: choice?['finish_reason']?.toString());
        return;
      }

      final dsmlFilter = _DsmlStreamFilter();
      String? streamFinishReason;
      await for (final line in response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trim();
        if (data.isEmpty) continue;
        if (data == '[DONE]') {
          final trailing = dsmlFilter.finish();
          if (trailing.isNotEmpty) yield ChatStreamEvent(textDelta: trailing);
          yield ChatStreamEvent(finished: true, finishReason: streamFinishReason);
          return;
        }
        try {
          final decoded = jsonDecode(data) as Map<String, dynamic>;
          final choices = decoded['choices'];
          final choice = choices is List && choices.isNotEmpty ? choices.first as Map? : null;
          final reason = choice?['finish_reason']?.toString();
          if (reason != null && reason != 'null' && reason.isNotEmpty) streamFinishReason = reason;
          final delta = choice?['delta'] as Map? ?? choice?['message'] as Map?;
          final content = delta?['content'];
          final rawText = content is String
              ? content
              : content is List
                  ? content.map((part) => part is Map ? part['text'] ?? '' : '').join()
                  : '';
          final text = dsmlFilter.add(rawText);
          final reasoning = delta?['reasoning_content'] ?? delta?['reasoning'] ?? delta?['analysis'] ?? delta?['thinking'] ?? '';
          final usage = _usageContainer(decoded);
          if (text.isNotEmpty || reasoning.toString().isNotEmpty) {
            yield ChatStreamEvent(
            textDelta: text,
            reasoningDelta: reasoning.toString(),
            inputTokens: _inputTokenCount(usage),
            outputTokens: _outputTokenCount(usage),
            cacheHitTokens: _cacheHitTokens(usage),
            cacheMissTokens: _cacheMissTokens(usage),
            cacheCreationTokens: _cacheCreationTokens(usage),
            );
          }
        } on FormatException {
          continue;
        }
      }
      final trailingVisibleText = dsmlFilter.finish();
      if (trailingVisibleText.isNotEmpty) {
        yield ChatStreamEvent(textDelta: trailingVisibleText);
      }
      yield ChatStreamEvent(finished: true, finishReason: streamFinishReason);
      return;
    }

    throw Exception('连接失败：$lastError');
  }
}
