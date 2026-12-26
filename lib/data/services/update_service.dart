import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UpdateInfo {
  final String version;
  final int buildNumber;
  final String apkUrl;
  final String changelog;

  const UpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.changelog,
  });
}

class UpdateService {
  static const String currentVersion = '1.0.0';
  static const int currentBuildNumber = 1;
  static const String _manifestUrlKey = 'update_manifest_url';
  static const MethodChannel _channel = MethodChannel(
    'com.mfaisal.music.obsidian_music/updater',
  );

  final Dio _dio;

  UpdateService(this._dio);

  Future<String> getSavedManifestUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_manifestUrlKey) ?? '';
  }

  Future<void> saveManifestUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_manifestUrlKey, url.trim());
  }

  Future<UpdateInfo?> checkForUpdate(String manifestUrl) async {
    final trimmed = manifestUrl.trim();
    if (trimmed.isEmpty) {
      throw Exception('URL manifest pembaruan belum diatur.');
    }

    final response = await _dio.get<Map<String, dynamic>>(trimmed);
    final data = response.data;
    if (data == null) return null;

    // Support both custom JSON and GitHub Releases API format
    if (data.containsKey('tag_name')) {
      final tag = (data['tag_name'] as String? ?? '').replaceFirst('v', '');
      final assets = (data['assets'] as List<dynamic>? ?? []);
      String? apkUrl;
      for (final asset in assets) {
        final map = Map<String, dynamic>.from(asset as Map);
        final name = (map['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = map['browser_download_url'] as String?;
          if (name.contains('arm64')) break;
        }
      }
      if (apkUrl == null) return null;
      if (_isNewerVersion(tag, currentVersion)) {
        return UpdateInfo(
          version: tag,
          buildNumber: currentBuildNumber + 1,
          apkUrl: apkUrl,
          changelog: (data['body'] as String? ?? 'Pembaruan tersedia.'),
        );
      }
      return null;
    }

    final remoteVersion = data['version'] as String? ?? currentVersion;
    final remoteBuild = (data['buildNumber'] as num?)?.toInt() ?? currentBuildNumber;
    final apkUrl = data['apkUrl'] as String? ?? '';
    final changelog = data['changelog'] as String? ?? 'Pembaruan tersedia.';

    if (apkUrl.isEmpty) return null;
    if (remoteBuild > currentBuildNumber ||
        _isNewerVersion(remoteVersion, currentVersion)) {
      return UpdateInfo(
        version: remoteVersion,
        buildNumber: remoteBuild,
        apkUrl: apkUrl,
        changelog: changelog,
      );
    }
    return null;
  }

  bool _isNewerVersion(String remote, String local) {
    final rParts = remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lParts = local.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = rParts.length > lParts.length ? rParts.length : lParts.length;
    for (int i = 0; i < len; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }

  Future<void> downloadAndInstall(
    String apkUrl, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/obsidian_music_update.apk';
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }

    await _dio.download(
      apkUrl,
      filePath,
      onReceiveProgress: (received, total) {
        if (total > 0 && onProgress != null) {
          onProgress(received / total);
        }
      },
    );

    await installApkFile(filePath);
  }

  Future<bool> pickAndInstallLocalApk() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
    );
    if (result.isEmpty) return false;
    final path = result.single.path;
    if (path == null) return false;
    await installApkFile(path);
    return true;
  }

  Future<void> installApkFile(String path) async {
    await _channel.invokeMethod<bool>('installApk', {'path': path});
  }
}
