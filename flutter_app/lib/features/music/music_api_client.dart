import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:encrypt/encrypt.dart' as encryption;

class MusicSong {
  const MusicSong({required this.id, required this.name, required this.artist, required this.album, required this.cover, required this.durationMs, this.fee = 0});
  final int id;
  final String name;
  final String artist;
  final String album;
  final String cover;
  final int durationMs;
  final int fee;

  factory MusicSong.fromJson(Map<String, dynamic> j) {
    final ar = j['ar'] ?? j['artists'] ?? [];
    final artist = ar is List ? ar.map((e) => e is Map ? e['name'] ?? '' : e).join(' / ') : '';
    final al = j['al'] ?? j['album'] ?? {};
    final cover = al is Map ? (al['picUrl'] ?? '').toString() : '';
    final duration = j['dt'] ?? j['duration'] ?? 0;
    return MusicSong(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: (j['name'] ?? '未知歌曲').toString(),
      artist: artist.isEmpty ? '未知歌手' : artist,
      album: al is Map ? (al['name'] ?? '').toString() : '',
      cover: cover.replaceFirst(RegExp(r'^http:'), 'https:'),
      durationMs: (duration as num?)?.toInt() ?? 0,
      fee: (j['fee'] as num?)?.toInt() ?? 0,
    );
  }
}

class MusicPlaylist {
  const MusicPlaylist({required this.id, required this.name, required this.cover, required this.count});
  final int id;
  final String name;
  final String cover;
  final int count;
  factory MusicPlaylist.fromJson(Map<String, dynamic> j) => MusicPlaylist(
    id: (j['id'] as num?)?.toInt() ?? 0,
    name: (j['name'] ?? '未命名歌单').toString(),
    cover: (j['coverImgUrl'] ?? '').toString().replaceFirst(RegExp(r'^http:'), 'https:'),
    count: (j['trackCount'] as num?)?.toInt() ?? 0,
  );
}

class MusicApiClient {
  static final Map<String, Map<String, dynamic>> _songUrlCache = {};
  static final Map<String, Map<String, dynamic>> _lyricCache = {};

  MusicApiClient({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25),
  ));
  final Dio _dio;
  Future<List<MusicSong>> search(String base, String keyword, {String cookie = ''}) async {
    final r = await _eapiPost(
      path: '/api/cloudsearch/pc',
      endpoint: 'https://interface.music.163.com/eapi/cloudsearch/pc',
      payload: {
        's': keyword,
        'type': 1,
        'limit': 30,
        'offset': 0,
        'total': true,
      },
      cookie: cookie,
    );
    final result = r['result'] ?? r['data'] ?? r;
    final rows = result is Map
        ? (result['songs'] ?? (result['result'] is Map ? result['result']['songs'] : null))
        : (r['songs'] is List ? r['songs'] : null);
    if (rows is! List) {
      final code = r['code'] ?? r['status'];
      final message = r['message'] ?? r['msg'] ?? r['error'];
      if (message != null || (code != null && code.toString() != '200')) {
        throw Exception('网易云搜索失败：${message ?? '接口状态码 $code'}');
      }
      throw Exception('网易云搜索响应格式异常：没有找到 songs 列表，返回字段为 ${r.keys.join(', ')}');
    }
    return rows
        .whereType<Map>()
        .map((e) => MusicSong.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.id > 0)
        .toList();
  }

  static const _eapiKey = 'e82ckenh8dichen8';
  static const _songUrlEndpoint =
      'https://interface.music.163.com/eapi/song/enhance/player/url/v1';
  static const _songUrlPath = '/api/song/enhance/player/url/v1';

  String _encryptEapi(String path, Map<String, dynamic> payload) {
    final json = jsonEncode(payload);
    final digest = md5.convert(utf8.encode('nobody${path}use${json}md5forencrypt')).toString();
    // EAPI signs the compact JSON first, then appends the MD5 digest.
    // The order is: path + separator + JSON + separator + digest.
    final plain = '$path-36cd479b6b5-$json-36cd479b6b5-$digest';
    final encrypter = encryption.Encrypter(encryption.AES(
      encryption.Key.fromUtf8(_eapiKey),
      mode: encryption.AESMode.ecb,
      padding: 'PKCS7',
    ));
    return encrypter.encrypt(plain).base16.toUpperCase();
  }

  Future<Map<String, dynamic>> _eapiPost({
    required String path,
    required String endpoint,
    required Map<String, dynamic> payload,
    String cookie = '',
  }) async {
    final requestPayload = Map<String, dynamic>.from(payload);
    requestPayload.putIfAbsent('header', () => jsonEncode({
      'os': 'android',
      'appver': '8.10.05',
      'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
      'clientSign': '',
    }));
    final params = _encryptEapi(path, requestPayload);
    final headers = <String, dynamic>{
      'User-Agent': 'NeteaseMusic/8.10.05 (Linux; Android 14)',
      'Referer': 'https://music.163.com/',
      'Cookie': 'os=android; appver=8.10.05${cookie.trim().isEmpty ? '' : '; ${cookie.trim()}'}',
      'Content-Type': 'application/x-www-form-urlencoded',
    };
    final response = await _dio.post<dynamic>(
      endpoint,
      data: {'params': params},
      options: Options(
        headers: headers,
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.json,
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    dynamic raw = response.data;
    if (raw is String) {
      final body = raw.trim();
      try {
        raw = jsonDecode(body);
      } catch (_) {
        final preview = body.length > 180 ? body.substring(0, 180) : body;
        throw Exception('网易云接口返回的不是 JSON（HTTP ${response.statusCode ?? '未知'}）：$preview');
      }
    }
    if ((response.statusCode ?? 0) < 200 || (response.statusCode ?? 0) >= 300) {
      final message = raw is Map ? raw['message'] ?? raw['msg'] : null;
      throw Exception(message ?? '网易云接口 HTTP ${response.statusCode}');
    }
    if (raw is Map<String, dynamic>) {
      final cookies = response.headers.map['set-cookie'];
      if (cookies != null && cookies.isNotEmpty) {
        raw['cookie'] = cookies.map((value) => value.split(';').first).where((value) => value.contains('=')).join('; ');
      }
      return raw;
    }
    if (raw is Map) {
      final result = Map<String, dynamic>.from(raw);
      final cookies = response.headers.map['set-cookie'];
      if (cookies != null && cookies.isNotEmpty) {
        result['cookie'] = cookies.map((value) => value.split(';').first).where((value) => value.contains('=')).join('; ');
      }
      return result;
    }
    throw Exception('网易云接口返回了无法识别的数据');
  }

  Future<String> songUrl(String base, int id, {String cookie = '', String quality = 'exhigh'}) async {
    // Direct NetEase request: no user-hosted server and no third-party proxy.
    final loggedIn = cookie.trim().isNotEmpty;
    final session = cookie.trim().hashCode;
    final key = 'netease-direct|$id|$quality|$session';
    final cached = _songUrlCache[key];
    if (cached != null && DateTime.now().difference(cached['time'] as DateTime) < const Duration(minutes: 2)) {
      return cached['url'] as String;
    }

    // 未登录时高音质几乎拿不到，直接从标准音质往下试；登录后再从高往低试。
    final levels = loggedIn
        ? <String>{quality, 'higher', 'standard'}.toList()
        : <String>{'standard', quality}.toList();
    Object? lastError;
    for (final level in levels) {
      try {
        final params = _encryptEapi(_songUrlPath, {
          // NetEase EAPI encodes ids as a JSON string inside its signed payload.
          'ids': jsonEncode([id]),
          'level': level,
          // aac 是移动端默认编码，未登录也能拿到；flac 未登录基本返回空。
          'encodeType': 'aac',
          'immerseType': 'c51',
          'header': jsonEncode({
            'os': 'android',
            'appver': '8.10.05',
            'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
            'clientSign': '',
          }),
        });
        final headers = <String, dynamic>{
          'User-Agent': 'NeteaseMusic/8.10.05 (Linux; Android 14)',
          'Referer': 'https://music.163.com/',
          'Cookie': 'os=android; appver=8.10.05${cookie.trim().isEmpty ? '' : '; ${cookie.trim()}'}',
          'Content-Type': 'application/x-www-form-urlencoded',
        };
        final response = await _dio.post<dynamic>(
          _songUrlEndpoint,
          data: {'params': params},
          options: Options(
            headers: headers,
            contentType: Headers.formUrlEncodedContentType,
            responseType: ResponseType.json,
            validateStatus: (status) => status != null && status < 500,
          ),
        );
        final raw = response.data;
        if ((response.statusCode ?? 0) < 200 || (response.statusCode ?? 0) >= 300) {
          throw Exception('网易云直连接口 HTTP ${response.statusCode}');
        }
        final data = raw is Map ? raw['data'] : null;
        if (data is List && data.isNotEmpty && data.first is Map) {
          final row = data.first as Map;
          final url = (row['url'] ?? '').toString().trim();
          final parsed = Uri.tryParse(url);
          if (parsed != null && (parsed.scheme == 'https' || parsed.scheme == 'http') && parsed.host.isNotEmpty) {
            final normalized = url.replaceFirst(RegExp(r'^http:'), 'https:');
            _songUrlCache[key] = {'url': normalized, 'time': DateTime.now()};
            return normalized;
          }
          lastError = Exception((row['message'] ?? row['msg'] ?? '网易云没有返回可播放地址').toString());
          final code = raw is Map ? raw['code'] : null;
          if (code != null && code != 200) lastError = Exception('网易云返回状态码 $code');
        } else {
          lastError = Exception('网易云直连接口没有返回歌曲地址');
        }
      } catch (error) {
        lastError = error;
        if (error is DioException &&
            error.type != DioExceptionType.connectionTimeout &&
            error.type != DioExceptionType.receiveTimeout &&
            error.type != DioExceptionType.sendTimeout &&
            error.type != DioExceptionType.connectionError) {
          rethrow;
        }
      }
    }
    throw Exception('网易云直连获取音源失败：${lastError == null ? '没有可用音源' : prettyError(lastError)}。可能是版权、会员权限或接口风控限制。');
  }

  Future<Map<String, dynamic>> lyric(String base, int id, {String cookie = ''}) async {
    final key = 'netease-direct|$id|${cookie.trim().hashCode}';
    final cached = _lyricCache[key];
    if (cached != null && DateTime.now().difference(cached['time'] as DateTime) < const Duration(hours: 12)) {
      return Map<String, dynamic>.from(cached['value'] as Map);
    }
    final value = await _eapiPost(
      path: '/api/song/lyric/v1',
      endpoint: 'https://interface3.music.163.com/eapi/song/lyric/v1',
      payload: {
        'id': id,
        'cp': false,
        'tv': '0',
        'lv': '0',
        'rv': '0',
        'kv': '0',
        'yv': '0',
        'ytv': '0',
        'yrv': '0',
      },
      cookie: cookie,
    );
    _lyricCache[key] = {'value': value, 'time': DateTime.now()};
    return value;
  }

  Future<Map<String, dynamic>> qrKey(String base) => _eapiPost(
    path: '/api/login/qrcode/unikey',
    endpoint: 'https://interface.music.163.com/eapi/login/qrcode/unikey',
    payload: {'type': 3},
  );

  Future<Map<String, dynamic>> qrCheck(
    String base,
    String key, {
    String cookie = '',
  }) => _eapiPost(
    path: '/api/login/qrcode/client/login',
    endpoint: 'https://interface.music.163.com/eapi/login/qrcode/client/login',
    payload: {'key': key, 'type': 3},
    cookie: cookie,
  );
  Future<Map<String, dynamic>> loginStatus(String base, String cookie) => _eapiPost(
    path: '/api/v1/user/info',
    endpoint: 'https://music.163.com/eapi/v1/user/info',
    payload: const {},
    cookie: cookie,
  );

  Future<List<MusicPlaylist>> playlists(String base, String cookie, int uid) async {
    final r = await _eapiPost(
      path: '/api/user/playlist',
      endpoint: 'https://music.163.com/eapi/user/playlist',
      payload: {
        'uid': uid,
        'limit': 60,
        'offset': 0,
        'includeVideo': true,
      },
      cookie: cookie,
    );
    final rows = r['playlist'] ?? (r['data'] is Map ? r['data']['playlist'] : null);
    if (rows is! List) return [];
    return rows
        .whereType<Map>()
        .map((e) => MusicPlaylist.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<MusicSong>> playlistSongs(String base, String cookie, int id) async {
    final r = await _eapiPost(
      path: '/api/v6/playlist/detail',
      endpoint: 'https://interface.music.163.com/eapi/v6/playlist/detail',
      payload: {
        'id': id,
        'n': 100,
        's': 8,
      },
      cookie: cookie,
    );
    final playlist = r['playlist'] ?? (r['data'] is Map ? r['data']['playlist'] : null);
    final rows = playlist is Map ? playlist['tracks'] : (r['songs'] ?? r['tracks']);
    if (rows is! List) return [];
    return rows
        .whereType<Map>()
        .map((e) => MusicSong.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.id > 0)
        .toList();
  }

  static String? extractMusicCookie(String raw) {
    final match = RegExp(r'(?:^|;\s*)MUSIC_U=([^;]+)', caseSensitive: false).firstMatch(raw.trim());
    if (match != null) return 'MUSIC_U=${match.group(1)}';
    final value = raw.trim();
    if (value.isNotEmpty && !value.contains('=') && value.length > 20) return 'MUSIC_U=$value';
    return null;
  }

  static String? qrKeyValue(Map<String, dynamic> r) {
    final d = r['data'];
    return (d is Map ? d['unikey'] : r['unikey'])?.toString();
  }
  static int? qrCode(Map<String, dynamic> r) => (r['code'] as num?)?.toInt();
  static int? userId(Map<String, dynamic> r) {
    final d = r['data'];
    final account = d is Map ? d['account'] : r['account'];
    final profile = d is Map ? d['profile'] : r['profile'];
    final userPoint = d is Map ? d['userPoint'] : r['userPoint'];
    final id = account is Map
        ? account['id']
        : (profile is Map
            ? profile['userId']
            : (userPoint is Map ? userPoint['userId'] : null));
    return (id as num?)?.toInt();
  }
  static String prettyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final message = data['message'] ?? data['msg'] ?? data['error'];
        if (message != null && message.toString().trim().isNotEmpty) {
          return message.toString();
        }
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return '音乐服务连接超时，请稍后重试';
      }
      if (error.type == DioExceptionType.connectionError) {
        return '无法连接音乐服务，请检查网络或代理地址';
      }
      return error.message ?? '音乐服务请求失败';
    }
    return error.toString().replaceFirst(RegExp(r'^Exception: ?'), '');
  }

  static String? lyricText(Map<String, dynamic> r) => (r['lrc'] is Map ? r['lrc']['lyric'] : null)?.toString();
}
