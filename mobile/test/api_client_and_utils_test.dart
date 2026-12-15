import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/auth/account_scope.dart';
import 'package:mobile/core/network/api_error.dart';
import 'package:mobile/core/utils/date_format.dart';

void main() {
  group('accountScopeFromToken', () {
    String makeJwt(Map<String, dynamic> payload) {
      final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
      final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
      return '$header.$body.sig';
    }

    test('extracts userId from valid JWT payload', () {
      expect(accountScopeFromToken(makeJwt({'userId': 99})), '99');
    });

    test('falls back to guest for null, empty, or invalid tokens', () {
      expect(accountScopeFromToken(null), 'guest');
      expect(accountScopeFromToken(''), 'guest');
      expect(accountScopeFromToken('not-a-jwt'), 'guest');
      expect(accountScopeFromToken('a.!!!.c'), 'guest');
      expect(accountScopeFromToken(makeJwt({'email': 'a@b.com'})), 'guest');
    });
  });

  group('formatApiError', () {
    final options = RequestOptions(path: '/test');

    test('returns backend error string from DioException map response', () {
      final err = DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: {'error': 'Invalid start PIN provided'},
        ),
      );
      expect(formatApiError(err), 'Invalid start PIN provided');
    });

    test('returns connection message when response is null', () {
      final err = DioException(requestOptions: options);
      expect(
        formatApiError(err),
        'Cannot reach the Wedapola API. Check your connection.',
      );
    });

    test('uses fallback with status code when server error is absent', () {
      final err = DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 503),
      );
      expect(
        formatApiError(err, fallback: 'Upload failed'),
        'Upload failed (HTTP 503)',
      );
    });

    test('strips Exception prefix from generic errors', () {
      expect(formatApiError(Exception('Bad input')), 'Bad input');
    });
  });

  group('date formatting helpers', () {
    test('formats ISO dates with zero-padded month and day', () {
      expect(formatIsoDate(DateTime(2026, 3, 5)), '2026-03-05');
    });

    test('formats display dates as DD/MM/YYYY', () {
      expect(formatDisplayDate(DateTime(2026, 3, 5)), '05/03/2026');
    });
  });
}
