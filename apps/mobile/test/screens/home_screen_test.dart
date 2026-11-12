import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whatever/app/app.dart';
import 'package:whatever/app/theme/colors.dart';
import 'package:whatever/core/design_system/mood_card.dart';
import 'package:whatever/core/design_system/mood_loop.dart';
import 'package:whatever/core/network/ninjas_client.dart';
import 'package:whatever/core/storage/credential_store.dart';
import 'package:whatever/features/mood/domain/mood_preset.dart';
import 'package:whatever/features/quote/application/quote_providers.dart';
import 'package:whatever/features/quote/data/quote_cache.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/quote_failure.dart';

import '../support/fakes.dart';

class _FailingClient implements QuoteSourceClient {
  @override
  Future<Quote> fetch({
    required String apiKey,
    required String category,
  }) async {
    throw const QuoteFailure(QuoteFailureKind.network);
  }
}

Widget buildApp({
  CredentialStore? credentials,
  QuoteCache? cache,
  QuoteSourceClient? client,
}) {
  return ProviderScope(
    overrides: [
      credentialStoreProvider.overrideWithValue(
        credentials ?? InMemoryCredentialStore(),
      ),
      quoteCacheProvider.overrideWithValue(cache ?? InMemoryQuoteCache()),
      quoteClientProvider.overrideWithValue(client ?? _FailingClient()),
      translationCacheProvider.overrideWithValue(InMemoryTranslationCache()),
      translationClientProvider.overrideWithValue(FakeTranslationClient()),
    ],
    child: const WhateverApp(),
  );
}

void main() {
  testWidgets('home renders the wordmark and three moods', (tester) async {
    await tester.pumpWidget(buildApp());

    expect(find.text('whatever.'), findsOneWidget);
    expect(find.text("What's the mood today?"), findsOneWidget);
    expect(find.text('FUCK'), findsOneWidget);
    expect(find.text('THANK GOD'), findsOneWidget);
    expect(find.text('GUESS WHAT'), findsOneWidget);
  });

  testWidgets('tapping a mood navigates to the quote screen', (tester) async {
    await tester.pumpWidget(buildApp());

    await tester.tap(find.text('FUCK'));
    await tester.pumpAndSettle();

    expect(find.text("No key, no quotes."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
  });

  testWidgets('cached fallback renders the quote with a cached marker',
      (tester) async {
    final cache = InMemoryQuoteCache(<Quote>[
      testQuote(
        content: 'Cached wisdom',
        categories: <String>['love'],
      ),
    ]);

    await tester.pumpWidget(
      buildApp(
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
        cache: cache,
      ),
    );

    await tester.tap(find.text('FUCK'));
    await tester.pumpAndSettle();

    expect(find.text('Cached wisdom'), findsOneWidget);
    expect(find.text('OFFLINE · CACHED'), findsOneWidget);
  });

  testWidgets('reduced motion collapses press animation and stops the loop',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: <Widget>[
                MoodCard(
                  mood: MoodPreset.fuck,
                  palette: AppColors.fuck,
                  onTap: () {},
                ),
                const SizedBox(height: 24),
                const MoodLoop(color: Colors.black),
              ],
            ),
          ),
        ),
      ),
    );

    final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.duration, Duration.zero);
    expect(
      find.descendant(
        of: find.byType(MoodLoop),
        matching: find.byType(AnimatedBuilder),
      ),
      findsNothing,
    );

    // Settles because the decorative loop is not running.
    await tester.pumpAndSettle();
  });
}
