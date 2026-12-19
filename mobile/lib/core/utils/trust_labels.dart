import 'package:flutter/material.dart';

class TrustBadgeInfo {
  const TrustBadgeInfo({
    required this.label,
    required this.shortLabel,
    required this.explanation,
    required this.color,
    required this.icon,
  });

  final String label;
  final String shortLabel;
  final String explanation;
  final Color color;
  final IconData icon;
}

TrustBadgeInfo describeTrustBadge(String? verificationStatus) {
  return switch (verificationStatus) {
    'PRO' => const TrustBadgeInfo(
      label: 'Pro Certified',
      shortLabel: 'Pro Certified',
      explanation: 'National ID, live selfie & trade credentials checked by Wedapola.',
      color: Color(0xFF15803D),
      icon: Icons.verified_rounded,
    ),
    'TRUSTED' => const TrustBadgeInfo(
      label: 'Trusted Member',
      shortLabel: 'Trusted',
      explanation: 'National ID & live selfie verified with priority Trust Member status.',
      color: Color(0xFF176B5B),
      icon: Icons.verified_user_rounded,
    ),
    'BASIC_VERIFIED' => const TrustBadgeInfo(
      label: 'ID & Selfie Verified',
      shortLabel: 'ID Verified',
      explanation: 'National ID card & live selfie checked by Wedapola.',
      color: Color(0xFFD97706),
      icon: Icons.badge_outlined,
    ),
    _ => const TrustBadgeInfo(
      label: 'Pending Verification',
      shortLabel: 'Pending',
      explanation: 'Identity verification is in progress.',
      color: Color(0xFF64748B),
      icon: Icons.hourglass_top_rounded,
    ),
  };
}

List<String> buildWorkerTrustChecklist({
  required String verificationStatus,
  required int completedJobsCount,
  required int totalReviews,
  bool isSubscribed = false,
  bool isFeatured = false,
  bool policeReportVerified = false,
}) {
  final checks = <String>[];
  if (const {'BASIC_VERIFIED', 'TRUSTED', 'PRO'}.contains(verificationStatus)) {
    checks.add('National ID (NIC) & live selfie checked by Wedapola');
  }
  if (verificationStatus == 'PRO') {
    checks.add('Trade qualifications / NVQ certificate reviewed');
  }
  if (policeReportVerified) {
    checks.add('Police clearance report verified');
  }
  if (isSubscribed || isFeatured) {
    checks.add('Active Wedapola Trust Member (Boosted & Priority)');
  }
  if (completedJobsCount > 0) {
    checks.add(
      '$completedJobsCount completed ${completedJobsCount == 1 ? 'job' : 'jobs'} on Wedapola',
    );
  }
  if (totalReviews > 0) {
    checks.add(
      '$totalReviews verified customer ${totalReviews == 1 ? 'review' : 'reviews'}',
    );
  }
  return checks;
}
