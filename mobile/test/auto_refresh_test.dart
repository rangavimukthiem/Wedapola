import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/auto_refresh.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AutoRefreshController triggers periodic and lifecycle resume refreshes', () async {
    var count = 0;
    var allowRefresh = true;
    final controller = AutoRefreshController(
      interval: const Duration(milliseconds: 50),
      resumeCooldown: Duration.zero,
      shouldRefresh: () => allowRefresh,
      onRefresh: () async {
        count++;
      },
    );

    controller.start();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(count, greaterThanOrEqualTo(2));

    final beforePause = count;
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(count, beforePause);

    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(count, greaterThan(beforePause));

    allowRefresh = false;
    final beforeDisabled = count;
    await controller.trigger();
    expect(count, beforeDisabled);

    controller.dispose();
  });
}
