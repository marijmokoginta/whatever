/// Categories verified against API Ninjas, 2026-11 (CONTRACTS §3).
///
/// The API uses AND semantics for `categories`, so exactly one category is
/// sent per request.
const List<String> categoryRegistry = <String>[
  'wisdom',
  'philosophy',
  'life',
  'truth',
  'inspirational',
  'relationships',
  'love',
  'faith',
  'humor',
  'success',
  'courage',
  'happiness',
  'art',
  'writing',
  'fear',
  'nature',
  'time',
  'freedom',
  'death',
  'leadership',
];

/// Mood pools (CONTRACTS §2). `guess_what` intentionally reuses the full
/// registry rather than a curated subset.
const List<String> fuckCategories = <String>[
  'love',
  'relationships',
  'life',
  'fear',
  'truth',
  'wisdom',
  'philosophy',
];

const List<String> thankGodCategories = <String>[
  'faith',
  'happiness',
  'inspirational',
  'success',
  'courage',
  'nature',
];
