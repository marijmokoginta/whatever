import 'dart:convert';

import 'package:crypto/crypto.dart';

// Whitespace set must match Go's unicode.IsSpace, which `strings.Fields` uses
// on the other side of the contract (§5). Dart's `\s` / `trim()` differ on
// U+0085 and U+FEFF, so spell the set out.
const String _spaceClass =
    r'\t\n\v\f\r \u0085\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000';

/// CONTRACTS §5: collapse whitespace runs to one space, lowercase, then strip
/// one leading (`"` or `“`) and one trailing (`"` or `”`) quote character.
String normalizeQuoteContent(String raw) {
  final pieces = raw
      .split(RegExp('[$_spaceClass]+'))
      .where((piece) => piece.isNotEmpty);
  var value = pieces.join(' ').toLowerCase();

  if (value.startsWith('"') || value.startsWith('“')) {
    value = value.substring(1);
  }
  if (value.endsWith('"') || value.endsWith('”')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// Cache identity: `sha256(normalized_content)` as lowercase hex.
String quoteContentHash(String raw) =>
    sha256.convert(utf8.encode(normalizeQuoteContent(raw))).toString();
