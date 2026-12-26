import 'dart:convert';
import 'package:dio/dio.dart';
import '../../core/utils/jiosaavn_decryptor.dart';
import '../models/song_model.dart';
import 'youtube_service.dart';

class ResolvedAudio {
  final String url;
  final String sourceLabel;
  final Map<String, String>? headers;

  const ResolvedAudio({
    required this.url,
    required this.sourceLabel,
    this.headers,
  });
}

class AudioResolverService {
  final YouTubeService _youtubeService;
  final Dio _dio;

  AudioResolverService(this._youtubeService, this._dio);

  /// Generates an ordered fallback stream pipeline for a song:
  /// 1. YouTube (IOS / ANDROID_VR / ANDROID Innertube with matching User-Agent)
  /// 2. Piped / Invidious audio stream
  /// 3. JioSaavn (DES-decrypted encrypted_media_url + HTTP 200 validated)
  /// 4. Deezer API (HTTP 200 validated)
  Stream<ResolvedAudio> resolveStreamPipeline(
    SongModel song, {
    bool preferMuxed = false,
  }) async* {
    String? matchedVideoId = song.youtubeId;

    if (matchedVideoId == null || matchedVideoId.isEmpty) {
      try {
        final query = '${song.cleanTitle} ${song.artist} official audio';
        final candidates = await _youtubeService.search(query, limit: 5);
        if (candidates.isNotEmpty) {
          candidates.sort((a, b) {
            final diffA = (a.durationMs - song.durationMs).abs();
            final diffB = (b.durationMs - song.durationMs).abs();
            return diffA.compareTo(diffB);
          });
          matchedVideoId = candidates.first.youtubeId;
        }
      } catch (_) {}
    }

    // Stage 1: YouTube Direct Innertube (IOS / ANDROID_VR / ANDROID) with matching User-Agent
    if (matchedVideoId != null && matchedVideoId.isNotEmpty) {
      try {
        final target = await _youtubeService.getAudioStreamTarget(
          matchedVideoId,
          preferMuxed: preferMuxed,
        );
        yield ResolvedAudio(
          url: target.url,
          sourceLabel: 'Stream via YT',
          headers: target.userAgent != null
              ? {'User-Agent': target.userAgent!}
              : null,
        );
      } catch (_) {}

      // Stage 2: Piped / Invidious audio stream
      final piped = await _resolveFromPipedOrInvidious(matchedVideoId);
      if (piped != null) {
        yield piped;
      }
    }

    // Stage 3: JioSaavn (DES decrypted + HTTP 200 validated)
    final saavn = await _resolveFromJioSaavn(song);
    if (saavn != null) {
      yield saavn;
    }

    // Stage 4: Deezer API (HTTP 200 validated)
    final deezer = await _resolveFromDeezer(song);
    if (deezer != null) {
      yield deezer;
    }
  }

  Future<ResolvedAudio?> _resolveFromPipedOrInvidious(String videoId) async {
    const pipedHosts = [
      'https://pipedapi.kavin.rocks',
      'https://pipedapi.moomoo.me',
      'https://api.piped.private.coffee',
    ];
    for (final host in pipedHosts) {
      try {
        final r = await _dio.get<Map<String, dynamic>>(
          '$host/streams/$videoId',
          options: Options(receiveTimeout: const Duration(seconds: 6)),
        );
        final audioStreams = (r.data?['audioStreams'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((s) => (s['url'] as String? ?? '').isNotEmpty)
            .toList();
        if (audioStreams.isNotEmpty) {
          audioStreams.sort(
            (a, b) => ((b['bitrate'] as num?)?.toInt() ?? 0)
                .compareTo((a['bitrate'] as num?)?.toInt() ?? 0),
          );
          final url = audioStreams.first['url'] as String;
          if (await _validateHttp200(url)) {
            return ResolvedAudio(url: url, sourceLabel: 'Stream via Piped');
          }
        }
      } catch (_) {}
    }

    const invidiousHosts = [
      'https://inv.nadeko.net',
      'https://invidious.nerdvpn.de',
      'https://yewtu.be',
    ];
    for (final host in invidiousHosts) {
      try {
        final r = await _dio.get<Map<String, dynamic>>(
          '$host/api/v1/videos/$videoId',
          options: Options(receiveTimeout: const Duration(seconds: 6)),
        );
        final formats = (r.data?['adaptiveFormats'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((f) =>
                (f['type'] as String? ?? '').startsWith('audio/') &&
                (f['url'] as String? ?? '').isNotEmpty)
            .toList();
        if (formats.isNotEmpty) {
          final url = formats.first['url'] as String;
          if (await _validateHttp200(url)) {
            return ResolvedAudio(url: url, sourceLabel: 'Stream via Invidious');
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<ResolvedAudio?> _resolveFromJioSaavn(SongModel song) async {
    try {
      final resp = await _dio.get<String>(
        'https://www.jiosaavn.com/api.php',
        queryParameters: {
          '__call': 'search.getResults',
          '_format': 'json',
          '_marker': '0',
          'cc': 'in',
          'includeMetaTags': '1',
          'q': '${song.cleanTitle} ${song.artist}',
        },
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final decoded = jsonDecode(resp.data ?? '{}') as Map<String, dynamic>;
      final results = decoded['results'] as List<dynamic>? ?? [];
      if (results.isEmpty) return null;

      final first = Map<String, dynamic>.from(results.first as Map);
      final songTitle = (first['song'] as String? ?? '').toLowerCase();
      final targetTitle = song.cleanTitle.toLowerCase();
      if (!songTitle.contains(targetTitle.split(' ').first)) {
        return null;
      }

      final moreInfo = first['more_info'] is Map
          ? Map<String, dynamic>.from(first['more_info'] as Map)
          : <String, dynamic>{};
      final encrypted = (first['encrypted_media_url'] ??
              moreInfo['encrypted_media_url'])
          as String?;

      if (encrypted != null && encrypted.isNotEmpty) {
        final decrypted = JioSaavnDecryptor.decryptUrl(encrypted);
        if (decrypted != null) {
          if (await _validateHttp200(decrypted)) {
            return ResolvedAudio(url: decrypted, sourceLabel: 'Stream via Saavn');
          }
          final fallback160 = decrypted.replaceAll('_320.mp4', '_160.mp4');
          if (await _validateHttp200(fallback160)) {
            return ResolvedAudio(
              url: fallback160,
              sourceLabel: 'Stream via Saavn',
            );
          }
        }
      }

      final previewUrl = first['media_preview_url'] as String?;
      if (previewUrl != null && previewUrl.isNotEmpty) {
        final hqUrl = previewUrl
            .replaceFirst('preview.saavncdn.com', 'aac.saavncdn.com')
            .replaceFirst('_96_p.mp4', '_320.mp4');
        if (await _validateHttp200(hqUrl)) {
          return ResolvedAudio(url: hqUrl, sourceLabel: 'Stream via Saavn');
        }
      }
    } catch (_) {}
    return null;
  }

  Future<ResolvedAudio?> _resolveFromDeezer(SongModel song) async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.deezer.com/search',
        queryParameters: {
          'q': '${song.cleanTitle} ${song.artist}',
          'limit': 3,
        },
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final data = resp.data?['data'] as List<dynamic>? ?? [];
      if (data.isEmpty) return null;
      final first = Map<String, dynamic>.from(data.first as Map);
      final preview = first['preview'] as String?;
      if (preview != null &&
          preview.isNotEmpty &&
          await _validateHttp200(preview)) {
        return ResolvedAudio(url: preview, sourceLabel: 'Stream via Deezer');
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _validateHttp200(String url) async {
    try {
      final resp = await _dio.get<List<int>>(
        url,
        options: Options(
          headers: {'Range': 'bytes=0-63'},
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      return resp.statusCode == 200 || resp.statusCode == 206;
    } catch (_) {
      return false;
    }
  }
}
