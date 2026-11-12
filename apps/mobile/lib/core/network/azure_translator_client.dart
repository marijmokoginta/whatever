import 'dart:convert';

import 'package:dio/dio.dart';

import '../../features/quote/domain/translation.dart';
import '../../features/quote/domain/translation_language.dart';

/// Minimal contract the translation service depends on, so tests can swap the
/// network out without touching Dio.
abstract class TranslationClient {
  Future<String> translate({
    required String apiKey,
    required String region,
    required String text,
    required String targetLanguage,
  });
}

/// Dio adapter for the Azure Translator v3 endpoint (CONTRACTS §11).
///
/// The subscription key only ever lives in the `Ocp-Apim-Subscription-Key`
/// header. The region header is omitted when the region is empty (global
/// resource). No retries.
class AzureTranslatorClient implements TranslationClient {
  AzureTranslatorClient(this._dio);

  factory AzureTranslatorClient.create() {
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.cognitive.microsofttranslator.com',
        connectTimeout: timeout,
        receiveTimeout: timeout,
        sendTimeout: timeout,
      ),
    );
    return AzureTranslatorClient(dio);
  }

  static const String endpoint = '/translate';
  static const Duration timeout = Duration(seconds: 8);

  final Dio _dio;

  @override
  Future<String> translate({
    required String apiKey,
    required String region,
    required String text,
    required String targetLanguage,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const TranslationFailure(TranslationFailureKind.notConfigured);
    }
    if (!TranslationLanguage.isSupported(targetLanguage)) {
      throw const TranslationFailure(
        TranslationFailureKind.unsupportedLanguage,
      );
    }

    final headers = <String, String>{
      'Ocp-Apim-Subscription-Key': key,
      'Content-Type': 'application/json; charset=UTF-8',
    };
    final trimmedRegion = region.trim();
    if (trimmedRegion.isNotEmpty) {
      headers['Ocp-Apim-Subscription-Region'] = trimmedRegion;
    }

    try {
      final response = await _dio.post<dynamic>(
        endpoint,
        queryParameters: <String, String>{
          'api-version': '3.0',
          'from': TranslationLanguage.sourceLanguage.code,
          'to': targetLanguage,
        },
        data: <Map<String, String>>[
          <String, String>{'Text': text},
        ],
        options: Options(
          headers: headers,
          // Parse manually so malformed JSON maps to invalidPayload instead of
          // escaping as a raw transformer error.
          responseType: ResponseType.plain,
        ),
      );
      return _decode(response.data);
    } on DioException catch (error) {
      throw _mapError(error);
    } on TranslationFailure {
      rethrow;
    } on Object {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
  }

  String _decode(Object? payload) {
    final data = payload is String ? _parse(payload) : payload;
    if (data is! List<dynamic> || data.isEmpty) {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
    final first = data.first;
    if (first is! Map<dynamic, dynamic>) {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
    final translations = first['translations'];
    if (translations is! List<dynamic> || translations.isEmpty) {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
    final candidate = translations.first;
    if (candidate is! Map<dynamic, dynamic>) {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
    final text = candidate['text'];
    if (text is! String || text.trim().isEmpty) {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
    return text.trim();
  }

  Object? _parse(String raw) {
    try {
      return jsonDecode(raw);
    } on FormatException {
      throw const TranslationFailure(TranslationFailureKind.invalidPayload);
    }
  }

  TranslationFailure _mapError(DioException error) {
    final status = error.response?.statusCode;
    if (status == 400) {
      return const TranslationFailure(
        TranslationFailureKind.unsupportedLanguage,
        'HTTP 400',
      );
    }
    if (status == 401 || status == 403) {
      return const TranslationFailure(
        TranslationFailureKind.invalidCredentials,
      );
    }
    if (status == 429) {
      return const TranslationFailure(TranslationFailureKind.rateLimited);
    }
    if (status != null) {
      return TranslationFailure(TranslationFailureKind.network, 'HTTP $status');
    }
    return const TranslationFailure(TranslationFailureKind.network);
  }
}
