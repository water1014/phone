import 'package:dio/dio.dart';
import '../../app/app_settings.dart';

/// 音乐后端：https://api-enhance-eight.vercel.app
/// 一个已部署的网易云音乐 API（NeteaseCloudMusicApi 风格），
/// 通过 cookie 参数传递登录态，不再依赖 EAPI 加密直连。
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
  MusicApiClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://api-enhance-eight.vercel.app',
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 25),
            ));
  final Dio _dio;

  static final Map<String, Map<String, dynamic>> _songUrlCache = {};
  static final Map<String, Map<String, dynamic>> _lyricCache = {};


  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, dynamic> query,
  ) async {
    final base = AppSettingsStore.value.value.musicApiBase.trim();
    final root = base.isEmpty ? kDefaultMusicApiBase : base;
    final response = await _dio.get<dynamic>(
      '$root$path',
      queryParameters: query.isEmpty ? null : query,
      options: Options(
        responseType: ResponseType.json,
        headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'},
      ),
    );
    final raw = response.data;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw Exception('音乐接口返回了无法识别的数据');
  }

  Future<List<MusicSong>> search(String base, String keyword, {String cookie = ''}) async {
    final query = <String, dynamic>{
      'keywords': keyword,
      'limit': 30,
      'offset': 0,
      'type': 1,
    };
    if (cookie.trim().isNotEmpty) query['cookie'] = cookie.trim();
    final r = await _get('/search', query);
    final result = r['result'];
    final rows = result is Map ? result['songs'] : null;
    if (rows is! List) {
      final code = r['code'];
      final message = r['message'] ?? r['msg'] ?? r['error'];
      if (message != null || (code != null && code.toString() != '200')) {
        throw Exception('网易云搜索失败：${message ?? '接口状态码 $code'}');
      }
      throw Exception('网易云搜索响应格式异常：没有找到 songs 列表');
    }
    return rows
        .whereType<Map>()
        .map((e) => MusicSong.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.id > 0)
        .toList();
  }

  Future<String> songUrl(String base, int id, {String cookie = '', String quality = 'exhigh'}) async {
    final loggedIn = cookie.trim().isNotEmpty;
    final session = cookie.trim().hashCode;
    final key = 'netease-vercel|$id|$quality|$session';
    final cached = _songUrlCache[key];
    if (cached != null && DateTime.now().difference(cached['time'] as DateTime) < const Duration(minutes: 2)) {
      return cached['url'] as String;
    }

    final levels = loggedIn
        ? <String>[quality, 'higher', 'standard']
        : <String>['standard', 'exhigh'];
    Object? lastError;
    for (final level in levels) {
      try {
        final query = <String, dynamic>{
          'id': id,
          'level': level,
        };
        if (cookie.trim().isNotEmpty) query['cookie'] = cookie.trim();
        final r = await _get('/song/url/v1', query);
        final data = r['data'];
        if (data is List && data.isNotEmpty && data.first is Map) {
          final row = data.first as Map;
          final url = (row['url'] ?? '').toString().trim();
          final parsed = Uri.tryParse(url);
          if (parsed != null && (parsed.scheme == 'https' || parsed.scheme == 'http') && parsed.host.isNotEmpty) {
            final normalized = url.replaceFirst(RegExp(r'^http:'), 'https:');
            _songUrlCache[key] = {'url': normalized, 'time': DateTime.now()};
            return normalized;
          }
          lastError = Exception('网易云没有返回可播放地址');
        } else {
          lastError = Exception('网易云没有返回歌曲地址');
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
    throw Exception('获取音源失败：${lastError == null ? '没有可用音源' : prettyError(lastError)}。可能是版权或会员限制。');
  }

  Future<Map<String, dynamic>> lyric(String base, int id, {String cookie = ''}) async {
    final key = 'netease-vercel|$id|${cookie.trim().hashCode}';
    final cached = _lyricCache[key];
    if (cached != null && DateTime.now().difference(cached['time'] as DateTime) < const Duration(hours: 12)) {
      return Map<String, dynamic>.from(cached['value'] as Map);
    }
    final query = <String, dynamic>{'id': id};
    if (cookie.trim().isNotEmpty) query['cookie'] = cookie.trim();
    final value = await _get('/lyric', query);
    _lyricCache[key] = {'value': value, 'time': DateTime.now()};
    return value;
  }

  Future<Map<String, dynamic>> qrKey(String base) => _get('/login/qr/key', {});

  Future<Map<String, dynamic>> qrCheck(
    String base,
    String key, {
    String cookie = '',
  }) => _get('/login/qr/check', {'key': key});

  Future<Map<String, dynamic>> loginStatus(String base, String cookie) =>
      _get('/login/status', {'cookie': cookie.trim()});

  Future<List<MusicPlaylist>> playlists(String base, String cookie, int uid) async {
    final r = await _get('/user/playlist', {
      'uid': uid,
      'cookie': cookie.trim(),
      'limit': 60,
      'offset': 0,
    });
    final rows = r['playlist'];
    if (rows is! List) return [];
    return rows
        .whereType<Map>()
        .map((e) => MusicPlaylist.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<MusicSong>> playlistSongs(String base, String cookie, int id) async {
    final r = await _get('/playlist/detail', {
      'id': id,
      'cookie': cookie.trim(),
      'n': 100,
      's': 8,
    });
    final playlist = r['playlist'];
    final rows = playlist is Map ? playlist['tracks'] : r['songs'] ?? r['tracks'];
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
  static Future<String> testConnection(String base) async {
    final root = base.trim().isEmpty ? kDefaultMusicApiBase : base.trim();
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 14),
    ));
    try {
      final r = await dio.get<dynamic>(
        '$root/search',
        queryParameters: {'keywords': '周杰伦', 'limit': 1, 'type': 1},
        options: Options(
          responseType: ResponseType.json,
          headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'},
        ),
      );
      final data = r.data;
      final ok = data is Map && data['result'] != null;
      return ok ? '连接成功，可以正常搜索歌曲' : '已连接，但返回格式不像是 NeteaseCloudMusicApi，请检查地址';
    } on DioException catch (e) {
      return '连接失败：${prettyError(e)}';
    } catch (e) {
      return '连接失败：$e';
    }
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
        return '无法连接音乐服务，请检查网络';
      }
      return error.message ?? '音乐服务请求失败';
    }
    return error.toString().replaceFirst(RegExp(r'^Exception: ?'), '');
  }

  static String? lyricText(Map<String, dynamic> r) => (r['lrc'] is Map ? r['lrc']['lyric'] : null)?.toString();
}
