import 'package:on_audio_query/on_audio_query.dart' as oaq;
import 'package:permission_handler/permission_handler.dart';
import '../models/song_model.dart';

class LocalAudioService {
  final oaq.OnAudioQuery _audioQuery = oaq.OnAudioQuery();

  Future<bool> requestPermission() async {
    final audioStatus = await Permission.audio.request();
    if (audioStatus.isGranted) return true;
    final storageStatus = await Permission.storage.request();
    return storageStatus.isGranted;
  }

  Future<List<SongModel>> scanLocalAudio() async {
    final granted = await requestPermission();
    if (!granted) return [];

    final deviceSongs = await _audioQuery.querySongs(
      sortType: oaq.SongSortType.DATE_ADDED,
      orderType: oaq.OrderType.DESC_OR_GREATER,
      uriType: oaq.UriType.EXTERNAL,
      ignoreCase: true,
    );

    return deviceSongs
        .where((s) => (s.isMusic ?? true) && s.data.isNotEmpty)
        .map((s) {
          final ext = s.fileExtension.toLowerCase();
          if (ext != 'mp3' && ext != 'm4a' && ext != 'flac' && ext != 'aac' && ext != 'wav') {
            return null;
          }
          return SongModel(
            id: 'local_${s.id}',
            title: s.title,
            cleanTitle: s.title,
            artist: (s.artist == null || s.artist == '<unknown>')
                ? 'Unknown Artist'
                : s.artist!,
            album: s.album,
            durationMs: s.duration ?? 0,
            sourceType: SongSourceType.local,
            localPath: s.data,
          );
        })
        .whereType<SongModel>()
        .toList();
  }
}
