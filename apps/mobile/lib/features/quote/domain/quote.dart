import 'dart:math';

enum QuoteSource {
  api('api_ninjas'),
  cache('cache');

  const QuoteSource(this.value);

  final String value;
}

/// CONTRACTS §1. `source` is a presentation-time value: cached quotes are
/// always reconstructed with [QuoteSource.cache].
class Quote {
  const Quote({
    required this.id,
    required this.content,
    required this.author,
    required this.work,
    required this.categories,
    required this.source,
    required this.fetchedAt,
    required this.lastSeenAt,
  });

  final String id;
  final String content;
  final String author;
  final String? work;
  final List<String> categories;
  final QuoteSource source;
  final DateTime fetchedAt;
  final DateTime lastSeenAt;

  String get authorLabel => author.trim().isEmpty ? 'Unknown' : author.trim();

  /// Copy/share include both versions when a translation is present
  /// (CONTRACTS §9). No language tags, no source labels.
  String shareText({String? translatedContent}) {
    final parts = <String>['"$content"'];
    if (author.trim().isNotEmpty) parts.add('— ${author.trim()}');
    final translation = translatedContent?.trim();
    if (translation != null && translation.isNotEmpty) {
      parts.add(translation);
    }
    return parts.join('\n\n');
  }

  /// The same quote re-keyed with the id the cache actually stored.
  Quote withId(String value) => Quote(
        id: value,
        content: content,
        author: author,
        work: work,
        categories: categories,
        source: source,
        fetchedAt: fetchedAt,
        lastSeenAt: lastSeenAt,
      );

  Quote asCached() => Quote(
        id: id,
        content: content,
        author: author,
        work: work,
        categories: categories,
        source: QuoteSource.cache,
        fetchedAt: fetchedAt,
        lastSeenAt: lastSeenAt,
      );
}

/// UUID v4 generated locally; the API has no quote identity (CONTRACTS §1).
String newQuoteId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int index) => bytes[index].toRadixString(16).padLeft(2, '0');
  return '${hex(0)}${hex(1)}${hex(2)}${hex(3)}-'
      '${hex(4)}${hex(5)}-'
      '${hex(6)}${hex(7)}-'
      '${hex(8)}${hex(9)}-'
      '${hex(10)}${hex(11)}${hex(12)}${hex(13)}${hex(14)}${hex(15)}';
}
