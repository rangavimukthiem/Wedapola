import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/home/presentation/customer_home_screen.dart';
import 'package:mobile/features/home/providers/home_provider.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';

void main() {
  testWidgets('My jobs shows all requests and quotes for an expanded request', (
    tester,
  ) async {
    final requestPaths = <String>[];
    final container = ProviderContainer(
      overrides: [
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        activeJobProvider.overrideWith(_NoActiveJobNotifier.new),
        categoriesProvider.overrideWith((ref) async => const []),
        availableTechniciansProvider.overrideWith((ref) async => const []),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requestPaths.add(options.path);
                final dynamic data = switch (options.path) {
                  '/requests' => [
                    {
                      'id': 100,
                      'category_name_en': 'Electrical',
                      'description': 'Repair a socket',
                      'status': 'REQUESTED',
                      'location_label': 'Colombo',
                    },
                    {
                      'id': 99,
                      'category_name_en': 'Plumbing',
                      'description': 'Fix a leaking tap',
                      'status': 'QUOTED',
                      'location_label': 'Dehiwala',
                    },
                  ],
                  '/requests/99/quotes' => [
                    {
                      'id': 13,
                      'technicianId': 7,
                      'technicianName': 'Ravi Perera',
                      'technicianPhone': '+94770000000',
                      'kycBadge': 'PRO',
                      'rating': '4.75',
                      'laborCost': '2500',
                      'materialCost': '300',
                      'notes': 'Can start today.',
                      'etaText': '30 mins',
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
        child: const MaterialApp(home: CustomerHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My jobs'));
    await tester.pumpAndSettle();

    expect(find.text('Active (2)'), findsOneWidget);
    expect(find.text('Completed (0)'), findsOneWidget);
    expect(find.text('Cancelled (0)'), findsOneWidget);
    expect(find.text('Electrical • Job #100'), findsOneWidget);
    expect(find.text('Plumbing • Job #99'), findsOneWidget);

    await tester.tap(find.text('Plumbing • Job #99'));
    await tester.pumpAndSettle();

    expect(requestPaths, ['/requests', '/requests/99/quotes']);
    expect(find.textContaining('Ravi Perera'), findsOneWidget);
    expect(find.textContaining('LKR 2800'), findsOneWidget);
  });

  testWidgets('Customer My jobs splits active, completed, and cancelled jobs into tabs', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        activeJobProvider.overrideWith(_NoActiveJobNotifier.new),
        categoriesProvider.overrideWith((ref) async => const []),
        availableTechniciansProvider.overrideWith((ref) async => const []),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                final dynamic data = switch (options.path) {
                  '/requests' => [
                    {
                      'id': 201,
                      'category_name_en': 'Electrical',
                      'description': 'Fix switch',
                      'status': 'IN_PROGRESS',
                      'location_label': 'Colombo',
                    },
                    {
                      'id': 202,
                      'category_name_en': 'Plumbing',
                      'description': 'Fix sink',
                      'status': 'REVIEWED',
                      'location_label': 'Nugegoda',
                    },
                    {
                      'id': 203,
                      'category_name_en': 'Cleaning',
                      'description': 'Deep clean',
                      'status': 'CANCELLED',
                      'location_label': 'Kandy',
                    },
                  ],
                  '/jobs' => [
                    {
                      'id': 301,
                      'request_id': 201,
                      'status': 'IN_PROGRESS',
                      'start_pin': '1234',
                      'technician_name': 'Sunil',
                      'technician_phone': '+94771234567',
                      'agreed_total': '3000',
                    },
                    {
                      'id': 302,
                      'request_id': 202,
                      'status': 'REVIEWED',
                      'start_pin': '5678',
                      'technician_name': 'Kusal',
                      'technician_phone': '+94719876543',
                      'agreed_total': '4500',
                    },
                    {
                      'id': 303,
                      'request_id': 203,
                      'status': 'CANCELLED',
                      'start_pin': '9999',
                      'technician_name': 'Nuwan',
                      'technician_phone': '+94765432109',
                      'agreed_total': '2000',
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
        child: const MaterialApp(home: CustomerHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My jobs'));
    await tester.pumpAndSettle();

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Completed (1)'), findsOneWidget);
    expect(find.text('Cancelled (1)'), findsOneWidget);
    expect(find.text('Electrical • Job #301'), findsOneWidget);

    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Plumbing • Job #302'), findsOneWidget);

    await tester.tap(find.text('Cancelled (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Cleaning • Job #303'), findsOneWidget);
  });
}

class _ClientModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.client);
}

class _NoActiveJobNotifier extends ActiveJobNotifier {
  @override
  ActiveJob? build() => null;
}
