import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whatever/app/app.dart';
import 'package:whatever/features/quote/application/quote_providers.dart';

import '../test/support/fakes.dart';

/// Widget smoke test: launch the app with fakes and confirm the mood entry points exist.
/// No device, network, or secure storage is involved.
void main() {
  testWidgets('app launches on the home screen', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          credentialStoreProvider.overrideWithValue(InMemoryCredentialStore()),
          quoteCacheProvider.overrideWithValue(InMemoryQuoteCache()),
        ],
        child: const WhateverApp(),
      ),
    );

    expect(find.text('whatever.'), findsOneWidget);
    expect(find.text('FUCK'), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
