import 'package:flutter_riverpod/flutter_riverpod.dart';

final authSessionExpiredProvider =
    NotifierProvider<AuthSessionExpiredNotifier, bool>(
      AuthSessionExpiredNotifier.new,
    );

class AuthSessionExpiredNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markExpired() => state = true;

  void reset() => state = false;
}
