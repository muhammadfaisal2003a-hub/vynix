import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class VinylDisc extends StatefulWidget {
  final String? imageUrl;
  final bool isPlaying;
  final double size;
  final String heroTag;
  final bool showRings;

  const VinylDisc({
    super.key,
    required this.imageUrl,
    required this.isPlaying,
    this.size = 54,
    this.heroTag = 'active_vinyl_disc',
    this.showRings = true,
  });

  @override
  State<VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: widget.heroTag,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.rotate(
            angle: _controller.value * 2 * math.pi,
            child: child,
          );
        },
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (widget.showRings) ...[
                Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.obsidianBlack,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.electricCyan.withValues(alpha: 0.16),
                        blurRadius: widget.size * 0.14,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: widget.size * 0.86,
                  height: widget.size * 0.86,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 1,
                    ),
                  ),
                ),
              ],
              ClipOval(
                child: SizedBox(
                  width: widget.size * (widget.showRings ? 0.68 : 0.92),
                  height: widget.size * (widget.showRings ? 0.68 : 0.92),
                  child: widget.imageUrl != null && widget.imageUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: widget.imageUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _fallbackArt(),
                        )
                      : _fallbackArt(),
                ),
              ),
              Container(
                width: widget.size * 0.14,
                height: widget.size * 0.14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.obsidianBlack,
                  border: Border.all(
                    color: AppColors.electricCyan.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackArt() {
    return Container(
      color: AppColors.midnightTeal,
      child: Icon(
        Icons.music_note_rounded,
        color: AppColors.electricCyan,
        size: widget.size * 0.34,
      ),
    );
  }
}
