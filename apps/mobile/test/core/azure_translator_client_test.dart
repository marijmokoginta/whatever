import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/core/network/azure_translator_client.dart';
import 'package:whatever/features/quote/domain/translation.dart';

import '../support/fakes.dart';

({
  AzureTranslatorClient client,
  CapturingHttpAdapter adapter,
}) buildClient(FutureOr<ResponseBody> Function(RequestOptions) handler) {
  final dio = Dio(
    BaseOptions(baseUrl: 'https://api.cognitive.microsofttranslator.com'),
  );
  final adapter = CapturingHttpAdapter(handler);
  dio.httpClientAdapter = adapter;
  return (client: AzureTranslatorClient(dio), adapter: adapter);
}

Future<TranslationFailure> failureFor(
  Future<String> future,
) async {
  try {
    await future;
  } on TranslationFailure catch (failure) {
    return failure;
  }
  fail('expected a TranslationFailure');
}

void main() {
  test('translates and takes translations[0].text, trimmed', () async {
    final built = buildClient(
      (_) => jsonResponse(<Map<String, Object?>>[
        <String, Object?>{
          'translations': <Map<String, String>>[
            <String, String>{'text': '  Halo dunia.  ', 'to': 'id'},
          ],
        },
      ]),
    );

    final text = await built.client.translate(
      apiKey: 'secret-key',
      region: '',
      text: 'Hello world.',
      targetLanguage: 'id',
    );

    expect(text, 'Halo dunia.');
    final request = built.adapter.lastRequest!;
    expect(request.method, 'POST');
    expect(request.path, '/translate');
    expect(request.queryParameters['api-version'], '3.0');
    expect(request.queryParameters['from'], 'en');
    expect(request.queryParameters['to'], 'id');
    expect(request.data, <Map<String, String>>[
      <String, String>{'Text': 'Hello world.'},
    ]);
    expect(
      request.headers['Ocp-Apim-Subscription-Key'],
      'secret-key',
    );
    expect(
      request.headers['Content-Type'],
      contains('application/json'),
    );
    expect(
      request.headers.containsKey('Ocp-Apim-Subscription-Region'),
      isFalse,
    );
  });

  test('sends the region header when a region is provided', () async {
    final built = buildClient(
      (_) => jsonResponse(<Map<String, Object?>>[
        <String, Object?>{
          'translations': <Map<String, String>>[
            <String, String>{'text': 'Halo', 'to': 'id'},
          ],
        },
      ]),
    );

    await built.client.translate(
      apiKey: 'k',
      region: ' southeastasia ',
      text: 'Hello',
      targetLanguage: 'id',
    );

    expect(
      built.adapter.lastRequest!.headers['Ocp-Apim-Subscription-Region'],
      'southeastasia',
    );
  });

  test('rejects an unsupported target language before any request', () async {
    final built = buildClient(
      (_) => jsonResponse(<String, Object?>{}),
    );

    final failure = await failureFor(
      built.client.translate(
        apiKey: 'k',
        region: '',
        text: 'Hello',
        targetLanguage: 'xx',
      ),
    );

    expect(failure.kind, TranslationFailureKind.unsupportedLanguage);
    expect(built.adapter.lastRequest, isNull);
  });

  test('rejects a missing key before any request', () async {
    final built = buildClient((_) => jsonResponse(<String, Object?>{}));

    final failure = await failureFor(
      built.client.translate(
        apiKey: '  ',
        region: '',
        text: 'Hello',
        targetLanguage: 'id',
      ),
    );

    expect(failure.kind, TranslationFailureKind.notConfigured);
    expect(built.adapter.lastRequest, isNull);
  });

  group('invalid payloads', () {
    final payloads = <String, Object?>{
      'empty array': <Object?>[],
      'object instead of array': <String, Object?>{'translations': 'x'},
      'missing translations': <Map<String, Object?>>[
        <String, Object?>{'foo': 'bar'},
      ],
      'empty translations': <Map<String, Object?>>[
        <String, Object?>{'translations': <Object?>[]},
      ],
      'blank text': <Map<String, Object?>>[
        <String, Object?>{
          'translations': <Map<String, String>>[
            <String, String>{'text': '   ', 'to': 'id'},
          ],
        },
      ],
      'invalid json': 'not json at all',
    };

    payloads.forEach((name, payload) {
      test(name, () async {
        final built = buildClient((_) => jsonResponse(payload));

        final failure = await failureFor(
          built.client.translate(
            apiKey: 'k',
            region: '',
            text: 'Hello',
            targetLanguage: 'id',
          ),
        );

        expect(failure.kind, TranslationFailureKind.invalidPayload);
      });
    });
  });

  group('HTTP status mapping', () {
    final cases = <int, TranslationFailureKind>{
      400: TranslationFailureKind.unsupportedLanguage,
      401: TranslationFailureKind.invalidCredentials,
      403: TranslationFailureKind.invalidCredentials,
      429: TranslationFailureKind.rateLimited,
      408: TranslationFailureKind.network,
      500: TranslationFailureKind.network,
      503: TranslationFailureKind.network,
    };

    cases.forEach((status, kind) {
      test('$status maps to ${kind.name}', () async {
        final built = buildClient(
          (_) => jsonResponse(
            <String, Object?>{'error': 'nope'},
            statusCode: status,
          ),
        );

        final failure = await failureFor(
          built.client.translate(
            apiKey: 'super-secret',
            region: '',
            text: 'Hello',
            targetLanguage: 'id',
          ),
        );

        expect(failure.kind, kind);
        expect(failure.toString(), isNot(contains('super-secret')));
        expect(failure.detail ?? '', isNot(contains('super-secret')));
      });
    });
  });

  test('timeout maps to a network failure without leaking the key', () async {
    final built = buildClient(
      (options) => throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
      ),
    );

    final failure = await failureFor(
      built.client.translate(
        apiKey: 'timeout-secret',
        region: '',
        text: 'Hello',
        targetLanguage: 'id',
      ),
    );

    expect(failure.kind, TranslationFailureKind.network);
    expect(failure.toString(), isNot(contains('timeout-secret')));
  });
}
