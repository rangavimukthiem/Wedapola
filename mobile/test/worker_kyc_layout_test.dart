import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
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
}
