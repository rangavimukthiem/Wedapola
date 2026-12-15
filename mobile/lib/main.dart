import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'core/notifications/notifications_sheet.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/jobs/providers/active_job_provider.dart';
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final isMobilePlatform = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (isMobilePlatform) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await MobileAds.instance.initialize();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  runApp(
    const ProviderScope(
      child: WedapolaApp(),
    ),
  );
}

class WedapolaApp extends ConsumerStatefulWidget {
  const WedapolaApp({super.key});

  @override
  ConsumerState<WedapolaApp> createState() => _WedapolaAppState();
}

class _WedapolaAppState extends ConsumerState<WedapolaApp> {
  StreamSubscription<RemoteMessage>? _pushSub;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    final pushService = ref.read(pushNotificationServiceProvider);
    _pushSub = pushService.incomingMessages.listen((message) {
      ref.invalidate(notificationsProvider);
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobsProvider);
      ref.invalidate(workerJobsProvider);
      ref.read(activeJobProvider.notifier).refreshActiveJobFromServer();
      final title = message.notification?.title;
      final body = message.notification?.body;
      final text = [title, body].whereType<String>().where((s) => s.isNotEmpty).join(': ');
      if (text.isNotEmpty) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(text)),
        );
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(authStateProvider) is AuthAuthenticated) {
        unawaited(pushService.initializeForAuthenticatedUser());
      }
    });
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authStateProvider, (previous, next) {
      final pushService = ref.read(pushNotificationServiceProvider);
      if (next is AuthAuthenticated) {
        unawaited(pushService.initializeForAuthenticatedUser());
      } else if (next is AuthUnauthenticated) {
        unawaited(pushService.reset());
      }
    });
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Wedapola',
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.lightTheme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
