import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/app_mode_provider.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/customer_home_screen.dart';
import '../../features/jobs/presentation/active_job_screen.dart';
import '../../features/jobs/presentation/post_job_screen.dart';
import '../../features/worker/presentation/worker_home_screen.dart';
import '../../features/worker/presentation/worker_kyc_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable();
  ref.listen(authStateProvider, (previous, next) {
    refreshListenable.refresh();
  });
  ref.listen(appModeProvider, (previous, next) {
    refreshListenable.refresh();
  });

  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final isLoggingIn = state.matchedLocation == '/login';
      final canAccessHome =
          authState is AuthAuthenticated || authState is AuthGuest;

      if (!canAccessHome && !isLoggingIn) return '/login';
      if (canAccessHome && isLoggingIn) return '/';

      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/',
        builder: (context, state) {
          return Consumer(
            builder: (context, ref, child) {
              final role = ref.watch(appModeProvider).role;
              return role == AppRole.worker
                  ? const WorkerHomeScreen()
                  : const CustomerHomeScreen();
            },
          );
        },
      ),
      GoRoute(
        path: '/post-job',
        builder: (context, state) => const PostJobScreen(),
      ),
      GoRoute(
        path: '/active-job',
        builder: (context, state) => const ActiveJobScreen(),
      ),
      GoRoute(
        path: '/worker-kyc',
        builder: (context, state) => const WorkerKycScreen(),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refreshListenable.dispose();
  });
  return router;
});

class _RouterRefreshListenable extends ChangeNotifier {
  void refresh() => notifyListeners();
}
