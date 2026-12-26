import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
