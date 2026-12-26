import 'package:dio/dio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../core/utils/metadata_cleaner.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';
import 'storage_service.dart';

class YouTubeService {
  final YoutubeExplode _yt = YoutubeExplode();
  final StorageService _storage;
  final Dio _dio;

  YouTubeService(this._storage, this._dio);

  Future<List<SongModel>> search(String query, {int limit = 20}) async {
    if (query.trim().isEmpty) return [];
    final results = await _yt.search.search(query.trim());
    final songs = <SongModel>[];

    for (final video in results.take(limit)) {
      final parsed = MetadataCleaner.parse(
        rawTitle: video.title,
        fallbackArtist: video.author,
      );
      songs.add(
        SongModel(
          id: 'yt_${video.id.value}',
          title: video.title,
          cleanTitle: parsed.title,
          artist: parsed.artist,
          thumbnailUrl: video.thumbnails.highResUrl,
          durationMs: (video.duration ?? const Duration(minutes: 3)).inMilliseconds,
          sourceType: SongSourceType.youtube,
          youtubeId: video.id.value,
          releaseDate: video.uploadDate,
        ),
      );
    }
    return songs;
  }

  Future<PlaylistModel> importPlaylist(String url) async {
    final playlistId = PlaylistId.parsePlaylistId(url.trim());
    final playlist = await _yt.playlists.get(playlistId);
    final songs = <SongModel>[];

    await for (final video in _yt.playlists.getVideos(playlist.id)) {
      final parsed = MetadataCleaner.parse(
        rawTitle: video.title,
        fallbackArtist: video.author,
      );
      songs.add(
        SongModel(
          id: 'yt_${video.id.value}',
          title: video.title,
          cleanTitle: parsed.title,
          artist: parsed.artist,
          thumbnailUrl: video.thumbnails.highResUrl,
          durationMs: (video.duration ?? const Duration(minutes: 3)).inMilliseconds,
          sourceType: SongSourceType.youtube,
          youtubeId: video.id.value,
          releaseDate: video.uploadDate,
        ),
      );
    }

    return PlaylistModel(
      id: 'pl_${playlist.id.value}_${DateTime.now().millisecondsSinceEpoch}',
      name: playlist.title,
      sourceUrl: url.trim(),
      thumbnailUrl: songs.isNotEmpty ? songs.first.thumbnailUrl : null,
      songs: songs,
      createdAt: DateTime.now(),
    );
  }

  Future<({String url, int totalBytes, String? userAgent})?> _fetchViaInnertube(
    String videoId, {
    bool preferMuxed = false,
  }) async {
    final clientConfigs = [
      {
        'userAgent':
            'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
        'client': {
          'clientName': 'IOS',
          'clientVersion': '20.10.4',
          'deviceMake': 'Apple',
          'deviceModel': 'iPhone16,2',
          'hl': 'en',
          'gl': 'US',
        },
      },
      {
        'userAgent':
            'com.google.android.apps.youtube.vr.oculus/1.57.29 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1)',
        'client': {
          'clientName': 'ANDROID_VR',
          'clientVersion': '1.57.29',
          'androidSdkVersion': 32,
          'hl': 'en',
          'gl': 'US',
        },
      },
      {
        'userAgent':
            'com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip',
        'client': {
          'clientName': 'ANDROID',
          'clientVersion': '20.10.38',
          'androidSdkVersion': 30,
          'hl': 'en',
          'gl': 'US',
        },
      },
    ];

    for (final cfg in clientConfigs) {
      try {
        final ua = cfg['userAgent'] as String;
        final resp = await _dio.post<Map<String, dynamic>>(
          'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': ua,
            },
            receiveTimeout: const Duration(seconds: 10),
          ),
          data: {
            'videoId': videoId,
            'context': {'client': cfg['client']},
          },
        );

        final data = resp.data;
        if (data == null) continue;
        final status = data['playabilityStatus']?['status'] as String?;
        if (status != 'OK') continue;

        final streamingData = data['streamingData'] as Map<String, dynamic>?;
        if (streamingData == null) continue;

        final adaptive = (streamingData['adaptiveFormats'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((f) => f['url'] != null)
            .toList();
        final muxed = (streamingData['formats'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((f) => f['url'] != null)
            .toList();

        if (preferMuxed && muxed.isNotEmpty) {
          final best = muxed.first;
          return (
            url: best['url'] as String,
            totalBytes: int.tryParse('${best['contentLength'] ?? 0}') ?? 0,
            userAgent: ua,
          );
        }

        final mp4Audio = adaptive
            .where((f) => (f['mimeType'] as String? ?? '').startsWith('audio/mp4'))
            .toList()
          ..sort((a, b) =>
              ((b['bitrate'] as num?)?.toInt() ?? 0)
                  .compareTo((a['bitrate'] as num?)?.toInt() ?? 0));

        if (mp4Audio.isNotEmpty) {
          final best = mp4Audio.first;
          return (
            url: best['url'] as String,
            totalBytes: int.tryParse('${best['contentLength'] ?? 0}') ?? 0,
            userAgent: ua,
          );
        }

        final anyAudio = adaptive
            .where((f) => (f['mimeType'] as String? ?? '').startsWith('audio/'))
            .toList()
          ..sort((a, b) =>
              ((b['bitrate'] as num?)?.toInt() ?? 0)
                  .compareTo((a['bitrate'] as num?)?.toInt() ?? 0));
        if (anyAudio.isNotEmpty) {
          final best = anyAudio.first;
          return (
            url: best['url'] as String,
            totalBytes: int.tryParse('${best['contentLength'] ?? 0}') ?? 0,
            userAgent: ua,
          );
        }

        if (muxed.isNotEmpty) {
          final best = muxed.first;
          return (
            url: best['url'] as String,
            totalBytes: int.tryParse('${best['contentLength'] ?? 0}') ?? 0,
            userAgent: ua,
          );
        }
      } catch (_) {}
    }
    return null;
  }

  Future<({String url, int totalBytes, String? userAgent})> getAudioDownloadTarget(
    String videoId,
  ) async {
    final direct = await _fetchViaInnertube(videoId);
    if (direct != null) return direct;

    final clientGroups = [
      [YoutubeApiClient.ios],
      [YoutubeApiClient.androidVr],
      [YoutubeApiClient.android],
      [YoutubeApiClient.androidSdkless],
    ];

    Object? lastError;
    for (final clients in clientGroups) {
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(videoId, ytClients: clients)
            .timeout(const Duration(seconds: 12));

        final mp4Audio = manifest.audioOnly
            .where((s) => s.container.name.toLowerCase() == 'mp4')
            .toList();
        if (mp4Audio.isNotEmpty) {
          mp4Audio.sort(
            (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
          );
          return (
            url: mp4Audio.first.url.toString(),
            totalBytes: mp4Audio.first.size.totalBytes,
            userAgent: null,
          );
        }
        if (manifest.audioOnly.isNotEmpty) {
          final best = manifest.audioOnly.withHighestBitrate();
          return (
            url: best.url.toString(),
            totalBytes: best.size.totalBytes,
            userAgent: null,
          );
        }
        if (manifest.muxed.isNotEmpty) {
          final best = manifest.muxed.withHighestBitrate();
          return (
            url: best.url.toString(),
            totalBytes: best.size.totalBytes,
            userAgent: null,
          );
        }
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('Tidak dapat mengambil stream unduhan ($lastError)');
  }

  Future<({String url, String? userAgent})> getAudioStreamTarget(
    String videoId, {
    bool preferMuxed = false,
  }) async {
    final direct = await _fetchViaInnertube(videoId, preferMuxed: preferMuxed);
    if (direct != null) {
      return (url: direct.url, userAgent: direct.userAgent);
    }

    final clientGroups = [
      [YoutubeApiClient.ios],
      [YoutubeApiClient.androidVr],
      [YoutubeApiClient.android],
      [YoutubeApiClient.androidSdkless],
    ];

    Object? lastError;
    for (final clients in clientGroups) {
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(videoId, ytClients: clients)
            .timeout(const Duration(seconds: 12));

        if (preferMuxed && manifest.muxed.isNotEmpty) {
          return (
            url: manifest.muxed.withHighestBitrate().url.toString(),
            userAgent: null,
          );
        }

        final mp4Audio = manifest.audioOnly
            .where((s) => s.container.name.toLowerCase() == 'mp4')
            .toList();
        if (mp4Audio.isNotEmpty) {
          mp4Audio.sort(
            (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
          );
          return (url: mp4Audio.first.url.toString(), userAgent: null);
        }
        if (manifest.audioOnly.isNotEmpty) {
          return (
            url: manifest.audioOnly.withHighestBitrate().url.toString(),
            userAgent: null,
          );
        }
        if (manifest.muxed.isNotEmpty) {
          return (
            url: manifest.muxed.withHighestBitrate().url.toString(),
            userAgent: null,
          );
        }
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('Tidak dapat mengambil stream audio ($lastError)');
  }

  Future<List<SongModel>> fetchNewReleasesRadar({bool forceRefresh = false}) async {
    if (!forceRefresh && _storage.isNewReleasesCacheValid()) {
      final cached = _storage.getCachedNewReleases();
      if (cached.isNotEmpty) return cached;
    }

    final topArtists = _storage.getTopArtists(limit: 10);
    final followed = _storage.getFollowedArtists();
    final combinedArtists = <String>{...followed, ...topArtists}.take(10).toList();

    if (combinedArtists.isEmpty) {
      return [];
    }

    final collected = <SongModel>[];
    final seenIds = <String>{};

    for (final artist in combinedArtists) {
      try {
        final query = '$artist official audio OR official music video';
        final results = await _yt.search.search(query);
        final candidates = results.take(5).toList();
        candidates.sort((a, b) {
          final da = a.uploadDate ?? DateTime(2000);
          final db = b.uploadDate ?? DateTime(2000);
          return db.compareTo(da);
        });

        for (final video in candidates.take(2)) {
          if (seenIds.contains(video.id.value)) continue;
          seenIds.add(video.id.value);

          final parsed = MetadataCleaner.parse(
            rawTitle: video.title,
            fallbackArtist: artist,
          );
          collected.add(
            SongModel(
              id: 'yt_${video.id.value}',
              title: video.title,
              cleanTitle: parsed.title,
              artist: parsed.artist,
              thumbnailUrl: video.thumbnails.highResUrl,
              durationMs:
                  (video.duration ?? const Duration(minutes: 3)).inMilliseconds,
              sourceType: SongSourceType.youtube,
              youtubeId: video.id.value,
              releaseDate: video.uploadDate,
              isNewRelease: true,
            ),
          );
        }
      } catch (_) {
        // Skip failing artist query without breaking the radar
      }
    }

    collected.sort((a, b) {
      final da = a.releaseDate ?? DateTime(2000);
      final db = b.releaseDate ?? DateTime(2000);
      return db.compareTo(da);
    });

    await _storage.saveNewReleasesCache(collected);
    return collected;
  }

  void dispose() {
    _yt.close();
  }
}
