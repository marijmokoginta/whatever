import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  test('share text is unchanged when no translation is present', () {
    final quote = testQuote(content: 'Stay hungry.', author: 'Steve Jobs');

    expect(quote.shareText(), '"Stay hungry."\n\n— Steve Jobs');
  });

  test('share text appends the translation without a language tag', () {
    final quote = testQuote(content: 'Stay hungry.', author: 'Steve Jobs');

    expect(
      quote.shareText(translatedContent: 'Tetap lapar.'),
      '"Stay hungry."\n\n— Steve Jobs\n\nTetap lapar.',
    );
  });

  test('missing author keeps the quote and translation only', () {
    final quote = testQuote(content: 'No author.', author: '');

    expect(quote.shareText(), '"No author."');
    expect(
      quote.shareText(translatedContent: 'Tanpa penulis.'),
      '"No author."\n\nTanpa penulis.',
    );
  });

  test('blank translated content is ignored', () {
    final quote = testQuote(content: 'Hi.', author: 'A');

    expect(quote.shareText(translatedContent: '   '), '"Hi."\n\n— A');
  });
}
