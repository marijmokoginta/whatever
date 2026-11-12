/// Closed registry of Azure `to` codes (CONTRACTS §10). Unknown codes are
/// rejected before any request is made.
enum TranslationLanguage {
  indonesian('id', 'Indonesian'),
  english('en', 'English'),
  malay('ms', 'Malay'),
  chineseSimplified('zh-Hans', 'Chinese (Simplified)'),
  japanese('ja', 'Japanese'),
  korean('ko', 'Korean'),
  hindi('hi', 'Hindi'),
  arabic('ar', 'Arabic'),
  thai('th', 'Thai'),
  vietnamese('vi', 'Vietnamese'),
  spanish('es', 'Spanish'),
  portuguese('pt', 'Portuguese'),
  french('fr', 'French'),
  german('de', 'German'),
  italian('it', 'Italian'),
  dutch('nl', 'Dutch'),
  polish('pl', 'Polish'),
  russian('ru', 'Russian'),
  turkish('tr', 'Turkish'),
  ukrainian('uk', 'Ukrainian');

  const TranslationLanguage(this.code, this.label);

  final String code;
  final String label;

  static const TranslationLanguage defaultLanguage =
      TranslationLanguage.indonesian;

  /// The language the API Ninjas provider writes in.
  static const TranslationLanguage sourceLanguage = TranslationLanguage.english;

  static TranslationLanguage? byCode(String? code) {
    final trimmed = code?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    for (final language in values) {
      if (language.code == trimmed) return language;
    }
    return null;
  }

  /// Invalid or missing stored values fall back to [defaultLanguage].
  static TranslationLanguage resolve(String? code) =>
      byCode(code) ?? defaultLanguage;

  static bool isSupported(String code) => byCode(code) != null;
}
