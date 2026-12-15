import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/features/worker/data/kyc_upload_service.dart';

void main() {
  late Directory tempDirectory;
  late XFile image;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('wedapola-kyc-');
    final imageFile = File('${tempDirectory.path}\\nic-front.jpg');
    await imageFile.writeAsBytes([1, 2, 3]);
    image = XFile(imageFile.path);
  });

  tearDown(() async {
    await tempDirectory.delete(recursive: true);
  });

  test(
    'retries the same image and succeeds before the three-attempt limit',
    () async {
      var healthChecks = 0;
      var uploadAttempts = 0;
      final attemptsReported = <int>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.uri.path == '/health') {
              healthChecks++;
              handler.resolve(
                Response(requestOptions: options, statusCode: 200),
              );
              return;
            }

            uploadAttempts++;
            final body = options.data as FormData;
            expect(
              body.fields.any(
                (field) => field.key == 'docType' && field.value == 'nic_front',
              ),
              isTrue,
            );
            expect(body.files.single.value.filename, 'nic-front.jpg');
            if (uploadAttempts < 3) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 503),
                  type: DioExceptionType.badResponse,
                ),
              );
              return;
            }
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );

      final response = await uploadKycDocument(
        dio: dio,
        image: image,
        docType: 'nic_front',
        onAttempt: attemptsReported.add,
      );

      expect(response.statusCode, 200);
      expect(healthChecks, 3);
      expect(uploadAttempts, 3);
      expect(attemptsReported, [1, 2, 3]);
    },
  );

  test('stops after three transient upload failures', () async {
    var healthChecks = 0;
    var uploadAttempts = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.path == '/health') {
            healthChecks++;
            handler.resolve(Response(requestOptions: options, statusCode: 200));
            return;
          }

          uploadAttempts++;
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response(requestOptions: options, statusCode: 503),
              type: DioExceptionType.badResponse,
            ),
          );
        },
      ),
    );

    await expectLater(
      uploadKycDocument(dio: dio, image: image, docType: 'selfie'),
      throwsA(isA<DioException>()),
    );

    expect(healthChecks, kycUploadMaxAttempts);
    expect(uploadAttempts, kycUploadMaxAttempts);
  });

  test('does not retry a non-transient client error', () async {
    var healthChecks = 0;
    var uploadAttempts = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.path == '/health') {
            healthChecks++;
            handler.resolve(Response(requestOptions: options, statusCode: 200));
            return;
          }

          uploadAttempts++;
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response(requestOptions: options, statusCode: 400),
              type: DioExceptionType.badResponse,
            ),
          );
        },
      ),
    );

    await expectLater(
      uploadKycDocument(dio: dio, image: image, docType: 'nic_back'),
      throwsA(isA<DioException>()),
    );

    expect(healthChecks, 1);
    expect(uploadAttempts, 1);
  });

  test('kycImageMimeType detects JPEG, PNG, WebP and rejects unsupported files', () {
    expect(kycImageMimeType(XFile('/tmp/front.JPG')), 'image/jpeg');
    expect(kycImageMimeType(XFile('/tmp/front.png')), 'image/png');
    expect(kycImageMimeType(XFile('/tmp/front.webp')), 'image/webp');
    expect(kycImageMimeType(XFile('/tmp/doc.pdf')), isNull);
  });
}
