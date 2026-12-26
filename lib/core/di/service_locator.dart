import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import '../../audio/audio_handler.dart';
import '../../data/services/audio_resolver_service.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/download_service.dart';
import '../../data/services/local_audio_service.dart';
import '../../data/services/local_stream_proxy.dart';
import '../../data/services/lyrics_service.dart';
import '../../data/services/spotify_service.dart';
import '../../data/services/storage_service.dart';
import '../../data/services/update_service.dart';
import '../../data/services/youtube_service.dart';

final sl = GetIt.instance;

Future<void> setupServiceLocator() async {
  final storage = StorageService();
  await storage.init();
  sl.registerSingleton<StorageService>(storage);

  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  sl.registerSingleton<Dio>(dio);

  final ytService = YouTubeService(storage, dio);
  sl.registerSingleton<YouTubeService>(ytService);
  sl.registerSingleton<SpotifyService>(SpotifyService(dio));

  final resolver = AudioResolverService(ytService, dio);
  sl.registerSingleton<AudioResolverService>(resolver);

  sl.registerSingleton<LyricsService>(LyricsService(dio));
  sl.registerSingleton<DownloadService>(DownloadService(dio, ytService, storage));
  sl.registerSingleton<LocalAudioService>(LocalAudioService());
  sl.registerSingleton<BackupService>(BackupService(storage));
  sl.registerSingleton<UpdateService>(UpdateService(dio));

  final proxy = LocalAudioProxyServer();
  await proxy.start();
  sl.registerSingleton<LocalAudioProxyServer>(proxy);

  final audioHandler = await AudioService.init(
    builder: () => ObsidianAudioHandler(resolver, storage, proxy),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.mfaisal.music.obsidian_music.audio',
      androidNotificationChannelName: 'Obsidian Music Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  sl.registerSingleton<ObsidianAudioHandler>(audioHandler);
}
