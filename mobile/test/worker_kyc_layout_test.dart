import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/core/profile/user_profile_provider.dart';
import 'package:mobile/features/home/providers/home_provider.dart';
import 'package:mobile/features/worker/presentation/worker_kyc_screen.dart';

void main() {
  testWidgets('KYC submit action stays above device navigation inset', (
    tester,
  ) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 28);
    tester.view.padding = const FakeViewPadding(bottom: 28);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWith((ref) {
            final dio = Dio();
            dio.interceptors.add(
              InterceptorsWrapper(
                onRequest: (options, handler) {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: <dynamic>[],
                    ),
                  );
                },
              ),
            );
            return dio;
          }),
        ],
        child: const MaterialApp(home: WorkerKycScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.ancestor(
      of: find.text('Submit KYC for review'),
      matching: find.byType(ElevatedButton),
    );
    final buttonRect = tester.getRect(button);
    expect(
      buttonRect.bottom,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio -
            tester.view.viewPadding.bottom / tester.view.devicePixelRatio,
      ),
    );
  });

  testWidgets('NIC tiles allow attaching existing image from gallery', (
    tester,
  ) async {
    late Directory tempDir;
    late File galleryFile;
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('wedapola-kyc-ui-');
      galleryFile = File('${tempDir.path}\\nic-front.jpg');
      await galleryFile.writeAsBytes([1, 2, 3]);
    });
    addTearDown(() => tester.runAsync(() => tempDir.delete(recursive: true)));

    ImageSource? pickedSource;
    final uploadedPaths = <String>[];

    final container = ProviderContainer(
      overrides: [
        kycImagePickerProvider.overrideWithValue(
          _FakeImagePicker(
            onPick: (source) {
              pickedSource = source;
              return XFile(galleryFile.path);
            },
          ),
        ),
        categoriesProvider.overrideWith((ref) async => const []),
        userProfileProvider.overrideWith(
          (ref) async => const UserProfile(
            name: 'Nimal',
            phone: '+94771234567',
            email: 'nimal@example.com',
            avatarUrl: null,
          ),
        ),
        dioProvider.overrideWith((ref) {
          final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                uploadedPaths.add(options.uri.path);
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: <String, dynamic>{'success': true},
                  ),
                );
              },
            ),
          );
          ref.onDispose(() => dio.close(force: true));
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkerKycScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byTooltip('Attach existing NIC front image'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Take NIC front photo'), findsOneWidget);
    expect(find.byTooltip('Attach existing NIC front image'), findsOneWidget);
    expect(find.byTooltip('Attach existing NIC back image'), findsOneWidget);

    await tester.tap(find.byTooltip('Attach existing NIC front image'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('NIC front uploaded securely').evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    await tester.pump(const Duration(milliseconds: 50));

    expect(pickedSource, ImageSource.gallery);
    expect(uploadedPaths, contains('/api/kyc/upload'));
    expect(find.text('NIC front uploaded securely'), findsOneWidget);
  });
}

class _FakeImagePicker extends ImagePicker {
  _FakeImagePicker({required this.onPick});

  final XFile? Function(ImageSource source) onPick;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    return onPick(source);
  }
}
