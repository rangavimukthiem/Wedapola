import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/providers/auth_session_provider.dart';
import '../auth/account_scope.dart';

final secureStorageProvider = Provider((ref) => const FlutterSecureStorage());

// Override for local development with:
// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
const _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://wedapola.ekafy.com/api',
);

final dioProvider = Provider<Dio>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final tokenRefresher = _AccessTokenRefresher(storage);
  ref.onDispose(tokenRefresher.dispose);

  final dio = Dio(
    BaseOptions(
      baseUrl: _apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );

  Future<SharedPreferences>? preferencesFuture;

  Future<void> clearExpiredSession() async {
    await storage.delete(key: 'access_token');
    await storage.delete(key: 'refresh_token');
    ref.read(authSessionExpiredProvider.notifier).markExpired();
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await storage.read(key: 'access_token');
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        final preferences = await (preferencesFuture ??=
            SharedPreferences.getInstance());
        final scope = accountScopeFromToken(token);
        options.headers['X-App-Mode'] =
            preferences.getString('wedapola_role_$scope') == 'worker'
            ? 'worker'
            : 'client';
        handler.next(options);
      },
      onError: (error, handler) async {
        if (!_isRefreshableAccessTokenError(error)) {
          handler.next(error);
          return;
        }

        String? accessToken;
        try {
          accessToken = await tokenRefresher.refresh();
        } on DioException catch (refreshError) {
          if (_isInvalidRefreshTokenError(refreshError)) {
            try {
              await clearExpiredSession();
            } catch (storageError) {
              handler.reject(
                DioException(
                  requestOptions: error.requestOptions,
                  error: storageError,
                  message: 'Could not clear the expired session.',
                ),
              );
              return;
            }
            handler.reject(_sessionExpiredError(error.requestOptions));
          } else {
            handler.next(refreshError);
          }
          return;
        } catch (refreshError) {
          handler.reject(
            DioException(
              requestOptions: error.requestOptions,
              error: refreshError,
              message: 'Could not refresh the session.',
            ),
          );
          return;
        }

        if (accessToken == null) {
          try {
            await clearExpiredSession();
          } catch (storageError) {
            handler.reject(
              DioException(
                requestOptions: error.requestOptions,
                error: storageError,
                message: 'Could not clear the expired session.',
              ),
            );
            return;
          }
          handler.reject(_sessionExpiredError(error.requestOptions));
          return;
        }

        final retryOptions = error.requestOptions.copyWith(
          headers: {
            ...error.requestOptions.headers,
            'Authorization': 'Bearer $accessToken',
          },
          extra: {
            ...error.requestOptions.extra,
            'retriedAfterTokenRefresh': true,
          },
        );
        try {
          handler.resolve(await dio.fetch(retryOptions));
        } on DioException catch (retryError) {
          if (!_isInvalidAccessTokenResponse(retryError)) {
            handler.next(retryError);
            return;
          }

          try {
            await clearExpiredSession();
          } catch (storageError) {
            handler.reject(
              DioException(
                requestOptions: retryError.requestOptions,
                error: storageError,
                message: 'Could not clear the expired session.',
              ),
            );
            return;
          }
          handler.reject(_sessionExpiredError(retryError.requestOptions));
        }
      },
    ),
  );

  return dio;
});

bool _isRefreshableAccessTokenError(DioException error) {
  final request = error.requestOptions;
  if (request.extra['retriedAfterTokenRefresh'] == true ||
      request.path.endsWith('/auth/google') ||
      request.path.endsWith('/auth/refresh')) {
    return false;
  }

  return _isInvalidAccessTokenResponse(error);
}

bool _isInvalidAccessTokenResponse(DioException error) {
  if (error.response?.statusCode == 401) return true;
  if (error.response?.statusCode != 403) return false;

  final responseData = error.response?.data;
  return responseData is Map &&
      responseData['error']?.toString().toLowerCase() ==
          'invalid or expired token';
}

bool _isInvalidRefreshTokenError(DioException error) {
  final statusCode = error.response?.statusCode;
  return statusCode == 401 || statusCode == 403;
}

DioException _sessionExpiredError(RequestOptions requestOptions) {
  return DioException(
    requestOptions: requestOptions,
    response: Response(
      requestOptions: requestOptions,
      statusCode: 401,
      data: {'error': 'Session expired. Please sign in again.'},
    ),
    type: DioExceptionType.badResponse,
  );
}

class _AccessTokenRefresher {
  _AccessTokenRefresher(this._storage)
    : _dio = Dio(
        BaseOptions(
          baseUrl: _apiBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );

  final FlutterSecureStorage _storage;
  final Dio _dio;
  Future<String?>? _pendingRefresh;

  Future<String?> refresh() {
    final pendingRefresh = _pendingRefresh;
    if (pendingRefresh != null) return pendingRefresh;

    final refresh = _performRefresh();
    _pendingRefresh = refresh;
    return refresh.whenComplete(() => _pendingRefresh = null);
  }

  Future<String?> _performRefresh() async {
    final refreshToken = await _storage.read(key: 'refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final response = await _dio.post(
      '/auth/refresh',
      data: {'refreshToken': refreshToken},
    );
    final responseData = response.data;
    final accessToken = responseData is Map
        ? responseData['accessToken']
        : null;
    if (accessToken is! String || accessToken.isEmpty) {
      throw const FormatException(
        'The server did not return a refreshed access token.',
      );
    }

    await _storage.write(key: 'access_token', value: accessToken);
    return accessToken;
  }

  void dispose() => _dio.close(force: true);
}
