import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/playlist_model.dart';
import '../../data/services/download_service.dart';
import '../../data/services/spotify_service.dart';
import '../../data/services/storage_service.dart';
import '../../data/services/youtube_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/song_tile.dart';

class PlaylistsScreen extends ConsumerStatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  ConsumerState<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends ConsumerState<PlaylistsScreen> {
  final TextEditingController _urlController = TextEditingController();
  bool _importing = false;

  Future<void> _importFromUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;

    setState(() => _importing = true);
    try {
      final spotify = sl<SpotifyService>();
      final playlist = spotify.isSpotifyPlaylistUrl(url)
          ? await spotify.importPublicPlaylist(url)
          : await sl<YouTubeService>().importPlaylist(url);
      await sl<StorageService>().savePlaylist(playlist);
      ref.read(libraryRevisionProvider.notifier).bump();
      _urlController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Berhasil mengimpor "${playlist.name}" (${playlist.songs.length} lagu)',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengimpor playlist: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(playlistsProvider);

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Playlist YouTube',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        TextField(
                          controller: _urlController,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            hintText:
                                'Tempel URL Playlist Spotify atau YouTube...',
                            hintStyle: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                            prefixIcon: Icon(
                              Icons.link_rounded,
                              color: AppColors.electricCyan,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton.icon(
                            onPressed: _importing ? null : _importFromUrl,
                            icon: _importing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.obsidianBlack,
                                    ),
                                  )
                                : const Icon(Icons.playlist_add_check_rounded),
                            label: Text(
                              _importing
                                  ? 'Mengimpor...'
                                  : 'Import Playlist Spotify / YT',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.electricCyan,
                              foregroundColor: AppColors.obsidianBlack,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (playlists.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    'Belum ada playlist tersimpan. Tempel tautan playlist YouTube di atas untuk mengimpor seluruh lagu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final pl = playlists[index];
                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: pl.thumbnailUrl != null
                            ? CachedNetworkImage(
                                imageUrl: pl.thumbnailUrl!,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                color: AppColors.midnightTeal,
                                child: const Icon(Icons.queue_music_rounded,
                                    color: AppColors.electricCyan),
                              ),
                      ),
                    ),
                    title: Text(
                      pl.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${pl.songs.length} lagu',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppColors.textSecondary),
                      onPressed: () async {
                        await sl<StorageService>().deletePlaylist(pl.id);
                        ref.read(libraryRevisionProvider.notifier).bump();
                      },
                    ),
                    onTap: () => _openPlaylistDetail(pl),
                  );
                },
                childCount: playlists.length,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }

  void _openPlaylistDetail(PlaylistModel playlist) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (_, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Unduh Semua Offline',
                    icon: const Icon(
                      Icons.download_for_offline_rounded,
                      color: AppColors.emeraldMint,
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      for (final song in playlist.songs) {
                        if (song.youtubeId != null) {
                          try {
                            await sl<DownloadService>().downloadSong(song);
                          } catch (_) {}
                        }
                      }
                      ref.read(libraryRevisionProvider.notifier).bump();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Selesai mengunduh playlist "${playlist.name}"',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ref.read(audioHandlerProvider).playQueue(playlist.songs);
                    },
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Putar'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.electricCyan,
                      foregroundColor: AppColors.obsidianBlack,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: playlist.songs.length,
                itemBuilder: (_, i) => SongTile(
                  song: playlist.songs[i],
                  onTap: () {
                    Navigator.pop(ctx);
                    ref
                        .read(audioHandlerProvider)
                        .playQueue(playlist.songs, initialIndex: i);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
