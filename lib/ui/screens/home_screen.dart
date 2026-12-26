import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/song_model.dart';
import '../../data/services/storage_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/song_tile.dart';

class HomeScreen extends ConsumerWidget {
  final ValueChanged<String> onSearchArtist;

  const HomeScreen({super.key, required this.onSearchArtist});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newReleasesAsync = ref.watch(newReleasesProvider);
    final followed = ref.watch(followedArtistsProvider);
    final topArtists = ref.watch(topArtistsProvider);
    final history = ref.watch(historyProvider);
    final allArtists = <String>{...followed, ...topArtists}.toList();

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vynix',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'by MFaisal',
                        style: TextStyle(
                          color: AppColors.electricCyan,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Ikuti Artis Manual',
                    onPressed: () => _showFollowArtistDialog(context, ref),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    color: AppColors.electricCyan,
                  ),
                ],
              ),
            ),
          ),

          // New Releases From Your Top Artists
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'New Releases From Your Top Artists',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Segarkan Radar Rilis Baru',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.electricCyan,
                      size: 20,
                    ),
                    onPressed: () {
                      ref.read(newReleasesProvider.notifier).refresh();
                    },
                  ),
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: SizedBox(
              height: 214,
              child: newReleasesAsync.when(
                loading: () => _buildShimmerCarousel(),
                error: (err, _) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Gagal memuat rilis terbaru',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Periksa koneksi internet Anda ($err).',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: () =>
                              ref.read(newReleasesProvider.notifier).refresh(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.electricCyan,
                            foregroundColor: AppColors.obsidianBlack,
                          ),
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (songs) {
                  if (songs.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCard,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Belum ada radar artis. Putar lagu atau ikuti artis favorit untuk memantau rilis baru.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _showFollowArtistDialog(context, ref),
                              icon: const Icon(Icons.person_add_rounded,
                                  size: 18),
                              label: const Text('Ikuti Artis'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.electricCyan,
                                side: const BorderSide(
                                    color: AppColors.electricCyan),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: songs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final song = songs[index];
                      return _NewReleaseCard(
                        song: song,
                        onTap: () {
                          ref
                              .read(audioHandlerProvider)
                              .playQueue(songs, initialIndex: index);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),

          // Followed & Top Artists
          if (allArtists.isNotEmpty) ...[
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 22, 20, 10),
                child: Text(
                  'Artis Favorit & Diikuti',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 42,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: allArtists.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final artist = allArtists[index];
                    final isFollowed =
                        sl<StorageService>().isArtistFollowed(artist);
                    return ActionChip(
                      avatar: Icon(
                        isFollowed ? Icons.verified_rounded : Icons.person,
                        size: 16,
                        color: isFollowed
                            ? AppColors.emeraldMint
                            : AppColors.electricCyan,
                      ),
                      label: Text(artist),
                      backgroundColor: AppColors.surfaceCard,
                      side: const BorderSide(color: AppColors.glassBorder),
                      onPressed: () => onSearchArtist(artist),
                    );
                  },
                ),
              ),
            ),
          ],

          // Recently Played
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              child: Text(
                'Baru Saja Diputar',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),

          if (history.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Text(
                  'Belum ada riwayat pemutaran. Cari lagu di tab Explore atau buka Library lokal Anda.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final song = history[index];
                  return SongTile(
                    song: song,
                    onTap: () => ref
                        .read(audioHandlerProvider)
                        .playQueue(history, initialIndex: index),
                  );
                },
                childCount: history.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }

  Widget _buildShimmerCarousel() {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      scrollDirection: Axis.horizontal,
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(width: 14),
      itemBuilder: (_, __) => Shimmer.fromColors(
        baseColor: AppColors.surfaceCard,
        highlightColor: AppColors.surfaceElevated,
        child: Container(
          width: 152,
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    );
  }

  void _showFollowArtistDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceCard,
        title: const Text('Ikuti Artis'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Contoh: Tulus, Hindia, NIKI',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                await sl<StorageService>().toggleFollowArtist(name);
                ref.read(libraryRevisionProvider.notifier).bump();
                ref.read(newReleasesProvider.notifier).refresh();
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.electricCyan,
              foregroundColor: AppColors.obsidianBlack,
            ),
            child: const Text('Ikuti'),
          ),
        ],
      ),
    );
  }
}

class _NewReleaseCard extends StatelessWidget {
  final SongModel song;
  final VoidCallback onTap;

  const _NewReleaseCard({required this.song, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 154,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: 154,
                    height: 154,
                    child: song.thumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: song.thumbnailUrl!,
                            fit: BoxFit.cover,
                          )
                        : Container(color: AppColors.midnightTeal),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldMint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'NEW',
                      style: TextStyle(
                        color: AppColors.obsidianBlack,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              song.cleanTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
