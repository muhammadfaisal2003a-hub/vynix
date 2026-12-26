import 'dart:convert';
import 'package:dio/dio.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';

class SpotifyService {
  final Dio _dio;

  SpotifyService(this._dio);

  /// Searches music catalog (tracks, artists, HD album art) via Deezer + iTunes
  /// public catalog endpoints without requiring user API keys.
  Future<List<SongModel>> searchCatalog(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    // Primary: Deezer public catalog (1000x1000 HD album art)
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.deezer.com/search',
        queryParameters: {'q': q, 'limit': limit},
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final items = resp.data?['data'] as List<dynamic>? ?? [];
      if (items.isNotEmpty) {
        return items.map((raw) {
          final map = Map<String, dynamic>.from(raw as Map);
          final artist = Map<String, dynamic>.from(
            (map['artist'] as Map?) ?? {},
          );
          final album = Map<String, dynamic>.from(
            (map['album'] as Map?) ?? {},
          );
          final title = map['title_short'] as String? ??
              map['title'] as String? ??
              'Unknown Track';
          final artistName = artist['name'] as String? ?? 'Unknown Artist';
          final art = album['cover_xl'] as String? ??
              album['cover_big'] as String? ??
              album['cover_medium'] as String?;
          final durationSec = (map['duration'] as num?)?.toInt() ?? 180;

          return SongModel(
            id: 'sp_${map['id']}',
            title: title,
            cleanTitle: title,
            artist: artistName,
            album: album['title'] as String?,
            thumbnailUrl: art,
            durationMs: durationSec * 1000,
            sourceType: SongSourceType.spotify,
          );
        }).toList();
      }
    } catch (_) {}

    // Fallback: iTunes Search API (600x600 HD album art)
    final itunesResp = await _dio.get<String>(
      'https://itunes.apple.com/search',
      queryParameters: {'term': q, 'entity': 'song', 'limit': limit},
      options: Options(receiveTimeout: const Duration(seconds: 8)),
    );
    final decoded = jsonDecode(itunesResp.data ?? '{}') as Map<String, dynamic>;
    final results = decoded['results'] as List<dynamic>? ?? [];
    return results.map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      final art100 = map['artworkUrl100'] as String? ?? '';
      final artHd = art100.replaceAll('100x100bb', '600x600bb');
      final title = map['trackName'] as String? ?? 'Unknown Track';
      final artist = map['artistName'] as String? ?? 'Unknown Artist';
      return SongModel(
        id: 'sp_it_${map['trackId']}',
        title: title,
        cleanTitle: title,
        artist: artist,
        album: map['collectionName'] as String?,
        thumbnailUrl: artHd.isNotEmpty ? artHd : null,
        durationMs: (map['trackTimeMillis'] as num?)?.toInt() ?? 180000,
        sourceType: SongSourceType.spotify,
      );
    }).toList();
  }

  bool isSpotifyPlaylistUrl(String url) {
    return url.contains('open.spotify.com/playlist/') ||
        url.startsWith('spotify:playlist:');
  }

  String? _extractPlaylistId(String url) {
    if (url.startsWith('spotify:playlist:')) {
      return url.split(':').last.trim();
    }
    final match = RegExp(r'playlist/([a-zA-Z0-9]+)').firstMatch(url);
    return match?.group(1);
  }

  /// Imports a public Spotify playlist by parsing Spotify's embed __NEXT_DATA__
  /// payload (up to 100 tracks with title, artist, and duration).
  Future<PlaylistModel> importPublicPlaylist(String url) async {
    final playlistId = _extractPlaylistId(url.trim());
    if (playlistId == null || playlistId.isEmpty) {
      throw Exception('URL playlist Spotify tidak valid.');
    }

    final resp = await _dio.get<String>(
      'https://open.spotify.com/embed/playlist/$playlistId',
      options: Options(receiveTimeout: const Duration(seconds: 12)),
    );
    final html = resp.data ?? '';
    final match = RegExp(
      r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);

    if (match == null) {
      throw Exception('Playlist Spotify bersifat privat atau tidak ditemukan.');
    }

    final json = jsonDecode(match.group(1)!) as Map<String, dynamic>;
    final entity = json['props']?['pageProps']?['state']?['data']?['entity']
        as Map<String, dynamic>?;
    if (entity == null) {
      throw Exception('Data playlist Spotify kosong.');
    }

    final playlistName =
        entity['name'] as String? ?? entity['title'] as String? ?? 'Spotify Playlist';
    final coverSources =
        (entity['visualIdentity']?['image'] as List<dynamic>? ??
                entity['coverArt']?['sources'] as List<dynamic>? ??
                [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final playlistArt =
        coverSources.isNotEmpty ? coverSources.first['url'] as String? : null;

    final trackList = (entity['trackList'] as List<dynamic>? ?? []);
    final rawEntries = trackList.map((raw) {
      final t = Map<String, dynamic>.from(raw as Map);
      final title = t['title'] as String? ?? 'Unknown Track';
      final subtitle = (t['subtitle'] as String? ?? 'Unknown Artist')
          .replaceAll('\u00A0', ' ');
      final durationMs = (t['duration'] as num?)?.toInt() ?? 180000;
      final uri = t['uri'] as String? ?? title;
      return (
        id: 'sp_${uri.split(':').last}',
        title: title,
        artist: subtitle,
        durationMs: durationMs,
      );
    }).toList();

    // Resolve each track's real HD album art via iTunes Search API (never reuse playlist collage)
    final songs = <SongModel>[];
    const batchSize = 6;
    for (int i = 0; i < rawEntries.length; i += batchSize) {
      final batch = rawEntries.skip(i).take(batchSize).toList();
      final resolvedBatch = await Future.wait(
        batch.map((item) async {
          final trackArt = await _resolveTrackArtwork(item.title, item.artist);
          return SongModel(
            id: item.id,
            title: item.title,
            cleanTitle: item.title,
            artist: item.artist,
            thumbnailUrl: trackArt,
            durationMs: item.durationMs,
            sourceType: SongSourceType.spotify,
          );
        }),
      );
      songs.addAll(resolvedBatch);
    }

    return PlaylistModel(
      id: 'pl_sp_${playlistId}_${DateTime.now().millisecondsSinceEpoch}',
      name: playlistName,
      sourceUrl: url.trim(),
      thumbnailUrl: playlistArt,
      songs: songs,
      createdAt: DateTime.now(),
    );
  }

  Future<String?> _resolveTrackArtwork(String title, String artist) async {
    try {
      final firstArtist = artist.split(',').first.trim();
      final resp = await _dio.get<String>(
        'https://itunes.apple.com/search',
        queryParameters: {
          'term': '$title $firstArtist',
          'entity': 'song',
          'limit': 1,
        },
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
      final decoded = jsonDecode(resp.data ?? '{}') as Map<String, dynamic>;
      final results = decoded['results'] as List<dynamic>? ?? [];
      if (results.isNotEmpty) {
        final art100 = (results.first as Map)['artworkUrl100'] as String? ?? '';
        if (art100.isNotEmpty) {
          return art100.replaceAll('100x100bb', '600x600bb');
        }
      }
    } catch (_) {}

    try {
      final firstArtist = artist.split(',').first.trim();
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.deezer.com/search',
        queryParameters: {'q': '$title $firstArtist', 'limit': 1},
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
      final items = resp.data?['data'] as List<dynamic>? ?? [];
      if (items.isNotEmpty) {
        final album = Map<String, dynamic>.from(
          ((items.first as Map)['album'] as Map?) ?? {},
        );
        return album['cover_xl'] as String? ?? album['cover_big'] as String?;
      }
    } catch (_) {}

    return null;
  }
}
