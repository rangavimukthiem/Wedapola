import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Session-scoped interstitial controller:
/// - Free users see at most ONE interstitial ad per app session.
/// - Trust subscribers (`isAdFree: true`) never see interstitial ads.
/// - Preloads in the background and times out cleanly if network/AdMob is slow.
class ContactInterstitialController {
  ContactInterstitialController._();

  static bool _shownThisSession = false;
  static InterstitialAd? _preloadedAd;
  static bool _isLoading = false;

  static bool get hasShownThisSession => _shownThisSession;

  @visibleForTesting
  static void resetSessionForTest() {
    _shownThisSession = false;
    _isLoading = false;
    _preloadedAd?.dispose();
    _preloadedAd = null;
  }

  static Future<void> preload({bool isAdFree = false}) async {
    if (isAdFree || _shownThisSession || _preloadedAd != null || _isLoading) {
      return;
    }
    final unitId = _interstitialUnitId;
    if (unitId == null) return;

    _isLoading = true;
    await InterstitialAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoading = false;
          if (_shownThisSession) {
            ad.dispose();
            return;
          }
          _preloadedAd?.dispose();
          _preloadedAd = ad;
        },
        onAdFailedToLoad: (_) {
          _isLoading = false;
        },
      ),
    );
  }

  static Future<void> showOncePerSession({bool isAdFree = false}) async {
    if (isAdFree || _shownThisSession) return;
    final unitId = _interstitialUnitId;
    if (unitId == null) return;

    _shownThisSession = true;

    final preloaded = _preloadedAd;
    _preloadedAd = null;
    if (preloaded != null) {
      await _presentAd(preloaded);
      return;
    }

    final completed = Completer<void>();
    final timeout = Timer(const Duration(milliseconds: 2500), () {
      if (!completed.isCompleted) completed.complete();
    });

    await InterstitialAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) async {
          timeout.cancel();
          if (completed.isCompleted) {
            ad.dispose();
            return;
          }
          await _presentAd(ad);
          if (!completed.isCompleted) completed.complete();
        },
        onAdFailedToLoad: (_) {
          timeout.cancel();
          if (!completed.isCompleted) completed.complete();
        },
      ),
    );

    await completed.future;
  }

  static Future<void> _presentAd(InterstitialAd ad) {
    final completer = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (shownAd) {
        shownAd.dispose();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (shownAd, error) {
        shownAd.dispose();
        if (!completer.isCompleted) completer.complete();
      },
    );
    ad.show();
    return completer.future;
  }
}

Future<void> preloadContactInterstitial({bool isAdFree = false}) =>
    ContactInterstitialController.preload(isAdFree: isAdFree);

/// Shows at most one full-screen ad per app session before revealing a contact.
/// Always skips for Trust/ad-free users and fails open if ads are unavailable.
Future<void> showContactInterstitial({bool isAdFree = false}) =>
    ContactInterstitialController.showOncePerSession(isAdFree: isAdFree);

String? get _interstitialUnitId {
  if (kIsWeb) return null;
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
