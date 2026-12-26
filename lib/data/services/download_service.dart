import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../models/song_model.dart';
import 'storage_service.dart';
import 'youtube_service.dart';

class DownloadService {
  final Dio _dio;
  final YouTubeService _youtubeService;
  final StorageService _storage;

  DownloadService(this._dio, this._youtubeService, this._storage);

  Future<Directory> _getDownloadsDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDir.path}/downloads');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<SongModel> downloadSong(
    SongModel song, {
    void Function(double progress)? onProgress,
  }) async {
    String? videoId = song.youtubeId;
    if (videoId == null || videoId.isEmpty) {
      if (song.id.startsWith('yt_')) {
        videoId = song.id.replaceFirst('yt_', '');
      } else {
        final matches = await _youtubeService.search(
          '${song.cleanTitle} ${song.artist} official audio',
          limit: 3,
        );
        if (matches.isNotEmpty) {
          videoId = matches.first.youtubeId;
        }
      }
    }
    if (videoId == null || videoId.isEmpty) {
      throw Exception('Sumber unduhan tidak ditemukan untuk ${song.cleanTitle}');
    }
    final target = await _youtubeService.getAudioDownloadTarget(videoId);
    final dir = await _getDownloadsDir();
    final filePath = '${dir.path}/$videoId.m4a';
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }

    try {
      await _downloadChunked(
        url: target.url,
        totalBytes: target.totalBytes,
        file: file,
        userAgent: target.userAgent,
        onProgress: onProgress,
      );
    } catch (_) {
      if (await file.exists()) {
        await file.delete();
      }
      await _dio.download(
        target.url,
        filePath,
        options: Options(
          headers: target.userAgent != null
              ? {'User-Agent': target.userAgent!}
              : null,
          receiveTimeout: const Duration(minutes: 5),
        ),
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            onProgress(received / total);
          }
        },
      );
    }

    final offlineSong = song.copyWith(
      sourceType: SongSourceType.downloaded,
      localPath: filePath,
    );
    await _storage.saveDownloadedSong(offlineSong);
    return offlineSong;
  }

  Future<void> _downloadChunked({
    required String url,
    required int totalBytes,
    required File file,
    String? userAgent,
    void Function(double progress)? onProgress,
  }) async {
    if (totalBytes <= 0) {
      throw Exception('Unknown totalBytes');
    }
    final sink = file.openWrite();
    const chunkSize = 1024 * 1024; // 1 MB
    int offset = 0;
    try {
      while (offset < totalBytes) {
        final end = (offset + chunkSize - 1 < totalBytes - 1)
            ? offset + chunkSize - 1
            : totalBytes - 1;
        final sep = url.contains('?') ? '&' : '?';
        final chunkUrl = '$url${sep}range=$offset-$end';
        final resp = await _dio.get<List<int>>(
          chunkUrl,
          options: Options(
            headers: userAgent != null ? {'User-Agent': userAgent} : null,
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(minutes: 2),
          ),
        );
        final data = resp.data;
        if (data == null || data.isEmpty) {
          throw Exception('Empty chunk received');
        }
        sink.add(data);
        offset += data.length;
        if (onProgress != null) {
          onProgress((offset / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> deleteDownloadedSong(SongModel song) async {
    if (song.localPath != null) {
      final file = File(song.localPath!);
      if (await file.exists()) {
        await file.delete();
      }
    }
    await _storage.removeDownloadedSong(song.id);
  }
}
