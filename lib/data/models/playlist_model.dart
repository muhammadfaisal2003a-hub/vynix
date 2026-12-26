import 'package:equatable/equatable.dart';
import 'song_model.dart';

class PlaylistModel extends Equatable {
  final String id;
  final String name;
  final String? sourceUrl;
  final String? thumbnailUrl;
  final List<SongModel> songs;
  final DateTime createdAt;

  const PlaylistModel({
    required this.id,
    required this.name,
    this.sourceUrl,
    this.thumbnailUrl,
    required this.songs,
    required this.createdAt,
  });

  PlaylistModel copyWith({
    String? id,
    String? name,
    String? sourceUrl,
    String? thumbnailUrl,
    List<SongModel>? songs,
    DateTime? createdAt,
  }) {
    return PlaylistModel(
      id: id ?? this.id,
      name: name ?? this.name,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      songs: songs ?? this.songs,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sourceUrl': sourceUrl,
        'thumbnailUrl': thumbnailUrl,
        'songs': songs.map((s) => s.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory PlaylistModel.fromJson(Map<String, dynamic> json) {
    final rawSongs = (json['songs'] as List<dynamic>? ?? []);
    return PlaylistModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled Playlist',
      sourceUrl: json['sourceUrl'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      songs: rawSongs
          .map((e) => SongModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [id, name, sourceUrl, thumbnailUrl, songs, createdAt];
}
