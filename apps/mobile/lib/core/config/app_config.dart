class AppConfig {
  const AppConfig._();

  /// Set only by the validated Staging build path; production defaults off.
  static const isStagingBuild = bool.fromEnvironment(
    'POSTDEE_STAGING_BUILD',
    defaultValue: false,
  );

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000',
  );

  /// Host of the short public store links. The app shows a store link the
  /// server sends only when it is exactly on this host or on the API host;
  /// anything else falls back to the API-host `/p/<slug>` link.
  static const publicStoreLinkHost = String.fromEnvironment(
    'PUBLIC_STORE_LINK_HOST',
    defaultValue: 'postdee.link',
  );

  /// True only in release (product-mode) builds.
  static const isReleaseBuild = bool.fromEnvironment('dart.vm.product');

  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const sentryEnvironment = String.fromEnvironment(
    'SENTRY_ENVIRONMENT', defaultValue: 'development',
  );
  static const sentryRelease = String.fromEnvironment('SENTRY_RELEASE');

  static const storeProMonthlyProductId = String.fromEnvironment(
    'STORE_PRO_MONTHLY_PRODUCT_ID',
    defaultValue: 'postdee_pro_monthly',
  );

  static const storeStarterMonthlyProductId = String.fromEnvironment(
    'STORE_STARTER_MONTHLY_PRODUCT_ID',
    defaultValue: 'postdee_starter_monthly',
  );

  static const storeBusinessMonthlyProductId = String.fromEnvironment(
    'STORE_BUSINESS_MONTHLY_PRODUCT_ID',
    defaultValue: 'postdee_business_monthly',
  );

  // Yearly products map to the same plan as their monthly product. The
  // paywall shows them only after the store returns their metadata.
  static const storeStarterYearlyProductId = String.fromEnvironment(
    'STORE_STARTER_YEARLY_PRODUCT_ID',
    defaultValue: 'postdee_starter_yearly',
  );

  static const storeProYearlyProductId = String.fromEnvironment(
    'STORE_PRO_YEARLY_PRODUCT_ID',
    defaultValue: 'postdee_pro_yearly',
  );

  static const storeBusinessYearlyProductId = String.fromEnvironment(
    'STORE_BUSINESS_YEARLY_PRODUCT_ID',
    defaultValue: 'postdee_business_yearly',
  );

  /// Entitlement of the paid extra account sets add-on, a monthly
  /// subscription group beside the plans. Plan purchases ignore it.
  static const extraAccountSetsEntitlementId = 'extra_account_sets';

  /// The extra account sets products, one per bought quantity: index 0 buys
  /// 1 set, index 8 buys 9 sets. Append-only, same ids on every store.
  static const extraAccountSetsProductIds = [
    'postdee_extra_sets_1_monthly',
    'postdee_extra_sets_2_monthly',
    'postdee_extra_sets_3_monthly',
    'postdee_extra_sets_4_monthly',
    'postdee_extra_sets_5_monthly',
    'postdee_extra_sets_6_monthly',
    'postdee_extra_sets_7_monthly',
    'postdee_extra_sets_8_monthly',
    'postdee_extra_sets_9_monthly',
  ];

  static const legacyPostCaptionAddonProductId = 'postdee_post100_caption50';
  static const storeSmallPostCaptionAddonProductId = 'postdee_post40_caption25';
  static const storeMediumPostCaptionAddonProductId = 'postdee_post90_caption50';
  static const storeLargePostCaptionAddonProductId = 'postdee_post190_caption100';
  static const storePostCaptionAddonProductId = String.fromEnvironment(
    'STORE_POST_CAPTION_ADDON_PRODUCT_ID',
    defaultValue: legacyPostCaptionAddonProductId,
  );

  static const mockUserId = String.fromEnvironment(
    'POSTDEE_MOCK_USER_ID',
    defaultValue: '',
  );

  static const mockSubscriptionPlan = String.fromEnvironment(
    'POSTDEE_MOCK_SUBSCRIPTION_PLAN',
    defaultValue: '',
  );

  static const enableFirebaseAuth = bool.fromEnvironment(
    'ENABLE_FIREBASE_AUTH',
    defaultValue: false,
  );

  static const allowLocalMockAuth = bool.fromEnvironment(
    'ALLOW_LOCAL_MOCK_AUTH',
    defaultValue: false,
  );

  /// App Check debug token for Staging (debug and profile) builds, kept in
  /// the ignored `staging.local.json`. Empty lets the SDK generate one.
  /// Release builds never use the debug provider, so they ignore it.
  static const appCheckDebugToken = String.fromEnvironment(
    'APP_CHECK_DEBUG_TOKEN',
    defaultValue: '',
  );

  static const googleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
    defaultValue: '',
  );

  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const enableRevenueCatBilling = bool.fromEnvironment(
    'ENABLE_REVENUECAT_BILLING',
    defaultValue: false,
  );

  /// Enables the internal-only beat-sync setup UI.
  ///
  /// This flag does not enable beat analysis or music rendering. Keep it off in
  /// production until the renderer and music-rights flow are complete.
  static const enableExperimentalBeatSync = bool.fromEnvironment(
    'ENABLE_EXPERIMENTAL_BEAT_SYNC',
    defaultValue: false,
  );

  /// Enables the internal-only AI hook setup UI.
  ///
  /// Keep this off in production until highlight selection and timeline
  /// rendering are implemented end to end.
  static const enableExperimentalAiHook = bool.fromEnvironment(
    'ENABLE_EXPERIMENTAL_AI_HOOK',
    defaultValue: false,
  );

  static const revenueCatApiKey = String.fromEnvironment(
    'REVENUECAT_API_KEY',
    defaultValue: '',
  );

  static const revenueCatAndroidApiKey = String.fromEnvironment(
    'REVENUECAT_ANDROID_API_KEY',
    defaultValue: '',
  );

  static const revenueCatIosApiKey = String.fromEnvironment(
    'REVENUECAT_IOS_API_KEY',
    defaultValue: '',
  );
}
