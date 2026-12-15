import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  final service = PushNotificationService(ref.watch(dioProvider));
  ref.onDispose(() => service.dispose());
  return service;
});

class PushNotificationService {
  PushNotificationService(this._dio);

  static const _notificationChannel = MethodChannel(
    'com.ekafy.wedapola.mobile/notifications',
  );

  final Dio _dio;
  bool _initialized = false;
  bool _initializing = false;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _messageSubscription;
  StreamSubscription<RemoteMessage>? _openedAppSubscription;
  final StreamController<RemoteMessage> _incomingMessages =
      StreamController<RemoteMessage>.broadcast();

  Stream<RemoteMessage> get incomingMessages => _incomingMessages.stream;

  Future<void> initializeForWorker() => initializeForAuthenticatedUser();

  Future<void> initializeForAuthenticatedUser() async {
    if (_initialized || _initializing || kIsWeb || Firebase.apps.isEmpty) {
      return;
    }
    _initializing = true;

    try {
      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported()) return;

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('Push notifications are disabled for this device.');
        return;
      }

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      await _tokenSubscription?.cancel();
      // The backend dispatches via Firebase Admin sendEachForMulticast, which
      // requires an FCM registration token rather than a Firebase Installation ID.
      // ignore: deprecated_member_use
      _tokenSubscription = messaging.onTokenRefresh.listen((newToken) {
        unawaited(_registerToken(newToken));
      });

      await _messageSubscription?.cancel();
      _messageSubscription = FirebaseMessaging.onMessage.listen((message) {
        debugPrint(
          'Foreground push received: ${message.messageId ?? 'no id'}',
        );
        unawaited(_showLocalSystemNotification(message));
        if (!_incomingMessages.isClosed) {
          _incomingMessages.add(message);
        }
      });

      await _openedAppSubscription?.cancel();
      _openedAppSubscription = FirebaseMessaging.onMessageOpenedApp.listen((
        message,
      ) {
        if (!_incomingMessages.isClosed) {
          _incomingMessages.add(message);
        }
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null && !_incomingMessages.isClosed) {
        _incomingMessages.add(initialMessage);
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        debugPrint('FCM getToken() returned null.');
        return;
      }

      final registered = await _registerToken(token);
      if (registered) {
        _initialized = true;
      }
    } catch (error) {
      debugPrint('Could not initialize push notifications: $error');
    } finally {
      _initializing = false;
    }
  }

  Future<void> _showLocalSystemNotification(RemoteMessage message) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final title =
        message.notification?.title ??
        message.data['title']?.toString() ??
        'Wedapola';
    final body =
        message.notification?.body ?? message.data['body']?.toString() ?? '';
    if (body.isEmpty && message.notification == null) return;

    try {
      await _notificationChannel.invokeMethod<void>('showNotification', {
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // Ignored in tests or non-Android hosts.
    } catch (error) {
      debugPrint('Could not show foreground notification: $error');
    }
  }

  Future<void> reset() async {
    _initialized = false;
    _initializing = false;
    await _tokenSubscription?.cancel();
    _tokenSubscription = null;
    await _messageSubscription?.cancel();
    _messageSubscription = null;
    await _openedAppSubscription?.cancel();
    _openedAppSubscription = null;
  }

  Future<bool> _registerToken(String token) async {
    final deviceType = defaultTargetPlatform == TargetPlatform.iOS
        ? 'IOS'
        : 'ANDROID';
    try {
      await _dio.post(
        '/kyc/fcm-token',
        data: {'fcmToken': token, 'deviceType': deviceType},
      );
      debugPrint('Push token registered with Wedapola API.');
      return true;
    } on DioException catch (error) {
      debugPrint(
        'Could not register push token (${error.response?.statusCode ?? 'network error'}).',
      );
      return false;
    }
  }

  Future<void> dispose() async {
    await reset();
    await _incomingMessages.close();
  }
}
