class CleanedMetadata {
  final String title;
  final String artist;

  const CleanedMetadata({required this.title, required this.artist});
}

class MetadataCleaner {
  MetadataCleaner._();

  static final RegExp _noisePattern = RegExp(
    r'(\(|\[)?\s*(official\s*(music\s*)?(video|audio|lyric\s*video|visualizer|mv)|'
    r'lyric\s*video|lyrics?|mv|m/v|4k|8k|hd|hq|1080p|720p|60fps|'
    r'explicit|clean\s*version|audio\s*only|full\s*song|remastered(\s*\d{4})?)\s*(\)|\])?',
    caseSensitive: false,
  );

  static final RegExp _featPattern = RegExp(
    r'\s*(\(|\[)?(feat\.?|ft\.?|featuring)\s+[^)\]]+(\)|\])?',
    caseSensitive: false,
  );

  static final RegExp _multiSpace = RegExp(r'\s{2,}');
  static final RegExp _emptyBrackets = RegExp(r'\(\s*\)|\[\s*\]');

  static String cleanTitleText(String rawTitle) {
    var result = rawTitle
        .replaceAll(_noisePattern, '')
        .replaceAll(_emptyBrackets, '')
        .replaceAll(_multiSpace, ' ')
        .trim();
    result = result.replaceAll(RegExp(r'^[-–—|:\s]+|[-–—|:\s]+$'), '').trim();
    return result.isEmpty ? rawTitle.trim() : result;
  }

  static String cleanChannelArtist(String rawArtist) {
    return rawArtist
        .replaceAll(
          RegExp(r'\s*-\s*Topic$', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'\s*(Official|VEVO|Music)$', caseSensitive: false),
          '',
        )
        .trim();
  }

  static CleanedMetadata parse({
    required String rawTitle,
    required String fallbackArtist,
  }) {
    final cleaned = cleanTitleText(rawTitle);
    final separators = [' - ', ' – ', ' | ', ' // '];

    for (final sep in separators) {
      if (cleaned.contains(sep)) {
        final idx = cleaned.indexOf(sep);
        final left = cleaned.substring(0, idx).trim();
        final right = cleaned.substring(idx + sep.length).trim();
        if (left.isNotEmpty && right.isNotEmpty) {
          final cleanSong = right.replaceAll(_featPattern, '').trim();
          return CleanedMetadata(
            artist: cleanChannelArtist(left),
            title: cleanSong.isEmpty ? right : cleanSong,
          );
        }
      }
    }

    final cleanSong = cleaned.replaceAll(_featPattern, '').trim();
    final artist = cleanChannelArtist(fallbackArtist);
    return CleanedMetadata(
      artist: artist.isEmpty ? 'Unknown Artist' : artist,
      title: cleanSong.isEmpty ? cleaned : cleanSong,
    );
  }
}
