import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';

class UserProfile {
  const UserProfile({
    required this.name,
    required this.phone,
    required this.email,
    required this.avatarUrl,
  });

  final String name;
  final String phone;
  final String email;
  final String? avatarUrl;
}

final userProfileProvider = FutureProvider<UserProfile>((ref) async {
  final response = await ref.read(dioProvider).get('/users/me');
  final data = response.data;
  final profile = data is Map
      ? data['customerProfile'] ?? data['profile']
      : null;
  if (data is! Map || profile is! Map) {
    throw const FormatException('The account profile response was invalid.');
  }
  return UserProfile(
    name: profile['name']?.toString() ?? '',
    phone: profile['phone']?.toString() ?? '',
    email: data['email']?.toString() ?? '',
    avatarUrl: profile['avatar_url']?.toString(),
  );
});
