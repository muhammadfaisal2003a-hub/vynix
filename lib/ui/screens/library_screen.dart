import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/download_service.dart';
import '../../data/services/update_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/song_tile.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const String _instagramUrl =
      'https://www.instagram.com/faisalical_alqorni?utm_source=ig_web_button_share_sheet&gwpx=ZDNlZDc0MzIxNw==';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              'Library & Pengaturan',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppColors.electricCyan,
            labelColor: AppColors.electricCyan,
            unselectedLabelColor: AppColors.textSecondary,
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(text: 'Offline'),
              Tab(text: 'Lokal HP'),
              Tab(text: 'Favorit'),
              Tab(text: 'Pengaturan'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildDownloadedTab(),
                _buildLocalAudioTab(),
                _buildFavoritesTab(),
                _buildSettingsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadedTab() {
    final downloaded = ref.watch(downloadedSongsProvider);
    if (downloaded.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'Belum ada lagu offline. Ketuk ikon unduh pada lagu untuk memutar 100% tanpa internet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: downloaded.length,
      itemBuilder: (context, index) {
        final song = downloaded[index];
        return SongTile(
          song: song,
          onTap: () => ref
              .read(audioHandlerProvider)
              .playQueue(downloaded, initialIndex: index),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline_rounded,
                color: AppColors.textSecondary),
            onPressed: () async {
              await sl<DownloadService>().deleteDownloadedSong(song);
              ref.read(libraryRevisionProvider.notifier).bump();
            },
          ),
        );
      },
    );
  }

  Widget _buildLocalAudioTab() {
    final localAsync = ref.watch(localSongsProvider);
    return localAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.electricCyan),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Gagal memindai audio lokal',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Pastikan izin penyimpanan audio diberikan ($err).',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => ref.invalidate(localSongsProvider),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.electricCyan,
                  foregroundColor: AppColors.obsidianBlack,
                ),
                child: const Text('Pindai Ulang Audio Lokal'),
              ),
            ],
          ),
        ),
      ),
      data: (songs) {
        if (songs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Tidak ada file MP3/M4A/FLAC ditemukan atau izin penyimpanan belum diberikan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => ref.invalidate(localSongsProvider),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Pindai Audio HP'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.electricCyan,
                      foregroundColor: AppColors.obsidianBlack,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 110),
          itemCount: songs.length,
          itemBuilder: (context, index) {
            return SongTile(
              song: songs[index],
              onTap: () => ref
                  .read(audioHandlerProvider)
                  .playQueue(songs, initialIndex: index),
            );
          },
        );
      },
    );
  }

  Widget _buildFavoritesTab() {
    final liked = ref.watch(likedSongsProvider);
    if (liked.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'Belum ada lagu favorit.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: liked.length,
      itemBuilder: (context, index) {
        return SongTile(
          song: liked[index],
          onTap: () => ref
              .read(audioHandlerProvider)
              .playQueue(liked, initialIndex: index),
        );
      },
    );
  }

  Widget _buildSettingsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.battery_saver_rounded,
                    color: AppColors.emeraldMint),
                title: const Text('Optimasi Baterai (Anti-Kill)'),
                subtitle: const Text(
                  'Atur baterai ke Tidak Dibatasi agar pemutaran latar tidak dimatikan sistem',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => openAppSettings(),
              ),
              const Divider(color: AppColors.glassBorder, height: 1),
              ListTile(
                leading: const Icon(Icons.upload_file_rounded,
                    color: AppColors.electricCyan),
                title: const Text('Export Backup (JSON)'),
                subtitle: const Text(
                  'Simpan playlist, riwayat, favorit & artis yang diikuti',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                onTap: () async {
                  await sl<BackupService>().exportBackup();
                },
              ),
              const Divider(color: AppColors.glassBorder, height: 1),
              ListTile(
                leading: const Icon(Icons.download_rounded,
                    color: AppColors.electricCyan),
                title: const Text('Restore Backup (JSON)'),
                subtitle: const Text(
                  'Pulihkan data dari file JSON cadangan',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                onTap: () async {
                  final ok = await sl<BackupService>().importBackup();
                  if (ok) {
                    ref.read(libraryRevisionProvider.notifier).bump();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Backup berhasil dipulihkan')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.system_update_rounded,
                    color: AppColors.electricCyan),
                title: const Text('Cek Pembaruan'),
                subtitle: FutureBuilder<String>(
                  future: sl<UpdateService>().getCurrentVersion(),
                  builder: (_, snap) => Text(
                    'Versi terpasang: v${snap.data ?? '1.0.0'}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showUpdateDialog(context),
              ),
              const Divider(color: AppColors.glassBorder, height: 1),
              ListTile(
                leading: const Icon(Icons.install_mobile_rounded,
                    color: AppColors.emeraldMint),
                title: const Text('Pasang Update dari File APK'),
                subtitle: const Text(
                  'Pilih file .apk versi baru langsung dari penyimpanan HP',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                onTap: () async {
                  try {
                    await sl<UpdateService>().pickAndInstallLocalApk();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Gagal memasang APK: $e')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.verified_rounded,
                      color: AppColors.electricCyan, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Vynix · Created by MFaisal',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Pemutar musik Android dengan audio latar belakang, equalizer 5-band, lirik sinkron LRCLIB, dan mode offline.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri.parse(_instagramUrl);
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Instagram @faisalical_alqorni'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.electricCyan,
                    side: const BorderSide(color: AppColors.electricCyan),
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
    );
  }

  Future<void> _showUpdateDialog(BuildContext context) async {
    final updateService = sl<UpdateService>();
    final savedUrl = await updateService.getSavedManifestUrl();
    final urlController = TextEditingController(text: savedUrl);
    if (!context.mounted) return;

    double? progress;
    String statusMsg = 'Masukkan URL JSON manifest atau GitHub Releases API.';
    UpdateInfo? foundUpdate;
    bool checking = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceCard,
          title: const Text('Cek Pembaruan Aplikasi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: urlController,
                decoration: const InputDecoration(
                  labelText: 'URL Manifest / GitHub Release',
                  hintText: 'https://api.github.com/repos/.../releases/latest',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                statusMsg,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              if (progress != null) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: progress,
                  color: AppColors.electricCyan,
                ),
                const SizedBox(height: 4),
                Text(
                  '${((progress ?? 0) * 100).toStringAsFixed(0)}%',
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
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Nanti'),
            ),
            if (foundUpdate == null)
              ElevatedButton(
                onPressed: checking
                    ? null
                    : () async {
                        setDialogState(() {
                          checking = true;
                          statusMsg = 'Memeriksa pembaruan...';
                        });
                        try {
                          await updateService
                              .saveManifestUrl(urlController.text);
                          final info = await updateService
                              .checkForUpdate(urlController.text);
                          final currentVer =
                              await updateService.getCurrentVersion();
                          setDialogState(() {
                            checking = false;
                            foundUpdate = info;
                            statusMsg = info == null
                                ? 'Aplikasi sudah versi terbaru (v$currentVer).'
                                : 'Tersedia v${info.version}\n${info.changelog}';
                          });
                        } catch (e) {
                          setDialogState(() {
                            checking = false;
                            statusMsg = 'Gagal memeriksa pembaruan: $e';
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.electricCyan,
                  foregroundColor: AppColors.obsidianBlack,
                ),
                child: const Text('Cek Sekarang'),
              )
            else
              ElevatedButton(
                onPressed: progress != null
                    ? null
                    : () async {
                        setDialogState(() => progress = 0.02);
                        try {
                          await updateService.downloadAndInstall(
                            foundUpdate!.apkUrl,
                            onProgress: (p) =>
                                setDialogState(() => progress = p),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          setDialogState(() {
                            progress = null;
                            statusMsg = 'Gagal mengunduh update: $e';
                          });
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
  }
}
