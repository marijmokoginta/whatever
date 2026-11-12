import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/features/quote/domain/translation_language.dart';

void main() {
  test('default language is Indonesian', () {
    expect(TranslationLanguage.defaultLanguage.code, 'id');
    expect(TranslationLanguage.resolve(null), TranslationLanguage.indonesian);
    expect(TranslationLanguage.resolve(''), TranslationLanguage.indonesian);
  });

  test('registry covers the closed Azure list', () {
    final codes = TranslationLanguage.values.map((l) => l.code).toList();
    expect(codes, hasLength(20));
    expect(codes.toSet(), hasLength(20));
    expect(
      codes,
      containsAll(<String>[
        'id',
        'en',
        'ms',
        'zh-Hans',
        'ja',
        'ko',
        'hi',
        'ar',
        'th',
        'vi',
        'es',
        'pt',
        'fr',
        'de',
        'it',
        'nl',
        'pl',
        'ru',
        'tr',
        'uk',
      ]),
    );
  });

  test('every language has a non-empty label', () {
    for (final language in TranslationLanguage.values) {
      expect(language.label.trim(), isNotEmpty, reason: language.code);
      expect(language.code.trim(), isNotEmpty, reason: language.label);
    }
  });

  test('lookup handles whitespace and rejects unknown codes', () {
    expect(TranslationLanguage.byCode(' ja ')?.code, 'ja');
    expect(TranslationLanguage.byCode('xx'), isNull);
    expect(TranslationLanguage.resolve('xx'), TranslationLanguage.indonesian);
    expect(TranslationLanguage.resolve('  '), TranslationLanguage.indonesian);
    expect(TranslationLanguage.isSupported('zh-Hans'), isTrue);
    expect(TranslationLanguage.isSupported('zh'), isFalse);
  });
}
