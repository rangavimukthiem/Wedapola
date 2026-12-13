import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/auth/providers/auth_provider.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';
import 'package:mobile/features/worker/presentation/worker_home_screen.dart';

void main() {
  testWidgets('Worker My jobs splits active, completed, and cancelled jobs into tabs', (
    tester,
  ) async {
    const locationChannel = MethodChannel('flutter.baseflow.com/geolocator');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationChannel, (call) async {
          switch (call.method) {
            case 'isLocationServiceEnabled':
              return true;
            case 'checkPermission':
              return 3;
            case 'getCurrentPosition':
              return {
                'latitude': 6.9271,
                'longitude': 79.8612,
                'timestamp': DateTime.now().millisecondsSinceEpoch,
                'accuracy': 10.0,
                'altitude': 0.0,
                'altitudeAccuracy': 1.0,
                'heading': 0.0,
                'headingAccuracy': 1.0,
                'speed': 0.0,
                'speedAccuracy': 1.0,
              };
            default:
              return null;
          }
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(locationChannel, null),
    );

    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_AuthenticatedNotifier.new),
        appModeProvider.overrideWith(_WorkerModeNotifier.new),
        activeJobProvider.overrideWith(_NoActiveJobNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                final dynamic data = switch (options.path) {
                  '/kyc/status' => <String, dynamic>{
                    'verification_status': 'BASIC_VERIFIED',
                    'is_available': true,
                  },
                  '/jobs' => [
                    {
                      'id': 11,
                      'request_id': 1,
                      'status': 'IN_PROGRESS',
                      'category_name_en': 'Electrical',
                      'description': 'Fix switch',
                      'location_label': 'Colombo',
                      'customer_name': 'Nimal',
                      'customer_phone': '+94771234567',
                      'latitude': 6.9,
                      'longitude': 79.8,
                      'equipment_provided': 0,
                      'near_hazard': 0,
                      'agreed_total': '3000',
                    },
                    {
                      'id': 12,
                      'request_id': 2,
                      'status': 'REVIEWED',
                      'category_name_en': 'Plumbing',
                      'description': 'Fix tap',
                      'location_label': 'Dehiwala',
                      'customer_name': 'Kamal',
                      'customer_phone': '+94779876543',
                      'latitude': 6.85,
                      'longitude': 79.86,
                      'equipment_provided': 0,
                      'near_hazard': 0,
                      'agreed_total': '2500',
                    },
                    {
                      'id': 13,
                      'request_id': 3,
                      'status': 'CANCELLED',
                      'category_name_en': 'Cleaning',
                      'description': 'House cleaning',
                      'location_label': 'Nugegoda',
                      'customer_name': 'Saman',
                      'customer_phone': '+94711223344',
                      'latitude': 6.87,
                      'longitude': 79.89,
                      'equipment_provided': 0,
                      'near_hazard': 0,
                      'agreed_total': '4000',
                    },
                  ],
                  _ => <dynamic>[],
                };
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: data,
                  ),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkerHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My jobs'));
    await tester.pumpAndSettle();

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Completed (1)'), findsOneWidget);
    expect(find.text('Cancelled (1)'), findsOneWidget);
    expect(find.text('Electrical • Job #11'), findsOneWidget);

    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Plumbing • Job #12'), findsOneWidget);

    await tester.tap(find.text('Cancelled (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Cleaning • Job #13'), findsOneWidget);
  });
}

class _AuthenticatedNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthAuthenticated();
}

class _WorkerModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(
    role: AppRole.worker,
    workerKycStatus: 'BASIC_VERIFIED',
  );
}

class _NoActiveJobNotifier extends ActiveJobNotifier {
  @override
  ActiveJob? build() => null;
}
