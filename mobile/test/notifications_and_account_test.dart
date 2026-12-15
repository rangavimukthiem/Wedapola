import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/core/notifications/notifications_sheet.dart';
import 'package:mobile/core/widgets/account_tab.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/auth/providers/auth_provider.dart';

void main() {
  testWidgets('NotificationsBellButton displays unread badge and marks notification read', (
    tester,
  ) async {
    var isRead = false;
    final markedIds = <String>[];

    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_AuthenticatedNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                if (options.path == '/kyc/notifications') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: [
                        {
                          'id': 5,
                          'type': 'QUOTE_RECEIVED',
                          'title': 'New Quote Received',
                          'body': 'You received a quote of LKR 2500.00.',
                          'is_read': isRead ? 1 : 0,
                          'created_at': '2026-12-13T08:00:00.000Z',
                        },
                      ],
                    ),
                  );
                  return;
                }
                if (options.path == '/kyc/notifications/5/read') {
                  isRead = true;
                  markedIds.add('5');
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true},
                    ),
                  );
                  return;
                }
                if (options.path == '/kyc/notifications/read-all') {
                  isRead = true;
                  markedIds.add('all');
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true},
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {}),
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
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const [NotificationsBellButton()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.text('New Quote Received'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();

    expect(markedIds, ['all']);
  });

  testWidgets('AccountTab shows profile name, email, phone and updates name', (
    tester,
  ) async {
    var currentName = 'Kasun Silva';
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_AuthenticatedNotifier.new),
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                if (options.path == '/users/me') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {
                        'email': 'kasun@example.com',
                        'customerProfile': {
                          'name': currentName,
                          'phone': '+94771234567',
                          'rating': '4.80',
                          'total_reviews': 5,
                        },
                        'workerProfile': {
                          'rating': '4.95',
                          'total_reviews': 12,
                          'completed_jobs_count': 15,
                        },
                      },
                    ),
                  );
                  return;
                }
                if (options.path == '/users/me/profile') {
                  currentName = (options.data as Map)['name'] as String;
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true},
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {}),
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
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kasun Silva'), findsOneWidget);
    expect(find.text('kasun@example.com'), findsOneWidget);
    expect(find.text('+94771234567'), findsOneWidget);
    expect(find.text('Customer rating'), findsOneWidget);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('5 reviews'), findsOneWidget);
    expect(find.text('Worker rating'), findsOneWidget);
    expect(find.text('5.0'), findsOneWidget);
    expect(find.text('12 reviews • 15 jobs'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kasun Perera');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(currentName, 'Kasun Perera');
    expect(find.text('Kasun Perera'), findsOneWidget);
  });
}

class _AuthenticatedNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthAuthenticated();
}

class _ClientModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.client);
}
