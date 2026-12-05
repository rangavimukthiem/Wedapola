import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/auth_repository.dart';
import 'auth_session_provider.dart';
import 'app_mode_provider.dart';
import '../../jobs/providers/active_job_provider.dart';
import '../../home/providers/home_provider.dart';

final authStateProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

abstract class AuthState {}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class AuthAuthenticated extends AuthState {}

class AuthGuest extends AuthState {}

class AuthUnauthenticated extends AuthState {}

class AuthError extends AuthState {
  final String message;
  AuthError(this.message);
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.listen(authSessionExpiredProvider, (previous, expired) {
      if (expired) state = AuthUnauthenticated();
    });
    _checkInitialState();
    return AuthInitial();
  }

  Future<void> _checkInitialState() async {
    final repository = ref.read(authRepositoryProvider);
    try {
      final isLoggedIn = await repository.isLoggedIn();
      if (isLoggedIn) {
        state = AuthAuthenticated();
      } else {
        state = AuthUnauthenticated();
      }
    } catch (e) {
      state = AuthUnauthenticated();
    }
  }

  Future<void> loginWithGoogle() async {
    final repository = ref.read(authRepositoryProvider);
    state = AuthLoading();
    try {
      await repository.signInWithGoogle();
      ref.read(authSessionExpiredProvider.notifier).reset();
      await ref.read(appModeProvider.notifier).reloadForCurrentAccount();
      ref.invalidate(activeJobProvider);
      ref.invalidate(workerLeadsProvider);
      ref.invalidate(availableTechniciansProvider);
      ref.invalidate(selectedCategoryProvider);
      ref.invalidate(searchQueryProvider);
      state = AuthAuthenticated();
    } catch (e) {
      state = AuthError(e.toString());
    }
  }

  void continueAsGuest() {
    ref.read(authSessionExpiredProvider.notifier).reset();
    state = AuthGuest();
  }

  Future<void> logout() async {
    final repository = ref.read(authRepositoryProvider);
    state = AuthLoading();
    try {
      await repository.signOut();
      ref.read(authSessionExpiredProvider.notifier).reset();
      await ref.read(appModeProvider.notifier).reloadForCurrentAccount();
      ref.invalidate(activeJobProvider);
      ref.invalidate(workerLeadsProvider);
      ref.invalidate(availableTechniciansProvider);
      ref.invalidate(selectedCategoryProvider);
      ref.invalidate(searchQueryProvider);
      state = AuthUnauthenticated();
    } catch (e) {
      state = AuthUnauthenticated();
    }
  }
}
