import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian_music/core/utils/metadata_cleaner.dart';

void main() {
  test('MetadataCleaner strips noise tags and splits artist and title', () {
    final res = MetadataCleaner.parse(
      rawTitle: 'Tulus - Hati-Hati di Jalan (Official Music Video) [4K]',
      fallbackArtist: 'Tulus',
    );
    expect(res.artist, 'Tulus');
    expect(res.title, 'Hati-Hati di Jalan');
  });
}
