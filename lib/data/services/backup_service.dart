import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'storage_service.dart';

class BackupService {
  final StorageService _storage;

  BackupService(this._storage);

  Future<void> exportBackup() async {
    final data = _storage.exportAllData();
    final jsonString = const JsonEncoder.withIndent('  ').convert(data);
    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}/obsidian_music_backup_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(jsonString);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Obsidian Music Backup',
      ),
    );
  }

  Future<bool> importBackup() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result.isEmpty) return false;
    final path = result.single.path;
    if (path == null) return false;

    final content = await File(path).readAsString();
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) return false;

    await _storage.importAllData(decoded);
    return true;
  }
}
