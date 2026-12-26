import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import '../audio/audio_handler.dart';
import '../core/di/service_locator.dart';
import '../core/theme/app_theme.dart';
import '../data/models/playlist_model.dart';
import '../data/models/song_model.dart';
import '../data/services/local_audio_service.dart';
import '../data/services/lyrics_service.dart';
import '../data/services/storage_service.dart';
import '../data/services/youtube_service.dart';

final audioHandlerProvider = Provider<ObsidianAudioHandler>(
  (_) => sl<ObsidianAudioHandler>(),
);

final storageProvider = Provider<StorageService>(
  (_) => sl<StorageService>(),
);

final currentSongProvider = StreamProvider<SongModel?>((ref) {
  return ref.watch(audioHandlerProvider).currentSongStream;
});

final songQueueProvider = StreamProvider<List<SongModel>>((ref) {
  return ref.watch(audioHandlerProvider).songQueueStream;
});

final isPlayingProvider = StreamProvider<bool>((ref) {
  return ref.watch(audioHandlerProvider).player.playingStream;
});

final positionProvider = StreamProvider<Duration>((ref) {
  return ref.watch(audioHandlerProvider).player.positionStream;
});

final durationProvider = StreamProvider<Duration?>((ref) {
  return ref.watch(audioHandlerProvider).player.durationStream;
});

final shuffleProvider = StreamProvider<bool>((ref) {
  return ref.watch(audioHandlerProvider).shuffleStream;
});

final repeatModeProvider = StreamProvider<RepeatModeState>((ref) {
  return ref.watch(audioHandlerProvider).repeatStream;
});

final sleepTimerProvider = StreamProvider<Duration?>((ref) {
  return ref.watch(audioHandlerProvider).sleepTimerRemainingStream;
});

final playbackErrorProvider = StreamProvider<String?>((ref) {
  return ref.watch(audioHandlerProvider).playbackErrorStream;
});

final streamSourceProvider = StreamProvider<String?>((ref) {
  return ref.watch(audioHandlerProvider).streamSourceStream;
});

final adaptiveColorProvider = FutureProvider<Color>((ref) async {
  final song = ref.watch(currentSongProvider).value;
  final url = song?.thumbnailUrl;
  if (url == null || url.isEmpty) {
    return AppColors.midnightTeal;
  }
  try {
    final palette = await PaletteGenerator.fromImageProvider(
      NetworkImage(url),
      size: const Size(100, 100),
      maximumColorCount: 8,
    );
    final raw = palette.dominantColor?.color ??
        palette.vibrantColor?.color ??
        AppColors.midnightTeal;
    return AppColors.sanitizeAdaptiveColor(raw);
  } catch (_) {
    return AppColors.midnightTeal;
  }
});

final currentLyricsProvider = FutureProvider<LyricsResult>((ref) async {
  final song = ref.watch(currentSongProvider).value;
  if (song == null) return const LyricsResult();
  return sl<LyricsService>().fetchLyrics(
    trackName: song.cleanTitle,
    artistName: song.artist,
    duration: song.duration,
  );
});

class NewReleasesNotifier extends AsyncNotifier<List<SongModel>> {
  @override
  Future<List<SongModel>> build() {
    return sl<YouTubeService>().fetchNewReleasesRadar();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => sl<YouTubeService>().fetchNewReleasesRadar(forceRefresh: true),
    );
  }
}

final newReleasesProvider =
    AsyncNotifierProvider<NewReleasesNotifier, List<SongModel>>(
  NewReleasesNotifier.new,
);

class LibraryRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final libraryRevisionProvider = NotifierProvider<LibraryRevisionNotifier, int>(
  LibraryRevisionNotifier.new,
);

final playlistsProvider = Provider<List<PlaylistModel>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getPlaylists();
});

final downloadedSongsProvider = Provider<List<SongModel>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getDownloadedSongs();
});

final likedSongsProvider = Provider<List<SongModel>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getLikedSongs();
});

final historyProvider = Provider<List<SongModel>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getHistory();
});

final followedArtistsProvider = Provider<List<String>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getFollowedArtists();
});

final topArtistsProvider = Provider<List<String>>((ref) {
  ref.watch(libraryRevisionProvider);
  return sl<StorageService>().getTopArtists();
});

final localSongsProvider = FutureProvider<List<SongModel>>((ref) async {
  ref.watch(libraryRevisionProvider);
  return sl<LocalAudioService>().scanLocalAudio();
});

final downloadProgressProvider =
    NotifierProvider<DownloadProgressNotifier, Map<String, double>>(
  DownloadProgressNotifier.new,
);

class DownloadProgressNotifier extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => {};

  void setProgress(String songId, double? progress) {
    final next = Map<String, double>.from(state);
    if (progress == null) {
      next.remove(songId);
    } else {
      next[songId] = progress;
    }
    state = next;
  }
}
