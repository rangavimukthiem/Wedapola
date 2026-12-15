import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/app_mode_provider.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/customer_home_screen.dart';
import '../../features/jobs/presentation/active_job_screen.dart';
import '../../features/jobs/presentation/post_job_screen.dart';
import '../../features/worker/presentation/worker_kyc_screen.dart';
import '../../features/worker/presentation/worker_monetization_screen.dart';
import '../../features/auth/presentation/profile_setup_screen.dart';
import '../../features/home/presentation/home_hub_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable();
  ref.listen(authStateProvider, (previous, next) {
    refreshListenable.refresh();
  });
  ref.listen<AppRole>(appModeProvider.select((mode) => mode.role), (
    previous,
    next,
  ) {
    refreshListenable.refresh();
  });

  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final isLoggingIn = state.matchedLocation == '/login';
      final isProfileSetup = state.matchedLocation == '/profile-setup';
      final canAccessHome =
          authState is AuthAuthenticated;

      if (authState is AuthProfileSetupRequired && !isProfileSetup) return '/profile-setup';
      if (!canAccessHome && authState is! AuthProfileSetupRequired && !isLoggingIn) return '/login';
      if (canAccessHome && (isLoggingIn || isProfileSetup)) return '/';

      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/profile-setup', builder: (context, state) => const ProfileSetupScreen()),
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeHubScreen(),
      ),
      GoRoute(path: '/find-workers', builder: (context, state) => const CustomerHomeScreen()),
      GoRoute(path: '/find-jobs', builder: (context, state) => const FindJobsGate()),
      GoRoute(path: '/verification-pending', builder: (context, state) => const VerificationPendingScreen()),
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
      GoRoute(
        path: '/worker-plans',
        builder: (context, state) => const WorkerMonetizationScreen(),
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
