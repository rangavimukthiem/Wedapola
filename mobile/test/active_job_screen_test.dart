import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/presentation/active_job_screen.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    const secureStorageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    const secureStorageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('customer confirms payment and submits review to backend', (
    tester,
  ) async {
    final requests = <(String path, dynamic data)>[];
    final container = ProviderContainer(
      overrides: [
        activeJobProvider.overrideWith(_PendingPaymentJobNotifier.new),
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requests.add((options.path, options.data));
                if (options.path == '/jobs/77/status') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true},
                    ),
                  );
                  return;
                }
                if (options.path == '/jobs/77/reviews') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 201,
                      data: {
                        'reviewId': 1,
                        'status': 'PUBLISHED',
                        'quarantined': false,
                      },
                    ),
                  );
                  return;
                }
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
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ActiveJobScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Final Bill Summary'), findsOneWidget);
    expect(find.text('Total Payable: LKR 3500'), findsOneWidget);

    await tester.tap(find.text('Pay Cash or LankaQR & Confirm'));
    await tester.pumpAndSettle();

    expect(
      requests.any(
        (call) =>
            call.$1 == '/jobs/77/status' &&
            (call.$2 as Map)['status'] == 'CUSTOMER_CONFIRMED',
      ),
      isTrue,
    );
    expect(find.text('Rate Worker & Behavior Tags'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'Great workmanship and clean finish.',
    );
    await tester.scrollUntilVisible(
      find.text('Submit Rating'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Rating'));
    await tester.pumpAndSettle();

    final reviewRequest = requests.firstWhere(
      (call) => call.$1 == '/jobs/77/reviews',
    );
    expect((reviewRequest.$2 as Map)['rating'], 5);
    expect(
      (reviewRequest.$2 as Map)['comment'],
      'Great workmanship and clean finish.',
    );
    expect(find.text('Thank you! Review published.'), findsOneWidget);
    expect(
      find.text('Thank you! Your review has been submitted.'),
      findsOneWidget,
    );
    expect(find.text('Submit Rating'), findsNothing);
  });

  testWidgets('worker can submit one-time rating after customer confirmation', (
    tester,
  ) async {
    final requests = <(String path, dynamic data)>[];
    final container = ProviderContainer(
      overrides: [
        activeJobProvider.overrideWith(_CompletedWorkerJobNotifier.new),
        appModeProvider.overrideWith(_WorkerModeNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requests.add((options.path, options.data));
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 201,
                    data: {
                      'reviewId': 3,
                      'status': 'PUBLISHED',
                      'quarantined': false,
                    },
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
        child: const MaterialApp(home: ActiveJobScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rate Client (2-Way Feedback)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Submit Rating'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Rating'));
    await tester.pumpAndSettle();

    expect(requests.single.$1, '/jobs/78/reviews');
    expect(
      find.text('Thank you! Your review has been submitted.'),
      findsOneWidget,
    );
    expect(find.text('Submit Rating'), findsNothing);
  });

  testWidgets('worker in pendingPayment sees waiting message instead of confirm button', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        activeJobProvider.overrideWith(_PendingPaymentJobNotifier.new),
        appModeProvider.overrideWith(_WorkerModeNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ActiveJobScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Work marked completed. Waiting for the customer to confirm completion and payment.',
      ),
      findsOneWidget,
    );
    expect(find.text('Confirm Cash / LankaQR Received'), findsNothing);
  });
}

class _PendingPaymentJobNotifier extends ActiveJobNotifier {
  @override
  ActiveJob? build() => const ActiveJob(
    id: 77,
    categoryName: 'Plumbing & Water Systems',
    description: 'Replace bathroom tap',
    status: JobStatus.pendingPayment,
    equipmentProvided: false,
    nearHazard: false,
    startPin: '1234',
    clientName: 'Nimal',
    clientPhone: '+94771112222',
    locationLabel: 'Dehiwala',
    latitude: 6.85,
    longitude: 79.86,
    workerName: 'Kusal',
    workerPhone: '+94719998888',
    baseQuoteTotal: 3500,
  );
}

class _ClientModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.client);
}

class _WorkerModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.worker);
}

class _CompletedWorkerJobNotifier extends ActiveJobNotifier {
  @override
  ActiveJob? build() => const ActiveJob(
    id: 78,
    categoryName: 'Electrical & Wiring',
    description: 'Inspect breaker panel',
    status: JobStatus.reviewed,
    equipmentProvided: false,
    nearHazard: false,
    startPin: '5678',
    clientName: 'Nimal',
    clientPhone: '+94771112222',
    locationLabel: 'Colombo 05',
    latitude: 6.89,
    longitude: 79.87,
    workerName: 'Sunil',
    workerPhone: '+94772223333',
    baseQuoteTotal: 4200,
    clientReviewed: true,
    workerReviewed: false,
  );
}
