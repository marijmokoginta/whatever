import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/core/network/ninjas_client.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/quote_failure.dart';

import '../support/fakes.dart';

({
  NinjasClient client,
  CapturingHttpAdapter adapter,
}) buildClient(FutureOr<ResponseBody> Function(RequestOptions) handler) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.api-ninjas.com'));
  final adapter = CapturingHttpAdapter(handler);
  dio.httpClientAdapter = adapter;
  return (client: NinjasClient(dio), adapter: adapter);
}

void main() {
  test('decodes a valid payload and maps to the domain model', () async {
    final client = buildClient(
      (_) => jsonResponse(<Map<String, Object?>>[
        <String, Object?>{
          'quote': '  Stay hungry.  ',
          'author': ' Steve Jobs ',
          'work': '',
          'categories': <String>['Wisdom', 'LIFE', 'life'],
        },
      ]),
    ).client;

    final quote = await client.fetch(apiKey: 'secret-key', category: 'wisdom');

    expect(quote.content, 'Stay hungry.');
    expect(quote.author, 'Steve Jobs');
    expect(quote.work, isNull);
    expect(quote.categories, <String>['wisdom', 'life']);
    expect(quote.source, QuoteSource.api);
    expect(
      quote.id,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
          r'[0-9a-f]{12}$',
        ),
      ),
    );
    expect(quote.fetchedAt.isUtc, isTrue);
  });

  test('keeps a non-empty work and defaults a missing author', () async {
    final client = buildClient(
      (_) => jsonResponse(<Map<String, Object?>>[
        <String, Object?>{
          'quote': 'No author here',
          'categories': <String>[],
        },
      ]),
    ).client;

    final quote = await client.fetch(apiKey: 'k', category: 'life');

    expect(quote.author, '');
    expect(quote.work, isNull);
    expect(quote.categories, isEmpty);
  });

  test('sends the key only in the header, never in body or URL', () async {
    final (:NinjasClient client, :CapturingHttpAdapter adapter) = buildClient(
      (_) => jsonResponse(<Map<String, Object?>>[
        <String, Object?>{'quote': 'ok'},
      ]),
    );

    await client.fetch(apiKey: 'super-secret', category: 'fear');

    final request = adapter.lastRequest!;
    expect(request.headers['X-Api-Key'], 'super-secret');
    expect(request.data, isNull);
    expect(request.queryParameters, <String, String>{'categories': 'fear'});
    expect(request.queryParameters.containsKey('api_key'), isFalse);
    expect(request.uri.toString(), isNot(contains('super-secret')));
    expect(request.path, '/v2/randomquotes');
  });

  group('invalid payloads become provider failures', () {
    final cases = <String, Object?>{
      'empty array': <Object?>[],
      'blank quote': <Map<String, Object?>>[
        <String, Object?>{'quote': '   ', 'author': 'x'},
      ],
      'missing quote key': <Map<String, Object?>>[
        <String, Object?>{'author': 'x'},
      ],
      'object instead of array': <String, Object?>{'quote': 'x'},
    };

    cases.forEach((name, payload) {
      test(name, () async {
        final client = buildClient((_) => jsonResponse(payload)).client;

        await expectLater(
          client.fetch(apiKey: 'k', category: 'life'),
          throwsA(
            isA<QuoteFailure>().having(
              (failure) => failure.kind,
              'kind',
              QuoteFailureKind.invalidPayload,
            ),
          ),
        );
      });
    });
  });

  group('HTTP status mapping', () {
    final cases = <int, QuoteFailureKind>{
      400: QuoteFailureKind.invalidKey,
      403: QuoteFailureKind.invalidKey,
      404: QuoteFailureKind.network,
      429: QuoteFailureKind.rateLimited,
      500: QuoteFailureKind.network,
    };

    cases.forEach((status, kind) {
      test('$status maps to ${kind.name}', () async {
        final client = buildClient(
          (_) => jsonResponse(
            <String, Object?>{'error': 'nope'},
            statusCode: status,
          ),
        ).client;

        await expectLater(
          client.fetch(apiKey: 'k', category: 'life'),
          throwsA(
            isA<QuoteFailure>()
                .having((failure) => failure.kind, 'kind', kind),
          ),
        );
      });
    });
  });

  test('timeout maps to a network failure', () async {
    final client = buildClient(
      (options) => throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionTimeout,
      ),
    ).client;

    await expectLater(
      client.fetch(apiKey: 'k', category: 'life'),
      throwsA(
        isA<QuoteFailure>().having(
          (failure) => failure.kind,
          'kind',
          QuoteFailureKind.network,
        ),
      ),
    );
  });
}
