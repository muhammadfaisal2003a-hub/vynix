import 'dart:io';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/lyric_line.dart';
import '../../data/models/song_model.dart';

class LyricCardSheet extends StatefulWidget {
  final SongModel song;
  final List<LyricLine> lines;
  final Color accentBackground;

  const LyricCardSheet({
    super.key,
    required this.song,
    required this.lines,
    required this.accentBackground,
  });

  @override
  State<LyricCardSheet> createState() => _LyricCardSheetState();
}

class _LyricCardSheetState extends State<LyricCardSheet> {
  final GlobalKey _posterKey = GlobalKey();
  final Set<int> _selectedIndices = {};
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < widget.lines.length && i < 3; i++) {
      _selectedIndices.add(i);
    }
  }

  void _toggleIndex(int index) {
    setState(() {
      if (_selectedIndices.contains(index)) {
        if (_selectedIndices.length > 1) {
          _selectedIndices.remove(index);
        }
      } else if (_selectedIndices.length < 5) {
        _selectedIndices.add(index);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maksimal 5 baris lirik per kartu.')),
        );
      }
    });
  }

  Future<void> _exportAndShare() async {
    setState(() => _exporting = true);
    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Poster belum siap dirender.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Gagal mengonversi poster ke PNG.');
      }
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/vynix_lyric_card_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '${widget.song.cleanTitle} — ${widget.song.artist} · Vynix',
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan kartu: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sortedIndices = _selectedIndices.toList()..sort();
    final selectedTexts =
        sortedIndices.map((i) => widget.lines[i].text).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Share Lyric Card (1-5 Baris)',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                ElevatedButton.icon(
                  onPressed: _exporting ? null : _exportAndShare,
                  icon: _exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.obsidianBlack,
                          ),
                        )
                      : const Icon(Icons.ios_share_rounded, size: 18),
                  label: Text(_exporting ? 'Menyiapkan...' : 'Bagikan'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.electricCyan,
                    foregroundColor: AppColors.obsidianBlack,
                  ),
                ),
              ],
            ),
          ),

          // Preview Poster Card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: RepaintBoundary(
              key: _posterKey,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      widget.accentBackground,
                      AppColors.deepSlate,
                      AppColors.obsidianBlack,
                    ],
                  ),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: widget.song.thumbnailUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: widget.song.thumbnailUrl!,
                                    fit: BoxFit.cover,
                                  )
                                : Container(color: AppColors.midnightTeal),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.song.cleanTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                widget.song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    for (final line in selectedTexts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          line,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            height: 1.32,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Vynix',
                          style: TextStyle(
                            color: AppColors.electricCyan,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'MFaisal',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          const Divider(color: AppColors.glassBorder, height: 16),

          // Lyric line picker
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              itemCount: widget.lines.length,
              itemBuilder: (context, index) {
                final selected = _selectedIndices.contains(index);
                return CheckboxListTile(
                  value: selected,
                  activeColor: AppColors.electricCyan,
                  checkColor: AppColors.obsidianBlack,
                  title: Text(
                    widget.lines[index].text,
                    style: TextStyle(
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  onChanged: (_) => _toggleIndex(index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
