import 'dart:async';
import 'dart:io';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config.dart';
import 'auth.dart';

enum AdOutcome { rewarded, closedEarly, unavailable }

/// Rewarded ads, used only when the user taps "Watch an ad to open now".
///
/// Nothing ad-related loads at app start. The ad SDK, the consent form
/// (UK/EU) and the ad itself are all loaded on that tap, and ads are
/// requested as non-personalised. The ad network never sees any memories:
/// those stay encrypted on the phone.
class Ads {
  static bool _initialised = false;

  static String get _unitId => Platform.isIOS ? kRewardedAdUnitIos : kRewardedAdUnitAndroid;

  /// Shows Google's consent form if the law requires it. Returns whether ads may be shown.
  static Future<bool> _consent() async {
    final done = Completer<void>();
    void finish([Object? _]) {
      if (!done.isCompleted) done.complete();
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired(finish),
      finish,
    );
    await done.future.timeout(const Duration(seconds: 60), onTimeout: () {});
    return ConsentInformation.instance.canRequestAds();
  }

  static Future<RewardedAd?> _load() {
    final c = Completer<RewardedAd?>();
    RewardedAd.load(
      adUnitId: _unitId,
      request: const AdRequest(nonPersonalizedAds: true),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => c.complete(ad),
        onAdFailedToLoad: (_) => c.complete(null),
      ),
    );
    return c.future.timeout(const Duration(seconds: 25), onTimeout: () => null);
  }

  /// Runs the whole flow: consent → load → show. Rewarded only if watched to the end.
  static Future<AdOutcome> watch() => AppLockGuard.run(() async {
        try {
          if (!await _consent()) return AdOutcome.unavailable;
          if (!_initialised) {
            await MobileAds.instance.initialize();
            _initialised = true;
          }
          final ad = await _load();
          if (ad == null) return AdOutcome.unavailable;

          var earned = false;
          final closed = Completer<void>();
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (a) {
              a.dispose();
              if (!closed.isCompleted) closed.complete();
            },
            onAdFailedToShowFullScreenContent: (a, _) {
              a.dispose();
              if (!closed.isCompleted) closed.complete();
            },
          );
          await ad.show(onUserEarnedReward: (_, __) => earned = true);
          await closed.future.timeout(const Duration(minutes: 3), onTimeout: () {});
          return earned ? AdOutcome.rewarded : AdOutcome.closedEarly;
        } catch (_) {
          return AdOutcome.unavailable;
        }
      });

  /// Lets the user change their ad consent (shown in Settings).
  static Future<bool> showPrivacyOptions() async {
    try {
      await _consent();
      final status = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
      if (status != PrivacyOptionsRequirementStatus.required) return false;
      final c = Completer<void>();
      ConsentForm.showPrivacyOptionsForm((_) => c.complete());
      await c.future;
      return true;
    } catch (_) {
      return false;
    }
  }
}
