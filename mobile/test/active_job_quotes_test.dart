import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/presentation/active_job_screen.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';

void main() {
  testWidgets('customer sees quotes fetched for their posted request', (
    tester,
  ) async {
    final requestPaths = <String>[];
    var returnNotFound = false;
    final container = ProviderContainer(
      overrides: [
        activeJobProvider.overrideWith(_ActiveJobNotifier.new),
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requestPaths.add(options.path);
                if (returnNotFound) {
                  handler.reject(
                    DioException(
                      requestOptions: options,
                      response: Response(
                        requestOptions: options,
                        statusCode: 404,
                        data: {'error': 'Request not found'},
                      ),
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: [
                      {
                        'id': 13,
                        'technicianId': 7,
                        'technicianName': 'Ravi Perera',
                        'technicianPhone': '+94770000000',
                        'kycBadge': 'PRO',
                        'rating': '4.75',
                        'laborCost': '2500.00',
                        'materialCost': '300.00',
                        'notes': 'Arrival ETA: 30 mins\nCan start today.',
                      },
                    ],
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

    expect(requestPaths, ['/requests/42/quotes']);
    expect(find.text('Ravi Perera'), findsOneWidget);
    expect(find.text('LKR 2800'), findsOneWidget);
    expect(find.text('★ 4.75 • PRO • ETA: 30 mins'), findsOneWidget);
    expect(find.text('Can start today.'), findsOneWidget);

    await tester.tap(find.byTooltip('Refresh quotes'));
    await tester.pumpAndSettle();
    expect(requestPaths, ['/requests/42/quotes', '/requests/42/quotes']);

    returnNotFound = true;
    await tester.tap(find.byTooltip('Refresh quotes'));
    await tester.pumpAndSettle();
    expect(find.text('Request not found'), findsOneWidget);
  });
}

class _ActiveJobNotifier extends ActiveJobNotifier {
  @override
  ActiveJob? build() => const ActiveJob(
    id: 42,
    categoryName: 'Plumbing',
    description: 'Repair a leaking tap',
    status: JobStatus.openForQuotes,
    equipmentProvided: false,
    nearHazard: false,
    startPin: '',
    clientName: 'Customer',
    clientPhone: '',
    locationLabel: 'Colombo',
    latitude: 6.9271,
    longitude: 79.8612,
  );
}

class _ClientModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.client);
}
