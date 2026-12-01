import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'music_api_client.dart';
import '../../app/audio_background_bootstrap.dart';

const _ink = Color(0xFF202020);
const _muted = Color(0xFF888888);
const _line = Color(0xFFE7E7E7);
const _paper = Color(0xFFFAFAFA);

class MusicPage extends StatefulWidget {
  const MusicPage({super.key});

  static Future<String> searchSongsForTool(String query, {int limit = 8}) =>
      _MusicPageState.searchSongsForTool(query, limit: limit);
  static Future<String> playSongForTool(String query, {int index = 1}) =>
      _MusicPageState.playSongForTool(query, index: index);
  static Future<String> readQueueForTool() => _MusicPageState.readQueueForTool();
  static Future<String> pauseForTool() => _MusicPageState.pauseForTool();
  static Future<String> resumeForTool() => _MusicPageState.resumeForTool();
  static Future<String> nextForTool() => _MusicPageState.nextForTool();
  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  static const _secure = FlutterSecureStorage();
  static final AudioPlayer _audio = AudioPlayer();
  static final MusicApiClient _backgroundApi = MusicApiClient();
  static StreamSubscription<PlayerState>? _globalPlayerSubscription;
  static _MusicPageState? _activePage;
  static List<MusicSong> _backgroundQueue = [];
  static int _backgroundCurrentId = 0;
  static String _backgroundCookie = '';
  static bool _backgroundAdvancing = false;
  static const _queueKey = 'phone.music.queue.v1';
  static const _currentKey = 'phone.music.currentId.v1';
  static const _cookieKey = 'phone.music.netease.cookie';
  static const _playbackErrorKey = 'phone.music.playbackError.v1';
  static String _backgroundPlaybackError = '';
  final _api = MusicApiClient();
  final _searchController = TextEditingController();

  String _cookie = '';
  String _accountName = '';
  String _message = '';
  bool _busy = false;
  bool _loggedIn = false;
  bool _audioReady = false;
  bool _audioInitializing = true;
  bool _audioAttemptInProgress = false;
  int _tab = 0;
  List<MusicSong> _results = [];
  List<MusicSong> _queue = [];
  List<MusicPlaylist> _playlists = [];
  MusicSong? _current;
  List<Map<String, dynamic>> _lyrics = [];
  bool _togetherRoomActive = false;
  bool _togetherRoomHost = false;
  String _togetherRoomCode = '';
  final TextEditingController _joinRoomController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _activePage = this;
    // Wait for media-session setup before touching AudioPlayer. This avoids
    // racing JustAudioBackground.init when the user opens Music immediately.
    unawaited(_initializePage());
  }

  Future<void> _initializePage() async {
    if (_audioAttemptInProgress) return;
    _audioAttemptInProgress = true;
    if (mounted) {
      setState(() {
        _audioInitializing = true;
        _message = '';
      });
    }
    final ready = await AudioBackgroundBootstrap.ensureInitialized();
    if (!mounted) return;
    if (!ready) {
      setState(() {
        _audioReady = false;
        _audioInitializing = false;
        _audioAttemptInProgress = false;
        _message = AudioBackgroundBootstrap.lastError ?? '后台播放服务暂时无法启动，请稍后重新连接';
      });
      return;
    }
    // Keep one listener for the lifetime of the process, not the music page.
    // The Android media service can therefore advance the queue after the
    // user navigates away from this screen.
    _globalPlayerSubscription ??= _audio.playerStateStream.listen((state) {
      if (state.processingState != ProcessingState.completed) return;
      final page = _activePage;
      if (page != null && page.mounted) {
        unawaited(page._next());
      } else {
        unawaited(_advanceBackgroundQueue());
      }
    });
    setState(() {
      _audioReady = true;
      _audioInitializing = false;
      _audioAttemptInProgress = false;
    });
    try {
      await _restore();
    } catch (error) {
      // A local preferences/keychain read failure must not escape the
      // unawaited page initializer and trigger Flutter's red error screen.
      if (mounted) {
        setState(() {
          _message = '音乐数据暂时无法读取：${MusicApiClient.prettyError(error)}';
        });
      }
      debugPrint('Music page restore failed: $error');
    }
  }

  @override
  void dispose() {
    if (identical(_activePage, this)) _activePage = null;
    _searchController.dispose();
    _joinRoomController.dispose();
    super.dispose();
  }

  static Future<void> _recordBackgroundError(Object error) async {
    final message = MusicApiClient.prettyError(error);
    _backgroundPlaybackError = message;
    debugPrint('Music background playback failed: $error');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_playbackErrorKey, message);
    } catch (storageError) {
      debugPrint('Could not persist music playback error: $storageError');
    }
    final page = _activePage;
    if (page != null && page.mounted) {
      page.setState(() => page._message = message);
    }
  }

  static Future<void> _clearBackgroundError() async {
    _backgroundPlaybackError = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_playbackErrorKey);
    } catch (error) {
      debugPrint('Could not clear music playback error: $error');
    }
  }

  static Future<void> _advanceBackgroundQueue() async {
    if (_backgroundAdvancing || _backgroundQueue.isEmpty) return;
    _backgroundAdvancing = true;
    try {
      final currentIndex = _backgroundQueue.indexWhere((song) => song.id == _backgroundCurrentId);
      final nextIndex = currentIndex < 0 ? 0 : (currentIndex + 1) % _backgroundQueue.length;
      final song = _backgroundQueue[nextIndex];
      final url = await _backgroundApi.songUrl(
        '',
        song.id,
        cookie: _backgroundCookie,
      );
      _backgroundCurrentId = song.id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_currentKey, song.id);
      await _audio.setAudioSource(
        AudioSource.uri(
          Uri.parse(url),
          tag: MediaItem(
            id: song.id.toString(),
            title: song.name,
            artist: song.artist,
            artUri: song.cover.isEmpty ? null : Uri.tryParse(song.cover),
          ),
        ),
      );
      await _clearBackgroundError();
      // Do not await play(): its future remains pending until playback
      // ends, which would keep the queue-advance guard locked for the whole song.
      unawaited(_audio.play().catchError((Object error) {
        unawaited(_recordBackgroundError(error));
      }));
    } catch (error) {
      // Keep the media session alive, but retain the reason for the next visit.
      await _recordBackgroundError(error);
    } finally {
      _backgroundAdvancing = false;
    }
  }

  static List<Map<String, dynamic>> _encodeQueue(List<MusicSong> songs) =>
      songs.map((song) => <String, dynamic>{
        'id': song.id,
        'name': song.name,
        'artist': song.artist,
        'album': song.album,
        'cover': song.cover,
        'durationMs': song.durationMs,
        'fee': song.fee,
      }).toList();

  static List<MusicSong> _decodeQueue(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.whereType<Map>().map((item) => MusicSong(
        id: (item['id'] as num?)?.toInt() ?? 0,
        name: (item['name'] ?? '未知歌曲').toString(),
        artist: (item['artist'] ?? '未知歌手').toString(),
        album: (item['album'] ?? '').toString(),
        cover: (item['cover'] ?? '').toString(),
        durationMs: (item['durationMs'] as num?)?.toInt() ?? 0,
        fee: (item['fee'] as num?)?.toInt() ?? 0,
      )).where((song) => song.id > 0).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final cookie = await _secure.read(key: _cookieKey) ?? '';
    final restoredQueue = _decodeQueue(prefs.getString(_queueKey));
    final restoredCurrentId = prefs.getInt(_currentKey) ?? 0;
    final playbackError = prefs.getString(_playbackErrorKey) ?? _backgroundPlaybackError;
    if (!mounted) return;
    _backgroundCookie = cookie;
    if (restoredQueue.isNotEmpty) _backgroundQueue = restoredQueue;
    if (restoredCurrentId > 0) _backgroundCurrentId = restoredCurrentId;
    setState(() {
      _cookie = cookie;
      if (playbackError.isNotEmpty) _message = playbackError;
      if (_queue.isEmpty) _queue = _backgroundQueue;
      if (_current == null) {
        for (final song in _queue) {
          if (song.id == _backgroundCurrentId) {
            _current = song;
            break;
          }
        }
      }
    });
    if (cookie.isNotEmpty) await _loadAccount(showError: false);
  }

  Future<void> _loadAccount({bool showError = true}) async {
    if (_cookie.isEmpty) return;
    try {
      final status = await _api.loginStatus('', _cookie);
      final uid = MusicApiClient.userId(status);
      final data = status['data'];
      final profile = data is Map ? data['profile'] : null;
      final nickname = profile is Map ? (profile['nickname'] ?? '').toString() : '';
      if (uid == null) throw Exception('登录状态未通过验证，请重新扫码');
      final playlists = await _api.playlists('', _cookie, uid);
      if (!mounted) return;
      setState(() {
        _loggedIn = true;
        _accountName = nickname;
        _playlists = playlists;
        _message = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loggedIn = false;
        _playlists = [];
        _message = showError ? MusicApiClient.prettyError(e) : '';
      });
    }
  }

  Future<void> _showLogin() async {
    final cookie = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _NetEaseLoginDialog(api: _api),
    );
    if (cookie == null || cookie.isEmpty || !mounted) return;
    try {
      await _secure.write(key: _cookieKey, value: cookie);
      if (!mounted) return;
      setState(() => _cookie = cookie);
      await _loadAccount();
      if (mounted) _toast('网易云已登录');
    } catch (error) {
      if (mounted) _toast('保存网易云登录状态失败：${MusicApiClient.prettyError(error)}');
    }
  }

  Future<void> _search() async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return;
    setState(() {
      _busy = true;
      _message = '';
      _tab = 0;
    });
    try {
      final songs = await _api.search('', keyword, cookie: _cookie);
      if (!mounted) return;
      setState(() {
        _results = songs;
        _message = songs.isEmpty ? '没有找到相关歌曲' : '';
      });
    } catch (e) {
      if (mounted) setState(() => _message = MusicApiClient.prettyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static int _playRequestGeneration = 0;
  VoidCallback? _playerRefresh;

  static Future<String> searchSongsForTool(String query, {int limit = 8}) async {
    final keyword = query.trim();
    if (keyword.isEmpty) throw Exception('请先提供歌曲名或歌手');
    final cookie = _backgroundCookie.isNotEmpty
        ? _backgroundCookie
        : await _secure.read(key: _cookieKey) ?? '';
    _backgroundCookie = cookie;
    final songs = await _backgroundApi.search('', keyword, cookie: cookie);
    final rows = songs.take(limit.clamp(1, 10).toInt()).map((song) => {
      'id': song.id,
      'name': song.name,
      'artist': song.artist,
      'album': song.album,
      'durationMs': song.durationMs,
      'cover': song.cover,
    }).toList();
    return jsonEncode(rows);
  }


  static Future<void> _ensureAudioReady() async {
    final ready = await AudioBackgroundBootstrap.ensureInitialized();
    if (!ready) {
      throw StateError('后台播放服务仍在初始化，请稍后重试');
    }
  }

  static Future<String> pauseForTool() async {
    await _ensureAudioReady();
    await _audio.pause();
    return '已暂停当前歌曲。';
  }

  static Future<void> _resumePlayback() async {
    await _ensureAudioReady();
    if (_audio.audioSource == null) {
      final prefs = await SharedPreferences.getInstance();
      if (_backgroundQueue.isEmpty) {
        _backgroundQueue = _decodeQueue(prefs.getString(_queueKey));
      }
      if (_backgroundCurrentId <= 0) _backgroundCurrentId = prefs.getInt(_currentKey) ?? 0;
      if (_backgroundQueue.isEmpty) throw Exception('没有可恢复的播放队列，请重新搜索歌曲');
      var song = _backgroundQueue.where((item) => item.id == _backgroundCurrentId).firstOrNull;
      song ??= _backgroundQueue.first;
      final cookie = _backgroundCookie.isNotEmpty
          ? _backgroundCookie
          : await _secure.read(key: _cookieKey) ?? '';
      _backgroundCookie = cookie;
      final url = await _backgroundApi.songUrl('', song.id, cookie: cookie);
      await _audio.setAudioSource(AudioSource.uri(
        Uri.parse(url),
        tag: MediaItem(
          id: song.id.toString(),
          title: song.name,
          artist: song.artist,
          artUri: song.cover.isEmpty ? null : Uri.tryParse(song.cover),
        ),
      ));
      _backgroundCurrentId = song.id;
      final page = _activePage;
      if (page != null && page.mounted) {
        page.setState(() {
          page._queue = List<MusicSong>.from(_backgroundQueue);
          page._current = song;
        });
      }
      await prefs.setInt(_currentKey, song.id);
    }
    unawaited(_audio.play().catchError((Object error) {
      unawaited(_recordBackgroundError(error));
    }));
  }

  static Future<String> resumeForTool() async {
    if (_backgroundCurrentId <= 0 && _backgroundQueue.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      _backgroundQueue = _decodeQueue(prefs.getString(_queueKey));
      _backgroundCurrentId = prefs.getInt(_currentKey) ?? 0;
    }
    if (_backgroundCurrentId <= 0 && _backgroundQueue.isEmpty) return '当前没有可继续播放的歌曲。';
    await _resumePlayback();
    return '已继续播放当前歌曲。';
  }

  static Future<String> nextForTool() async {
    await _ensureAudioReady();
    if (_backgroundQueue.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      _backgroundQueue = _decodeQueue(prefs.getString(_queueKey));
      _backgroundCurrentId = prefs.getInt(_currentKey) ?? 0;
    }
    if (_backgroundQueue.length < 2) return '播放队列中没有下一首歌曲。';
    final page = _activePage;
    if (page != null && page.mounted) {
      await page._next();
    } else {
      await _advanceBackgroundQueue();
    }
    return '已切换到下一首歌曲。';
  }

  static Future<String> readQueueForTool() async {
    await _ensureAudioReady();
    final prefs = await SharedPreferences.getInstance();
    if (_backgroundQueue.isEmpty) {
      _backgroundQueue = _decodeQueue(prefs.getString(_queueKey));
      _backgroundCurrentId = prefs.getInt(_currentKey) ?? 0;
    }
    final current = _backgroundQueue.where((song) => song.id == _backgroundCurrentId);
    return jsonEncode({
      'current': current.isEmpty ? null : {
        'id': current.first.id,
        'name': current.first.name,
        'artist': current.first.artist,
      },
      'queue': _backgroundQueue.map((song) => {
        'id': song.id,
        'name': song.name,
        'artist': song.artist,
        'album': song.album,
      }).toList(),
      'isPlaying': _audio.playing,
    });
  }

  static Future<String> playSongForTool(String query, {int index = 1}) async {
    await _ensureAudioReady();
    final keyword = query.trim();
    if (keyword.isEmpty) throw Exception('请先提供歌曲名或歌手');
    final cookie = _backgroundCookie.isNotEmpty
        ? _backgroundCookie
        : await _secure.read(key: _cookieKey) ?? '';
    _backgroundCookie = cookie;
    final songs = await _backgroundApi.search('', keyword, cookie: cookie);
    if (songs.isEmpty) throw Exception('没有找到匹配的歌曲');
    final selectedIndex = (index - 1).clamp(0, songs.length - 1).toInt();
    final song = songs[selectedIndex];
    final url = await _backgroundApi.songUrl('', song.id, cookie: cookie);
    await _audio.setAudioSource(AudioSource.uri(
      Uri.parse(url),
      tag: MediaItem(
        id: song.id.toString(),
        title: song.name,
        artist: song.artist,
        artUri: song.cover.isEmpty ? null : Uri.tryParse(song.cover),
      ),
    ));
    _backgroundQueue = List<MusicSong>.unmodifiable(songs);
    _backgroundCurrentId = song.id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_queueKey, jsonEncode(_encodeQueue(_backgroundQueue)));
    await prefs.setInt(_currentKey, song.id);
    await _clearBackgroundError();
    unawaited(_audio.play().catchError((Object error) {
      unawaited(_recordBackgroundError(error));
    }));
    final page = _activePage;
    if (page != null && page.mounted) {
      page.setState(() {
        page._queue = List<MusicSong>.from(_backgroundQueue);
        page._current = song;
        page._busy = false;
        page._lyrics = [];
      });
      page._playerRefresh?.call();
      unawaited(_backgroundApi.lyric('', song.id, cookie: cookie).then((response) {
        if (!page.mounted || page._current?.id != song.id) return;
        page.setState(() => page._lyrics = page._parseLyrics(MusicApiClient.lyricText(response) ?? ''));
        page._playerRefresh?.call();
      }).catchError((_) {}));
    }
    return '已开始播放《${song.name}》，歌手：${song.artist}。';
  }

  Future<void> _play(MusicSong song, {List<MusicSong>? source}) async {
    if (!mounted) return;
    final request = ++_playRequestGeneration;
    setState(() {
      _busy = true;
      _current = song;
      _lyrics = [];
      if (source != null) _queue = source;
      if (!_queue.any((item) => item.id == song.id)) _queue = [..._queue, song];
    });
    _backgroundCookie = _cookie;
    _backgroundQueue = List<MusicSong>.unmodifiable(_queue);
    _backgroundCurrentId = song.id;
    unawaited(SharedPreferences.getInstance().then((prefs) async {
      await prefs.setString(_queueKey, jsonEncode(_encodeQueue(_backgroundQueue)));
      await prefs.setInt(_currentKey, song.id);
    }));
    _playerRefresh?.call();
    try {
      // Fetch the playable URL first. Lyrics are deliberately loaded after
      // playback starts so a slow lyric endpoint cannot hold up the music.
      final url = await _api.songUrl('', song.id, cookie: _cookie);
      if (request != _playRequestGeneration) return;
      await _audio.setAudioSource(
        AudioSource.uri(
          Uri.parse(url),
          tag: MediaItem(
            id: song.id.toString(),
            title: song.name,
            artist: song.artist,
            artUri: song.cover.isEmpty ? null : Uri.tryParse(song.cover),
          ),
        ),
      );
      if (request != _playRequestGeneration) return;
      await _clearBackgroundError();
      // Playback belongs to the app-wide player, not this page instance.
      // Continue starting audio even if the user navigated away meanwhile.
      unawaited(_audio.play().catchError((Object error) {
        unawaited(_recordBackgroundError(error));
        if (mounted && request == _playRequestGeneration) _toast(MusicApiClient.prettyError(error));
      }));
      if (mounted) setState(() => _busy = false);

      // Lyrics load independently and only update the lyric panel if this is
      // still the currently requested track.
      unawaited(_api.lyric('', song.id, cookie: _cookie).then((response) {
        if (!mounted || request != _playRequestGeneration) return;
        final raw = MusicApiClient.lyricText(response) ?? '';
        setState(() => _lyrics = _parseLyrics(raw));
        _playerRefresh?.call();
      }).catchError((_) {}));
    } catch (e) {
      if (request == _playRequestGeneration) {
        await _recordBackgroundError(e);
        if (mounted) _toast(MusicApiClient.prettyError(e));
      }
    } finally {
      if (mounted && request == _playRequestGeneration && _busy) {
        setState(() => _busy = false);
      }
    }
  }

  int _lyricIndexAt(double seconds) {
    var low = 0;
    var high = _lyrics.length - 1;
    var answer = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final time = _lyrics[mid]['time'] as double;
      if (time <= seconds) {
        answer = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return answer;
  }

  List<Map<String, dynamic>> _parseLyrics(String raw) {
    final lines = <Map<String, dynamic>>[];
    final pattern = RegExp(r'^\[(\d+):(\d+(?:\.\d+)?)\](.*)$');
    for (final line in raw.split(RegExp(r'\r?\n'))) {
      final match = pattern.firstMatch(line.trim());
      if (match == null) continue;
      final text = match.group(3)?.trim() ?? '';
      if (text.isEmpty) continue;
      final seconds = int.parse(match.group(1)!) * 60 + double.parse(match.group(2)!);
      lines.add({'time': seconds, 'text': text});
    }
    lines.sort((a, b) => (a['time'] as double).compareTo(b['time'] as double));
    return lines;
  }

  Future<void> _openPlaylist(MusicPlaylist playlist) async {
    setState(() => _busy = true);
    try {
      final songs = await _api.playlistSongs('', _cookie, playlist.id);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _paper,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .76,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                  child: Row(children: [
                    Expanded(child: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _ink))),
                    Text('${songs.length} 首', style: const TextStyle(fontSize: 11, color: _muted)),
                  ]),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: songs.length,
                    itemBuilder: (_, index) => _songTile(songs[index], index + 1, onTap: () => _play(songs[index], source: songs)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      _toast(MusicApiClient.prettyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _songTile(MusicSong song, int index, {VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap ?? () => _play(song, source: _results),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          SizedBox(
            width: 22,
            child: Center(child: Text(index.toString().padLeft(2, '0'), style: const TextStyle(fontSize: 9, color: Color(0xFF999999)))),
          ),
          const SizedBox(width: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: song.cover.isEmpty
                ? Container(width: 46, height: 46, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666), size: 20))
                : Image.network(song.cover, width: 46, height: 46, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(width: 46, height: 46, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666), size: 20))),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(song.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: _current?.id == song.id ? const Color(0xFF202020) : const Color(0xFF414141), fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Color(0xFF888888))),
          ])),
          const SizedBox(width: 8),
          Icon(_current?.id == song.id ? Icons.equalizer_rounded : Icons.play_circle_outline_rounded,
              color: const Color(0xFF666666), size: 21),
        ]),
      ),
    ),
  );

  Widget _homeContent() {
    final featured = _current ?? (_queue.isNotEmpty ? _queue.first : null);
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_loggedIn ? '欢迎回来' : '听歌时间',
                    style: const TextStyle(fontSize: 9, letterSpacing: 2.2, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
                const SizedBox(height: 7),
                Text(_loggedIn && _accountName.isNotEmpty ? _accountName : '音乐',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 25, color: Color(0xFF202020), fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(_loggedIn ? '网易云音乐已连接' : '让喜欢的音乐，随时陪着你',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
              ]),
            ),
            GestureDetector(
              onTap: _loggedIn ? _logout : _showLogin,
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .82), shape: BoxShape.circle, border: Border.all(color: Colors.white)),
                child: Icon(_loggedIn ? Icons.check_rounded : Icons.person_outline_rounded, color: const Color(0xFF303030)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 27),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('正在播放', style: TextStyle(fontSize: 10, letterSpacing: 2, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
          Text(_queue.isEmpty ? '我的音乐' : '${_queue.length.toString().padLeft(2, '0')} 首歌曲',
              style: const TextStyle(fontSize: 9, letterSpacing: 1.2, color: Color(0xFF999999))),
        ]),
        const SizedBox(height: 12),
        if (featured != null)
          GestureDetector(
            onTap: _showPlayer,
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .84),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white, width: 1.2),
                boxShadow: [BoxShadow(color: const Color(0xFF666666).withValues(alpha: .08), blurRadius: 24, offset: const Offset(0, 10))],
              ),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: featured.cover.isEmpty
                      ? Container(width: 92, height: 92, color: const Color(0xFFF2F2F2), child: const Icon(Icons.music_note_rounded, size: 35, color: Color(0xFF666666)))
                      : Image.network(featured.cover, width: 92, height: 92, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(width: 92, height: 92, color: const Color(0xFFF2F2F2), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666)))),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('继续聆听', style: TextStyle(fontSize: 8, letterSpacing: 1.5, color: Color(0xFF666666))),
                  const SizedBox(height: 8),
                  Text(featured.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF202020))),
                  const SizedBox(height: 4),
                  Text(featured.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
                  const SizedBox(height: 9),
                  const Row(children: [
                    Icon(Icons.graphic_eq_rounded, size: 14, color: Color(0xFF202020)),
                    SizedBox(width: 5),
                    Text('打开播放器', style: TextStyle(fontSize: 8, letterSpacing: 1.2, color: Color(0xFF202020), fontWeight: FontWeight.w700)),
                  ]),
                ])),
              ]),
            ),
          )
        else
          GestureDetector(
            onTap: _showLogin,
            child: Container(
              height: 154,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white),
              ),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.headphones_rounded, size: 34, color: Color(0xFF202020)),
                SizedBox(height: 12),
                Text('让喜欢的音乐住进来', style: TextStyle(fontSize: 14, color: Color(0xFF414141), fontWeight: FontWeight.w600)),
                SizedBox(height: 5),
                Text('登录网易云音乐，读取你的歌单', style: TextStyle(fontSize: 10, color: Color(0xFF888888))),
              ]),
            ),
          ),
        const SizedBox(height: 27),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('我的歌单', style: TextStyle(fontSize: 10, letterSpacing: 2, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
          TextButton(onPressed: () => setState(() => _tab = 1),
              child: const Text('查看全部  ›', style: TextStyle(fontSize: 9, letterSpacing: 1, color: Color(0xFF202020)))),
        ]),
        if (_playlists.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 22),
            alignment: Alignment.centerLeft,
            child: Text(_loggedIn ? '还没有读取到歌单' : '登录后，这里会出现你的网易云歌单',
                style: const TextStyle(fontSize: 11, color: Color(0xFF888888))),
          )
        else
          SizedBox(
            height: 158,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _playlists.length > 8 ? 8 : _playlists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 13),
              itemBuilder: (_, i) {
                final p = _playlists[i];
                return GestureDetector(
                  onTap: () => _openPlaylist(p),
                  child: SizedBox(width: 112, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: p.cover.isEmpty
                          ? Container(width: 112, height: 112, color: const Color(0xFFF0F0F0), child: const Icon(Icons.album_rounded, color: Color(0xFF666666), size: 30))
                          : Image.network(p.cover, width: 112, height: 112, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(width: 112, height: 112, color: const Color(0xFFF0F0F0), child: const Icon(Icons.album_rounded, color: Color(0xFF666666)))),
                    ),
                    const SizedBox(height: 7),
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF414141), fontWeight: FontWeight.w600)),
                    Text('${p.count} 首歌曲', style: const TextStyle(fontSize: 9, color: Color(0xFF888888))),
                  ])),
                );
              },
            ),
          ),
        const SizedBox(height: 20),
        if (_queue.isNotEmpty) ...[
          const Text('接下来播放', style: TextStyle(fontSize: 10, letterSpacing: 2, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ..._queue.take(4).toList().asMap().entries.map((entry) => _songTile(entry.value, entry.key + 1)),
        ],
      ],
    );
  }

  void _createTogetherRoom() {
    final stamp = DateTime.now().millisecondsSinceEpoch.toString();
    final code = stamp.substring(stamp.length - 6);
    setState(() {
      _togetherRoomCode = code;
      _togetherRoomHost = true;
      _togetherRoomActive = true;
    });
  }

  void _joinTogetherRoom() {
    final code = _joinRoomController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
    if (!_loggedIn) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.library_music_outlined, size: 42, color: Color(0xFF666666)),
          const SizedBox(height: 14),
          const Text('登录后查看你的歌单', style: TextStyle(fontSize: 14, color: Color(0xFF414141), fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('用网易云音乐扫码即可同步', style: TextStyle(fontSize: 10, color: Color(0xFF888888))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _showLogin, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020)), child: const Text('连接网易云')),
        ]),
      ));
    }
    if (_playlists.isEmpty) return _empty('暂时没有读取到歌单', Icons.queue_music_rounded);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
      itemCount: _playlists.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final p = _playlists[i];
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openPlaylist(p),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .82), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white)),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: p.cover.isEmpty
                    ? Container(width: 66, height: 66, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666)))
                    : Image.network(p.cover, width: 66, height: 66, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 66, height: 66, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666)))),
              ),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Color(0xFF414141), fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text('${p.count} 首歌曲', style: const TextStyle(fontSize: 10, color: Color(0xFF888888))),
              ])),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF666666)),
            ]),
          ),
        );
      },
    );
  }

  Widget _discoverContent() {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
        child: Row(children: [
          Expanded(child: Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white), boxShadow: [
              BoxShadow(color: const Color(0xFF666666).withValues(alpha: .07), blurRadius: 18, offset: const Offset(0, 6)),
            ]),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: const InputDecoration(
                hintText: '搜索歌曲或歌手…',
                hintStyle: TextStyle(fontSize: 12, color: Color(0xFF999999)),
                prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF777777), size: 19),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          )),
          const SizedBox(width: 9),
          SizedBox(height: 47, child: FilledButton(
            onPressed: _busy ? null : _search,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20)),
            child: _busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('搜索'),
          )),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(22, 2, 22, 8),
        child: Row(children: [
          Text('发现音乐', style: TextStyle(fontSize: 10, letterSpacing: 2.3, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
          SizedBox(width: 10),
          Expanded(child: Divider(color: Color(0xFFE7E7E7))),
        ]),
      ),
      Expanded(child: _results.isNotEmpty
          ? ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
              itemCount: _results.length,
              itemBuilder: (_, i) => _songTile(_results[i], i + 1, onTap: () => _play(_results[i], source: _results)),
            )
          : _message.isNotEmpty
              ? _empty(_message, Icons.info_outline_rounded)
              : _queue.isNotEmpty
                  ? ListView(children: [
                      const Padding(padding: EdgeInsets.fromLTRB(22, 16, 22, 8), child: Text('最近播放', style: TextStyle(fontSize: 10, letterSpacing: 1.8, color: Color(0xFF888888)))),
                      ..._queue.asMap().entries.map((entry) => _songTile(entry.value, entry.key + 1)),
                    ])
                  : _empty('搜索一首想听的歌，发现下一首喜欢的音乐', Icons.headphones_rounded)),
    ]);
  }

  Widget _empty(String text, IconData icon) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 34, color: const Color(0xFF999999)),
        const SizedBox(height: 13),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, height: 1.7, color: Color(0xFF777777))),
      ]),
    ),
  );

  Widget _miniPlayer() {
    final song = _current!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _showPlayer,
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 9, 12, 9),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE7E7E7)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: song.cover.isEmpty
                    ? Container(width: 43, height: 43, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF777777)))
                    : Image.network(song.cover, width: 43, height: 43, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 43, height: 43, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF777777)))),
              ),
              const SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(song.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
              ])),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  try {
                    if (_audio.playing) {
                      await _audio.pause();
                    } else {
                      await _resumePlayback();
                    }
                  } catch (error) {
                    if (mounted) _toast(MusicApiClient.prettyError(error));
                  }
                  if (mounted) setState(() {});
                },
                icon: StreamBuilder<PlayerState>(
                  stream: _audio.playerStateStream,
                  builder: (_, snapshot) => Icon(snapshot.data?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: _ink, size: 26),
                ),
              ),
              IconButton(visualDensity: VisualDensity.compact, onPressed: _next, icon: const Icon(Icons.skip_next_rounded, color: _ink, size: 24)),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _next() async {
    if (_queue.isEmpty || _current == null) return;
    final index = _queue.indexWhere((s) => s.id == _current!.id);
    final next = _queue[(index + 1) % _queue.length];
    await _play(next, source: _queue);
  }

  Future<void> _showPlayer() async {
    if (_current == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black26,
      builder: (sheetContext) => StatefulBuilder(builder: (context, refresh) {
        _playerRefresh = () {
          if (sheetContext.mounted) refresh(() {});
        };
        final song = _current!;
        final size = MediaQuery.of(context).size;
        return Container(
          height: size.height * .96,
          decoration: const BoxDecoration(
            color: _paper,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: Column(children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFD8D8D8), borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _ink, size: 28),
                  ),
                  const Expanded(
                    child: Column(children: [
                      Text('NOW PLAYING', style: TextStyle(fontSize: 8, letterSpacing: 2.4, color: _muted, fontWeight: FontWeight.w700)),
                      SizedBox(height: 3),
                      Text('正在播放', style: TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _showSettings();
                    },
                    icon: const Icon(Icons.tune_rounded, color: _ink, size: 21),
                  ),
                ]),
                const SizedBox(height: 12),
                Flexible(
                  flex: 5,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 270, maxHeight: size.height * .34),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: song.cover.isEmpty
                              ? Container(
                                  color: const Color(0xFFECECEC),
                                  child: const Icon(Icons.music_note_rounded, size: 76, color: Color(0xFF777777)),
                                )
                              : Image.network(
                                  song.cover,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFFECECEC),
                                    child: const Icon(Icons.music_note_rounded, size: 76, color: Color(0xFF777777)),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(song.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, color: _ink, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _muted)),
                  ])),
                  const Icon(Icons.graphic_eq_rounded, color: _muted, size: 22),
                ]),
                const SizedBox(height: 10),
                Expanded(
                  flex: 3,
                  child: _lyrics.isEmpty
                      ? const Center(
                          child: Text('让音乐慢慢流淌', style: TextStyle(fontSize: 12, color: _muted)),
                        )
                      : StreamBuilder<int>(
                          stream: _audio.positionStream.map((position) =>
                              _lyricIndexAt(position.inMilliseconds / 1000)).distinct(),
                          builder: (_, snapshot) {
                            final active = (snapshot.data ?? 0).clamp(0, _lyrics.length - 1);
                            return ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              itemCount: _lyrics.length,
                              itemBuilder: (_, index) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                child: Text(
                                  _lyrics[index]['text'] as String,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: index == active ? 17 : 13,
                                    height: 1.45,
                                    color: index == active ? _ink : const Color(0xFFAAAAAA),
                                    fontWeight: index == active ? FontWeight.w700 : FontWeight.w400,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 8),
                StreamBuilder<Duration>(
                  stream: _audio.positionStream,
                  builder: (_, snapshot) {
                    final position = snapshot.data ?? Duration.zero;
                    final duration = _audio.duration ?? Duration.zero;
                    final max = duration.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
                    return Column(children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: _ink,
                          inactiveTrackColor: const Color(0xFFE2E2E2),
                          thumbColor: _ink,
                          overlayColor: _ink.withValues(alpha: .08),
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        ),
                        child: Slider(
                          value: position.inMilliseconds.toDouble().clamp(0.0, max).toDouble(),
                          max: max,
                          onChanged: (value) => _audio.seek(Duration(milliseconds: value.toInt())),
                        ),
                      ),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(_time(position), style: const TextStyle(fontSize: 9, color: _muted)),
                        Text(_time(duration), style: const TextStyle(fontSize: 9, color: _muted)),
                      ]),
                    ]);
                  },
                ),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  IconButton(
                    onPressed: _previous,
                    icon: const Icon(Icons.skip_previous_rounded, color: _ink, size: 31),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: _audio.playerStateStream,
                    builder: (_, snapshot) {
                      final playing = snapshot.data?.playing == true;
                      return IconButton(
                        onPressed: () async {
                          if (playing) {
                            await _audio.pause();
                          } else {
                            await _audio.play();
                          }
                          if (sheetContext.mounted) refresh(() {});
                        },
                        icon: Icon(
                          playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                          color: _ink,
                          size: 64,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    onPressed: _next,
                    icon: const Icon(Icons.skip_next_rounded, color: _ink, size: 31),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                  'QUEUE  ·  ${_queue.length.toString().padLeft(2, '0')} TRACKS',
                  style: const TextStyle(fontSize: 8, letterSpacing: 1.8, color: Color(0xFFAAAAAA)),
                ),
              ]),
            ),
          ),
        );
      }),
    );
    _playerRefresh = null;
  }

  Future<void> _previous() async {
    if (_queue.isEmpty || _current == null) return;
    final index = _queue.indexWhere((s) => s.id == _current!.id);
    final previous = _queue[(index - 1 + _queue.length) % _queue.length];
    await _play(previous, source: _queue);
  }

  String _time(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _showSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('音乐连接设置', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 10),
            const Text('音乐搜索、登录、歌单、歌词和播放地址均由手机直接连接网易云音乐，不需要填写服务器或代理地址。实际可播放内容仍受歌曲版权、会员权限和网络环境影响。', style: TextStyle(fontSize: 12, height: 1.7, color: _muted)),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context),
              child: const Text('知道了'),
            )),
          ]),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await _secure.delete(key: _cookieKey);
    if (!mounted) return;
    setState(() {
      _cookie = '';
      _loggedIn = false;
      _accountName = '';
      _playlists = [];
    });
    _toast('已退出网易云账号');
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) => !_audioReady
      ? Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_audioInitializing)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF555555)),
                    )
                  else
                    const Icon(Icons.music_off_rounded, size: 30, color: Color(0xFF777777)),
                  const SizedBox(height: 14),
                  Text(
                    _audioInitializing ? '正在启动音乐服务…' : (_message.isEmpty ? '音乐服务暂时不可用' : _message),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, height: 1.6, color: Color(0xFF555555)),
                  ),
                  if (!_audioInitializing) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _initializePage,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('重新连接'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        )
      : Scaffold(
    backgroundColor: const Color(0xFFF7F7F7),
    body: SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(17, 8, 17, 8),
        child: SizedBox(height: 48, child: Stack(alignment: Alignment.center, children: [
          const Text('音乐', style: TextStyle(fontSize: 22, color: Color(0xFF202020), fontWeight: FontWeight.w700, letterSpacing: 1)),
          Align(alignment: Alignment.centerLeft, child: _roundHeaderButton(Icons.chevron_left_rounded, () => Navigator.of(context).maybePop())),
          Align(alignment: Alignment.centerRight, child: Row(mainAxisSize: MainAxisSize.min, children: [
            _roundHeaderButton(Icons.tune_rounded, _showSettings),
          ])),
        ])),
      ),
      Expanded(child: _tab == 0 ? _homeContent() : _tab == 1 ? _playlistContent() : _tab == 2 ? _discoverContent() : _togetherContent()),
      if (_current != null) _miniPlayer(),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
        child: Container(
          height: 66,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .88), borderRadius: BorderRadius.circular(35), border: Border.all(color: Colors.white, width: 1.2),
            boxShadow: [BoxShadow(color: const Color(0xFF666666).withValues(alpha: .08), blurRadius: 20, offset: const Offset(0, 7))]),
          child: Row(children: [
            _bottomTab(Icons.home_outlined, '首页', 0),
            _bottomTab(Icons.library_music_outlined, '歌单', 1),
            _bottomTab(Icons.search_rounded, '发现', 2),
            _bottomTab(Icons.headphones_rounded, '一起听', 3),
          ]),
        ),
      ),
    ])),
  );

  Widget _roundHeaderButton(IconData icon, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(30),
    child: Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .9), shape: BoxShape.circle, border: Border.all(color: Colors.white)),
      child: Icon(icon, color: const Color(0xFF303030), size: 22)),
  );

  Widget _bottomTab(IconData icon, String label, int value) => Expanded(
    child: GestureDetector(
      onTap: () => setState(() => _tab = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: _tab == value ? const Color(0xFFEAEAEA) : Colors.transparent, borderRadius: BorderRadius.circular(28)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 21, color: _tab == value ? const Color(0xFF202020) : const Color(0xFF999999)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 9, color: _tab == value ? const Color(0xFF202020) : const Color(0xFF999999), fontWeight: _tab == value ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    ),
  );

}


/// Owns its timer and text controller so dismissing the QR dialog cannot leave
/// asynchronous polling callbacks attached to a disposed StatefulBuilder.
class _NetEaseLoginDialog extends StatefulWidget {
  const _NetEaseLoginDialog({required this.api});

  final MusicApiClient api;

  @override
  State<_NetEaseLoginDialog> createState() => _NetEaseLoginDialogState();
}

class _NetEaseLoginDialogState extends State<_NetEaseLoginDialog> {
  final TextEditingController _manualController = TextEditingController();
  Timer? _timer;
  String? _qrKey;
  String _qrCookie = '';
  String _status = '正在生成二维码…';
  bool _checking = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      final response = await widget.api.qrKey('');
      final key = MusicApiClient.qrKeyValue(response);
      _qrCookie = (response['cookie'] ?? '').toString();
      if (key == null || key.isEmpty) throw Exception('无法获取登录二维码');
      if (!mounted) return;
      setState(() {
        _qrKey = key;
        _status = '请使用网易云音乐 App 扫描二维码';
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
        unawaited(_poll());
      });
      unawaited(_poll());
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = MusicApiClient.prettyError(error));
    }
  }

  Future<void> _poll() async {
    final key = _qrKey;
    if (!mounted || _finished || _checking || key == null) return;
    _checking = true;
    try {
      final response = await widget.api.qrCheck('', key, cookie: _qrCookie);
      final returnedCookie = (response['cookie'] ?? '').toString();
      if (returnedCookie.isNotEmpty) _qrCookie = _mergeCookies(_qrCookie, returnedCookie);
      if (!mounted || _finished) return;
      final code = MusicApiClient.qrCode(response);
      String nextStatus;
      if (code == 800) {
        nextStatus = '二维码已过期，请关闭后重新打开';
        _timer?.cancel();
      } else if (code == 801) {
        nextStatus = '请使用网易云音乐 App 扫描二维码';
      } else if (code == 802) {
        nextStatus = '已扫描，请在网易云音乐 App 中确认登录';
      } else if (code == 803) {
        final cookie = MusicApiClient.extractMusicCookie(_qrCookie);
        if (cookie == null) {
          nextStatus = '登录完成，但没有取得登录凭据，请改用 Cookie 登录';
        } else {
          _finish(cookie);
          return;
        }
      } else {
        nextStatus = _status;
      }
      if (mounted && !_finished) setState(() => _status = nextStatus);
    } catch (error) {
      if (mounted && !_finished) {
        setState(() => _status = MusicApiClient.prettyError(error));
      }
    } finally {
      _checking = false;
    }
  }

  String _mergeCookies(String first, String second) {
    final values = <String, String>{};
    for (final source in [first, second]) {
      for (final part in source.split(';')) {
        final separator = part.indexOf('=');
        if (separator <= 0) continue;
        final name = part.substring(0, separator).trim();
        final value = part.substring(separator + 1).trim();
        if (name.isNotEmpty && value.isNotEmpty) values[name] = value;
      }
    }
    return values.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
  }

  void _finish(String cookie) {
    if (_finished || !mounted) return;
    _finished = true;
    _timer?.cancel();
    Navigator.of(context).pop(cookie);
  }

  @override
  void dispose() {
    _finished = true;
    _timer?.cancel();
    _manualController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: _paper,
    surfaceTintColor: Colors.transparent,
    title: const Text(
      '连接网易云音乐',
      style: TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w600),
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_qrKey != null)
            Container(
              width: 190,
              height: 190,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _line),
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: 'https://music.163.com/login?codekey=$_qrKey',
                version: QrVersions.auto,
                size: 174,
                backgroundColor: Colors.white,
              ),
            )
          else
            const SizedBox(
              width: 190,
              height: 110,
              child: Center(child: Icon(Icons.qr_code_2_rounded, size: 70, color: _muted)),
            ),
          const SizedBox(height: 10),
          Text(
            _status,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, height: 1.5, color: _muted),
          ),
          const SizedBox(height: 18),
          const Divider(color: _line),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '也可以粘贴 MUSIC_U Cookie',
              style: TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _manualController,
            minLines: 1,
            maxLines: 3,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: 'MUSIC_U=…',
              hintStyle: const TextStyle(fontSize: 11, color: Color(0xFFAAAAAA)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _line),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消', style: TextStyle(color: _muted)),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
        onPressed: () {
          final cookie = MusicApiClient.extractMusicCookie(_manualController.text);
          if (cookie == null) {
            setState(() => _status = '没有识别到 MUSIC_U，请粘贴完整 Cookie');
            return;
          }
          _finish(cookie);
        },
        child: const Text('保存并验证'),
      ),
    ],
  );
}
).hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入 6 位房间号')),
      );
      return;
    }
    setState(() {
      _togetherRoomCode = code;
      _togetherRoomHost = false;
      _togetherRoomActive = true;
    });
    FocusScope.of(context).unfocus();
  }

  void _leaveTogetherRoom() {
    setState(() {
      _togetherRoomActive = false;
      _togetherRoomCode = '';
      _togetherRoomHost = false;
    });
  }

  Widget _togetherContent() {
    if (_togetherRoomActive) return _togetherRoomContent();
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      children: [
        const Text('LISTEN TOGETHER', style: TextStyle(fontSize: 9, letterSpacing: 2.4, color: Color(0xFF777777), fontWeight: FontWeight.w700)),
        const SizedBox(height: 9),
        const Text('把喜欢的歌，分享给彼此。', style: TextStyle(fontSize: 23, height: 1.35, color: Color(0xFF202020), fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        const Text('创建一个房间，邀请想一起听歌的人。', style: TextStyle(fontSize: 11, color: Color(0xFF888888))),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF202020),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: const Color(0xFF202020).withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 10))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), shape: BoxShape.circle), child: const Icon(Icons.headphones_rounded, color: Colors.white, size: 21)),
              const SizedBox(width: 10),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LISTENING ROOM', style: TextStyle(fontSize: 9, letterSpacing: 1.8, color: Color(0xFFBDBDBD))),
                SizedBox(height: 4),
                Text('让音乐成为你们的共同空间', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600)),
              ])),
            ]),
            const SizedBox(height: 28),
            const Text('同一首歌，同一个时刻。', style: TextStyle(fontSize: 19, color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            const Text('一起播放、一起切歌，把此刻分享给对方。', style: TextStyle(fontSize: 10, height: 1.6, color: Color(0xFFBDBDBD))),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, height: 46, child: FilledButton(
              onPressed: _createTogetherRoom,
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF202020), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: const Text('创建一起听房间', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            )),
          ]),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('加入朋友的房间', style: TextStyle(fontSize: 14, color: Color(0xFF303030), fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('输入对方分享给你的 6 位房间号', style: TextStyle(fontSize: 10, color: Color(0xFF888888))),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: TextField(
                controller: _joinRoomController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '输入房间号',
                  filled: true,
                  fillColor: const Color(0xFFF6F6F6),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                ),
              )),
              const SizedBox(width: 9),
              SizedBox(height: 47, child: FilledButton(
                onPressed: _joinTogetherRoom,
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                child: const Text('加入', style: TextStyle(fontSize: 12)),
              )),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(16)),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline_rounded, size: 17, color: Color(0xFF777777)),
            SizedBox(width: 9),
            Expanded(child: Text('当前先补齐一起听页面和本机交互预览。跨设备实时房间、成员在线状态与播放进度同步服务尚未接入，房间号暂不能让另一台设备真正连入。', style: TextStyle(fontSize: 10, height: 1.6, color: Color(0xFF777777)))),
          ]),
        ),
      ],
    );
  }

  Widget _togetherRoomContent() {
    final song = _current;
    final playing = _audio.playing;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
      children: [
        Row(children: [
          IconButton(onPressed: _leaveTogetherRoom, icon: const Icon(Icons.chevron_left_rounded, size: 26), style: IconButton.styleFrom(backgroundColor: Colors.white)),
          const SizedBox(width: 8),
          const Expanded(child: Text('一起听房间', style: TextStyle(fontSize: 18, color: Color(0xFF202020), fontWeight: FontWeight.w700))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFECECEC), borderRadius: BorderRadius.circular(20)), child: const Text('本机预览', style: TextStyle(fontSize: 9, color: Color(0xFF555555)))),
        ]),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(24)),
          child: Column(children: [
            const Text('ROOM CODE', style: TextStyle(fontSize: 9, letterSpacing: 2.2, color: Color(0xFFBDBDBD))),
            const SizedBox(height: 8),
            Text(_togetherRoomCode, style: const TextStyle(fontSize: 34, letterSpacing: 7, color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)), child: QrImageView(data: 'xiaowo://together/$_togetherRoomCode', size: 112, backgroundColor: Colors.white)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _togetherRoomCode));
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('房间号已复制')));
              },
              icon: const Icon(Icons.copy_rounded, size: 15),
              label: const Text('复制房间号'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF666666))),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('房间成员', style: TextStyle(fontSize: 13, color: Color(0xFF303030), fontWeight: FontWeight.w700)),
            const SizedBox(height: 15),
            Row(children: [
              _togetherAvatar(Icons.person_rounded, '我'),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_togetherRoomHost ? '房间创建者' : '已输入房间号', style: const TextStyle(fontSize: 11, color: Color(0xFF333333), fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                const Text('本机预览成员', style: TextStyle(fontSize: 9, color: Color(0xFF999999))),
              ])),
              const Text('我', style: TextStyle(fontSize: 10, color: Color(0xFF888888))),
            ]),
            const Padding(padding: EdgeInsets.symmetric(vertical: 13), child: Divider(height: 1, color: _line)),
            Row(children: [
              _togetherAvatar(Icons.person_add_alt_1_rounded, '＋'),
              const SizedBox(width: 12),
              const Expanded(child: Text('等待另一位听众', style: TextStyle(fontSize: 11, color: Color(0xFF777777)))),
              const Text('待连接', style: TextStyle(fontSize: 9, color: Color(0xFF999999))),
            ]),
          ]),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('房间正在播放', style: TextStyle(fontSize: 12, color: Color(0xFF303030), fontWeight: FontWeight.w700)),
            const SizedBox(height: 13),
            Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: song == null || song.cover.isEmpty
                ? Container(width: 58, height: 58, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF777777)))
                : Image.network(song.cover, width: 58, height: 58, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 58, height: 58, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded)))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(song?.name ?? '还没有选择歌曲', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF303030), fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(song?.artist ?? '先播放一首喜欢的歌', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Color(0xFF888888))),
              ])),
              IconButton(onPressed: song == null ? null : () => playing ? _audio.pause() : _audio.play(), icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: 36, color: const Color(0xFF202020))),
            ]),
          ]),
        ),
        const SizedBox(height: 15),
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(15)), child: const Text('提示：此页面目前是可操作的本机界面预览。真正的跨设备房间连接、同步播放/暂停/切歌和成员状态需要后续接入实时房间服务。', style: TextStyle(fontSize: 10, height: 1.6, color: Color(0xFF777777)))),
      ],
    );
  }

  Widget _togetherAvatar(IconData icon, String label) => Container(
    width: 42, height: 42,
    decoration: BoxDecoration(color: const Color(0xFFF0F0F0), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
    child: Center(child: Tooltip(message: label, child: Icon(icon, size: 19, color: const Color(0xFF555555)))),
  );

  Widget _playlistContent() {
    if (!_loggedIn) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.library_music_outlined, size: 42, color: Color(0xFF666666)),
          const SizedBox(height: 14),
          const Text('登录后查看你的歌单', style: TextStyle(fontSize: 14, color: Color(0xFF414141), fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('用网易云音乐扫码即可同步', style: TextStyle(fontSize: 10, color: Color(0xFF888888))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _showLogin, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020)), child: const Text('连接网易云')),
        ]),
      ));
    }
    if (_playlists.isEmpty) return _empty('暂时没有读取到歌单', Icons.queue_music_rounded);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
      itemCount: _playlists.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final p = _playlists[i];
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openPlaylist(p),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .82), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white)),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: p.cover.isEmpty
                    ? Container(width: 66, height: 66, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666)))
                    : Image.network(p.cover, width: 66, height: 66, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 66, height: 66, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF666666)))),
              ),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Color(0xFF414141), fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text('${p.count} 首歌曲', style: const TextStyle(fontSize: 10, color: Color(0xFF888888))),
              ])),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF666666)),
            ]),
          ),
        );
      },
    );
  }

  Widget _discoverContent() {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
        child: Row(children: [
          Expanded(child: Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white), boxShadow: [
              BoxShadow(color: const Color(0xFF666666).withValues(alpha: .07), blurRadius: 18, offset: const Offset(0, 6)),
            ]),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: const InputDecoration(
                hintText: '搜索歌曲或歌手…',
                hintStyle: TextStyle(fontSize: 12, color: Color(0xFF999999)),
                prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF777777), size: 19),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          )),
          const SizedBox(width: 9),
          SizedBox(height: 47, child: FilledButton(
            onPressed: _busy ? null : _search,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF202020), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20)),
            child: _busy ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('搜索'),
          )),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(22, 2, 22, 8),
        child: Row(children: [
          Text('发现音乐', style: TextStyle(fontSize: 10, letterSpacing: 2.3, color: Color(0xFF666666), fontWeight: FontWeight.w700)),
          SizedBox(width: 10),
          Expanded(child: Divider(color: Color(0xFFE7E7E7))),
        ]),
      ),
      Expanded(child: _results.isNotEmpty
          ? ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
              itemCount: _results.length,
              itemBuilder: (_, i) => _songTile(_results[i], i + 1, onTap: () => _play(_results[i], source: _results)),
            )
          : _message.isNotEmpty
              ? _empty(_message, Icons.info_outline_rounded)
              : _queue.isNotEmpty
                  ? ListView(children: [
                      const Padding(padding: EdgeInsets.fromLTRB(22, 16, 22, 8), child: Text('最近播放', style: TextStyle(fontSize: 10, letterSpacing: 1.8, color: Color(0xFF888888)))),
                      ..._queue.asMap().entries.map((entry) => _songTile(entry.value, entry.key + 1)),
                    ])
                  : _empty('搜索一首想听的歌，发现下一首喜欢的音乐', Icons.headphones_rounded)),
    ]);
  }

  Widget _empty(String text, IconData icon) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 34, color: const Color(0xFF999999)),
        const SizedBox(height: 13),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, height: 1.7, color: Color(0xFF777777))),
      ]),
    ),
  );

  Widget _miniPlayer() {
    final song = _current!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _showPlayer,
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 9, 12, 9),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE7E7E7)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: song.cover.isEmpty
                    ? Container(width: 43, height: 43, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF777777)))
                    : Image.network(song.cover, width: 43, height: 43, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 43, height: 43, color: const Color(0xFFF0F0F0), child: const Icon(Icons.music_note_rounded, color: Color(0xFF777777)))),
              ),
              const SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(song.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: _muted)),
              ])),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  try {
                    if (_audio.playing) {
                      await _audio.pause();
                    } else {
                      await _resumePlayback();
                    }
                  } catch (error) {
                    if (mounted) _toast(MusicApiClient.prettyError(error));
                  }
                  if (mounted) setState(() {});
                },
                icon: StreamBuilder<PlayerState>(
                  stream: _audio.playerStateStream,
                  builder: (_, snapshot) => Icon(snapshot.data?.playing == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: _ink, size: 26),
                ),
              ),
              IconButton(visualDensity: VisualDensity.compact, onPressed: _next, icon: const Icon(Icons.skip_next_rounded, color: _ink, size: 24)),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _next() async {
    if (_queue.isEmpty || _current == null) return;
    final index = _queue.indexWhere((s) => s.id == _current!.id);
    final next = _queue[(index + 1) % _queue.length];
    await _play(next, source: _queue);
  }

  Future<void> _showPlayer() async {
    if (_current == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black26,
      builder: (sheetContext) => StatefulBuilder(builder: (context, refresh) {
        _playerRefresh = () {
          if (sheetContext.mounted) refresh(() {});
        };
        final song = _current!;
        final size = MediaQuery.of(context).size;
        return Container(
          height: size.height * .96,
          decoration: const BoxDecoration(
            color: _paper,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: Column(children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFD8D8D8), borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _ink, size: 28),
                  ),
                  const Expanded(
                    child: Column(children: [
                      Text('NOW PLAYING', style: TextStyle(fontSize: 8, letterSpacing: 2.4, color: _muted, fontWeight: FontWeight.w700)),
                      SizedBox(height: 3),
                      Text('正在播放', style: TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _showSettings();
                    },
                    icon: const Icon(Icons.tune_rounded, color: _ink, size: 21),
                  ),
                ]),
                const SizedBox(height: 12),
                Flexible(
                  flex: 5,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 270, maxHeight: size.height * .34),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: song.cover.isEmpty
                              ? Container(
                                  color: const Color(0xFFECECEC),
                                  child: const Icon(Icons.music_note_rounded, size: 76, color: Color(0xFF777777)),
                                )
                              : Image.network(
                                  song.cover,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFFECECEC),
                                    child: const Icon(Icons.music_note_rounded, size: 76, color: Color(0xFF777777)),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(song.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, color: _ink, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _muted)),
                  ])),
                  const Icon(Icons.graphic_eq_rounded, color: _muted, size: 22),
                ]),
                const SizedBox(height: 10),
                Expanded(
                  flex: 3,
                  child: _lyrics.isEmpty
                      ? const Center(
                          child: Text('让音乐慢慢流淌', style: TextStyle(fontSize: 12, color: _muted)),
                        )
                      : StreamBuilder<int>(
                          stream: _audio.positionStream.map((position) =>
                              _lyricIndexAt(position.inMilliseconds / 1000)).distinct(),
                          builder: (_, snapshot) {
                            final active = (snapshot.data ?? 0).clamp(0, _lyrics.length - 1);
                            return ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              itemCount: _lyrics.length,
                              itemBuilder: (_, index) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                child: Text(
                                  _lyrics[index]['text'] as String,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: index == active ? 17 : 13,
                                    height: 1.45,
                                    color: index == active ? _ink : const Color(0xFFAAAAAA),
                                    fontWeight: index == active ? FontWeight.w700 : FontWeight.w400,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 8),
                StreamBuilder<Duration>(
                  stream: _audio.positionStream,
                  builder: (_, snapshot) {
                    final position = snapshot.data ?? Duration.zero;
                    final duration = _audio.duration ?? Duration.zero;
                    final max = duration.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
                    return Column(children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: _ink,
                          inactiveTrackColor: const Color(0xFFE2E2E2),
                          thumbColor: _ink,
                          overlayColor: _ink.withValues(alpha: .08),
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        ),
                        child: Slider(
                          value: position.inMilliseconds.toDouble().clamp(0.0, max).toDouble(),
                          max: max,
                          onChanged: (value) => _audio.seek(Duration(milliseconds: value.toInt())),
                        ),
                      ),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(_time(position), style: const TextStyle(fontSize: 9, color: _muted)),
                        Text(_time(duration), style: const TextStyle(fontSize: 9, color: _muted)),
                      ]),
                    ]);
                  },
                ),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  IconButton(
                    onPressed: _previous,
                    icon: const Icon(Icons.skip_previous_rounded, color: _ink, size: 31),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: _audio.playerStateStream,
                    builder: (_, snapshot) {
                      final playing = snapshot.data?.playing == true;
                      return IconButton(
                        onPressed: () async {
                          if (playing) {
                            await _audio.pause();
                          } else {
                            await _audio.play();
                          }
                          if (sheetContext.mounted) refresh(() {});
                        },
                        icon: Icon(
                          playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                          color: _ink,
                          size: 64,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    onPressed: _next,
                    icon: const Icon(Icons.skip_next_rounded, color: _ink, size: 31),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                  'QUEUE  ·  ${_queue.length.toString().padLeft(2, '0')} TRACKS',
                  style: const TextStyle(fontSize: 8, letterSpacing: 1.8, color: Color(0xFFAAAAAA)),
                ),
              ]),
            ),
          ),
        );
      }),
    );
    _playerRefresh = null;
  }

  Future<void> _previous() async {
    if (_queue.isEmpty || _current == null) return;
    final index = _queue.indexWhere((s) => s.id == _current!.id);
    final previous = _queue[(index - 1 + _queue.length) % _queue.length];
    await _play(previous, source: _queue);
  }

  String _time(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _showSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('音乐连接设置', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 10),
            const Text('音乐搜索、登录、歌单、歌词和播放地址均由手机直接连接网易云音乐，不需要填写服务器或代理地址。实际可播放内容仍受歌曲版权、会员权限和网络环境影响。', style: TextStyle(fontSize: 12, height: 1.7, color: _muted)),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context),
              child: const Text('知道了'),
            )),
          ]),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await _secure.delete(key: _cookieKey);
    if (!mounted) return;
    setState(() {
      _cookie = '';
      _loggedIn = false;
      _accountName = '';
      _playlists = [];
    });
    _toast('已退出网易云账号');
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) => !_audioReady
      ? Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_audioInitializing)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF555555)),
                    )
                  else
                    const Icon(Icons.music_off_rounded, size: 30, color: Color(0xFF777777)),
                  const SizedBox(height: 14),
                  Text(
                    _audioInitializing ? '正在启动音乐服务…' : (_message.isEmpty ? '音乐服务暂时不可用' : _message),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, height: 1.6, color: Color(0xFF555555)),
                  ),
                  if (!_audioInitializing) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _initializePage,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('重新连接'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        )
      : Scaffold(
    backgroundColor: const Color(0xFFF7F7F7),
    body: SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(17, 8, 17, 8),
        child: SizedBox(height: 48, child: Stack(alignment: Alignment.center, children: [
          const Text('音乐', style: TextStyle(fontSize: 22, color: Color(0xFF202020), fontWeight: FontWeight.w700, letterSpacing: 1)),
          Align(alignment: Alignment.centerLeft, child: _roundHeaderButton(Icons.chevron_left_rounded, () => Navigator.of(context).maybePop())),
          Align(alignment: Alignment.centerRight, child: Row(mainAxisSize: MainAxisSize.min, children: [
            _roundHeaderButton(Icons.tune_rounded, _showSettings),
          ])),
        ])),
      ),
      Expanded(child: _tab == 0 ? _homeContent() : _tab == 1 ? _playlistContent() : _discoverContent()),
      if (_current != null) _miniPlayer(),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
        child: Container(
          height: 66,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .88), borderRadius: BorderRadius.circular(35), border: Border.all(color: Colors.white, width: 1.2),
            boxShadow: [BoxShadow(color: const Color(0xFF666666).withValues(alpha: .08), blurRadius: 20, offset: const Offset(0, 7))]),
          child: Row(children: [
            _bottomTab(Icons.home_outlined, '首页', 0),
            _bottomTab(Icons.library_music_outlined, '歌单', 1),
            _bottomTab(Icons.search_rounded, '发现', 2),
          ]),
        ),
      ),
    ])),
  );

  Widget _roundHeaderButton(IconData icon, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(30),
    child: Container(width: 42, height: 42, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .9), shape: BoxShape.circle, border: Border.all(color: Colors.white)),
      child: Icon(icon, color: const Color(0xFF303030), size: 22)),
  );

  Widget _bottomTab(IconData icon, String label, int value) => Expanded(
    child: GestureDetector(
      onTap: () => setState(() => _tab = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: _tab == value ? const Color(0xFFEAEAEA) : Colors.transparent, borderRadius: BorderRadius.circular(28)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 21, color: _tab == value ? const Color(0xFF202020) : const Color(0xFF999999)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 9, color: _tab == value ? const Color(0xFF202020) : const Color(0xFF999999), fontWeight: _tab == value ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    ),
  );

}


/// Owns its timer and text controller so dismissing the QR dialog cannot leave
/// asynchronous polling callbacks attached to a disposed StatefulBuilder.
class _NetEaseLoginDialog extends StatefulWidget {
  const _NetEaseLoginDialog({required this.api});

  final MusicApiClient api;

  @override
  State<_NetEaseLoginDialog> createState() => _NetEaseLoginDialogState();
}

class _NetEaseLoginDialogState extends State<_NetEaseLoginDialog> {
  final TextEditingController _manualController = TextEditingController();
  Timer? _timer;
  String? _qrKey;
  String _qrCookie = '';
  String _status = '正在生成二维码…';
  bool _checking = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      final response = await widget.api.qrKey('');
      final key = MusicApiClient.qrKeyValue(response);
      _qrCookie = (response['cookie'] ?? '').toString();
      if (key == null || key.isEmpty) throw Exception('无法获取登录二维码');
      if (!mounted) return;
      setState(() {
        _qrKey = key;
        _status = '请使用网易云音乐 App 扫描二维码';
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
        unawaited(_poll());
      });
      unawaited(_poll());
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = MusicApiClient.prettyError(error));
    }
  }

  Future<void> _poll() async {
    final key = _qrKey;
    if (!mounted || _finished || _checking || key == null) return;
    _checking = true;
    try {
      final response = await widget.api.qrCheck('', key, cookie: _qrCookie);
      final returnedCookie = (response['cookie'] ?? '').toString();
      if (returnedCookie.isNotEmpty) _qrCookie = _mergeCookies(_qrCookie, returnedCookie);
      if (!mounted || _finished) return;
      final code = MusicApiClient.qrCode(response);
      String nextStatus;
      if (code == 800) {
        nextStatus = '二维码已过期，请关闭后重新打开';
        _timer?.cancel();
      } else if (code == 801) {
        nextStatus = '请使用网易云音乐 App 扫描二维码';
      } else if (code == 802) {
        nextStatus = '已扫描，请在网易云音乐 App 中确认登录';
      } else if (code == 803) {
        final cookie = MusicApiClient.extractMusicCookie(_qrCookie);
        if (cookie == null) {
          nextStatus = '登录完成，但没有取得登录凭据，请改用 Cookie 登录';
        } else {
          _finish(cookie);
          return;
        }
      } else {
        nextStatus = _status;
      }
      if (mounted && !_finished) setState(() => _status = nextStatus);
    } catch (error) {
      if (mounted && !_finished) {
        setState(() => _status = MusicApiClient.prettyError(error));
      }
    } finally {
      _checking = false;
    }
  }

  String _mergeCookies(String first, String second) {
    final values = <String, String>{};
    for (final source in [first, second]) {
      for (final part in source.split(';')) {
        final separator = part.indexOf('=');
        if (separator <= 0) continue;
        final name = part.substring(0, separator).trim();
        final value = part.substring(separator + 1).trim();
        if (name.isNotEmpty && value.isNotEmpty) values[name] = value;
      }
    }
    return values.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
  }

  void _finish(String cookie) {
    if (_finished || !mounted) return;
    _finished = true;
    _timer?.cancel();
    Navigator.of(context).pop(cookie);
  }

  @override
  void dispose() {
    _finished = true;
    _timer?.cancel();
    _manualController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: _paper,
    surfaceTintColor: Colors.transparent,
    title: const Text(
      '连接网易云音乐',
      style: TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w600),
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_qrKey != null)
            Container(
              width: 190,
              height: 190,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _line),
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: 'https://music.163.com/login?codekey=$_qrKey',
                version: QrVersions.auto,
                size: 174,
                backgroundColor: Colors.white,
              ),
            )
          else
            const SizedBox(
              width: 190,
              height: 110,
              child: Center(child: Icon(Icons.qr_code_2_rounded, size: 70, color: _muted)),
            ),
          const SizedBox(height: 10),
          Text(
            _status,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, height: 1.5, color: _muted),
          ),
          const SizedBox(height: 18),
          const Divider(color: _line),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '也可以粘贴 MUSIC_U Cookie',
              style: TextStyle(fontSize: 12, color: _ink, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _manualController,
            minLines: 1,
            maxLines: 3,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: 'MUSIC_U=…',
              hintStyle: const TextStyle(fontSize: 11, color: Color(0xFFAAAAAA)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _line),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消', style: TextStyle(color: _muted)),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white),
        onPressed: () {
          final cookie = MusicApiClient.extractMusicCookie(_manualController.text);
          if (cookie == null) {
            setState(() => _status = '没有识别到 MUSIC_U，请粘贴完整 Cookie');
            return;
          }
          _finish(cookie);
        },
        child: const Text('保存并验证'),
      ),
    ],
  );
}
