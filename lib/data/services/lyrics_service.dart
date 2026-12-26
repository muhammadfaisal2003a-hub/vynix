import 'package:dio/dio.dart';
import '../models/lyric_line.dart';

class LyricsResult {
  final List<LyricLine> syncedLines;
  final String? plainLyrics;

  const LyricsResult({
    this.syncedLines = const [],
    this.plainLyrics,
  });

  bool get hasSynced => syncedLines.isNotEmpty;
  bool get isEmpty => syncedLines.isEmpty && (plainLyrics == null || plainLyrics!.isEmpty);
}

class LyricsService {
  final Dio _dio;

  LyricsService(this._dio);

  static final RegExp _lrcLineRegex = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)');

  Future<LyricsResult> fetchLyrics({
    required String trackName,
    required String artistName,
    required Duration duration,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://lrclib.net/api/get',
        queryParameters: {
          'track_name': trackName,
          'artist_name': artistName,
          'duration': duration.inSeconds > 0 ? duration.inSeconds : 180,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 8),
          sendTimeout: const Duration(seconds: 8),
        ),
      );
      final data = response.data;
      if (data != null) {
        return _parseLrcResponse(data);
      }
    } catch (_) {
      // Fall back to search endpoint below
    }

    try {
      final searchResp = await _dio.get<List<dynamic>>(
        'https://lrclib.net/api/search',
        queryParameters: {
          'q': '$artistName $trackName',
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 8),
          sendTimeout: const Duration(seconds: 8),
        ),
      );
      final items = searchResp.data;
      if (items != null && items.isNotEmpty) {
        final first = Map<String, dynamic>.from(items.first as Map);
        return _parseLrcResponse(first);
      }
    } catch (_) {
      // Ignore network/not-found errors
    }

    return const LyricsResult();
  }

  LyricsResult _parseLrcResponse(Map<String, dynamic> data) {
    final syncedRaw = data['syncedLyrics'] as String?;
    final plainRaw = data['plainLyrics'] as String?;
    final lines = <LyricLine>[];

    if (syncedRaw != null && syncedRaw.isNotEmpty) {
      for (final rawLine in syncedRaw.split('\n')) {
        final match = _lrcLineRegex.firstMatch(rawLine.trim());
        if (match != null) {
          final minutes = int.tryParse(match.group(1) ?? '0') ?? 0;
          final seconds = int.tryParse(match.group(2) ?? '0') ?? 0;
          final fracStr = match.group(3) ?? '0';
          final millis = fracStr.length == 2
              ? (int.tryParse(fracStr) ?? 0) * 10
              : (int.tryParse(fracStr) ?? 0);
          final text = (match.group(4) ?? '').trim();
          if (text.isNotEmpty) {
            lines.add(
              LyricLine(
                timestamp: Duration(
                  minutes: minutes,
                  seconds: seconds,
                  milliseconds: millis,
                ),
                text: text,
              ),
            );
          }
        }
      }
    }

    return LyricsResult(syncedLines: lines, plainLyrics: plainRaw);
  }
}
