import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/auth/providers/auth_provider.dart';
import 'package:mobile/main.dart';

void main() {
  testWidgets('WedapolaApp shows login screen when unauthenticated', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authStateProvider.overrideWith(_UnauthenticatedNotifier.new)],
        child: const WedapolaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Wedapola'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('WedapolaApp routes to home hub when authenticated', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authStateProvider.overrideWith(_AuthenticatedNotifier.new)],
        child: const WedapolaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('What would you like to do?'), findsOneWidget);
    expect(find.text('Find workers\nnear you'), findsOneWidget);
    expect(find.text('Find a job\nnear you'), findsOneWidget);
  });
}

class _UnauthenticatedNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthUnauthenticated();
}

class _AuthenticatedNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthAuthenticated();
}
