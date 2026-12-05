import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/auth/providers/auth_provider.dart';

void main() {
  testWidgets('KYC status updates do not navigate away from the KYC form', (
    tester,
  ) async {
    late _WorkerModeNotifier workerMode;
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_AuthenticatedNotifier.new),
        appModeProvider.overrideWith(() => workerMode = _WorkerModeNotifier()),
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                handler.resolve(
                  Response(requestOptions: options, data: <dynamic>[]),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    router.go('/worker-kyc');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _RouterTestApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Worker profile and KYC'), findsOneWidget);

    workerMode.updateKycStatus('VERIFIED');
    await tester.pumpAndSettle();

    expect(find.text('Worker profile and KYC'), findsOneWidget);
  });
}

class _RouterTestApp extends ConsumerWidget {
  const _RouterTestApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(routerConfig: ref.watch(routerProvider));
  }
}

class _AuthenticatedNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthAuthenticated();
}

class _WorkerModeNotifier extends AppModeNotifier {
  @override
  AppModeState build() => const AppModeState(role: AppRole.worker);

  void updateKycStatus(String status) {
    state = state.copyWith(workerKycStatus: status);
  }
}
