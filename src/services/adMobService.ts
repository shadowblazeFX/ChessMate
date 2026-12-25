/**
 * AdMob-ready placeholder structure (No ads shown in v1).
 * When ready for Play Store monetization, install @capacitor-community/admob
 * and toggle ENABLE_ADS via Firebase Remote Config.
 */
export const ADMOB_ENABLED_IN_V1 = false;

export const AD_UNIT_PLACEHOLDERS = {
  bannerAndroid: 'ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX',
  interstitialAndroid: 'ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX',
  rewardedHintAndroid: 'ca-app-pub-XXXXXXXXXXXXXXXX/XXXXXXXXXX',
};

export function initAdsIfEnabled(): void {
  if (!ADMOB_ENABLED_IN_V1) return;
}

export function showInterstitialIfEligible(): void {
  if (!ADMOB_ENABLED_IN_V1) return;
}
