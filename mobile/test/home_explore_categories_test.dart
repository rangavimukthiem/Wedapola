import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/auth/providers/app_mode_provider.dart';
import 'package:mobile/features/home/data/home_repository.dart';
import 'package:mobile/features/home/presentation/customer_home_screen.dart';
import 'package:mobile/features/home/providers/home_provider.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';

void main() {
  testWidgets('Explore category chips and autocomplete filter categories', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        appModeProvider.overrideWith(_ClientModeNotifier.new),
        activeJobProvider.overrideWith(_NoActiveJobNotifier.new),
        categoriesProvider.overrideWith(
          (ref) async => const [
            ServiceCategory(
              id: 8,
              nameEn: 'Plumbing',
              nameSi: 'Plumbing si',
              groupNameEn: 'Home services',
            ),
          ],
        ),
        availableTechniciansProvider.overrideWith((ref) async => const []),
        dioProvider.overrideWith((ref) => Dio()),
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

    expect(find.text('All services'), findsOneWidget);
    expect(find.text('Plumbing'), findsOneWidget);

    await tester.tap(find.text('Plumbing'));
    await tester.pumpAndSettle();
    expect(container.read(selectedCategoryProvider), 8);

    await tester.tap(find.text('All services'));
    await tester.pumpAndSettle();
    expect(container.read(selectedCategoryProvider), isNull);

    await tester.enterText(find.byType(TextField), 'Plumb');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Plumbing'),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(selectedCategoryProvider), 8);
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
