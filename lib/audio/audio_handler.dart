import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';
import '../data/models/song_model.dart';
import '../data/services/audio_resolver_service.dart';
import '../data/services/local_stream_proxy.dart';
import '../data/services/storage_service.dart';

enum RepeatModeState { off, all, one }

class ObsidianAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  final AudioResolverService _resolver;
  final StorageService _storage;
  final LocalAudioProxyServer _proxy;

  late final AndroidEqualizer _equalizer;
  late final AudioPlayer _player;

  final BehaviorSubject<List<SongModel>> _songQueueSubject =
      BehaviorSubject<List<SongModel>>.seeded([]);
  final BehaviorSubject<SongModel?> _currentSongSubject =
      BehaviorSubject<SongModel?>.seeded(null);
  final BehaviorSubject<bool> _shuffleSubject =
      BehaviorSubject<bool>.seeded(false);
  final BehaviorSubject<RepeatModeState> _repeatSubject =
      BehaviorSubject<RepeatModeState>.seeded(RepeatModeState.off);
  final BehaviorSubject<Duration?> _sleepTimerRemainingSubject =
      BehaviorSubject<Duration?>.seeded(null);
  final BehaviorSubject<bool> _sleepAfterCurrentSongSubject =
      BehaviorSubject<bool>.seeded(false);
  final BehaviorSubject<String?> _playbackErrorSubject =
      BehaviorSubject<String?>.seeded(null);
  final BehaviorSubject<String?> _streamSourceSubject =
      BehaviorSubject<String?>.seeded(null);

  int _currentIndex = -1;
  bool _isRecovering = false;
  int _consecutiveFailures = 0;
  Timer? _sleepTimer;
  double _preFadeVolume = 1.0;

  static const Map<String, List<double>> eqPresets = {
    'Flat': [0.0, 0.0, 0.0, 0.0, 0.0],
    'Bass Boost': [5.5, 4.0, 0.5, -0.5, 0.0],
    'Pop': [-1.5, 2.5, 4.5, 2.0, -1.0],
    'Rock': [4.0, 2.0, -1.5, 2.5, 4.5],
    'Acoustic': [2.5, 1.5, 1.0, 3.0, 2.5],
    'Vocal': [-2.0, -1.0, 4.0, 4.5, 1.5],
  };

  ObsidianAudioHandler(this._resolver, this._storage, this._proxy) {
    _equalizer = AndroidEqualizer();
    _player = AudioPlayer(
      audioPipeline: AudioPipeline(androidAudioEffects: [_equalizer]),
    );
    _init();
  }

  AudioPlayer get player => _player;
  AndroidEqualizer get equalizer => _equalizer;

  Stream<List<SongModel>> get songQueueStream => _songQueueSubject.stream;
  List<SongModel> get songQueue => _songQueueSubject.value;

  Stream<SongModel?> get currentSongStream => _currentSongSubject.stream;
  SongModel? get currentSong => _currentSongSubject.value;

  Stream<bool> get shuffleStream => _shuffleSubject.stream;
  bool get isShuffled => _shuffleSubject.value;

  Stream<RepeatModeState> get repeatStream => _repeatSubject.stream;
  RepeatModeState get repeatMode => _repeatSubject.value;

  Stream<Duration?> get sleepTimerRemainingStream =>
      _sleepTimerRemainingSubject.stream;
  Stream<bool> get sleepAfterCurrentSongStream =>
      _sleepAfterCurrentSongSubject.stream;
  Stream<String?> get playbackErrorStream => _playbackErrorSubject.stream;
  Stream<String?> get streamSourceStream => _streamSourceSubject.stream;

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    session.interruptionEventStream.listen((event) {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _player.setVolume(0.3);
            break;
          case AudioInterruptionType.pause:
          case AudioInterruptionType.unknown:
            pause();
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _player.setVolume(1.0);
            break;
          case AudioInterruptionType.pause:
            play();
            break;
          case AudioInterruptionType.unknown:
            break;
        }
      }
    });

    session.becomingNoisyEventStream.listen((_) {
      pause();
    });

    // Restore saved speed & pitch
    await _player.setSpeed(_storage.getPlaybackSpeed());
    await _player.setPitch(_storage.getPlaybackPitch());

    _player.playbackEventStream.listen(
      _broadcastState,
      onError: (Object error, StackTrace stackTrace) {
        _handlePlaybackError();
      },
    );

    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        _onTrackCompleted();
      }
    });
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentIndex >= 0 ? _currentIndex : null,
      ),
    );
  }

  Future<void> playQueue(List<SongModel> songs, {int initialIndex = 0}) async {
    if (songs.isEmpty) return;
    final clampedIndex = initialIndex.clamp(0, songs.length - 1);
    _songQueueSubject.add(List<SongModel>.from(songs));
    queue.add(songs.map(_toMediaItem).toList());
    await _loadAndPlayAtIndex(clampedIndex);
  }

  Future<void> playSingle(SongModel song) async {
    await playQueue([song], initialIndex: 0);
  }

  void addToQueue(SongModel song) {
    final updated = List<SongModel>.from(_songQueueSubject.value)..add(song);
    _songQueueSubject.add(updated);
    queue.add(updated.map(_toMediaItem).toList());
  }

  Future<void> removeFromQueue(int index) async {
    final list = List<SongModel>.from(_songQueueSubject.value);
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    _songQueueSubject.add(list);
    queue.add(list.map(_toMediaItem).toList());

    if (list.isEmpty) {
      _currentIndex = -1;
      _currentSongSubject.add(null);
      await stop();
      return;
    }

    if (index == _currentIndex) {
      final nextIdx = index.clamp(0, list.length - 1);
      await _loadAndPlayAtIndex(nextIdx);
    } else if (index < _currentIndex) {
      _currentIndex -= 1;
    }
  }

  void reorderQueue(int oldIndex, int newIndex) {
    final list = List<SongModel>.from(_songQueueSubject.value);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= list.length) return;

    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);

    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex -= 1;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex += 1;
    }

    _songQueueSubject.add(list);
    queue.add(list.map(_toMediaItem).toList());
  }

  Future<void> _loadAndPlayAtIndex(int index, {bool isRetry = false}) async {
    final list = _songQueueSubject.value;
    if (index < 0 || index >= list.length) return;

    _currentIndex = index;
    final song = list[index];
    _currentSongSubject.add(song);
    mediaItem.add(_toMediaItem(song));
    _playbackErrorSubject.add(null);

    try {
      await _player.setVolume(1.0);
      final downloaded = _storage.getDownloadedSong(song.id);
      if (downloaded?.localPath != null &&
          await File(downloaded!.localPath!).exists()) {
        _streamSourceSubject.add('Offline');
        await _player.setFilePath(downloaded.localPath!);
      } else if (song.localPath != null &&
          await File(song.localPath!).exists()) {
        _streamSourceSubject.add('Local');
        await _player.setFilePath(song.localPath!);
      } else {
        Object? lastPlayerError;
        bool loaded = false;
        await for (final candidate in _resolver.resolveStreamPipeline(
          song,
          preferMuxed: isRetry,
        )) {
          try {
            _streamSourceSubject.add(candidate.sourceLabel);
            final proxiedUrl = await _proxy.buildProxyUrl(
              candidate.url,
              userAgent: candidate.headers?['User-Agent'],
            );
            await _player.setAudioSource(
              AudioSource.uri(Uri.parse(proxiedUrl)),
            );
            loaded = true;
            break;
          } catch (e) {
            lastPlayerError = e;
          }
        }
        if (!loaded) {
          throw Exception(
            lastPlayerError ?? 'Semua sumber stream gagal untuk ${song.cleanTitle}',
          );
        }
      }

      await _player.play();
      _consecutiveFailures = 0;
      await _storage.addToHistory(song);
      await _storage.incrementArtistPlayCount(song.artist);
    } catch (e) {
      _consecutiveFailures++;
      if (_consecutiveFailures < 2 &&
          list.length > 1 &&
          _currentIndex + 1 < list.length) {
        await _loadAndPlayAtIndex(_currentIndex + 1, isRetry: true);
      } else {
        _consecutiveFailures = 0;
        _playbackErrorSubject.add('Gagal memutar "${song.cleanTitle}": $e');
        await _player.stop();
      }
    }
  }

  Future<void> _handlePlaybackError() async {
    if (_isRecovering) return;
    _isRecovering = true;
    try {
      final song = _currentSongSubject.value;
      if (song != null && song.localPath == null) {
        final pos = _player.position;
        await for (final candidate in _resolver.resolveStreamPipeline(
          song,
          preferMuxed: true,
        )) {
          try {
            _streamSourceSubject.add(candidate.sourceLabel);
            final proxiedUrl = await _proxy.buildProxyUrl(
              candidate.url,
              userAgent: candidate.headers?['User-Agent'],
            );
            await _player.setAudioSource(
              AudioSource.uri(Uri.parse(proxiedUrl)),
              initialPosition: pos,
            );
            await _player.play();
            _consecutiveFailures = 0;
            return;
          } catch (_) {}
        }
        await _autoSkipOnError();
      } else {
        await _autoSkipOnError();
      }
    } catch (e) {
      _consecutiveFailures++;
      if (_consecutiveFailures < 2) {
        await _autoSkipOnError();
      } else {
        _consecutiveFailures = 0;
        _playbackErrorSubject.add('Pemutaran terhenti: $e');
        await _player.stop();
      }
    } finally {
      _isRecovering = false;
    }
  }

  Future<void> _autoSkipOnError() async {
    final list = _songQueueSubject.value;
    if (list.length > 1 && _currentIndex + 1 < list.length) {
      await _loadAndPlayAtIndex(_currentIndex + 1, isRetry: true);
    }
  }

  Future<void> _onTrackCompleted() async {
    if (_sleepAfterCurrentSongSubject.value) {
      _sleepAfterCurrentSongSubject.add(false);
      await pause();
      return;
    }

    final mode = _repeatSubject.value;
    if (mode == RepeatModeState.one) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }

    await skipToNext();
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> skipToNext() async {
    final list = _songQueueSubject.value;
    if (list.isEmpty) return;

    int nextIndex;
    if (_shuffleSubject.value && list.length > 1) {
      nextIndex = (_currentIndex + 1 + DateTime.now().millisecond) % list.length;
      if (nextIndex == _currentIndex) {
        nextIndex = (_currentIndex + 1) % list.length;
      }
    } else if (_currentIndex + 1 < list.length) {
      nextIndex = _currentIndex + 1;
    } else if (_repeatSubject.value == RepeatModeState.all) {
      nextIndex = 0;
    } else {
      await pause();
      await seek(Duration.zero);
      return;
    }

    await _loadAndPlayAtIndex(nextIndex);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final list = _songQueueSubject.value;
    if (list.isEmpty) return;
    final prevIndex = (_currentIndex - 1 + list.length) % list.length;
    await _loadAndPlayAtIndex(prevIndex);
  }

  @override
  Future<void> skipToQueueItem(int index) => _loadAndPlayAtIndex(index);

  void toggleShuffle() {
    _shuffleSubject.add(!_shuffleSubject.value);
  }

  void cycleRepeatMode() {
    final current = _repeatSubject.value;
    final next = switch (current) {
      RepeatModeState.off => RepeatModeState.all,
      RepeatModeState.all => RepeatModeState.one,
      RepeatModeState.one => RepeatModeState.off,
    };
    _repeatSubject.add(next);
  }

  @override
  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    await _player.setSpeed(clamped);
    await _storage.setPlaybackSpeed(clamped);
  }

  Future<void> setPitch(double pitch) async {
    final clamped = pitch.clamp(0.5, 2.0);
    await _player.setPitch(clamped);
    await _storage.setPlaybackPitch(clamped);
  }

  Future<void> applyEqPreset(String presetName) async {
    final gains = eqPresets[presetName];
    if (gains == null) return;
    try {
      await _equalizer.setEnabled(true);
      final params = await _equalizer.parameters;
      final bands = params.bands;
      for (int i = 0; i < bands.length && i < gains.length; i++) {
        final clamped = gains[i].clamp(params.minDecibels, params.maxDecibels);
        await bands[i].setGain(clamped);
      }
      await _storage.setEqPreset(presetName);
    } catch (_) {
      // Equalizer may not be supported on non-Android or emulator audio sinks
    }
  }

  void startSleepTimer(Duration duration) {
    cancelSleepTimer();
    _sleepAfterCurrentSongSubject.add(false);
    _sleepTimerRemainingSubject.add(duration);
    _preFadeVolume = _player.volume;

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final current = _sleepTimerRemainingSubject.value;
      if (current == null) {
        timer.cancel();
        return;
      }
      final next = current - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        timer.cancel();
        _sleepTimerRemainingSubject.add(null);
        await pause();
        await _player.setVolume(_preFadeVolume);
      } else {
        _sleepTimerRemainingSubject.add(next);
        if (next.inSeconds <= 5) {
          final fadeVol = (_preFadeVolume * (next.inSeconds / 5.0)).clamp(0.0, 1.0);
          await _player.setVolume(fadeVol);
        }
      }
    });
  }

  void setSleepAfterCurrentSong(bool enabled) {
    if (enabled) {
      cancelSleepTimer();
    }
    _sleepAfterCurrentSongSubject.add(enabled);
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerRemainingSubject.add(null);
    _sleepAfterCurrentSongSubject.add(false);
    _player.setVolume(1.0);
  }

  MediaItem _toMediaItem(SongModel song) {
    return MediaItem(
      id: song.id,
      title: song.cleanTitle,
      artist: song.artist,
      album: song.album ?? 'Obsidian Music',
      duration: song.duration,
      artUri: song.thumbnailUrl != null ? Uri.tryParse(song.thumbnailUrl!) : null,
    );
  }
}
