import 'package:equatable/equatable.dart';

enum SongSourceType { youtube, spotify, local, downloaded }

class SongModel extends Equatable {
  final String id;
  final String title;
  final String cleanTitle;
  final String artist;
  final String? album;
  final String? thumbnailUrl;
  final int durationMs;
  final SongSourceType sourceType;
  final String? localPath;
  final String? youtubeId;
  final DateTime? releaseDate;
  final bool isNewRelease;

  const SongModel({
    required this.id,
    required this.title,
    required this.cleanTitle,
    required this.artist,
    this.album,
    this.thumbnailUrl,
    required this.durationMs,
    required this.sourceType,
    this.localPath,
    this.youtubeId,
    this.releaseDate,
    this.isNewRelease = false,
  });

  Duration get duration => Duration(milliseconds: durationMs);

  SongModel copyWith({
    String? id,
    String? title,
    String? cleanTitle,
    String? artist,
    String? album,
    String? thumbnailUrl,
    int? durationMs,
    SongSourceType? sourceType,
    String? localPath,
    String? youtubeId,
    DateTime? releaseDate,
    bool? isNewRelease,
  }) {
    return SongModel(
      id: id ?? this.id,
      title: title ?? this.title,
      cleanTitle: cleanTitle ?? this.cleanTitle,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationMs: durationMs ?? this.durationMs,
      sourceType: sourceType ?? this.sourceType,
      localPath: localPath ?? this.localPath,
      youtubeId: youtubeId ?? this.youtubeId,
      releaseDate: releaseDate ?? this.releaseDate,
      isNewRelease: isNewRelease ?? this.isNewRelease,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'cleanTitle': cleanTitle,
        'artist': artist,
        'album': album,
        'thumbnailUrl': thumbnailUrl,
        'durationMs': durationMs,
        'sourceType': sourceType.name,
        'localPath': localPath,
        'youtubeId': youtubeId,
        'releaseDate': releaseDate?.toIso8601String(),
        'isNewRelease': isNewRelease,
      };

  factory SongModel.fromJson(Map<String, dynamic> json) {
    final sourceName = json['sourceType'] as String? ?? 'youtube';
    final source = SongSourceType.values.firstWhere(
      (e) => e.name == sourceName,
      orElse: () => SongSourceType.youtube,
    );
    return SongModel(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      cleanTitle: json['cleanTitle'] as String? ?? (json['title'] as String? ?? ''),
      artist: json['artist'] as String? ?? 'Unknown Artist',
      album: json['album'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      sourceType: source,
      localPath: json['localPath'] as String?,
      youtubeId: json['youtubeId'] as String?,
      releaseDate: json['releaseDate'] != null
          ? DateTime.tryParse(json['releaseDate'] as String)
          : null,
      isNewRelease: json['isNewRelease'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        cleanTitle,
        artist,
        album,
        thumbnailUrl,
        durationMs,
        sourceType,
        localPath,
        youtubeId,
        releaseDate,
        isNewRelease,
      ];
}
