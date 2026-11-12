import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/app/theme/theme.dart';
import 'package:whatever/core/storage/credential_store.dart';
import 'package:whatever/features/quote/application/quote_providers.dart';
import 'package:whatever/features/settings/presentation/settings_screen.dart';

import '../support/fakes.dart';

Widget buildSettings({InMemoryCredentialStore? credentials}) {
  return ProviderScope(
    overrides: [
      credentialStoreProvider.overrideWithValue(
        credentials ?? InMemoryCredentialStore(),
      ),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      home: const SettingsScreen(),
    ),
  );
}

void main() {
  testWidgets('shows the three sections in order with English UI',
      (tester) async {
    await tester.pumpWidget(buildSettings());
    await tester.pumpAndSettle();

    expect(find.text('APPLICATION'), findsOneWidget);
    expect(find.text('Application language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('QUOTE PREFERENCES'), findsOneWidget);
    expect(find.text('Quote Translation Language'), findsOneWidget);
    expect(find.text('Indonesian'), findsOneWidget);
    expect(find.text('API CONFIGURATION'), findsOneWidget);
    expect(find.text('API Ninjas key'), findsOneWidget);
    expect(find.text('Azure Translator key'), findsOneWidget);
    expect(find.text('Azure region'), findsOneWidget);
    expect(
      find.text(
        'Choose the language used for translated quotes. This does not change '
        'the application language.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('changing the translation language persists immediately',
      (tester) async {
    final credentials = InMemoryCredentialStore();
    await tester.pumpWidget(buildSettings(credentials: credentials));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Quote Translation Language'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Japanese'));
    await tester.pumpAndSettle();

    expect(
      credentials.values[quoteTargetLanguageStorageKey],
      'ja',
    );
    expect(find.text('Translation language saved.'), findsOneWidget);
    expect(find.text('Japanese'), findsOneWidget);
  });

  testWidgets('a stored key is never rendered, only a Saved hint',
      (tester) async {
    await tester.pumpWidget(
      buildSettings(
        credentials: InMemoryCredentialStore(apiKey: 'super-secret-key'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('super-secret-key'), findsNothing);
    expect(find.textContaining('Saved'), findsOneWidget);

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('saving a new key writes it and clears the field',
      (tester) async {
    final credentials = InMemoryCredentialStore();
    await tester.pumpWidget(buildSettings(credentials: credentials));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'new-ninjas-key',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Save key').first);
    await tester.tap(find.text('Save key').first);
    await tester.pumpAndSettle();

    expect(
      credentials.values[apiNinjasKeyStorageKey],
      'new-ninjas-key',
    );
    expect(find.text('API Ninjas key saved.'), findsOneWidget);
    expect(find.textContaining('Saved'), findsOneWidget);

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, isEmpty);
  });
}
