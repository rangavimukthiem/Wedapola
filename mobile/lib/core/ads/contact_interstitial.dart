import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Shows a full screen ad before revealing a job contact when one is available.
/// Contact access remains available if ads are disabled, unavailable, or fail.
Future<void> showContactInterstitial() async {
  final unitId = _interstitialUnitId;
  if (unitId == null) return;

  final completed = Completer<void>();
  InterstitialAd.load(
    adUnitId: unitId,
    request: const AdRequest(),
    adLoadCallback: InterstitialAdLoadCallback(
      onAdLoaded: (ad) {
        ad.fullScreenContentCallback = FullScreenContentCallback(
          onAdDismissedFullScreenContent: (ad) {
            ad.dispose();
            if (!completed.isCompleted) completed.complete();
          },
          onAdFailedToShowFullScreenContent: (ad, error) {
            ad.dispose();
            if (!completed.isCompleted) completed.complete();
          },
        );
        ad.show();
      },
      onAdFailedToLoad: (_) {
        if (!completed.isCompleted) completed.complete();
      },
    ),
  );
  await completed.future;
}

String? get _interstitialUnitId {
  const androidProductionId = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_UNIT_ID',
  );
  const iosProductionId = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_UNIT_ID',
  );
  if (kReleaseMode) {
    return switch (defaultTargetPlatform) {
      TargetPlatform.android when androidProductionId.isNotEmpty =>
        androidProductionId,
      TargetPlatform.iOS when iosProductionId.isNotEmpty => iosProductionId,
      _ => null,
    };
  }
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'ca-app-pub-3940256099942544/1033173712',
    TargetPlatform.iOS => 'ca-app-pub-3940256099942544/4411468910',
    _ => null,
  };
}
