import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/home/data/home_repository.dart';
import 'package:mobile/features/home/providers/home_provider.dart';
import 'package:mobile/features/jobs/presentation/post_job_screen.dart';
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

  testWidgets('PostJobScreen syncs first category and submits selected urgency', (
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

    Map<String, dynamic>? postedBody;
    final router = GoRouter(
      initialLocation: '/post-job',
      routes: [
        GoRoute(
          path: '/post-job',
          builder: (_, _) => const PostJobScreen(),
        ),
        GoRoute(
          path: '/active-job',
          builder: (_, _) => const Scaffold(body: Text('Active Job Destination')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesProvider.overrideWith(
            (ref) async => const [
              ServiceCategory(
                id: 3,
                nameEn: 'Plumbing & Water Systems',
                nameSi: 'ජලනල',
                groupNameEn: 'Technical Trades',
              ),
            ],
          ),
          dioProvider.overrideWith((ref) {
            final dio = Dio();
            dio.interceptors.add(
              InterceptorsWrapper(
                onRequest: (options, handler) {
                  if (options.path == '/requests' && options.method == 'POST') {
                    postedBody = Map<String, dynamic>.from(options.data as Map);
                    handler.resolve(
                      Response(
                        requestOptions: options,
                        statusCode: 201,
                        data: {'id': 91},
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
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'Burst pipe under kitchen sink',
    );
    await tester.tap(find.text('Urgent'));
    await tester.pumpAndSettle();

    final submitBtn = find.text('Post Request & Get Quotes');
    await tester.scrollUntilVisible(
      submitBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(postedBody?['categoryId'], 3);
    expect(postedBody?['urgency'], 'HIGH');
    expect(postedBody?['description'], 'Burst pipe under kitchen sink');
    expect(find.text('Active Job Destination'), findsOneWidget);
  });
}
