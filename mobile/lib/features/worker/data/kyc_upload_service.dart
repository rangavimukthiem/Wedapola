import 'dart:io';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

const kycUploadMaxAttempts = 3;

Future<Response<dynamic>> uploadKycDocument({
  required Dio dio,
  required XFile image,
  required String docType,
  void Function(int attempt)? onAttempt,
}) async {
  for (var attempt = 1; attempt <= kycUploadMaxAttempts; attempt++) {
    onAttempt?.call(attempt);
    try {
      final healthUri = Uri.parse(dio.options.baseUrl).resolve('/health');
      await dio.getUri<void>(healthUri);

      final mimeType = kycImageMimeType(image);
      final response = await dio.post(
        '/kyc/upload',
        data: FormData.fromMap({
          'docType': docType,
          'file': await MultipartFile.fromFile(
            image.path,
            filename: image.name,
            contentType: mimeType == null ? null : DioMediaType.parse(mimeType),
          ),
        }),
      );
      if (response.statusCode != 200) {
        throw DioException(
          requestOptions: response.requestOptions,
          response: response,
          message: 'The server did not accept the uploaded document.',
        );
      }
      return response;
    } on DioException catch (error) {
      if (attempt == kycUploadMaxAttempts || !_isRetryable(error)) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
    } on FileSystemException {
      rethrow;
    }
  }

  throw StateError('KYC upload attempts finished without a result or error.');
}

bool _isRetryable(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
      return true;
    case DioExceptionType.badResponse:
      final statusCode = error.response?.statusCode;
      return statusCode == 408 ||
          statusCode == 425 ||
          statusCode == 429 ||
          (statusCode != null && statusCode >= 500);
    case DioExceptionType.cancel:
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      return false;
  }
}

String? kycImageMimeType(XFile image) {
  final raw = image.mimeType?.toLowerCase();
  if (raw == 'image/jpg' || raw == 'image/jpeg') return 'image/jpeg';
  if (raw == 'image/png' || raw == 'image/webp') return raw;

  final path = (image.name.isNotEmpty ? image.name : image.path).toLowerCase();
  if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
  if (path.endsWith('.png')) return 'image/png';
  if (path.endsWith('.webp')) return 'image/webp';
  return null;
}
