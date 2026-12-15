import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// A reserved, responsive banner slot for low-intent browsing screens.
///
/// The Android unit is Google's test banner ID. The iOS unit and app ID are
/// also Google's test IDs until production iOS IDs are provided.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  static const _androidBannerUnitId = 'ca-app-pub-3940256099942544/9214589741';
  static const _iosBannerUnitId = 'ca-app-pub-3940256099942544/2435281174';
  static const _androidProductionBannerUnitId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_UNIT_ID',
  );
  static const _iosProductionBannerUnitId = String.fromEnvironment(
    'ADMOB_IOS_BANNER_UNIT_ID',
  );

  static String? get _bannerUnitId {
    if (kIsWeb) return null;
    if (kReleaseMode) {
      return switch (defaultTargetPlatform) {
        TargetPlatform.android when _androidProductionBannerUnitId.isNotEmpty =>
          _androidProductionBannerUnitId,
        TargetPlatform.iOS when _iosProductionBannerUnitId.isNotEmpty =>
          _iosProductionBannerUnitId,
        _ => null,
      };
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _androidBannerUnitId,
      TargetPlatform.iOS => _iosBannerUnitId,
      _ => null,
    };
  }

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _banner;
  int? _requestedWidth;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = MediaQuery.sizeOf(context).width.truncate();
    if (width != _requestedWidth) {
      _requestedWidth = width;
      _loadBanner(width);
    }
  }

  Future<void> _loadBanner(int width) async {
    _banner?.dispose();
    _banner = null;
    _loaded = false;

    final unitId = AdBannerSlot._bannerUnitId;
    if (unitId == null || width <= 0) return;

    final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
    if (!mounted || width != _requestedWidth || size == null) return;

    late final BannerAd banner;
    banner = BannerAd(
      adUnitId: unitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted || !identical(_banner, banner)) {
            ad.dispose();
            return;
          }
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (mounted && identical(_banner, banner)) {
            setState(() {
              _banner = null;
              _loaded = false;
            });
          }
        },
      ),
    );
    _banner = banner;
    await banner.load();
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (!_loaded || banner == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        width: banner.size.width.toDouble(),
        height: banner.size.height.toDouble(),
        child: AdWidget(ad: banner),
      ),
    );
  }
}
