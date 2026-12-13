import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

Future<String> currentAccountScope(FlutterSecureStorage storage) async {
  final token = await storage.read(key: 'access_token');
  return accountScopeFromToken(token);
}

String accountScopeFromToken(String? token) {
  if (token == null || token.isEmpty) return 'guest';

  try {
    final parts = token.split('.');
    if (parts.length != 3) return 'guest';
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final userId = payload is Map ? payload['userId'] : null;
    return userId == null ? 'guest' : userId.toString();
  } on FormatException {
    return 'guest';
  }
}
