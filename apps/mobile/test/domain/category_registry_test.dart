import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/features/mood/domain/category_registry.dart';
import 'package:whatever/features/mood/domain/mood_preset.dart';

void main() {
  test('registry matches the verified API list', () {
    expect(categoryRegistry, hasLength(20));
    expect(categoryRegistry.toSet(), hasLength(20));
    expect(
      categoryRegistry,
      containsAll(<String>['wisdom', 'humor', 'death', 'leadership']),
    );
  });

  test('every mood pool is a subset of the registry', () {
    final registry = categoryRegistry.toSet();
    for (final mood in MoodPreset.all) {
      expect(mood.categories, isNotEmpty, reason: mood.id);
      expect(mood.categories.toSet(), hasLength(mood.categories.length),
          reason: '${mood.id} has duplicate categories');
      expect(registry.containsAll(mood.categories), isTrue, reason: mood.id);
    }
  });

  test('guess_what uses the full registry, not a subset', () {
    expect(MoodPreset.guessWhat.categories, categoryRegistry);
    expect(MoodPreset.fuck.categories.length, lessThan(20));
    expect(MoodPreset.thankGod.categories.length, lessThan(20));
  });

  test('mood ids are unique', () {
    expect(MoodPreset.all.map((mood) => mood.id).toSet(), hasLength(3));
  });
}
