import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../audio/audio_handler.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/lyric_line.dart';
import '../../data/models/song_model.dart';
import '../../data/services/download_service.dart';
import '../../data/services/storage_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/adaptive_mesh_background.dart';
import '../widgets/glass_container.dart';
import '../widgets/lyric_card_sheet.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  final GlobalKey _shareCardKey = GlobalKey();
  final ScrollController _lyricsScrollController = ScrollController();
  late final AnimationController _waveController;

  int _activeTab = 0;
  int _lastActiveLyricIndex = -1;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _lyricsScrollController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() => _activeTab = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final song = ref.watch(currentSongProvider).value;
    final isPlaying = ref.watch(isPlayingProvider).value ?? false;
    final position = ref.watch(positionProvider).value ?? Duration.zero;
    final totalDuration =
        ref.watch(durationProvider).value ?? song?.duration ?? Duration.zero;
    final isShuffled = ref.watch(shuffleProvider).value ?? false;
    final repeatMode =
        ref.watch(repeatModeProvider).value ?? RepeatModeState.off;
    final sleepRemaining = ref.watch(sleepTimerProvider).value;
    final streamSource = ref.watch(streamSourceProvider).value;
    final handler = ref.read(audioHandlerProvider);

    if (isPlaying && !_waveController.isAnimating) {
      _waveController.repeat();
    } else if (!isPlaying && _waveController.isAnimating) {
      _waveController.stop();
    }

    return Scaffold(
      backgroundColor: AppColors.obsidianBlack,
      body: AdaptiveMeshBackground(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: SafeArea(
            child: song == null
                ? _buildEmpty(context)
                : Column(
                    children: [
                      // Top bar + 3-mode switcher
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 30,
                              ),
                              onPressed: () => Navigator.pop(context),
                            ),
                            _buildModePills(),
                            const SizedBox(width: 44),
                          ],
                        ),
                      ),

                      if (sleepRemaining != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Sleep Timer: ${_formatDuration(sleepRemaining)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.emeraldMint,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),

                      // 3-Tab Swipeable Center Area (Artwork / Lyrics / Visualizer)
                      Expanded(
                        child: PageView(
                          controller: _pageController,
                          onPageChanged: (idx) =>
                              setState(() => _activeTab = idx),
                          children: [
                            _buildArtworkTab(song, isPlaying),
                            _buildLyricsView(song, position, handler),
                            _buildVisualizerTab(song, isPlaying),
                          ],
                        ),
                      ),

                      // Song Metadata + Stream Source Badge + Like
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    song.cleanTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  if (streamSource != null) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: streamSource == 'Offline' ||
                                                streamSource == 'Local'
                                            ? AppColors.emeraldMint
                                                .withValues(alpha: 0.16)
                                            : AppColors.electricCyan
                                                .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: streamSource == 'Offline' ||
                                                  streamSource == 'Local'
                                              ? AppColors.emeraldMint
                                                  .withValues(alpha: 0.45)
                                              : AppColors.electricCyan
                                                  .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: Text(
                                        streamSource,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: streamSource == 'Offline' ||
                                                  streamSource == 'Local'
                                              ? AppColors.emeraldMint
                                              : AppColors.electricCyan,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                sl<StorageService>().isLiked(song.id)
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: sl<StorageService>().isLiked(song.id)
                                    ? AppColors.emeraldMint
                                    : AppColors.textPrimary,
                              ),
                              onPressed: () async {
                                await sl<StorageService>().toggleLike(song);
                                ref
                                    .read(libraryRevisionProvider.notifier)
                                    .bump();
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),

                      // Interactive Slider
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                        child: Column(
                          children: [
                            Slider(
                              value: position.inMilliseconds
                                  .toDouble()
                                  .clamp(
                                    0.0,
                                    totalDuration.inMilliseconds > 0
                                        ? totalDuration.inMilliseconds
                                            .toDouble()
                                        : 1.0,
                                  ),
                              max: totalDuration.inMilliseconds > 0
                                  ? totalDuration.inMilliseconds.toDouble()
                                  : 1.0,
                              onChanged: (val) {
                                handler
                                    .seek(Duration(milliseconds: val.round()));
                              },
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _formatDuration(position),
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    _formatDuration(totalDuration),
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Main Playback Controls
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.shuffle_rounded,
                                color: isShuffled
                                    ? AppColors.electricCyan
                                    : AppColors.textSecondary,
                              ),
                              onPressed: handler.toggleShuffle,
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.skip_previous_rounded,
                                size: 36,
                              ),
                              onPressed: handler.skipToPrevious,
                            ),
                            GestureDetector(
                              onTap: isPlaying ? handler.pause : handler.play,
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.electricCyan,
                                ),
                                child: Icon(
                                  isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 38,
                                  color: AppColors.obsidianBlack,
                                ),
                              ),
                            ),
                            IconButton(
                              icon:
                                  const Icon(Icons.skip_next_rounded, size: 36),
                              onPressed: handler.skipToNext,
                            ),
                            IconButton(
                              icon: Icon(
                                repeatMode == RepeatModeState.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                color: repeatMode == RepeatModeState.off
                                    ? AppColors.textSecondary
                                    : AppColors.electricCyan,
                              ),
                              onPressed: handler.cycleRepeatMode,
                            ),
                          ],
                        ),
                      ),

                      // Bottom Polish Row (EQ, Sleep Timer, Queue, Download, Share)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                        child: GlassContainer(
                          borderRadius: BorderRadius.circular(20),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              IconButton(
                                tooltip: 'Equalizer & Kecepatan',
                                icon: const Icon(
                                  Icons.equalizer_rounded,
                                  size: 22,
                                ),
                                onPressed: () =>
                                    _showAudioPolishSheet(context, handler),
                              ),
                              IconButton(
                                tooltip: 'Sleep Timer',
                                icon: Icon(
                                  Icons.bedtime_outlined,
                                  size: 22,
                                  color: sleepRemaining != null
                                      ? AppColors.emeraldMint
                                      : AppColors.textPrimary,
                                ),
                                onPressed: () =>
                                    _showSleepTimerSheet(context, handler),
                              ),
                              IconButton(
                                tooltip: 'Antrean Lagu',
                                icon: const Icon(
                                  Icons.queue_music_rounded,
                                  size: 22,
                                ),
                                onPressed: () => _showQueueSheet(context),
                              ),
                              if (song.sourceType != SongSourceType.local)
                                IconButton(
                                  tooltip: 'Unduh Offline',
                                  icon: const Icon(
                                    Icons.download_for_offline_outlined,
                                    size: 22,
                                  ),
                                  onPressed: () => _downloadCurrent(song),
                                ),
                              IconButton(
                                tooltip: 'Bagikan Kartu',
                                icon: const Icon(
                                  Icons.ios_share_rounded,
                                  size: 21,
                                ),
                                onPressed: () => _shareCard(song),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildModePills() {
    const labels = ['Artwork', 'Lyrics', 'Visualizer'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(labels.length, (i) {
          final active = _activeTab == i;
          return GestureDetector(
            onTap: () => _selectTab(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: active ? AppColors.electricCyan : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                labels[i],
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color:
                      active ? AppColors.obsidianBlack : AppColors.textSecondary,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildArtworkTab(SongModel song, bool isPlaying) {
    final size = MediaQuery.of(context).size.width * 0.76;
    return Center(
      child: RepaintBoundary(
        key: _shareCardKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: isPlaying ? 1.0 : 0.88,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 32,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: song.thumbnailUrl != null &&
                          song.thumbnailUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: song.thumbnailUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _artFallback(),
                        )
                      : _artFallback(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Vynix · MFaisal',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artFallback() {
    return Container(
      color: AppColors.midnightTeal,
      child: const Icon(
        Icons.music_note_rounded,
        size: 72,
        color: AppColors.electricCyan,
      ),
    );
  }

  Widget _buildVisualizerTab(SongModel song, bool isPlaying) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: AppColors.surfaceCard.withValues(alpha: 0.65),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (song.thumbnailUrl != null && song.thumbnailUrl!.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Opacity(
                  opacity: 0.22,
                  child: CachedNetworkImage(
                    imageUrl: song.thumbnailUrl!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
            AnimatedBuilder(
              animation: _waveController,
              builder: (context, _) {
                return CustomPaint(
                  size: const Size(double.infinity, 180),
                  painter: _SoundwavePainter(
                    phase: _waveController.value * 2 * math.pi,
                    isPlaying: isPlaying,
                  ),
                );
              },
            ),
            Positioned(
              bottom: 16,
              child: Text(
                isPlaying ? 'LIVE AUDIO CANVAS' : 'PAUSED',
                style: const TextStyle(
                  color: AppColors.electricCyan,
                  fontSize: 11,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.album_rounded,
            size: 64,
            color: AppColors.electricCyan,
          ),
          const SizedBox(height: 12),
          const Text('Belum ada lagu yang diputar'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.electricCyan,
              foregroundColor: AppColors.obsidianBlack,
            ),
            child: const Text('Kembali'),
          ),
        ],
      ),
    );
  }

  Widget _buildLyricsView(
    SongModel song,
    Duration position,
    ObsidianAudioHandler handler,
  ) {
    final lyricsAsync = ref.watch(currentLyricsProvider);
    final accentBg =
        ref.watch(adaptiveColorProvider).value ?? AppColors.midnightTeal;

    return lyricsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.electricCyan),
      ),
      error: (_, __) => const Center(
        child: Text(
          'Lirik tidak tersedia.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      ),
      data: (result) {
        if (result.isEmpty) {
          return const Center(
            child: Text(
              'Lirik tidak ditemukan di LRCLIB.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        final shareableLines = result.hasSynced
            ? result.syncedLines
            : (result.plainLyrics ?? '')
                .split('\n')
                .where((l) => l.trim().isNotEmpty)
                .map((l) => LyricLine(timestamp: Duration.zero, text: l.trim()))
                .toList();

        Widget buildShareButton() => Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: shareableLines.isEmpty
                      ? null
                      : () {
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => LyricCardSheet(
                              song: song,
                              lines: shareableLines,
                              accentBackground: accentBg,
                            ),
                          );
                        },
                  icon: const Icon(Icons.style_rounded, size: 17),
                  label: const Text('Share Lyric Card'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.electricCyan,
                    side: const BorderSide(color: AppColors.electricCyan),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            );

        if (!result.hasSynced && result.plainLyrics != null) {
          return Column(
            children: [
              buildShareButton(),
              Expanded(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Text(
                    result.plainLyrics!,
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.7,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final lines = result.syncedLines;
        int activeIndex = 0;
        for (int i = 0; i < lines.length; i++) {
          if (position >= lines[i].timestamp) {
            activeIndex = i;
          } else {
            break;
          }
        }

        if (activeIndex != _lastActiveLyricIndex &&
            _lyricsScrollController.hasClients) {
          _lastActiveLyricIndex = activeIndex;
          final targetOffset = (activeIndex * 54.0 - 120.0).clamp(
            0.0,
            _lyricsScrollController.position.maxScrollExtent,
          );
          _lyricsScrollController.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        }

        return Column(
          children: [
            buildShareButton(),
            Expanded(
              child: ListView.builder(
                controller: _lyricsScrollController,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                itemCount: lines.length,
                itemBuilder: (context, index) {
                  final LyricLine line = lines[index];
                  final isActive = index == activeIndex;
                  return GestureDetector(
                    onTap: () => handler.seek(line.timestamp),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        style: TextStyle(
                          fontSize: isActive ? 22 : 17,
                          fontWeight:
                              isActive ? FontWeight.w800 : FontWeight.w500,
                          color: isActive
                              ? AppColors.electricCyan
                              : AppColors.textSecondary.withValues(alpha: 0.65),
                        ),
                        child: Text(line.text),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _showAudioPolishSheet(
    BuildContext context,
    ObsidianAudioHandler handler,
  ) {
    final storage = sl<StorageService>();
    var speed = storage.getPlaybackSpeed();
    var pitch = storage.getPlaybackPitch();
    var preset = storage.getEqPreset();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Equalizer 5-Band & Audio Polish',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ObsidianAudioHandler.eqPresets.keys.map((name) {
                    final selected = preset == name;
                    return ChoiceChip(
                      label: Text(name),
                      selected: selected,
                      selectedColor: AppColors.electricCyan,
                      labelStyle: TextStyle(
                        color: selected
                            ? AppColors.obsidianBlack
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) async {
                        await handler.applyEqPreset(name);
                        setModalState(() => preset = name);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text('Kecepatan Putar: ${speed.toStringAsFixed(2)}x'),
                Slider(
                  value: speed,
                  min: 0.5,
                  max: 2.0,
                  divisions: 15,
                  onChanged: (v) async {
                    await handler.setSpeed(v);
                    setModalState(() => speed = v);
                  },
                ),
                Text('Pitch: ${pitch.toStringAsFixed(2)}x'),
                Slider(
                  value: pitch,
                  min: 0.5,
                  max: 2.0,
                  divisions: 15,
                  onChanged: (v) async {
                    await handler.setPitch(v);
                    setModalState(() => pitch = v);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSleepTimerSheet(
    BuildContext context,
    ObsidianAudioHandler handler,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Sleep Timer (Fade-Out Halus)',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            for (final mins in [15, 30, 45, 60])
              ListTile(
                leading: const Icon(
                  Icons.timer_outlined,
                  color: AppColors.electricCyan,
                ),
                title: Text('$mins menit'),
                onTap: () {
                  handler.startSleepTimer(Duration(minutes: mins));
                  Navigator.pop(ctx);
                },
              ),
            ListTile(
              leading: const Icon(
                Icons.music_note_rounded,
                color: AppColors.emeraldMint,
              ),
              title: const Text('Akhir Lagu Ini'),
              onTap: () {
                handler.setSleepAfterCurrentSong(true);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.cancel_outlined,
                color: AppColors.danger,
              ),
              title: const Text('Matikan Sleep Timer'),
              onTap: () {
                handler.cancelSleepTimer();
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showQueueSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, __) => Consumer(
          builder: (context, ref, _) {
            final queue = ref.watch(songQueueProvider).value ?? [];
            final current = ref.watch(currentSongProvider).value;
            final handler = ref.read(audioHandlerProvider);

            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Antrean Berikutnya (Tahan & Geser)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    itemCount: queue.length,
                    onReorder: handler.reorderQueue,
                    itemBuilder: (_, index) {
                      final s = queue[index];
                      final isCurrent = s.id == current?.id;
                      return ListTile(
                        key: ValueKey('${s.id}_$index'),
                        leading: const Icon(Icons.drag_handle_rounded),
                        title: Text(
                          s.cleanTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isCurrent
                                ? AppColors.electricCyan
                                : AppColors.textPrimary,
                            fontWeight:
                                isCurrent ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          s.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 19),
                          onPressed: () => handler.removeFromQueue(index),
                        ),
                        onTap: () => handler.skipToQueueItem(index),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _downloadCurrent(SongModel song) async {
    final notifier = ref.read(downloadProgressProvider.notifier);
    try {
      notifier.setProgress(song.id, 0.05);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Mengunduh: ${song.cleanTitle}...')),
        );
      }
      await sl<DownloadService>().downloadSong(
        song,
        onProgress: (p) => notifier.setProgress(song.id, p),
      );
      ref.read(libraryRevisionProvider.notifier).bump();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tersimpan offline: ${song.cleanTitle}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengunduh: $e')),
        );
      }
    } finally {
      notifier.setProgress(song.id, null);
    }
  }

  Future<void> _shareCard(SongModel song) async {
    try {
      final boundary = _shareCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.5);
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final bytes = byteData.buffer.asUint8List();
          final tempDir = await getTemporaryDirectory();
          final file = File('${tempDir.path}/now_playing_card.png');
          await file.writeAsBytes(bytes);
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path)],
              text:
                  'Sedang mendengarkan ${song.cleanTitle} - ${song.artist} di Vynix (by MFaisal)',
            ),
          );
          return;
        }
      }
      await SharePlus.instance.share(
        ShareParams(
          text:
              'Sedang mendengarkan ${song.cleanTitle} - ${song.artist} di Vynix (by MFaisal)',
        ),
      );
    } catch (_) {
      await SharePlus.instance.share(
        ShareParams(
          text:
              'Sedang mendengarkan ${song.cleanTitle} - ${song.artist} di Vynix (by MFaisal)',
        ),
      );
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _SoundwavePainter extends CustomPainter {
  final double phase;
  final bool isPlaying;

  _SoundwavePainter({required this.phase, required this.isPlaying});

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 34;
    final spacing = size.width / (barCount + 2);
    final centerY = size.height / 2;

    for (int i = 0; i < barCount; i++) {
      final norm = i / barCount;
      final amp = isPlaying
          ? (0.25 + 0.75 * ((math.sin(phase + i * 0.55) + 1) / 2))
          : 0.14;
      final barHeight = (size.height * 0.78) * amp;
      final x = spacing * (i + 1.5);

      final color = Color.lerp(
        AppColors.electricCyan,
        AppColors.emeraldMint,
        norm,
      )!;

      final paint = Paint()
        ..color = color.withValues(alpha: 0.9)
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x, centerY - barHeight / 2),
        Offset(x, centerY + barHeight / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SoundwavePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.isPlaying != isPlaying;
}
