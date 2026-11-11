import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:whatever/core/storage/api_key_store.dart';
import 'package:whatever/features/quote/data/quote_cache.dart';
import 'package:whatever/features/quote/domain/quote.dart';

class InMemoryKeyStore implements ApiKeyStore {
  InMemoryKeyStore([this.value]);

  String? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> save(String apiKey) async => value = apiKey.trim();
}

/// Cache fake that mimics the contract: pool match first, then any quote.
class InMemoryQuoteCache implements QuoteCache {
  InMemoryQuoteCache([List<Quote>? initial])
      : quotes = <Quote>[...?initial];

  final List<Quote> quotes;
  int reads = 0;

  @override
  Future<Quote?> randomAny() async {
    reads++;
    return quotes.isEmpty ? null : quotes.first;
  }

  @override
  Future<Quote?> randomForCategories(Set<String> categories) async {
    reads++;
    for (final quote in quotes) {
      if (quote.categories.any(categories.contains)) {
        return quote.asCached();
      }
    }
    return null;
  }

  @override
  Future<void> save(Quote quote) async {
    final exists = quotes.any(
      (existing) =>
          existing.content.trim().toLowerCase() ==
          quote.content.trim().toLowerCase(),
    );
    if (!exists) quotes.add(quote);
  }
}

Quote testQuote({
  String id = 'quote-id',
  String content = 'The only way out is through.',
  String author = 'Robert Frost',
  String? work,
  List<String> categories = const <String>['wisdom'],
  QuoteSource source = QuoteSource.api,
}) {
  final now = DateTime.utc(2026, 11, 11, 12);
  return Quote(
    id: id,
    content: content,
    author: author,
    work: work,
    categories: categories,
    source: source,
    fetchedAt: now,
    lastSeenAt: now,
  );
}

/// Dio adapter fake. Records the outgoing request so tests can prove the API
/// key never leaves the header.
class CapturingHttpAdapter implements HttpClientAdapter {
  CapturingHttpAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object? payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    payload is String ? payload : jsonEncode(payload),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}
