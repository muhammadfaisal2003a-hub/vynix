import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/song_model.dart';
import '../../data/services/download_service.dart';
import '../../data/services/storage_service.dart';
import '../../providers/app_providers.dart';

class SongTile extends ConsumerWidget {
  final SongModel song;
  final VoidCallback onTap;
  final Widget? trailing;

  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentSongProvider).value;
    final isCurrent = current?.id == song.id;
    final progress = ref.watch(downloadProgressProvider)[song.id];
    final storage = sl<StorageService>();
    final isDownloaded = storage.getDownloadedSong(song.id) != null ||
        song.sourceType == SongSourceType.downloaded;
    final isLocal = song.sourceType == SongSourceType.local;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 52,
          height: 52,
          child: song.thumbnailUrl != null && song.thumbnailUrl!.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: song.thumbnailUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => _thumbFallback(),
                )
              : _thumbFallback(),
        ),
      ),
      title: Text(
        song.cleanTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isCurrent ? AppColors.electricCyan : AppColors.textPrimary,
          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
          fontSize: 15,
        ),
      ),
      subtitle: Row(
        children: [
          if (isDownloaded || isLocal) ...[
            Icon(
              isLocal ? Icons.phone_android_rounded : Icons.offline_pin_rounded,
              size: 13,
              color: AppColors.emeraldMint,
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              '${song.artist} · ${_formatDuration(song.duration)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
      trailing: trailing ??
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (progress != null)
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 2.2,
                    color: AppColors.electricCyan,
                  ),
                )
              else if (!isLocal && !isDownloaded)
                IconButton(
                  icon: const Icon(
                    Icons.download_for_offline_outlined,
                    color: AppColors.textSecondary,
                    size: 21,
                  ),
                  onPressed: () => _download(context, ref),
                ),
              IconButton(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => _showMenu(context, ref),
              ),
            ],
          ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      color: AppColors.midnightTeal,
      child: const Icon(
        Icons.music_note_rounded,
        color: AppColors.electricCyan,
      ),
    );
  }

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(downloadProgressProvider.notifier);
    try {
      notifier.setProgress(song.id, 0.05);
      await sl<DownloadService>().downloadSong(
        song,
        onProgress: (p) => notifier.setProgress(song.id, p),
      );
      ref.read(libraryRevisionProvider.notifier).bump();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tersimpan offline: ${song.cleanTitle}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengunduh: $e')),
        );
      }
    } finally {
      notifier.setProgress(song.id, null);
    }
  }

  void _showMenu(BuildContext context, WidgetRef ref) {
    final storage = sl<StorageService>();
    final isLiked = storage.isLiked(song.id);
    final isFollowed = storage.isArtistFollowed(song.artist);

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded,
                  color: AppColors.electricCyan),
              title: const Text('Tambahkan ke Antrean'),
              onTap: () {
                ref.read(audioHandlerProvider).addToQueue(song);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ditambahkan ke antrean')),
                );
              },
            ),
            ListTile(
              leading: Icon(
                isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: isLiked ? AppColors.emeraldMint : AppColors.textPrimary,
              ),
              title: Text(isLiked ? 'Hapus dari Favorit' : 'Simpan ke Favorit'),
              onTap: () async {
                await storage.toggleLike(song);
                ref.read(libraryRevisionProvider.notifier).bump();
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: Icon(
                isFollowed
                    ? Icons.person_remove_rounded
                    : Icons.person_add_alt_1_rounded,
                color: AppColors.electricCyan,
              ),
              title: Text(
                isFollowed
                    ? 'Berhenti Ikuti ${song.artist}'
                    : 'Ikuti Artis (${song.artist})',
              ),
              onTap: () async {
                await storage.toggleFollowArtist(song.artist);
                ref.read(libraryRevisionProvider.notifier).bump();
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
