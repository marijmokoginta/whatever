import 'category_registry.dart';

/// A product-level mood. The API only knows categories.
class MoodPreset {
  const MoodPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.loadingCopy,
    required this.categories,
  });

  final String id;
  final String label;
  final String description;
  final String loadingCopy;
  final List<String> categories;

  static const MoodPreset fuck = MoodPreset(
    id: 'fuck',
    label: 'FUCK',
    description: "Life's being difficult.",
    loadingCopy: 'Finding the words you might need...',
    categories: fuckCategories,
  );

  static const MoodPreset thankGod = MoodPreset(
    id: 'thank_god',
    label: 'THANK GOD',
    description: 'Something feels right.',
    loadingCopy: 'A little reminder of the good things...',
    categories: thankGodCategories,
  );

  static const MoodPreset guessWhat = MoodPreset(
    id: 'guess_what',
    label: 'GUESS WHAT',
    description: 'Surprise me.',
    loadingCopy: "Let's see what life has for you...",
    categories: categoryRegistry,
  );

  static const List<MoodPreset> all = <MoodPreset>[fuck, thankGod, guessWhat];

  @override
  bool operator ==(Object other) => other is MoodPreset && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
