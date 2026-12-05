import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/auth/account_scope.dart';
import '../../../core/network/api_client.dart';

enum AppRole { client, worker }

enum AppLanguage { en, si, ta }

extension AppLanguageX on AppLanguage {
  String get label {
    switch (this) {
      case AppLanguage.en:
        return 'English';
      case AppLanguage.si:
        return 'සිංහල';
      case AppLanguage.ta:
        return 'தமிழ்';
    }
  }

  String get code => name;
}

class AppModeState {
  final AppRole role;
  final AppLanguage language;
  final bool onboardingDone;
  final bool workerAvailable;
  final String workerKycStatus;

  const AppModeState({
    this.role = AppRole.client,
    this.language = AppLanguage.en,
    this.onboardingDone = false,
    this.workerAvailable = true,
    this.workerKycStatus = 'PENDING',
  });

  AppModeState copyWith({
    AppRole? role,
    AppLanguage? language,
    bool? onboardingDone,
    bool? workerAvailable,
    String? workerKycStatus,
  }) {
    return AppModeState(
      role: role ?? this.role,
      language: language ?? this.language,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      workerAvailable: workerAvailable ?? this.workerAvailable,
      workerKycStatus: workerKycStatus ?? this.workerKycStatus,
    );
  }
}

final appModeProvider = NotifierProvider<AppModeNotifier, AppModeState>(
  AppModeNotifier.new,
);

class AppModeNotifier extends Notifier<AppModeState> {
  static const _roleKey = 'wedapola_role';
  static const _langKey = 'wedapola_lang';
  static const _onboardKey = 'wedapola_onboard_done';
  static const _availKey = 'wedapola_worker_avail';
  static const _kycKey = 'wedapola_worker_kyc';
  final _secureStorage = const FlutterSecureStorage();

  @override
  AppModeState build() {
    _load();
    return const AppModeState();
  }

  Future<void> reloadForCurrentAccount() => _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scope = await currentAccountScope(_secureStorage);
      final roleStr = prefs.getString('${_roleKey}_$scope');
      final langStr = prefs.getString('${_langKey}_$scope');
      final onboard = prefs.getBool('${_onboardKey}_$scope') ?? false;
      final avail = prefs.getBool('${_availKey}_$scope') ?? true;
      final kyc = prefs.getString('${_kycKey}_$scope') ?? 'PENDING';

      state = state.copyWith(
        role: roleStr == 'worker' ? AppRole.worker : AppRole.client,
        language: langStr == 'si'
            ? AppLanguage.si
            : langStr == 'ta'
            ? AppLanguage.ta
            : AppLanguage.en,
        onboardingDone: onboard,
        workerAvailable: avail,
        workerKycStatus: kyc,
      );
    } catch (error) {
      debugPrint('Could not load preferences for the current account: $error');
    }
  }

  Future<void> setRole(AppRole role) async {
    state = state.copyWith(role: role);
    final prefs = await SharedPreferences.getInstance();
    final scope = await currentAccountScope(_secureStorage);
    await prefs.setString('${_roleKey}_$scope', role.name);
  }

  Future<void> toggleRole() async {
    final next = state.role == AppRole.client ? AppRole.worker : AppRole.client;
    await setRole(next);
  }

  Future<void> setLanguage(AppLanguage lang) async {
    state = state.copyWith(language: lang);
    final prefs = await SharedPreferences.getInstance();
    final scope = await currentAccountScope(_secureStorage);
    await prefs.setString('${_langKey}_$scope', lang.code);
  }

  Future<void> completeOnboarding(AppRole role, AppLanguage lang) async {
    state = state.copyWith(role: role, language: lang, onboardingDone: true);
    final prefs = await SharedPreferences.getInstance();
    final scope = await currentAccountScope(_secureStorage);
    await prefs.setString('${_roleKey}_$scope', role.name);
    await prefs.setString('${_langKey}_$scope', lang.code);
    await prefs.setBool('${_onboardKey}_$scope', true);
  }

  Future<void> toggleWorkerAvailability(bool available) async {
    await ref
        .read(dioProvider)
        .put('/users/me/availability', data: {'isAvailable': available});
    await setWorkerAvailabilityFromServer(available);
  }

  Future<void> setWorkerAvailabilityFromServer(bool available) async {
    state = state.copyWith(workerAvailable: available);
    final prefs = await SharedPreferences.getInstance();
    final scope = await currentAccountScope(_secureStorage);
    await prefs.setBool('${_availKey}_$scope', available);
  }

  Future<void> setWorkerKycStatus(String status) async {
    state = state.copyWith(workerKycStatus: status);
    final prefs = await SharedPreferences.getInstance();
    final scope = await currentAccountScope(_secureStorage);
    await prefs.setString('${_kycKey}_$scope', status);
  }
}
