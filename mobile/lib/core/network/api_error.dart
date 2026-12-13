import 'package:dio/dio.dart';

String formatApiError(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error is DioException) {
    final responseData = error.response?.data;
    if (responseData is Map && responseData['error'] is String) {
      final message = (responseData['error'] as String).trim();
      if (message.isNotEmpty) return message;
    }
    if (error.response == null) {
      return 'Cannot reach the Wedapola API. Check your connection.';
    }
    final status = error.response?.statusCode;
    return status == null ? fallback : '$fallback (HTTP $status)';
  }
  final text = error.toString().replaceFirst('Exception: ', '').trim();
  return text.isEmpty ? fallback : text;
}
