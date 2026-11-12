/// Translation failure taxonomy (CONTRACTS §11). The presentation layer never
/// shows these; they stay in application/diagnostic layers.
enum TranslationFailureKind {
  notConfigured,
  invalidCredentials,
  unsupportedLanguage,
  rateLimited,
  network,
  invalidPayload,
}

class TranslationFailure implements Exception {
  const TranslationFailure(this.kind, [this.detail]);

  final TranslationFailureKind kind;

  /// Diagnostic only. Never contains the subscription key or the request text.
  final String? detail;

  @override
  String toString() => 'TranslationFailure(${kind.name})';
}

/// Provider tag persisted with every translation row.
const String azureTranslationProvider = 'azure';

/// One translated rendition of a quote (CONTRACTS §10). The original quote is
/// never replaced; this is additive content.
class Translation {
  const Translation({
    required this.id,
    required this.quoteId,
    required this.targetLanguage,
    required this.content,
    required this.provider,
    required this.translatedAt,
    required this.updatedAt,
  });

  final String id;
  final String quoteId;
  final String targetLanguage;
  final String content;
  final String provider;
  final DateTime translatedAt;
  final DateTime updatedAt;

  Translation copyWith({
    String? content,
    String? provider,
    DateTime? updatedAt,
  }) =>
      Translation(
        id: id,
        quoteId: quoteId,
        targetLanguage: targetLanguage,
        content: content ?? this.content,
        provider: provider ?? this.provider,
        translatedAt: translatedAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
