import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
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
  static const String defaultGithubUrl = 'https://github.com';
  static const String _manifestUrlKey = 'update_manifest_url';

  final Dio _dio;

  UpdateService(this._dio);

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.0.0';
    }
  }

  Future<String> getSavedManifestUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_manifestUrlKey);
    if (saved == null || saved.trim().isEmpty) {
      return defaultGithubUrl;
    }
    return saved;
  }

  Future<void> saveManifestUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_manifestUrlKey, url.trim());
  }

  String _normalizeGithubReleaseApiUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.contains('api.github.com/repos/')) {
      return trimmed;
    }
    final match = RegExp(
      r'https?://github\.com/([^/]+)/([^/]+)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (match != null) {
      final owner = match.group(1)!;
      final repo = match.group(2)!.replaceAll('.git', '');
      return 'https://api.github.com/repos/$owner/$repo/releases/latest';
    }
    return trimmed;
  }

  Future<UpdateInfo?> checkForUpdate(String manifestUrl) async {
    final trimmed = manifestUrl.trim();
    if (trimmed.isEmpty || trimmed == defaultGithubUrl) {
      return null;
    }

    final currentVer = await getCurrentVersion();
    final apiUrl = _normalizeGithubReleaseApiUrl(trimmed);
    final response = await _dio.get<Map<String, dynamic>>(
      apiUrl,
      options: Options(
        headers: {'Accept': 'application/vnd.github+json'},
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    final data = response.data;
    if (data == null) return null;

    if (data.containsKey('tag_name')) {
      final tag = (data['tag_name'] as String? ?? '')
          .replaceFirst(RegExp(r'^v', caseSensitive: false), '');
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
      if (_isNewerVersion(tag, currentVer)) {
        return UpdateInfo(
          version: tag,
          buildNumber: 0,
          apkUrl: apkUrl,
          changelog: (data['body'] as String? ?? 'Pembaruan tersedia.'),
        );
      }
      return null;
    }

    final remoteVersion = (data['version'] as String? ?? currentVer)
        .replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final remoteBuild = (data['buildNumber'] as num?)?.toInt() ?? 0;
    final apkUrl = data['apkUrl'] as String? ?? '';
    final changelog = data['changelog'] as String? ?? 'Pembaruan tersedia.';

    if (apkUrl.isEmpty) return null;
    if (_isNewerVersion(remoteVersion, currentVer)) {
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
    final filePath = '${dir.path}/vynix_update.apk';
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }

    await _dio.download(
      apkUrl,
      filePath,
      options: Options(receiveTimeout: const Duration(minutes: 5)),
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
    final res = await OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
    if (res.type != ResultType.done) {
      throw Exception('Gagal membuka installer APK: ${res.message}');
    }
  }
}
