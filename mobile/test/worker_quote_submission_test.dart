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
  testWidgets('sending a quote closes the dialog and updates the job card', (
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
              throw PlatformException(
                code: 'unimplemented',
                message: 'Unexpected location method: ${call.method}',
              );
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
        workerLeadsProvider.overrideWith(_WorkerLeadsNotifier.new),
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
                  '/requests' => <dynamic>[
                    <String, dynamic>{
                      'id': 42,
                      'category_name_en': 'Plumbing',
                      'description': 'Fix a leaking tap',
                      'location_label': 'Colombo',
                      'distance_km': 2,
                      'equipment_provided': false,
                      'near_hazard': false,
                      'urgency': 'MEDIUM',
                    },
                  ],
                  _ => <String, dynamic>{'id': 42},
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

    await tester.ensureVisible(find.text('Send Quotation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send Quotation'));
    await tester.pumpAndSettle();
    expect(find.text('Send quotation for #42'), findsOneWidget);

    await tester.tap(find.text('Send Quotation').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Send quotation for #42'), findsNothing);
    expect(find.text('✓ Quote Sent'), findsOneWidget);
    expect(find.text('Quotation sent successfully.'), findsOneWidget);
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

class _WorkerLeadsNotifier extends WorkerLeadsNotifier {
  @override
  List<OpenJobLead> build() => const [
    OpenJobLead(
      requestId: 42,
      categoryName: 'Plumbing',
      description: 'Fix a leaking tap',
      areaName: 'Colombo',
      distanceKm: 2,
      equipmentProvided: false,
      nearHazard: false,
      urgency: 'MEDIUM',
    ),
  ];
}
