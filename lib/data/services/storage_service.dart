import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';

class StorageService {
  static const String _playCountsBox = 'play_counts';
  static const String _followedArtistsBox = 'followed_artists';
  static const String _newReleasesBox = 'new_releases_cache';
  static const String _playlistsBox = 'playlists';
  static const String _likedSongsBox = 'liked_songs';
  static const String _historyBox = 'history';
  static const String _downloadsBox = 'downloads';
  static const String _settingsBox = 'settings';

  late final Box<dynamic> _playCounts;
  late final Box<dynamic> _followedArtists;
  late final Box<dynamic> _newReleases;
  late final Box<dynamic> _playlists;
  late final Box<dynamic> _likedSongs;
  late final Box<dynamic> _history;
  late final Box<dynamic> _downloads;
  late final Box<dynamic> _settings;
  late final SharedPreferences _prefs;

  Future<void> init() async {
    await Hive.initFlutter();
    _playCounts = await Hive.openBox<dynamic>(_playCountsBox);
    _followedArtists = await Hive.openBox<dynamic>(_followedArtistsBox);
    _newReleases = await Hive.openBox<dynamic>(_newReleasesBox);
    _playlists = await Hive.openBox<dynamic>(_playlistsBox);
    _likedSongs = await Hive.openBox<dynamic>(_likedSongsBox);
    _history = await Hive.openBox<dynamic>(_historyBox);
    _downloads = await Hive.openBox<dynamic>(_downloadsBox);
    _settings = await Hive.openBox<dynamic>(_settingsBox);
    _prefs = await SharedPreferences.getInstance();
  }

  // --- Play Count Tracker ---
  Future<void> incrementArtistPlayCount(String artist) async {
    final normalized = artist.trim();
    if (normalized.isEmpty ||
        normalized.toLowerCase() == 'unknown artist' ||
        normalized.toLowerCase() == '<unknown>') {
      return;
    }
    final current = (_playCounts.get(normalized) as int?) ?? 0;
    await _playCounts.put(normalized, current + 1);
  }

  List<String> getTopArtists({int limit = 10}) {
    final entries = _playCounts.toMap().entries.map((e) {
      return MapEntry(e.key.toString(), (e.value as num?)?.toInt() ?? 0);
    }).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(limit).map((e) => e.key).toList();
  }

  Map<String, int> getAllPlayCounts() {
    return _playCounts.toMap().map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
  }

  // --- Followed Artists ---
  List<String> getFollowedArtists() {
    return _followedArtists.values.map((e) => e.toString()).toList();
  }

  bool isArtistFollowed(String artist) {
    final target = artist.trim().toLowerCase();
    return _followedArtists.values
        .any((e) => e.toString().trim().toLowerCase() == target);
  }

  Future<void> toggleFollowArtist(String artist) async {
    final trimmed = artist.trim();
    if (trimmed.isEmpty) return;
    final key = trimmed.toLowerCase();
    if (_followedArtists.containsKey(key)) {
      await _followedArtists.delete(key);
    } else {
      await _followedArtists.put(key, trimmed);
    }
  }

  // --- New Releases Cache (6-hour TTL) ---
  bool isNewReleasesCacheValid({Duration ttl = const Duration(hours: 6)}) {
    final lastFetchedMs = _prefs.getInt('new_releases_last_fetched');
    if (lastFetchedMs == null) return false;
    final lastFetched = DateTime.fromMillisecondsSinceEpoch(lastFetchedMs);
    return DateTime.now().difference(lastFetched) < ttl;
  }

  List<SongModel> getCachedNewReleases() {
    final raw = _newReleases.get('items') as String?;
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => SongModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveNewReleasesCache(List<SongModel> songs) async {
    await _newReleases.put(
      'items',
      jsonEncode(songs.map((s) => s.toJson()).toList()),
    );
    await _prefs.setInt(
      'new_releases_last_fetched',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  // --- History ---
  List<SongModel> getHistory() {
    final raw = _history.get('items') as String?;
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => SongModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addToHistory(SongModel song) async {
    final list = getHistory().where((s) => s.id != song.id).toList();
    list.insert(0, song);
    if (list.length > 50) {
      list.removeRange(50, list.length);
    }
    await _history.put(
      'items',
      jsonEncode(list.map((s) => s.toJson()).toList()),
    );
  }

  // --- Liked Songs ---
  List<SongModel> getLikedSongs() {
    return _likedSongs.values
        .map((raw) => SongModel.fromJson(
              Map<String, dynamic>.from(jsonDecode(raw as String) as Map),
            ))
        .toList();
  }

  bool isLiked(String songId) => _likedSongs.containsKey(songId);

  Future<void> toggleLike(SongModel song) async {
    if (_likedSongs.containsKey(song.id)) {
      await _likedSongs.delete(song.id);
    } else {
      await _likedSongs.put(song.id, jsonEncode(song.toJson()));
    }
  }

  // --- Playlists ---
  List<PlaylistModel> getPlaylists() {
    return _playlists.values
        .map((raw) => PlaylistModel.fromJson(
              Map<String, dynamic>.from(jsonDecode(raw as String) as Map),
            ))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> savePlaylist(PlaylistModel playlist) async {
    await _playlists.put(playlist.id, jsonEncode(playlist.toJson()));
  }

  Future<void> deletePlaylist(String id) async {
    await _playlists.delete(id);
  }

  // --- Downloads ---
  List<SongModel> getDownloadedSongs() {
    return _downloads.values
        .map((raw) => SongModel.fromJson(
              Map<String, dynamic>.from(jsonDecode(raw as String) as Map),
            ))
        .toList();
  }

  SongModel? getDownloadedSong(String id) {
    final raw = _downloads.get(id) as String?;
    if (raw == null) return null;
    return SongModel.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  }

  Future<void> saveDownloadedSong(SongModel song) async {
    await _downloads.put(song.id, jsonEncode(song.toJson()));
  }

  Future<void> removeDownloadedSong(String id) async {
    await _downloads.delete(id);
  }

  // --- Audio Settings ---
  double getPlaybackSpeed() => (_settings.get('speed') as num?)?.toDouble() ?? 1.0;
  Future<void> setPlaybackSpeed(double speed) => _settings.put('speed', speed);

  double getPlaybackPitch() => (_settings.get('pitch') as num?)?.toDouble() ?? 1.0;
  Future<void> setPlaybackPitch(double pitch) => _settings.put('pitch', pitch);

  String getEqPreset() => (_settings.get('eq_preset') as String?) ?? 'Flat';
  Future<void> setEqPreset(String preset) => _settings.put('eq_preset', preset);

  // --- Backup & Restore ---
  Map<String, dynamic> exportAllData() {
    return {
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'playlists': getPlaylists().map((p) => p.toJson()).toList(),
      'likedSongs': getLikedSongs().map((s) => s.toJson()).toList(),
      'history': getHistory().map((s) => s.toJson()).toList(),
      'followedArtists': getFollowedArtists(),
      'playCounts': getAllPlayCounts(),
    };
  }

  Future<void> importAllData(Map<String, dynamic> data) async {
    final playlists = (data['playlists'] as List<dynamic>? ?? []);
    for (final p in playlists) {
      final model = PlaylistModel.fromJson(Map<String, dynamic>.from(p as Map));
      await savePlaylist(model);
    }

    final liked = (data['likedSongs'] as List<dynamic>? ?? []);
    for (final s in liked) {
      final model = SongModel.fromJson(Map<String, dynamic>.from(s as Map));
      await _likedSongs.put(model.id, jsonEncode(model.toJson()));
    }

    final history = (data['history'] as List<dynamic>? ?? []);
    if (history.isNotEmpty) {
      await _history.put('items', jsonEncode(history));
    }

    final followed = (data['followedArtists'] as List<dynamic>? ?? []);
    for (final artist in followed) {
      final name = artist.toString().trim();
      if (name.isNotEmpty) {
        await _followedArtists.put(name.toLowerCase(), name);
      }
    }

    final counts = (data['playCounts'] as Map<dynamic, dynamic>? ?? {});
    for (final entry in counts.entries) {
      await _playCounts.put(
        entry.key.toString(),
        (entry.value as num?)?.toInt() ?? 1,
      );
    }
  }
}
