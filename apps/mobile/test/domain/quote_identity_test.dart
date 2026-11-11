import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/features/quote/domain/quote_identity.dart';

void main() {
  group('normalizeQuoteContent', () {
    test('trims, collapses whitespace and lowercases', () {
      expect(normalizeQuoteContent('  Hello   World  '), 'hello world');
      expect(normalizeQuoteContent('ONE\nTWO\tTHREE'), 'one two three');
    });

    test('strips one leading and one trailing quote character', () {
      expect(normalizeQuoteContent('"Hello"'), 'hello');
      expect(normalizeQuoteContent('“Hello”'), 'hello');
      expect(normalizeQuoteContent('“Quoted.”'), 'quoted.');
      expect(normalizeQuoteContent('"'), '');
    });

    test('does not strip quotes that are not at the edges', () {
      expect(normalizeQuoteContent('He said "hi" today'), 'he said "hi" today');
    });

    // Parity fixtures shared with apps/cli/internal/domain/quote_test.go.
    test('matches the Go normalizer on edge cases', () {
      expect(normalizeQuoteContent('”Hello”'), '”hello');
      expect(normalizeQuoteContent('“Hello“'), 'hello“');
      expect(normalizeQuoteContent('Hello\u0085World'), 'hello world');
      expect(normalizeQuoteContent('\ufeffHello'), '\ufeffhello');
    });
  });

  group('quoteContentHash', () {
    test('matches sha256 of the normalized content', () {
      expect(
        quoteContentHash('  Hello   World  '),
        'b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9',
      );
      expect(
        quoteContentHash('“Quoted.”'),
        '31b9222c5c667d0d76ae300c02234821737c6a4f31ac571c713d126a776d7583',
      );
      expect(
        quoteContentHash('The only way out is through'),
        '1000c2b08b5d04895fb8dcd18f769abf07bf3b8d788e032d26bb8a55b0893236',
      );
    });

    test('case and spacing differences collapse to the same hash', () {
      expect(
        quoteContentHash('HELLO   world'),
        quoteContentHash('hello world'),
      );
    });
  });
}
