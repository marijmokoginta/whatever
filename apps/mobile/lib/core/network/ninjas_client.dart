import 'package:dio/dio.dart';

import '../../features/quote/domain/quote.dart';
import '../../features/quote/domain/quote_failure.dart';

/// Minimal contract the fetch service depends on, so tests can swap the
/// network out without touching Dio.
abstract class QuoteSourceClient {
  Future<Quote> fetch({required String apiKey, required String category});
}

/// Dio adapter for API Ninjas random quotes (CONTRACTS §3/§4).
///
/// Only `categories` is sent as a query parameter and the key only ever lives
/// in the `X-Api-Key` header — never in a body, URL, or log.
class NinjasClient implements QuoteSourceClient {
  NinjasClient(this._dio);

  factory NinjasClient.create() {
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.api-ninjas.com',
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return NinjasClient(dio);
  }

  static const String endpoint = '/v2/randomquotes';

  final Dio _dio;

  @override
  Future<Quote> fetch({required String apiKey, required String category}) async {
    try {
      final response = await _dio.get<dynamic>(
        endpoint,
        queryParameters: <String, String>{'categories': category},
        options: Options(headers: <String, String>{'X-Api-Key': apiKey}),
      );
      final quote = _decode(response.data);
      final now = DateTime.now().toUtc();
      return Quote(
        id: newQuoteId(),
        content: quote.content,
        author: quote.author,
        work: quote.work,
        categories: quote.categories,
        source: QuoteSource.api,
        fetchedAt: now,
        lastSeenAt: now,
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  _DecodedQuote _decode(Object? payload) {
    if (payload is! List<dynamic> || payload.isEmpty) {
      throw const QuoteFailure(QuoteFailureKind.invalidPayload);
    }
    final first = payload.first;
    if (first is! Map<dynamic, dynamic>) {
      throw const QuoteFailure(QuoteFailureKind.invalidPayload);
    }

    final content = first['quote'];
    if (content is! String || content.trim().isEmpty) {
      throw const QuoteFailure(QuoteFailureKind.invalidPayload);
    }

    final rawAuthor = first['author'];
    final rawWork = first['work'];
    final rawCategories = first['categories'];

    final categories = <String>[];
    if (rawCategories is List<dynamic>) {
      for (final tag in rawCategories) {
        if (tag is! String) continue;
        final normalized = tag.trim().toLowerCase();
        if (normalized.isNotEmpty && !categories.contains(normalized)) {
          categories.add(normalized);
        }
      }
    }

    return _DecodedQuote(
      content: content.trim(),
      author: rawAuthor is String ? rawAuthor.trim() : '',
      work: rawWork is String && rawWork.trim().isNotEmpty
          ? rawWork.trim()
          : null,
      categories: List<String>.unmodifiable(categories),
    );
  }

  QuoteFailure _mapError(DioException error) {
    final status = error.response?.statusCode;
    if (status == 400 || status == 403) {
      return const QuoteFailure(QuoteFailureKind.invalidKey);
    }
    if (status == 429) {
      return const QuoteFailure(QuoteFailureKind.rateLimited);
    }
    return const QuoteFailure(QuoteFailureKind.network);
  }
}

class _DecodedQuote {
  const _DecodedQuote({
    required this.content,
    required this.author,
    required this.work,
    required this.categories,
  });

  final String content;
  final String author;
  final String? work;
  final List<String> categories;
}
