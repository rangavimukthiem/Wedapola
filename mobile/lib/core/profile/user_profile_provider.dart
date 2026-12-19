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
    this.customerRating,
    this.customerTotalReviews = 0,
    this.workerRating,
    this.workerTotalReviews = 0,
    this.workerCompletedJobs = 0,
    this.isAdFree = false,
    this.hasActiveSubscription = false,
    this.subscriptionPlanCode,
    this.subscriptionExpiresAt,
  });

  final String name;
  final String phone;
  final String email;
  final String? avatarUrl;
  final double? latitude;
  final double? longitude;
  final String? workerKycStatus;
  final String? workerKycRejectionReason;
  final double? customerRating;
  final int customerTotalReviews;
  final double? workerRating;
  final int workerTotalReviews;
  final int workerCompletedJobs;
  final bool isAdFree;
  final bool hasActiveSubscription;
  final String? subscriptionPlanCode;
  final String? subscriptionExpiresAt;
}

bool _parseBool(dynamic value) =>
    value == true || value == 1 || value?.toString() == '1';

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
  final hasActiveSubscription =
      _parseBool(data['hasActiveSubscription']) ||
      _parseBool(workerProfile?['has_active_subscription']);
  final isAdFree = _parseBool(data['isAdFree']) || hasActiveSubscription;
  return UserProfile(
    name: profile['name']?.toString() ?? '',
    phone: profile['phone']?.toString() ?? '',
    email: data['email']?.toString() ?? '',
    avatarUrl: profile['avatar_url']?.toString(),
    latitude: double.tryParse('${profile['latitude'] ?? ''}'),
    longitude: double.tryParse('${profile['longitude'] ?? ''}'),
    workerKycStatus: workerProfile?['verification_status']?.toString(),
    workerKycRejectionReason: workerProfile?['kyc_rejection_reason']?.toString(),
    customerRating: double.tryParse('${profile['rating'] ?? ''}'),
    customerTotalReviews:
        int.tryParse('${profile['total_reviews'] ?? 0}') ?? 0,
    workerRating: workerProfile == null
        ? null
        : double.tryParse('${workerProfile['rating'] ?? ''}'),
    workerTotalReviews:
        int.tryParse('${workerProfile?['total_reviews'] ?? 0}') ?? 0,
    workerCompletedJobs:
        int.tryParse('${workerProfile?['completed_jobs_count'] ?? 0}') ?? 0,
    isAdFree: isAdFree,
    hasActiveSubscription: hasActiveSubscription,
    subscriptionPlanCode:
        data['subscriptionPlanCode']?.toString() ??
        workerProfile?['subscription_plan_code']?.toString(),
    subscriptionExpiresAt:
        data['subscriptionExpiresAt']?.toString() ??
        workerProfile?['subscription_expires_at']?.toString(),
  );
});
