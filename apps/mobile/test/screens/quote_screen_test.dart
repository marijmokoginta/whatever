import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/app/theme/theme.dart';
import 'package:whatever/core/design_system/cached_badge.dart';
import 'package:whatever/core/design_system/hairline_divider.dart';
import 'package:whatever/core/network/ninjas_client.dart';
import 'package:whatever/core/storage/credential_store.dart';
import 'package:whatever/features/mood/domain/mood_preset.dart';
import 'package:whatever/features/quote/application/quote_providers.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/quote_failure.dart';
import 'package:whatever/features/quote/domain/translation.dart';
import 'package:whatever/features/quote/domain/translation_language.dart';
import 'package:whatever/features/quote/presentation/quote_screen.dart';

import '../support/fakes.dart';

class _StubQuoteClient implements QuoteSourceClient {
  _StubQuoteClient({this.quote, this.failure});

  final Quote? quote;
  final Object? failure;
  int calls = 0;

  @override
  Future<Quote> fetch({
    required String apiKey,
    required String category,
  }) async {
    calls++;
    final error = failure;
    if (error != null) throw error;
    return quote!;
  }
}

Widget buildQuoteApp({
  required InMemoryCredentialStore credentials,
  required InMemoryQuoteCache cache,
  required QuoteSourceClient client,
  FakeTranslationClient? translator,
  InMemoryTranslationCache? translations,
  MoodPreset mood = MoodPreset.fuck,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      credentialStoreProvider.overrideWithValue(credentials),
      quoteCacheProvider.overrideWithValue(cache),
      quoteClientProvider.overrideWithValue(client),
      translationCacheProvider.overrideWithValue(
        translations ?? InMemoryTranslationCache(),
      ),
      translationClientProvider.overrideWithValue(
        translator ?? FakeTranslationClient(),
      ),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: QuoteScreen(mood: mood),
    ),
  );
}

void main() {
  testWidgets('renders original and translation without any labels',
      (tester) async {
    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(
          quote: testQuote(content: 'The only way out is through.'),
        ),
        translator: FakeTranslationClient(result: 'Satu-satunya jalan keluar.'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('The only way out is through.'), findsOneWidget);
    expect(find.text('Satu-satunya jalan keluar.'), findsOneWidget);
    expect(find.text('— Robert Frost'), findsOneWidget);

    expect(find.textContaining('CATEGORY'), findsNothing);
    expect(find.textContaining('ORIGINAL'), findsNothing);
    expect(find.textContaining('TRANSLATED'), findsNothing);
    expect(find.textContaining('Indonesian'), findsNothing);
  });

  testWidgets('translation failure leaves the original untouched',
      (tester) async {
    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'bad-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(quote: testQuote(content: 'Still here')),
        translator: FakeTranslationClient(
          failure: const TranslationFailure(
            TranslationFailureKind.invalidCredentials,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Still here'), findsOneWidget);
    expect(find.text('— Robert Frost'), findsOneWidget);
    expect(find.byType(HairlineDivider), findsNothing);
    expect(find.textContaining('Translation'), findsNothing);
  });

  testWidgets('copy includes both versions when a translation is shown',
      (tester) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map<dynamic, dynamic>)['text']
              as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(quote: testQuote()),
        translator: FakeTranslationClient(result: 'Terjemahan asli.'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Copy quote'));
    await tester.pumpAndSettle();

    expect(
      clipboardText,
      '"The only way out is through."\n\n— Robert Frost\n\nTerjemahan asli.',
    );
  });

  testWidgets('cached quotes keep the offline marker and get translations',
      (tester) async {
    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(<Quote>[
          testQuote(content: 'Cached wisdom', categories: <String>['love']),
        ]),
        client: _StubQuoteClient(
          failure: const QuoteFailure(QuoteFailureKind.network),
        ),
        translator: FakeTranslationClient(result: 'Kebijaksanaan tersimpan.'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cached wisdom'), findsOneWidget);
    expect(find.byType(CachedBadge), findsOneWidget);
    expect(find.text('Kebijaksanaan tersimpan.'), findsOneWidget);
  });

  testWidgets('reduced motion still reveals the translation', (tester) async {
    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(quote: testQuote()),
        translator: FakeTranslationClient(result: 'Tanpa animasi.'),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tanpa animasi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('original renders before the translation resolves',
      (tester) async {
    final translator = FakeTranslationClient(
      result: 'Datang kemudian.',
      delay: const Duration(milliseconds: 400),
    );

    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(quote: testQuote(content: 'Original first')),
        translator: translator,
      ),
    );
    await tester.pump();

    expect(find.text('Original first'), findsOneWidget);
    expect(find.text('Datang kemudian.'), findsNothing);
    expect(find.byType(HairlineDivider), findsNothing);

    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();

    expect(find.text('Datang kemudian.'), findsOneWidget);
  });

  testWidgets('changing the language re-resolves the displayed quote',
      (tester) async {
    final credentials = InMemoryCredentialStore(
      apiKey: 'api-key',
      azureKey: 'azure-key',
    );
    final translator = FakeTranslationClient(result: 'Terjemahan asli.');

    await tester.pumpWidget(
      buildQuoteApp(
        credentials: credentials,
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(quote: testQuote()),
        translator: translator,
      ),
    );
    await tester.pumpAndSettle();

    expect(translator.calls, 1);
    expect(translator.lastLanguage, 'id');

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QuoteScreen)),
    );
    await container
        .read(targetLanguageProvider.notifier)
        .select(TranslationLanguage.japanese);
    await tester.pumpAndSettle();

    expect(credentials.values[quoteTargetLanguageStorageKey], 'ja');
    expect(translator.calls, 2);
    expect(translator.lastLanguage, 'ja');
  });

  testWidgets('no overflow at 1.3 text scale on a narrow screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildQuoteApp(
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        cache: InMemoryQuoteCache(),
        client: _StubQuoteClient(
          quote: testQuote(
            content: 'A deliberately long quote that has to wrap across many '
                'lines without breaking the layout at all.',
            author: 'A Rather Long Author Name',
          ),
        ),
        translator: FakeTranslationClient(
          result: 'Kutipan yang sengaja panjang dan harus dibungkus menjadi '
              'beberapa baris tanpa merusak tata letak.',
        ),
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('— A Rather Long Author Name'), findsOneWidget);
  });
}
