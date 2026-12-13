import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';

class UserProfile {
  const UserProfile({
    required this.name,
    required this.phone,
    required this.email,
    required this.avatarUrl,
    this.latitude,
    this.longitude,
    this.workerKycStatus,
    this.workerKycRejectionReason,
  });

  final String name;
  final String phone;
  final String email;
  final String? avatarUrl;
  final double? latitude;
  final double? longitude;
  final String? workerKycStatus;
  final String? workerKycRejectionReason;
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
  final workerProfile = data['workerProfile'] is Map
      ? data['workerProfile'] as Map
      : null;
  return UserProfile(
    name: profile['name']?.toString() ?? '',
    phone: profile['phone']?.toString() ?? '',
    email: data['email']?.toString() ?? '',
    avatarUrl: profile['avatar_url']?.toString(),
    latitude: double.tryParse('${profile['latitude'] ?? ''}'),
    longitude: double.tryParse('${profile['longitude'] ?? ''}'),
    workerKycStatus: workerProfile?['verification_status']?.toString(),
    workerKycRejectionReason: workerProfile?['kyc_rejection_reason']?.toString(),
  );
});
