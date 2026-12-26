import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/update_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/adaptive_mesh_background.dart';
import '../widgets/floating_pill_nav.dart';
import 'explore_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'now_playing_screen.dart';
import 'playlists_screen.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  String? _exploreQuery;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAutoUpdate());
  }

  Future<void> _checkAutoUpdate() async {
    try {
      final service = sl<UpdateService>();
      final url = await service.getSavedManifestUrl();
      final info = await service.checkForUpdate(url);
      if (info == null || !mounted) return;

      double? progress;
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: AppColors.surfaceCard,
            title: Text('Pembaruan Tersedia (v${info.version})'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.changelog,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                if (progress != null) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: progress,
                    color: AppColors.electricCyan,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mengunduh ${((progress ?? 0) * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                      color: AppColors.electricCyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: progress != null ? null : () => Navigator.pop(ctx),
                child: const Text('Nanti'),
              ),
              ElevatedButton(
                onPressed: progress != null
                    ? null
                    : () async {
                        setDialogState(() => progress = 0.02);
                        try {
                          await service.downloadAndInstall(
                            info.apkUrl,
                            onProgress: (p) =>
                                setDialogState(() => progress = p),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          setDialogState(() => progress = null);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Gagal update: $e')),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.emeraldMint,
                  foregroundColor: AppColors.obsidianBlack,
                ),
                child: const Text('Update Sekarang'),
              ),
            ],
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const NowPlayingScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<String?>>(playbackErrorProvider, (_, next) {
      final err = next.value;
      if (err != null && err.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
      }
    });

    return Scaffold(
      extendBody: true,
      body: AdaptiveMeshBackground(
        child: PageView(
          controller: _pageController,
          onPageChanged: (idx) => setState(() => _currentIndex = idx),
          children: [
            HomeScreen(
              onSearchArtist: (artist) {
                setState(() => _exploreQuery = artist);
                _selectTab(1);
              },
            ),
            ExploreScreen(initialQuery: _exploreQuery),
            const PlaylistsScreen(),
            const LibraryScreen(),
          ],
        ),
      ),
      bottomNavigationBar: FloatingPillNav(
        currentIndex: _currentIndex,
        onSelectTab: _selectTab,
        onOpenNowPlaying: _openNowPlaying,
      ),
    );
  }
}
