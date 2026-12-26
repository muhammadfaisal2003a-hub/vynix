import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import 'glass_container.dart';
import 'vinyl_disc.dart';

class FloatingPillNav extends ConsumerWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenNowPlaying;

  const FloatingPillNav({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onOpenNowPlaying,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentSong = ref.watch(currentSongProvider).value;
    final isPlaying = ref.watch(isPlayingProvider).value ?? false;
    final handler = ref.read(audioHandlerProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) {
            final vx = details.primaryVelocity ?? 0;
            if (vx < -220 && currentIndex < 3) {
              onSelectTab(currentIndex + 1);
            } else if (vx > 220 && currentIndex > 0) {
              onSelectTab(currentIndex - 1);
            }
          },
          child: SizedBox(
            height: 76,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                GlassContainer(
                  borderRadius: BorderRadius.circular(36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: SizedBox(
                    height: 64,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _NavIconButton(
                          icon: Icons.home_rounded,
                          label: 'Home',
                          selected: currentIndex == 0,
                          onTap: () => onSelectTab(0),
                        ),
                        _NavIconButton(
                          icon: Icons.explore_rounded,
                          label: 'Explore',
                          selected: currentIndex == 1,
                          onTap: () => onSelectTab(1),
                        ),
                        const SizedBox(width: 68),
                        _NavIconButton(
                          icon: Icons.queue_music_rounded,
                          label: 'Playlist',
                          selected: currentIndex == 2,
                          onTap: () => onSelectTab(2),
                        ),
                        _NavIconButton(
                          icon: Icons.library_music_rounded,
                          label: 'Library',
                          selected: currentIndex == 3,
                          onTap: () => onSelectTab(3),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  child: GestureDetector(
                    onTap: onOpenNowPlaying,
                    onHorizontalDragEnd: (details) {
                      final vx = details.primaryVelocity ?? 0;
                      if (vx < -180) {
                        handler.skipToNext();
                      } else if (vx > 180) {
                        handler.skipToPrevious();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.obsidianBlack.withValues(alpha: 0.85),
                        border: Border.all(
                          color: isPlaying
                              ? AppColors.electricCyan.withValues(alpha: 0.7)
                              : AppColors.glassBorder,
                          width: 1.5,
                        ),
                      ),
                      child: VinylDisc(
                        imageUrl: currentSong?.thumbnailUrl,
                        isPlaying: isPlaying,
                        size: 62,
                        showRings: false,
                      ),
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
}

class _NavIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavIconButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.electricCyan : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 56,
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 23),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
