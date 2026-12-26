import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/song_model.dart';
import '../../data/services/spotify_service.dart';
import '../../data/services/youtube_service.dart';
import '../../providers/app_providers.dart';
import '../widgets/song_tile.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  final String? initialQuery;

  const ExploreScreen({super.key, this.initialQuery});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final TextEditingController _controller = TextEditingController();
  List<SongModel> _results = [];
  bool _loading = false;
  bool _useSpotifyCatalog = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _controller.text = widget.initialQuery!;
      _performSearch(widget.initialQuery!);
    }
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != null &&
        widget.initialQuery!.isNotEmpty &&
        widget.initialQuery != oldWidget.initialQuery) {
      _controller.text = widget.initialQuery!;
      _performSearch(widget.initialQuery!);
    }
  }

  Future<void> _performSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final songs = _useSpotifyCatalog
          ? await sl<SpotifyService>().searchCatalog(q)
          : await sl<YouTubeService>().search(q);
      if (mounted) {
        setState(() {
          _results = songs;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal mencari lagu: $e';
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.glassBorder),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onSubmitted: _performSearch,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Cari lagu, artis, atau album HD...',
                  hintStyle: const TextStyle(color: AppColors.textSecondary),
                  icon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.electricCyan,
                  ),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 19),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _results = []);
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Katalog Spotify'),
                  selected: _useSpotifyCatalog,
                  selectedColor: AppColors.emeraldMint,
                  labelStyle: TextStyle(
                    color: _useSpotifyCatalog
                        ? AppColors.obsidianBlack
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  onSelected: (_) {
                    setState(() => _useSpotifyCatalog = true);
                    if (_controller.text.trim().isNotEmpty) {
                      _performSearch(_controller.text);
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('YouTube'),
                  selected: !_useSpotifyCatalog,
                  selectedColor: AppColors.electricCyan,
                  labelStyle: TextStyle(
                    color: !_useSpotifyCatalog
                        ? AppColors.obsidianBlack
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  onSelected: (_) {
                    setState(() => _useSpotifyCatalog = false);
                    if (_controller.text.trim().isNotEmpty) {
                      _performSearch(_controller.text);
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return ListView.builder(
        padding: const EdgeInsets.only(bottom: 110),
        itemCount: 7,
        itemBuilder: (_, __) => Shimmer.fromColors(
          baseColor: AppColors.surfaceCard,
          highlightColor: AppColors.surfaceElevated,
          child: const ListTile(
            leading: CircleAvatar(radius: 24),
            title: SizedBox(height: 14, child: ColoredBox(color: Colors.white)),
            subtitle:
                SizedBox(height: 10, child: ColoredBox(color: Colors.white)),
          ),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _performSearch(_controller.text),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.electricCyan,
                  foregroundColor: AppColors.obsidianBlack,
                ),
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'Cari lagu atau artis dari katalog Spotify (dengan album art HD) atau YouTube.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final song = _results[index];
        return SongTile(
          song: song,
          onTap: () => ref
              .read(audioHandlerProvider)
              .playQueue(_results, initialIndex: index),
        );
      },
    );
  }
}
