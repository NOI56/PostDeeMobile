import { describe, expect, it } from 'vitest';

import { readServerConfig } from './env.js';

describe('readServerConfig', () => {
  it('keeps Business sales opt-in and configures distinct monthly provider mappings', () => {
    expect(readServerConfig({})).toMatchObject({ billingBusinessEnabled: false,
      revenueCatBusinessEntitlementId: 'business', revenueCatBusinessProductId: 'postdee_business_monthly',
      storeBusinessMonthlyProductId: 'postdee_business_monthly' });
    expect(readServerConfig({ BILLING_BUSINESS_ENABLED: 'true', REVENUECAT_BUSINESS_ENTITLEMENT_ID: 'business-access',
      REVENUECAT_BUSINESS_PRODUCT_ID: 'rc-business-monthly', STORE_BUSINESS_MONTHLY_PRODUCT_ID: 'store-business-monthly' }))
      .toMatchObject({ billingBusinessEnabled: true, revenueCatBusinessEntitlementId: 'business-access',
        revenueCatBusinessProductId: 'rc-business-monthly', storeBusinessMonthlyProductId: 'store-business-monthly' });
    expect(() => readServerConfig({ BILLING_BUSINESS_ENABLED: 'yes' })).toThrow('BILLING_BUSINESS_ENABLED must be true or false');
  });
  it.each(['REVENUECAT_BUSINESS_PRODUCT_ID', 'STORE_BUSINESS_MONTHLY_PRODUCT_ID'])(
    'rejects ambiguous Business subscription mapping in %s even before sales are enabled', key => {
      expect(() => readServerConfig({ [key]: 'postdee_pro_monthly' })).toThrow('Subscription product identifiers must map to exactly one plan');
      for (const sku of ['postdee_post100_caption50', 'postdee_post40_caption25', 'postdee_post90_caption50', 'postdee_post190_caption100']) {
        expect(() => readServerConfig({ [key]: sku })).toThrow(/differ from subscription product identifiers/);
      }
      expect(() => readServerConfig({ [key]: 'historical-custom', REVENUECAT_ADDON_PRODUCT_ID: 'historical-custom' }))
        .toThrow('REVENUECAT_ADDON_PRODUCT_ID must differ from subscription product identifiers');
    });
  it('configures yearly RevenueCat products for every paid plan with overridable defaults', () => {
    expect(readServerConfig({})).toMatchObject({ revenueCatStarterYearlyProductId: 'postdee_starter_yearly',
      revenueCatProYearlyProductId: 'postdee_pro_yearly', revenueCatBusinessYearlyProductId: 'postdee_business_yearly' });
    expect(readServerConfig({ REVENUECAT_STARTER_YEARLY_PRODUCT_ID: 'rc-starter-annual',
      REVENUECAT_PRO_YEARLY_PRODUCT_ID: 'rc-pro-annual', REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID: 'rc-business-annual' }))
      .toMatchObject({ revenueCatStarterYearlyProductId: 'rc-starter-annual',
        revenueCatProYearlyProductId: 'rc-pro-annual', revenueCatBusinessYearlyProductId: 'rc-business-annual' });
    expect(readServerConfig({ REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro:monthly', STORE_PRO_MONTHLY_PRODUCT_ID: 'postdee_pro:monthly',
      REVENUECAT_PRO_YEARLY_PRODUCT_ID: 'postdee_pro:yearly' }).revenueCatProYearlyProductId).toBe('postdee_pro:yearly');
  });
  it.each(['REVENUECAT_STARTER_YEARLY_PRODUCT_ID', 'REVENUECAT_PRO_YEARLY_PRODUCT_ID', 'REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID'])(
    'rejects an add-on identifier in %s', key => {
      for (const sku of ['postdee_post100_caption50', 'postdee_post40_caption25', 'postdee_post90_caption50', 'postdee_post190_caption100']) {
        expect(() => readServerConfig({ [key]: sku })).toThrow(/differ from subscription product identifiers/);
      }
      expect(() => readServerConfig({ [key]: 'historical-custom', REVENUECAT_ADDON_PRODUCT_ID: 'historical-custom' }))
        .toThrow('REVENUECAT_ADDON_PRODUCT_ID must differ from subscription product identifiers');
    });
  it.each([
    ['REVENUECAT_STARTER_YEARLY_PRODUCT_ID', 'postdee_pro_yearly'],
    ['REVENUECAT_STARTER_YEARLY_PRODUCT_ID', 'postdee_business_monthly'],
    ['REVENUECAT_PRO_YEARLY_PRODUCT_ID', 'postdee_starter_monthly'],
    ['REVENUECAT_PRO_YEARLY_PRODUCT_ID', 'postdee_starter_yearly:yearly'],
    ['REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID', 'postdee_pro_monthly:monthly'],
    ['REVENUECAT_PRO_PRODUCT_ID', 'postdee_business_yearly'],
    ['STORE_STARTER_MONTHLY_PRODUCT_ID', 'postdee_pro_yearly']
  ])('rejects %s=%s because it maps to another plan', (key, productId) => {
    expect(() => readServerConfig({ [key]: productId })).toThrow('Subscription product identifiers must map to exactly one plan');
  });
  it.each([
    ['REVENUECAT_STARTER_YEARLY_PRODUCT_ID', 'postdee_starter_monthly'],
    ['REVENUECAT_PRO_YEARLY_PRODUCT_ID', 'postdee_pro_monthly'],
    ['REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID', 'postdee_business_monthly'],
    ['REVENUECAT_PRO_PRODUCT_ID', 'postdee_pro_yearly'],
    ['STORE_STARTER_MONTHLY_PRODUCT_ID', 'postdee_starter_yearly'],
    ['STORE_BUSINESS_MONTHLY_PRODUCT_ID', 'postdee_business_yearly']
  ])('rejects %s=%s because a yearly product must differ from every monthly product', (key, productId) => {
    expect(() => readServerConfig({ [key]: productId }))
      .toThrow('Yearly subscription product identifiers must differ from monthly product identifiers');
  });
  it.each(['starter', 'pro'])( 'rejects Business entitlement collision with %s', id => {
    expect(() => readServerConfig({ REVENUECAT_BUSINESS_ENTITLEMENT_ID: id }))
      .toThrow('RevenueCat entitlement identifiers must map to exactly one plan');
  });
  it.each(['postdee_post100_caption50', 'postdee_post40_caption25', 'postdee_post90_caption50', 'postdee_post190_caption100'])(
    'does not map an add-on identifier %s as a subscription entitlement', id => {
      expect(() => readServerConfig({ REVENUECAT_BUSINESS_ENTITLEMENT_ID: id }))
        .toThrow('RevenueCat subscription entitlement identifiers must differ from add-on identifiers');
    });
  it('keeps the replacement add-on tiers disabled until explicitly enabled', () => {
    expect(readServerConfig({}).billingAddonTiersEnabled).toBe(false);
    expect(readServerConfig({ BILLING_ADDON_TIERS_ENABLED: 'true' }).billingAddonTiersEnabled).toBe(true);
    expect(() => readServerConfig({ BILLING_ADDON_TIERS_ENABLED: 'yes' }))
      .toThrow('BILLING_ADDON_TIERS_ENABLED must be true or false');
  });
  it.each(['postdee_post40_caption25', 'postdee_post90_caption50', 'postdee_post190_caption100'])(
    'rejects new SKU %s being configured as a historical 100/50 alias', productId => {
      expect(() => readServerConfig({ REVENUECAT_ADDON_PRODUCT_ID: productId }))
        .toThrow('REVENUECAT_ADDON_PRODUCT_ID must not reuse a replacement tier identifier');
      expect(() => readServerConfig({ REVENUECAT_PRO_PRODUCT_ID: productId }))
        .toThrow('Add-on tier identifiers must differ from subscription product identifiers');
    });
  it('keeps the canonical historical add-on distinct from subscriptions when a legacy alias is configured', () => {
    expect(() => readServerConfig({ REVENUECAT_ADDON_PRODUCT_ID: 'historical-alias',
      REVENUECAT_PRO_PRODUCT_ID: 'postdee_post100_caption50' }))
      .toThrow('Add-on tier identifiers must differ from subscription product identifiers');
  });
  it('reads AI caption tier models, time budgets and the Smart switch', () => {
    const config = readServerConfig({
      GEMINI_CAPTION_SMART_MODEL: 'gemini-smart', GEMINI_CAPTION_FALLBACK_MODEL: 'none',
      GEMINI_CAPTION_HEDGE_DELAY_MS: '6000', GEMINI_CAPTION_SMART_HEDGE_DELAY_MS: '12000',
      CAPTION_GENERATION_TIMEOUT_MS: '20000', CAPTION_SMART_GENERATION_TIMEOUT_MS: '45000',
      AI_CAPTION_SMART_ENABLED: 'true'
    });
    expect(config).toMatchObject({
      geminiCaptionSmartModel: 'gemini-smart', geminiCaptionFallbackModel: 'none',
      geminiCaptionHedgeDelayMs: 6_000, geminiCaptionSmartHedgeDelayMs: 12_000,
      captionGenerationTimeoutMs: 20_000, captionSmartGenerationTimeoutMs: 45_000, aiCaptionSmartEnabled: true
    });
    expect(() => readServerConfig({ AI_CAPTION_SMART_ENABLED: 'yes' })).toThrow('AI_CAPTION_SMART_ENABLED must be true or false');
  });
  it.each([
    [{ GEMINI_CAPTION_HEDGE_DELAY_MS: '52000' }, 'GEMINI_CAPTION_HEDGE_DELAY_MS must be shorter than CAPTION_GENERATION_TIMEOUT_MS'],
    [{ GEMINI_CAPTION_SMART_HEDGE_DELAY_MS: '82000' }, 'GEMINI_CAPTION_SMART_HEDGE_DELAY_MS must be shorter'],
    [{ CAPTION_GENERATION_TIMEOUT_MS: '5000' }, 'CAPTION_GENERATION_TIMEOUT_MS must be at least 8000'],
    [{ CAPTION_SMART_GENERATION_TIMEOUT_MS: 'soon' }, 'CAPTION_SMART_GENERATION_TIMEOUT_MS must be a positive number']
  ])('rejects caption timing %j', (env, message) => {
    expect(() => readServerConfig(env)).toThrow(message);
  });
  it('reads the publish and AI caption concurrency limits; publish keeps 4, captions follow memory when unset', () => {
    expect(readServerConfig({})).toMatchObject({ publishMaxConcurrent: 4, aiCaptionMaxConcurrent: undefined });
    expect(readServerConfig({ PUBLISH_MAX_CONCURRENT: '12', AI_CAPTION_MAX_CONCURRENT: '6' }))
      .toMatchObject({ publishMaxConcurrent: 12, aiCaptionMaxConcurrent: 6 });
    expect(readServerConfig({ PUBLISH_MAX_CONCURRENT: '32', AI_CAPTION_MAX_CONCURRENT: '64' }))
      .toMatchObject({ publishMaxConcurrent: 32, aiCaptionMaxConcurrent: 64 });
  });
  it.each([
    [{ PUBLISH_MAX_CONCURRENT: '0' }, 'PUBLISH_MAX_CONCURRENT must be a positive number'],
    [{ PUBLISH_MAX_CONCURRENT: '2.5' }, 'PUBLISH_MAX_CONCURRENT must be a positive number'],
    [{ PUBLISH_MAX_CONCURRENT: '33' }, 'PUBLISH_MAX_CONCURRENT must be at most 32'],
    [{ AI_CAPTION_MAX_CONCURRENT: 'many' }, 'AI_CAPTION_MAX_CONCURRENT must be a positive number'],
    [{ AI_CAPTION_MAX_CONCURRENT: '65' }, 'AI_CAPTION_MAX_CONCURRENT must be at most 64']
  ])('rejects concurrency limit %j', (env, message) => {
    expect(() => readServerConfig(env)).toThrow(message);
  });
  it('reads an optional database connection limit, leaving Prisma\'s default when unset', () => {
    expect(readServerConfig({}).databaseConnectionLimit).toBeUndefined();
    expect(readServerConfig({ DATABASE_CONNECTION_LIMIT: '20' }).databaseConnectionLimit).toBe(20);
    expect(readServerConfig({ DATABASE_CONNECTION_LIMIT: '100' }).databaseConnectionLimit).toBe(100);
  });
  it.each([
    [{ DATABASE_CONNECTION_LIMIT: '0' }, 'DATABASE_CONNECTION_LIMIT must be a positive number'],
    [{ DATABASE_CONNECTION_LIMIT: 'lots' }, 'DATABASE_CONNECTION_LIMIT must be a positive number'],
    [{ DATABASE_CONNECTION_LIMIT: '101' }, 'DATABASE_CONNECTION_LIMIT must be at most 100']
  ])('rejects database connection limit %j', (env, message) => {
    expect(() => readServerConfig(env)).toThrow(message);
  });
  it('keeps TikTok Direct Post off unless the switch is set', () => {
    expect(readServerConfig({}).tikTokDirectPostEnabled).toBe(false);
    expect(readServerConfig({ TIKTOK_DIRECT_POST_ENABLED: 'true' }).tikTokDirectPostEnabled).toBe(true);
    expect(readServerConfig({ TIKTOK_DIRECT_POST_ENABLED: 'false' }).tikTokDirectPostEnabled).toBe(false);
    expect(readServerConfig({}).postProxyTikTokPrivateOnly).toBe(false);
    expect(readServerConfig({ POSTPROXY_TIKTOK_PRIVATE_ONLY: 'true' }).postProxyTikTokPrivateOnly).toBe(true);
    expect(() => readServerConfig({ POSTPROXY_TIKTOK_PRIVATE_ONLY: 'yes' }))
      .toThrow('POSTPROXY_TIKTOK_PRIVATE_ONLY must be true or false');
    expect(() => readServerConfig({ TIKTOK_DIRECT_POST_ENABLED: 'yes' }))
      .toThrow('TIKTOK_DIRECT_POST_ENABLED must be true or false');
  });
  it('leaves the Instagram sign-in route to PostProxy unless one is set', () => {
    expect(readServerConfig({}).postProxyInstagramOnboarding).toBeUndefined();
    expect(readServerConfig({ POSTPROXY_INSTAGRAM_ONBOARDING: 'facebook' }).postProxyInstagramOnboarding).toBe('facebook');
    expect(readServerConfig({ POSTPROXY_INSTAGRAM_ONBOARDING: 'instagram' }).postProxyInstagramOnboarding).toBe('instagram');
    expect(() => readServerConfig({ POSTPROXY_INSTAGRAM_ONBOARDING: 'Facebook' }))
      .toThrow('POSTPROXY_INSTAGRAM_ONBOARDING must be instagram or facebook');
  });
  it('ignores the removed AI video editing settings instead of rejecting them', () => {
    const config = readServerConfig({
      AI_EDITING_ENABLED: 'yes',
      EDIT_PLAN_PROVIDER: 'groq',
      GEMINI_EDIT_PLAN_MODEL: 'gemini-2.5-flash'
    });
    expect(config).not.toHaveProperty('aiEditingEnabled');
    expect(config).not.toHaveProperty('editPlanProvider');
    expect(config).not.toHaveProperty('geminiEditPlanModel');
  });
  it('isolates paid subscriptions in production by default and requires an explicit sandbox setting', () => {
    expect(readServerConfig({}).revenueCatSubscriptionEnvironment).toBe('PRODUCTION');
    expect(readServerConfig({ REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX' }).revenueCatSubscriptionEnvironment).toBe('SANDBOX');
    expect(() => readServerConfig({ REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'both' }))
      .toThrow('REVENUECAT_SUBSCRIPTION_ENVIRONMENT must be SANDBOX or PRODUCTION');
  });
  it.each(['REVENUECAT_STARTER_PRODUCT_ID', 'REVENUECAT_PRO_PRODUCT_ID',
    'STORE_STARTER_MONTHLY_PRODUCT_ID', 'STORE_PRO_MONTHLY_PRODUCT_ID'])('rejects add-on SKU collision with %s even while disabled', key => {
    expect(() => readServerConfig({ [key]: 'postdee_post100_caption50' })).toThrow('REVENUECAT_ADDON_PRODUCT_ID must differ from subscription product identifiers');
  });
  it('keeps add-on sales off and isolates the configured store environment', () => {
    expect(readServerConfig({})).toMatchObject({ billingAddonsEnabled: false, revenueCatAddonEnvironment: 'PRODUCTION', revenueCatAddonProductId: 'postdee_post100_caption50' });
    expect(readServerConfig({ BILLING_ADDONS_ENABLED: 'true', REVENUECAT_ADDON_ENVIRONMENT: 'SANDBOX' })).toMatchObject({ billingAddonsEnabled: true, revenueCatAddonEnvironment: 'SANDBOX' });
    expect(() => readServerConfig({ REVENUECAT_ADDON_ENVIRONMENT: 'both' })).toThrow('REVENUECAT_ADDON_ENVIRONMENT must be SANDBOX or PRODUCTION');
  });
  it('requires a database for enabled trial access and keeps it opt-in', () => {
    expect(readServerConfig({}).trialAccessEnabled).toBe(false);
    expect(() => readServerConfig({ TRIAL_ACCESS_ENABLED: 'true' })).toThrow('DATABASE_URL is required');
  });
  it('keeps the per-address ceiling at or above the per-client limit', () => {
    expect(readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '5000' }).rateLimitAddressMaxRequests).toBe(5000);
    expect(readServerConfig({ RATE_LIMIT_ADDRESS_MAX_REQUESTS: '1200' }).rateLimitAddressMaxRequests).toBe(1200);
    expect(() => readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '500', RATE_LIMIT_ADDRESS_MAX_REQUESTS: '400' }))
      .toThrow('RATE_LIMIT_ADDRESS_MAX_REQUESTS must be at least RATE_LIMIT_MAX_REQUESTS');
  });

  it('uses safe local defaults for scaffold development', () => {
    const config = readServerConfig({});

    expect(config).toEqual({
      adminConsole: undefined,
      trialAccessEnabled: false,
      port: 4000,
      nodeEnv: 'development',
      databaseUrl: undefined,
      redisUrl: 'redis://localhost:6379',
      awsRegion: 'ap-southeast-1',
      awsS3Bucket: undefined,
      awsS3UploadExpiresSeconds: 900,
      cloudflareR2Bucket: undefined,
      cloudflareR2AccountId: undefined,
      cloudflareR2AccessKeyId: undefined,
      cloudflareR2SecretAccessKey: undefined,
      cloudflareR2Endpoint: undefined,
      cloudflareR2UploadExpiresSeconds: 300,
      uploadMaxSizeBytes: 524_288_000,
      uploadProtocolMode: 'legacy',
      multipartUploadPartSizeBytes: 16_777_216,
      multipartUploadSessionExpiresSeconds: 3600,
      rateLimitWindowMs: 60_000,
      rateLimitMaxRequests: 300,
      rateLimitAddressMaxRequests: 3000,
      openAiApiKey: undefined,
      elevenLabsApiKey: undefined,
      geminiApiKey: undefined,
      billingProvider: 'mock',
      billingBusinessEnabled: false,
      revenueCatWebhookAuthToken: undefined,
      revenueCatRestApiV1Key: undefined,
      revenueCatSubscriptionEnvironment: 'PRODUCTION',
      billingAddonsEnabled: false,
      billingAddonTiersEnabled: false,
      revenueCatAddonProductId: 'postdee_post100_caption50',
      revenueCatAddonEnvironment: 'PRODUCTION',
      revenueCatStarterEntitlementId: 'starter',
      revenueCatProEntitlementId: 'pro',
      revenueCatBusinessEntitlementId: 'business',
      revenueCatStarterProductId: 'postdee_starter_monthly',
      revenueCatProProductId: 'postdee_pro_monthly',
      revenueCatBusinessProductId: 'postdee_business_monthly',
      revenueCatStarterYearlyProductId: 'postdee_starter_yearly',
      revenueCatProYearlyProductId: 'postdee_pro_yearly',
      revenueCatBusinessYearlyProductId: 'postdee_business_yearly',
      storeStarterMonthlyProductId: 'postdee_starter_monthly',
      storeProMonthlyProductId: 'postdee_pro_monthly',
      storeBusinessMonthlyProductId: 'postdee_business_monthly',
      googlePlayPackageName: undefined,
      googlePlayServiceAccountKeyJson: undefined,
      googlePlayAccessToken: undefined,
      googlePlayNotificationAuthToken: undefined,
      appleAppBundleId: undefined,
      appleAppStoreIssuerId: undefined,
      appleAppStoreKeyId: undefined,
      appleAppStorePrivateKey: undefined,
      appleAppStoreRootCertificatesBase64: undefined,
      appleAppAppleId: undefined,
      appleAppStoreEnvironment: 'sandbox',
      firebaseProjectId: undefined,
      pushSender: 'mock',
      firebaseServiceAccountJson: undefined,
      firebaseAuthDeleteEnabled: false,
      appCheckMode: 'off',
      appCheckAllowedAppIds: [],
      templateStore: 'memory',
      templateStoreUserId: 'local-dev-user',
      postStore: 'memory',
      subscriptionStore: 'memory',
      analyticsStore: 'memory',
      captionUsageStore: 'memory',
      publishQueue: 'memory',
      videoStorage: 'mock',
      captionProvider: 'mock',
      openAiCaptionModel: 'gpt-4o-mini',
      supportBotProvider: 'off',
      openAiSupportBotModel: 'gpt-4o-mini',
      geminiSupportBotModel: 'gemini-3.5-flash-lite',
      geminiSupportBotFallbackModel: 'gemini-3.1-flash-lite',
      geminiCaptionModel: 'gemini-2.5-flash-lite',
      geminiCaptionSmartModel: 'gemini-3.5-flash-lite',
      geminiCaptionFallbackModel: 'gemini-3.1-flash-lite',
      geminiCaptionHedgeDelayMs: 8_000,
      geminiCaptionSmartHedgeDelayMs: 16_000,
      captionGenerationTimeoutMs: 55_000,
      captionSmartGenerationTimeoutMs: 85_000,
      publishMaxConcurrent: 4,
      aiCaptionMaxConcurrent: undefined,
      aiCaptionMediaInput: 'inline',
      aiCaptionSmartEnabled: false,
      tikTokDirectPostEnabled: false,
      postProxyTikTokPrivateOnly: false,
      authProvider: 'mock',
      socialPublisher: 'mock',
      socialMultiAccountEnabled: false,
      socialExtraSetsEnabled: false,
      revenueCatExtraSetsEntitlementId: 'extra_account_sets',
      socialPublishRequireEmptyBacklog: false,
      postPeerApiKey: undefined,
      postPeerApiBaseUrl: 'https://api.postpeer.dev',
      postPeerLegacyRecoveryFingerprint: undefined,
      postPeerLegacyRecoveryProfileId: undefined,
      postPeerTiktokAccountId: undefined,
      postPeerYoutubeAccountId: undefined,
      postPeerInstagramAccountId: undefined,
      postPeerFacebookAccountId: undefined,
      postProxyApiKey: undefined,
      postProxyApiBaseUrl: 'https://api.postproxy.dev',
      postProxyWebhookSecret: undefined,
      socialGroupCleanup: 'off',
      postStatsSync: 'off',
      reminderChannels: 'off',
      tikTokPublisher: 'postproxy',
      tikTokAppAudited: false,
      tikTokClientKey: undefined,
      tikTokClientSecret: undefined,
      tikTokTokenKey: undefined,
      tikTokRedirectUri: undefined,
      transcriptionProvider: 'mock',
      whisperModel: 'whisper-1',
      elevenLabsTranscriptionModel: 'scribe_v2',
      elevenLabsTranscriptionKeyterms: [],
      aiEditUsageStore: 'memory',
      mockUserId: 'local-dev-user'
    });
  });

  it('reads configured service values from the environment', () => {
    const config = readServerConfig({
      PORT: '4500',
      NODE_ENV: 'development',
      DATABASE_URL: 'postgresql://user:pass@localhost:5432/postdee',
      REDIS_URL: 'redis://redis:6379',
      AWS_REGION: 'ap-southeast-7',
      AWS_S3_BUCKET: 'postdee-temp',
      AWS_S3_UPLOAD_EXPIRES_SECONDS: '1200',
      CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp',
      CLOUDFLARE_R2_ACCOUNT_ID: 'cloudflare-account-id',
      CLOUDFLARE_R2_ACCESS_KEY_ID: 'cloudflare-access-key',
      CLOUDFLARE_R2_SECRET_ACCESS_KEY: 'cloudflare-secret-key',
      CLOUDFLARE_R2_ENDPOINT: 'https://custom-r2-endpoint.local',
      CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS: '1500',
      UPLOAD_MAX_SIZE_BYTES: '123456789',
      UPLOAD_PROTOCOL_MODE: 'dual',
      MULTIPART_UPLOAD_PART_SIZE_BYTES: '8388608',
      MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS: '7200',
      RATE_LIMIT_WINDOW_MS: '30000',
      RATE_LIMIT_MAX_REQUESTS: '50',
      OPENAI_API_KEY: 'openai-key',
      ELEVENLABS_API_KEY: 'elevenlabs-key',
      ELEVENLABS_TRANSCRIPTION_MODEL: 'scribe_v2',
      ELEVENLABS_TRANSCRIPTION_KEYTERMS:
        'PostDee, ปักตะกร้า,แอฟฟิลิเอต,PostDee',
      GEMINI_API_KEY: 'gemini-key',
      BILLING_PROVIDER: 'store',
      REVENUECAT_REST_API_V1_KEY: 'revenuecat-rest-key',
      STORE_STARTER_MONTHLY_PRODUCT_ID: 'postdee_starter_monthly_test',
      STORE_PRO_MONTHLY_PRODUCT_ID: 'postdee_pro_monthly_test',
      GOOGLE_PLAY_PACKAGE_NAME: 'com.postdee',
      GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON: '{"client_email":"play@example.com"}',
      GOOGLE_PLAY_ACCESS_TOKEN: 'google-play-access-token',
      GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN: 'google-play-notification-token',
      APPLE_APP_BUNDLE_ID: 'com.postdee',
      APPLE_APP_STORE_ISSUER_ID: 'apple-issuer-id',
      APPLE_APP_STORE_KEY_ID: 'apple-key-id',
      APPLE_APP_STORE_PRIVATE_KEY: 'apple-private-key',
      APPLE_APP_STORE_ROOT_CERTIFICATES_BASE64: 'apple-root-cert-base64',
      APPLE_APP_APPLE_ID: '1234567890',
      APPLE_APP_STORE_ENVIRONMENT: 'production',
      FIREBASE_PROJECT_ID: 'postdee-firebase',
      FIREBASE_AUTH_DELETE_ENABLED: 'true',
      TEMPLATE_STORE: 'prisma',
      TEMPLATE_STORE_USER_ID: 'user-1',
      POST_STORE: 'prisma',
      SUBSCRIPTION_STORE: 'prisma',
      ANALYTICS_STORE: 'prisma',
      CAPTION_USAGE_STORE: 'prisma',
      PUBLISH_QUEUE: 'bullmq',
      VIDEO_STORAGE: 's3',
      CAPTION_PROVIDER: 'gemini',
      OPENAI_CAPTION_MODEL: 'gpt-4o-mini',
      GEMINI_CAPTION_MODEL: 'gemini-2.5-flash-lite',
      AUTH_PROVIDER: 'firebase',
      SOCIAL_PUBLISHER: 'postpeer',
      POSTPEER_API_KEY: 'postpeer-key',
      POSTPEER_API_BASE_URL: 'https://postpeer.example.com',
      POSTPEER_LEGACY_RECOVERY_FINGERPRINT: 'a'.repeat(64),
      POSTPEER_LEGACY_RECOVERY_PROFILE_ID: 'legacy-profile-explicit',
      POSTPEER_TIKTOK_ACCOUNT_ID: 'postpeer-tiktok',
      POSTPEER_YOUTUBE_ACCOUNT_ID: 'postpeer-youtube',
      POSTPEER_INSTAGRAM_ACCOUNT_ID: 'postpeer-instagram',
      POSTPEER_FACEBOOK_ACCOUNT_ID: 'postpeer-facebook',
      TRANSCRIPTION_PROVIDER: 'elevenlabs',
      MOCK_USER_ID: 'mock-user-1'
    });

    expect(config).toMatchObject({
      port: 4500,
      nodeEnv: 'development',
      databaseUrl: 'postgresql://user:pass@localhost:5432/postdee',
      redisUrl: 'redis://redis:6379',
      awsRegion: 'ap-southeast-7',
      awsS3Bucket: 'postdee-temp',
      awsS3UploadExpiresSeconds: 1200,
      cloudflareR2Bucket: 'postdee-r2-temp',
      cloudflareR2AccountId: 'cloudflare-account-id',
      cloudflareR2AccessKeyId: 'cloudflare-access-key',
      cloudflareR2SecretAccessKey: 'cloudflare-secret-key',
      cloudflareR2Endpoint: 'https://custom-r2-endpoint.local',
      cloudflareR2UploadExpiresSeconds: 1500,
      uploadMaxSizeBytes: 123456789,
      uploadProtocolMode: 'dual',
      multipartUploadPartSizeBytes: 8_388_608,
      multipartUploadSessionExpiresSeconds: 7200,
      rateLimitWindowMs: 30000,
      rateLimitMaxRequests: 50,
      openAiApiKey: 'openai-key',
      elevenLabsApiKey: 'elevenlabs-key',
      geminiApiKey: 'gemini-key',
      billingProvider: 'store',
      revenueCatRestApiV1Key: 'revenuecat-rest-key',
      storeStarterMonthlyProductId: 'postdee_starter_monthly_test',
      storeProMonthlyProductId: 'postdee_pro_monthly_test',
      googlePlayPackageName: 'com.postdee',
      googlePlayServiceAccountKeyJson: '{"client_email":"play@example.com"}',
      googlePlayAccessToken: 'google-play-access-token',
      googlePlayNotificationAuthToken: 'google-play-notification-token',
      appleAppBundleId: 'com.postdee',
      appleAppStoreIssuerId: 'apple-issuer-id',
      appleAppStoreKeyId: 'apple-key-id',
      appleAppStorePrivateKey: 'apple-private-key',
      appleAppStoreRootCertificatesBase64: 'apple-root-cert-base64',
      appleAppAppleId: 1234567890,
      appleAppStoreEnvironment: 'production',
      firebaseProjectId: 'postdee-firebase',
      firebaseAuthDeleteEnabled: true,
      templateStore: 'prisma',
      templateStoreUserId: 'user-1',
      postStore: 'prisma',
      subscriptionStore: 'prisma',
      analyticsStore: 'prisma',
      captionUsageStore: 'prisma',
      publishQueue: 'bullmq',
      videoStorage: 's3',
      captionProvider: 'gemini',
      openAiCaptionModel: 'gpt-4o-mini',
      geminiCaptionModel: 'gemini-2.5-flash-lite',
      authProvider: 'firebase',
      socialPublisher: 'postpeer',
      postPeerApiKey: 'postpeer-key',
      postPeerApiBaseUrl: 'https://postpeer.example.com',
      postPeerLegacyRecoveryFingerprint: 'a'.repeat(64),
      postPeerLegacyRecoveryProfileId: 'legacy-profile-explicit',
      postPeerTiktokAccountId: 'postpeer-tiktok',
      postPeerYoutubeAccountId: 'postpeer-youtube',
      postPeerInstagramAccountId: 'postpeer-instagram',
      postPeerFacebookAccountId: 'postpeer-facebook',
      transcriptionProvider: 'elevenlabs',
      elevenLabsTranscriptionModel: 'scribe_v2',
      elevenLabsTranscriptionKeyterms: [
        'PostDee',
        'ปักตะกร้า',
        'แอฟฟิลิเอต'
      ],
      mockUserId: 'mock-user-1'
    });
  });

  it('rejects Groq as a runtime transcription provider', () => {
    expect(() =>
      readServerConfig({ TRANSCRIPTION_PROVIDER: 'groq' })
    ).toThrow('TRANSCRIPTION_PROVIDER must be mock, openai, elevenlabs, or disabled');
  });

  it('rejects invalid Firebase account deletion flags', () => {
    expect(() =>
      readServerConfig({ FIREBASE_AUTH_DELETE_ENABLED: 'yes' })
    ).toThrow('FIREBASE_AUTH_DELETE_ENABLED must be true or false');
  });

  it('rejects a partial PostPeer legacy recovery configuration', () => {
    expect(() =>
      readServerConfig({
        POSTPEER_API_KEY: 'postpeer-key',
        POSTPEER_LEGACY_RECOVERY_FINGERPRINT: 'a'.repeat(64)
      })
    ).toThrow(
      'POSTPEER_LEGACY_RECOVERY_FINGERPRINT and POSTPEER_LEGACY_RECOVERY_PROFILE_ID must be configured together'
    );
    expect(() =>
      readServerConfig({
        POSTPEER_API_KEY: 'postpeer-key',
        POSTPEER_LEGACY_RECOVERY_PROFILE_ID: 'legacy-profile-explicit'
      })
    ).toThrow(
      'POSTPEER_LEGACY_RECOVERY_FINGERPRINT and POSTPEER_LEGACY_RECOVERY_PROFILE_ID must be configured together'
    );
  });

  it('rejects malformed or unusable PostPeer legacy recovery configuration', () => {
    expect(() =>
      readServerConfig({
        POSTPEER_API_KEY: 'postpeer-key',
        POSTPEER_LEGACY_RECOVERY_FINGERPRINT: 'not-a-sha256-fingerprint',
        POSTPEER_LEGACY_RECOVERY_PROFILE_ID: 'legacy-profile-explicit'
      })
    ).toThrow('POSTPEER_LEGACY_RECOVERY_FINGERPRINT must be 64 hexadecimal characters');
    expect(() =>
      readServerConfig({
        POSTPEER_LEGACY_RECOVERY_FINGERPRINT: 'a'.repeat(64),
        POSTPEER_LEGACY_RECOVERY_PROFILE_ID: 'legacy-profile-explicit'
      })
    ).toThrow('POSTPEER_API_KEY is required for PostPeer legacy recovery');
  });

  it('rejects mock auth and billing shortcuts in production', () => {
    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'mock',
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token'
      })
    ).toThrow('AUTH_PROVIDER=mock is not allowed when NODE_ENV=production');

    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'mock'
      })
    ).toThrow('BILLING_PROVIDER=mock is not allowed when NODE_ENV=production');
  });

  it('rejects unwired store billing in production', () => {
    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'store',
        SOCIAL_PUBLISHER: 'postpeer',
        POSTPEER_API_KEY: 'postpeer-key',
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
      })
    ).toThrow(
      'BILLING_PROVIDER=store is not allowed when NODE_ENV=production: direct App Store / Google Play verification is not wired into the server. Use BILLING_PROVIDER=revenuecat.'
    );
  });

  it('still accepts store billing outside production', () => {
    expect(
      readServerConfig({
        NODE_ENV: 'development',
        BILLING_PROVIDER: 'store'
      }).billingProvider
    ).toBe('store');
  });

  it('rejects mock social publisher and video storage in production', () => {
    const productionBase = {
      NODE_ENV: 'production',
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-prod',
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token'
    };

    expect(() =>
      readServerConfig({
        ...productionBase,
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
        // SOCIAL_PUBLISHER left at its mock default.
      })
    ).toThrow('SOCIAL_PUBLISHER=mock is not allowed when NODE_ENV=production');

    expect(() =>
      readServerConfig({
        ...productionBase,
        SOCIAL_PUBLISHER: 'postpeer',
        POSTPEER_API_KEY: 'postpeer-key'
        // VIDEO_STORAGE left at its mock default.
      })
    ).toThrow('VIDEO_STORAGE=mock is not allowed when NODE_ENV=production');
  });

  describe('Firebase App Check', () => {
    const serviceAccountJson = '{"project_id":"postdee-test"}';
    const androidAppId = '1:123456789012:android:0123456789abcdef';
    const iosAppId = '1:123456789012:ios:fedcba9876543210';

    it('stays off by default and needs nothing', () => {
      expect(readServerConfig({})).toMatchObject({ appCheckMode: 'off', appCheckAllowedAppIds: [] });
      expect(readServerConfig({ APP_CHECK_MODE: 'off' }).appCheckMode).toBe('off');
    });

    it('rejects an unknown mode', () => {
      for (const value of ['on', 'true', 'Enforce', 'strict']) {
        expect(() => readServerConfig({ APP_CHECK_MODE: value }))
          .toThrow('APP_CHECK_MODE must be off, monitor, or enforce');
      }
    });

    it('reads a comma-separated, trimmed and de-duplicated list of Firebase app ids', () => {
      expect(readServerConfig({
        APP_CHECK_ALLOWED_APP_IDS: ` ${androidAppId}, ${iosAppId},,${androidAppId} `
      }).appCheckAllowedAppIds).toEqual([androidAppId, iosAppId]);
    });

    it.each(['com.postdee.postdee_mobile', 'postdee-3c163', '1:123:android', '1:123456789012:windows:abc'])(
      'rejects %s as an allowed app id', (value) => {
        expect(() => readServerConfig({ APP_CHECK_ALLOWED_APP_IDS: `${androidAppId},${value}` }))
          .toThrow('APP_CHECK_ALLOWED_APP_IDS must be comma-separated Firebase app ids');
      });

    it.each(['monitor', 'enforce'])('refuses to boot in %s mode without the Firebase Admin key or app ids', (mode) => {
      expect(() => readServerConfig({ APP_CHECK_MODE: mode, APP_CHECK_ALLOWED_APP_IDS: androidAppId }))
        .toThrow(`FIREBASE_SERVICE_ACCOUNT_JSON is required when APP_CHECK_MODE=${mode}`);
      expect(() => readServerConfig({ APP_CHECK_MODE: mode, FIREBASE_SERVICE_ACCOUNT_JSON: serviceAccountJson }))
        .toThrow(`APP_CHECK_ALLOWED_APP_IDS is required when APP_CHECK_MODE=${mode}`);
      expect(() => readServerConfig({
        APP_CHECK_MODE: mode, FIREBASE_SERVICE_ACCOUNT_JSON: serviceAccountJson, APP_CHECK_ALLOWED_APP_IDS: ' , '
      })).toThrow(`APP_CHECK_ALLOWED_APP_IDS is required when APP_CHECK_MODE=${mode}`);
      expect(readServerConfig({
        APP_CHECK_MODE: mode, FIREBASE_SERVICE_ACCOUNT_JSON: serviceAccountJson, APP_CHECK_ALLOWED_APP_IDS: androidAppId
      })).toMatchObject({ appCheckMode: mode, appCheckAllowedAppIds: [androidAppId] });
    });

    it('does not require App Check in production yet', () => {
      const config = readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
        SOCIAL_PUBLISHER: 'disabled',
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
      });

      expect(config.appCheckMode).toBe('off');
    });
  });

  it('lets production turn transcription off without an ElevenLabs key', () => {
    const config = readServerConfig({
      NODE_ENV: 'production',
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-prod',
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
      SOCIAL_PUBLISHER: 'disabled',
      VIDEO_STORAGE: 'r2',
      CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp',
      TRANSCRIPTION_PROVIDER: 'disabled'
    });

    expect(config.transcriptionProvider).toBe('disabled');
    expect(config.elevenLabsApiKey).toBeUndefined();
  });

  it('keeps the support bot off by default and validates its provider', () => {
    expect(readServerConfig({}).supportBotProvider).toBe('off');
    expect(readServerConfig({ SUPPORT_BOT_PROVIDER: 'mock' })).toMatchObject({
      supportBotProvider: 'mock',
      openAiSupportBotModel: 'gpt-4o-mini'
    });
    expect(() => readServerConfig({ SUPPORT_BOT_PROVIDER: 'gpt' })).toThrow(
      'SUPPORT_BOT_PROVIDER must be off, mock, openai, or gemini'
    );
    expect(() => readServerConfig({ SUPPORT_BOT_PROVIDER: 'gemini' })).toThrow(
      'GEMINI_API_KEY is required when SUPPORT_BOT_PROVIDER=gemini'
    );
    expect(readServerConfig({ SUPPORT_BOT_PROVIDER: 'gemini', GEMINI_API_KEY: 'gemini-test' })).toMatchObject({
      supportBotProvider: 'gemini',
      geminiSupportBotModel: 'gemini-3.5-flash-lite',
      geminiSupportBotFallbackModel: 'gemini-3.1-flash-lite'
    });
    expect(readServerConfig({
      SUPPORT_BOT_PROVIDER: 'gemini', GEMINI_API_KEY: 'gemini-test',
      GEMINI_SUPPORT_BOT_MODEL: 'gemini-3.6-flash', GEMINI_SUPPORT_BOT_FALLBACK_MODEL: 'none'
    })).toMatchObject({ geminiSupportBotModel: 'gemini-3.6-flash', geminiSupportBotFallbackModel: undefined });
    // A backup that is the main model would only repeat the same failure.
    expect(readServerConfig({
      SUPPORT_BOT_PROVIDER: 'gemini', GEMINI_API_KEY: 'gemini-test', GEMINI_SUPPORT_BOT_MODEL: 'gemini-3.1-flash-lite'
    }).geminiSupportBotFallbackModel).toBeUndefined();
    expect(() => readServerConfig({ SUPPORT_BOT_PROVIDER: 'openai' })).toThrow(
      'OPENAI_API_KEY is required when SUPPORT_BOT_PROVIDER=openai'
    );
    expect(
      readServerConfig({ SUPPORT_BOT_PROVIDER: 'openai', OPENAI_API_KEY: 'sk-test', OPENAI_SUPPORT_BOT_MODEL: 'gpt-4.1-mini' })
    ).toMatchObject({ supportBotProvider: 'openai', openAiSupportBotModel: 'gpt-4.1-mini' });
    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
        SOCIAL_PUBLISHER: 'postpeer',
        POSTPEER_API_KEY: 'postpeer-key',
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp',
        SUPPORT_BOT_PROVIDER: 'mock'
      })
    ).toThrow('SUPPORT_BOT_PROVIDER=mock is not allowed when NODE_ENV=production');
  });

  it('allows an explicitly disabled social publisher to fail closed in staging', () => {
    const config = readServerConfig({
      NODE_ENV: 'production',
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-staging',
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
      SOCIAL_PUBLISHER: 'disabled',
      VIDEO_STORAGE: 'r2',
      CLOUDFLARE_R2_BUCKET: 'postdee-r2-staging'
    });

    expect(config.socialPublisher).toBe('disabled');
  });

  it('allows RevenueCat billing in production', () => {
    const config = readServerConfig({
      NODE_ENV: 'production',
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-prod',
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
      REVENUECAT_STARTER_ENTITLEMENT_ID: 'starter',
      REVENUECAT_PRO_ENTITLEMENT_ID: 'pro',
      REVENUECAT_STARTER_PRODUCT_ID: 'postdee_starter_monthly',
      REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly',
      SOCIAL_PUBLISHER: 'postpeer',
      POSTPEER_API_KEY: 'postpeer-key',
      VIDEO_STORAGE: 'r2',
      CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
    });

    expect(config).toMatchObject({
      nodeEnv: 'production',
      authProvider: 'firebase',
      billingProvider: 'revenuecat',
      revenueCatWebhookAuthToken: 'revenuecat-webhook-token',
      revenueCatStarterEntitlementId: 'starter',
      revenueCatProEntitlementId: 'pro',
      revenueCatStarterProductId: 'postdee_starter_monthly',
      revenueCatProProductId: 'postdee_pro_monthly'
    });
  });

  it('rejects shared PostPeer account ids in production', () => {
    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
        SOCIAL_PUBLISHER: 'postpeer',
        POSTPEER_API_KEY: 'postpeer-key',
        POSTPEER_TIKTOK_ACCOUNT_ID: 'shared-postpeer-tiktok',
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
      })
    ).toThrow('POSTPEER_*_ACCOUNT_ID cannot be used in production; use user-owned social connections instead');
  });

  it('requires a RevenueCat webhook token in production RevenueCat billing mode', () => {
    expect(() =>
      readServerConfig({
        NODE_ENV: 'production',
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-prod',
        BILLING_PROVIDER: 'revenuecat'
      })
    ).toThrow(
      'REVENUECAT_WEBHOOK_AUTH_TOKEN is required when BILLING_PROVIDER=revenuecat in production'
    );
  });

  it('does not expose legacy clip review config values', () => {
    const config = readServerConfig({
      CLIP_REVIEW_PROVIDER: 'gemini',
      GEMINI_CLIP_REVIEW_MODEL: 'gemini-2.5-flash-lite-preview'
    });

    expect(config).not.toHaveProperty('clipReviewProvider');
    expect(config).not.toHaveProperty('geminiClipReviewModel');
  });

  it('rejects invalid PORT values', () => {
    expect(() => readServerConfig({ PORT: 'not-a-number' })).toThrow(
      'PORT must be a number between 1 and 65535'
    );
  });

  it('rejects invalid TEMPLATE_STORE values', () => {
    expect(() => readServerConfig({ TEMPLATE_STORE: 'database' })).toThrow(
      'TEMPLATE_STORE must be memory or prisma'
    );
  });

  it('rejects invalid POST_STORE values', () => {
    expect(() => readServerConfig({ POST_STORE: 'database' })).toThrow(
      'POST_STORE must be memory or prisma'
    );
  });

  it('rejects invalid SUBSCRIPTION_STORE values', () => {
    expect(() => readServerConfig({ SUBSCRIPTION_STORE: 'database' })).toThrow(
      'SUBSCRIPTION_STORE must be memory or prisma'
    );
  });

  it('rejects invalid BILLING_PROVIDER values', () => {
    expect(() => readServerConfig({ BILLING_PROVIDER: 'paypal' })).toThrow(
      'BILLING_PROVIDER must be mock, store, or revenuecat'
    );
  });

  it('rejects invalid APPLE_APP_STORE_ENVIRONMENT values', () => {
    expect(() => readServerConfig({ APPLE_APP_STORE_ENVIRONMENT: 'testflight' })).toThrow(
      'APPLE_APP_STORE_ENVIRONMENT must be sandbox or production'
    );
  });

  it('rejects invalid APPLE_APP_APPLE_ID values', () => {
    expect(() => readServerConfig({ APPLE_APP_APPLE_ID: '0' })).toThrow(
      'APPLE_APP_APPLE_ID must be a positive number'
    );
  });

  it('rejects invalid ANALYTICS_STORE values', () => {
    expect(() => readServerConfig({ ANALYTICS_STORE: 'external' })).toThrow(
      'ANALYTICS_STORE must be memory or prisma'
    );
  });

  it('rejects invalid CAPTION_USAGE_STORE values', () => {
    expect(() => readServerConfig({ CAPTION_USAGE_STORE: 'external' })).toThrow(
      'CAPTION_USAGE_STORE must be memory or prisma'
    );
  });

  it('rejects invalid PUBLISH_QUEUE values', () => {
    expect(() => readServerConfig({ PUBLISH_QUEUE: 'redis' })).toThrow(
      'PUBLISH_QUEUE must be memory or bullmq'
    );
  });

  it('requires the Prisma post store when BullMQ publish queue is enabled', () => {
    expect(() =>
      readServerConfig({
        PUBLISH_QUEUE: 'bullmq',
        POST_STORE: 'memory'
      })
    ).toThrow('PUBLISH_QUEUE=bullmq requires POST_STORE=prisma');
  });

  it('keeps the real-publisher empty-backlog activation guard opt-in', () => {
    expect(readServerConfig().socialPublishRequireEmptyBacklog).toBe(false);
    expect(
      readServerConfig({
        SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG: 'true'
      }).socialPublishRequireEmptyBacklog
    ).toBe(true);
  });

  it('rejects an invalid real-publisher empty-backlog activation guard value', () => {
    expect(() =>
      readServerConfig({
        SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG: 'sometimes'
      })
    ).toThrow('SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG must be true or false');
  });

  it('does not allow the in-process activation guard to imply BullMQ worker safety', () => {
    expect(() =>
      readServerConfig({
        SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG: 'true',
        PUBLISH_QUEUE: 'bullmq',
        POST_STORE: 'prisma',
        DATABASE_URL: 'configured-for-test'
      })
    ).toThrow('SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG requires PUBLISH_QUEUE=memory');
  });

  it('requires DATABASE_URL when a Prisma-backed store is enabled', () => {
    expect(() =>
      readServerConfig({
        POST_STORE: 'prisma'
      })
    ).toThrow('DATABASE_URL is required when any Prisma-backed store is enabled');
  });

  it('requires DATABASE_URL when managed multipart uploads are enabled', () => {
    expect(() => readServerConfig({ UPLOAD_PROTOCOL_MODE: 'dual' })).toThrow(
      'DATABASE_URL is required when any Prisma-backed store is enabled'
    );
    expect(() => readServerConfig({ UPLOAD_PROTOCOL_MODE: 'multipart' })).toThrow(
      'DATABASE_URL is required when any Prisma-backed store is enabled'
    );
  });

  it('requires Prisma posts when Prisma analytics are enabled', () => {
    expect(() =>
      readServerConfig({
        DATABASE_URL: 'postgresql://user:pass@localhost:5432/postdee',
        ANALYTICS_STORE: 'prisma',
        POST_STORE: 'memory'
      })
    ).toThrow('ANALYTICS_STORE=prisma requires POST_STORE=prisma');
  });

  it('rejects invalid VIDEO_STORAGE values', () => {
    expect(() => readServerConfig({ VIDEO_STORAGE: 'filesystem' })).toThrow(
      'VIDEO_STORAGE must be mock, s3, or r2'
    );
  });

  it('rejects invalid AWS_S3_UPLOAD_EXPIRES_SECONDS values', () => {
    expect(() => readServerConfig({ AWS_S3_UPLOAD_EXPIRES_SECONDS: '0' })).toThrow(
      'AWS_S3_UPLOAD_EXPIRES_SECONDS must be a positive number'
    );
  });

  it('rejects invalid UPLOAD_MAX_SIZE_BYTES values', () => {
    expect(() => readServerConfig({ UPLOAD_MAX_SIZE_BYTES: '0' })).toThrow(
      'UPLOAD_MAX_SIZE_BYTES must be a positive number'
    );
  });

  it('rejects invalid managed upload settings', () => {
    expect(() => readServerConfig({ UPLOAD_PROTOCOL_MODE: 'automatic' })).toThrow(
      'UPLOAD_PROTOCOL_MODE must be legacy, dual, or multipart'
    );
    expect(() =>
      readServerConfig({ MULTIPART_UPLOAD_PART_SIZE_BYTES: '1048576' })
    ).toThrow('MULTIPART_UPLOAD_PART_SIZE_BYTES must be at least 5242880');
    expect(() =>
      readServerConfig({ MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS: '0' })
    ).toThrow('MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS must be a positive number');
  });

  it('rejects invalid RATE_LIMIT_WINDOW_MS values', () => {
    expect(() => readServerConfig({ RATE_LIMIT_WINDOW_MS: '0' })).toThrow(
      'RATE_LIMIT_WINDOW_MS must be a positive number'
    );
  });

  it('rejects invalid RATE_LIMIT_MAX_REQUESTS values', () => {
    expect(() => readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '-5' })).toThrow(
      'RATE_LIMIT_MAX_REQUESTS must be a positive number'
    );
  });

  it('rejects invalid CAPTION_PROVIDER values', () => {
    expect(() => readServerConfig({ CAPTION_PROVIDER: 'local' })).toThrow(
      'CAPTION_PROVIDER must be mock, openai, or gemini'
    );
  });

  it('rejects invalid TRANSCRIPTION_PROVIDER values', () => {
    expect(() => readServerConfig({ TRANSCRIPTION_PROVIDER: 'local' })).toThrow(
      'TRANSCRIPTION_PROVIDER must be mock, openai, elevenlabs, or disabled'
    );
  });

  it('rejects unsafe or oversized ElevenLabs transcription keyterms', () => {
    expect(() =>
      readServerConfig({
        ELEVENLABS_TRANSCRIPTION_KEYTERMS: 'PostDee,สินค้า[ใหม่]'
      })
    ).toThrow(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS contains unsupported characters'
    );

    expect(() =>
      readServerConfig({
        ELEVENLABS_TRANSCRIPTION_KEYTERMS: Array.from(
          { length: 101 },
          (_, index) => `term-${index}`
        ).join(',')
      })
    ).toThrow(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS supports at most 100 entries'
    );
  });

  it('rejects invalid AUTH_PROVIDER values', () => {
    expect(() => readServerConfig({ AUTH_PROVIDER: 'password' })).toThrow(
      'AUTH_PROVIDER must be mock or firebase'
    );
  });

  it('leaves the public store link host off unless PUBLIC_STORE_LINK_BASE_URL is set', () => {
    expect(readServerConfig({}).publicStoreLinkBaseUrl).toBeUndefined();
    expect(readServerConfig({ PUBLIC_STORE_LINK_BASE_URL: '  ' }).publicStoreLinkBaseUrl).toBeUndefined();
  });

  it.each([
    ['https://postdee.link', 'https://postdee.link'],
    ['https://postdee.link/', 'https://postdee.link'],
    [' HTTPS://PostDee.Link ', 'https://postdee.link'],
    ['https://shop.example.co.th', 'https://shop.example.co.th'],
    ['https://xn--12c1fe0br.xn--o3cw4h', 'https://xn--12c1fe0br.xn--o3cw4h']
  ])('normalizes the public store link origin %s', (value, origin) => {
    expect(readServerConfig({ PUBLIC_STORE_LINK_BASE_URL: value }).publicStoreLinkBaseUrl).toBe(origin);
  });

  it.each([
    'postdee.link',
    'http://postdee.link',
    'ftp://postdee.link',
    'https://postdee.link/p',
    'https://postdee.link/p/',
    'https://postdee.link?ref=bio',
    'https://postdee.link/#top',
    'https://owner:secret@postdee.link',
    'https://postdee.link:8443',
    'https://postdee.link:443',
    'https://127.0.0.1',
    'https://[::1]',
    'https://localhost',
    'https://*.postdee.link',
    'https://postdee..link',
    'https://-postdee.link'
  ])('rejects the unsafe public store link base %s at boot', (value) => {
    expect(() => readServerConfig({ PUBLIC_STORE_LINK_BASE_URL: value })).toThrow(
      'PUBLIC_STORE_LINK_BASE_URL must be an https origin with a domain name, such as https://postdee.link'
    );
  });
  describe('PostProxy settings', () => {
    const productionBase = {
      NODE_ENV: 'production',
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-prod',
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'revenuecat-webhook-token',
      SOCIAL_PUBLISHER: 'disabled',
      VIDEO_STORAGE: 'r2',
      CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
    };

    it('stays inert by default', () => {
      expect(readServerConfig({})).toMatchObject({
        postProxyApiKey: undefined,
        postProxyApiBaseUrl: 'https://api.postproxy.dev',
        postProxyWebhookSecret: undefined
      });
      expect(readServerConfig({
        POSTPROXY_API_KEY: '  ',
        POSTPROXY_API_BASE_URL: ' ',
        POSTPROXY_WEBHOOK_SECRET: ''
      })).toMatchObject({
        postProxyApiKey: undefined,
        postProxyApiBaseUrl: 'https://api.postproxy.dev',
        postProxyWebhookSecret: undefined
      });
    });

    it('reads SOCIAL_GROUP_CLEANUP as off by default and refuses unknown modes', () => {
      expect(readServerConfig({}).socialGroupCleanup).toBe('off');
      expect(readServerConfig({ SOCIAL_GROUP_CLEANUP: ' ' }).socialGroupCleanup).toBe('off');
      expect(readServerConfig({ SOCIAL_GROUP_CLEANUP: ' dry_run ' }).socialGroupCleanup).toBe('dry_run');
      expect(readServerConfig({ SOCIAL_GROUP_CLEANUP: 'on' }).socialGroupCleanup).toBe('on');
      expect(() => readServerConfig({ SOCIAL_GROUP_CLEANUP: 'true' }))
        .toThrow('SOCIAL_GROUP_CLEANUP must be off, dry_run, or on');
    });

    it('reads REMINDER_CHANNELS as off by default, refuses unknown values and needs the memory queue when on', () => {
      expect(readServerConfig({}).reminderChannels).toBe('off');
      expect(readServerConfig({ REMINDER_CHANNELS: ' ' }).reminderChannels).toBe('off');
      expect(readServerConfig({ REMINDER_CHANNELS: ' off ' }).reminderChannels).toBe('off');
      expect(readServerConfig({ REMINDER_CHANNELS: ' on ' }).reminderChannels).toBe('on');
      expect(() => readServerConfig({ REMINDER_CHANNELS: 'true' })).toThrow('REMINDER_CHANNELS must be off or on');
      expect(() => readServerConfig({
        REMINDER_CHANNELS: 'on', PUBLISH_QUEUE: 'bullmq', POST_STORE: 'prisma',
        DATABASE_URL: 'postgresql://postdee:postdee@localhost:5432/postdee'
      }))
        .toThrow('REMINDER_CHANNELS=on requires PUBLISH_QUEUE=memory');
    });

    it('reads POST_STATS_SYNC as off by default, refuses unknown values and needs PostProxy when on', () => {
      expect(readServerConfig({}).postStatsSync).toBe('off');
      expect(readServerConfig({ POST_STATS_SYNC: ' ' }).postStatsSync).toBe('off');
      expect(readServerConfig({ POST_STATS_SYNC: ' off ' }).postStatsSync).toBe('off');
      expect(() => readServerConfig({ POST_STATS_SYNC: 'true' })).toThrow('POST_STATS_SYNC must be off or on');
      expect(() => readServerConfig({ POST_STATS_SYNC: 'on' }))
        .toThrow('POST_STATS_SYNC=on requires SOCIAL_PUBLISHER=postproxy');
      expect(() => readServerConfig({ POST_STATS_SYNC: 'on', SOCIAL_PUBLISHER: 'postpeer' }))
        .toThrow('POST_STATS_SYNC=on requires SOCIAL_PUBLISHER=postproxy');
      expect(readServerConfig({
        POST_STATS_SYNC: ' on ', SOCIAL_PUBLISHER: 'postproxy', POSTPROXY_API_KEY: 'postproxy-key',
        PUBLIC_API_BASE_URL: 'https://api.postdee.test'
      }).postStatsSync).toBe('on');
    });

    it('reads explicit values, trimmed, without changing the social publisher', () => {
      const config = readServerConfig({
        POSTPROXY_API_KEY: ' postproxy-key ',
        POSTPROXY_API_BASE_URL: ' https://sandbox.postproxy.example/ ',
        POSTPROXY_WEBHOOK_SECRET: ' whsec-value '
      });
      expect(config).toMatchObject({
        postProxyApiKey: 'postproxy-key',
        postProxyApiBaseUrl: 'https://sandbox.postproxy.example',
        postProxyWebhookSecret: 'whsec-value',
        socialPublisher: 'mock'
      });
      expect(() => readServerConfig({ SOCIAL_PUBLISHER: 'postproxy-v2' }))
        .toThrow('SOCIAL_PUBLISHER must be mock, disabled, postpeer, or postproxy');
    });

    it('accepts SOCIAL_PUBLISHER=postproxy outside production with a key and the public API origin', () => {
      expect(readServerConfig({
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        PUBLIC_API_BASE_URL: ' https://postdee-api-staging.onrender.com/ '
      })).toMatchObject({
        socialPublisher: 'postproxy',
        postProxyApiKey: 'postproxy-key',
        publicApiBaseUrl: 'https://postdee-api-staging.onrender.com'
      });
      expect(readServerConfig({
        SOCIAL_PUBLISHER: 'postproxy', POSTPROXY_API_KEY: 'postproxy-key', PUBLIC_API_BASE_URL: 'http://localhost:4000'
      }).publicApiBaseUrl).toBe('http://localhost:4000');
      expect(readServerConfig({}).publicApiBaseUrl).toBeUndefined();
    });

    it('requires the PostProxy key and the public API origin in postproxy mode', () => {
      expect(() => readServerConfig({ SOCIAL_PUBLISHER: 'postproxy', PUBLIC_API_BASE_URL: 'https://api.postdee.test' }))
        .toThrow('POSTPROXY_API_KEY is required when SOCIAL_PUBLISHER=postproxy');
      expect(() => readServerConfig({ SOCIAL_PUBLISHER: 'postproxy', POSTPROXY_API_KEY: 'postproxy-key' }))
        .toThrow('PUBLIC_API_BASE_URL is required when SOCIAL_PUBLISHER=postproxy');
    });

    it('refuses shared PostPeer accounts in postproxy mode', () => {
      expect(() => readServerConfig({
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        PUBLIC_API_BASE_URL: 'https://api.postdee.test',
        POSTPEER_YOUTUBE_ACCOUNT_ID: 'shared-youtube'
      })).toThrow('POSTPEER_*_ACCOUNT_ID cannot be used with SOCIAL_PUBLISHER=postproxy');
    });

    it('accepts SOCIAL_PUBLISHER=postproxy in production with the key, the webhook secret and the public API origin', () => {
      expect(readServerConfig({
        ...productionBase,
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        POSTPROXY_WEBHOOK_SECRET: 'whsec-value',
        PUBLIC_API_BASE_URL: 'https://postdee-api.onrender.com'
      })).toMatchObject({
        nodeEnv: 'production',
        socialPublisher: 'postproxy',
        postProxyWebhookSecret: 'whsec-value',
        publicApiBaseUrl: 'https://postdee-api.onrender.com'
      });
      expect(() => readServerConfig({ ...productionBase, PUBLIC_API_BASE_URL: 'http://postdee-api.onrender.com' }))
        .toThrow('PUBLIC_API_BASE_URL must be an https origin, such as https://postdee-api.onrender.com');
    });

    it('requires the webhook secret, the key and the public API origin for postproxy in production', () => {
      expect(() => readServerConfig({
        ...productionBase,
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        PUBLIC_API_BASE_URL: 'https://postdee-api.onrender.com'
      })).toThrow('POSTPROXY_WEBHOOK_SECRET is required when SOCIAL_PUBLISHER=postproxy in production');
      expect(() => readServerConfig({
        ...productionBase,
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_WEBHOOK_SECRET: 'whsec-value',
        PUBLIC_API_BASE_URL: 'https://postdee-api.onrender.com'
      })).toThrow('POSTPROXY_API_KEY is required when SOCIAL_PUBLISHER=postproxy');
      expect(() => readServerConfig({
        ...productionBase,
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        POSTPROXY_WEBHOOK_SECRET: 'whsec-value'
      })).toThrow('PUBLIC_API_BASE_URL is required when SOCIAL_PUBLISHER=postproxy');
    });

    it('keeps the webhook secret optional outside production', () => {
      expect(readServerConfig({
        SOCIAL_PUBLISHER: 'postproxy', POSTPROXY_API_KEY: 'postproxy-key', PUBLIC_API_BASE_URL: 'https://api.postdee.test'
      }).postProxyWebhookSecret).toBeUndefined();
    });

    it('requires the in-process publish queue in postproxy mode', () => {
      expect(() => readServerConfig({
        SOCIAL_PUBLISHER: 'postproxy',
        POSTPROXY_API_KEY: 'postproxy-key',
        PUBLIC_API_BASE_URL: 'https://api.postdee.test',
        PUBLISH_QUEUE: 'bullmq',
        POST_STORE: 'prisma',
        DATABASE_URL: 'postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'
      })).toThrow('SOCIAL_PUBLISHER=postproxy requires PUBLISH_QUEUE=memory');
    });

    it.each([
      'postdee-api.onrender.com',
      'https://postdee-api.onrender.com/api',
      'https://postdee-api.onrender.com?x=1',
      'https://user:secret@postdee-api.onrender.com',
      'https:\\postdee-api.onrender.com'
    ])('rejects the unsafe public API origin %s', (value) => {
      expect(() => readServerConfig({ PUBLIC_API_BASE_URL: value }))
        .toThrow('PUBLIC_API_BASE_URL must be an http(s) origin, such as https://postdee-api.onrender.com');
    });

    it('allows a plain http origin only outside production', () => {
      expect(readServerConfig({ POSTPROXY_API_BASE_URL: 'http://localhost:4010' }).postProxyApiBaseUrl)
        .toBe('http://localhost:4010');
      expect(readServerConfig({ ...productionBase, POSTPROXY_API_BASE_URL: 'https://api.postproxy.dev' })
        .postProxyApiBaseUrl).toBe('https://api.postproxy.dev');
      expect(() => readServerConfig({ ...productionBase, POSTPROXY_API_BASE_URL: 'http://api.postproxy.dev' }))
        .toThrow('POSTPROXY_API_BASE_URL must be an https origin, such as https://api.postproxy.dev');
    });

    it.each([
      'api.postproxy.dev',
      'ftp://api.postproxy.dev',
      'https://api.postproxy.dev/api',
      'https://api.postproxy.dev?x=1',
      'https://api.postproxy.dev/#top',
      'https://user:secret@api.postproxy.dev',
      'https://@api.postproxy.dev',
      'https://api.postproxy.dev:443',
      'https:\\api.postproxy.dev'
    ])('rejects the unsafe PostProxy base URL %s', (value) => {
      expect(() => readServerConfig({ POSTPROXY_API_BASE_URL: value }))
        .toThrow('POSTPROXY_API_BASE_URL must be an http(s) origin, such as https://api.postproxy.dev');
    });
  });

  describe('Direct TikTok settings', () => {
    // 32 bytes of 0x07, standard base64 and URL-safe base64.
    const tokenKey = Buffer.alloc(32, 7).toString('base64');
    const urlSafeTokenKey = Buffer.alloc(32, 250).toString('base64url');
    const postProxyBase = {
      SOCIAL_PUBLISHER: 'postproxy',
      POSTPROXY_API_KEY: 'postproxy-key',
      PUBLIC_API_BASE_URL: 'https://postdee-api-staging.onrender.com'
    };
    const directBase = {
      ...postProxyBase,
      TIKTOK_PUBLISHER: 'direct',
      TIKTOK_CLIENT_KEY: ' sandbox-client-key ',
      TIKTOK_CLIENT_SECRET: ' sandbox-client-secret ',
      TIKTOK_TOKEN_KEY: tokenKey,
      TIKTOK_REDIRECT_URI: 'https://postdee.link/social-connections/tiktok/callback'
    };

    it('keeps TikTok on PostProxy unless TIKTOK_PUBLISHER=direct is set', () => {
      expect(readServerConfig({}).tikTokPublisher).toBe('postproxy');
      expect(readServerConfig({ TIKTOK_PUBLISHER: 'postproxy' }).tikTokPublisher).toBe('postproxy');
      expect(() => readServerConfig({ TIKTOK_PUBLISHER: 'tiktok' }))
        .toThrow('TIKTOK_PUBLISHER must be postproxy or direct');
    });

    it('accepts direct TikTok with PostProxy for the other platforms and every TikTok value', () => {
      expect(readServerConfig(directBase)).toMatchObject({
        socialPublisher: 'postproxy',
        tikTokPublisher: 'direct',
        tikTokClientKey: 'sandbox-client-key',
        tikTokClientSecret: 'sandbox-client-secret',
        tikTokTokenKey: tokenKey,
        tikTokRedirectUri: 'https://postdee.link/social-connections/tiktok/callback'
      });
      expect(readServerConfig({ ...directBase, TIKTOK_TOKEN_KEY: urlSafeTokenKey }).tikTokTokenKey).toBe(urlSafeTokenKey);
    });

    it('requires PostProxy mode for direct TikTok', () => {
      const { SOCIAL_PUBLISHER: _ignored, POSTPROXY_API_KEY: _key, ...withoutPostProxy } = directBase;
      expect(() => readServerConfig({ ...withoutPostProxy, SOCIAL_PUBLISHER: 'disabled' }))
        .toThrow('TIKTOK_PUBLISHER=direct requires SOCIAL_PUBLISHER=postproxy');
    });

    it.each(['TIKTOK_CLIENT_KEY', 'TIKTOK_CLIENT_SECRET', 'TIKTOK_TOKEN_KEY', 'TIKTOK_REDIRECT_URI'])(
      'requires %s for direct TikTok', (key) => {
        expect(() => readServerConfig({ ...directBase, [key]: ' ' }))
          .toThrow(`${key} is required when TIKTOK_PUBLISHER=direct`);
      });

    it('rejects a token key that is not 32 bytes of base64, in any mode', () => {
      for (const value of [
        Buffer.alloc(16, 1).toString('base64'),
        Buffer.alloc(33, 1).toString('base64'),
        'not base64 at all!',
        `${tokenKey}AA`
      ]) {
        expect(() => readServerConfig({ TIKTOK_TOKEN_KEY: value }))
          .toThrow('TIKTOK_TOKEN_KEY must be base64 of 32 random bytes');
      }
    });

    it('rejects a redirect URI TikTok would refuse', () => {
      for (const value of [
        'postdee.link/social-connections/tiktok/callback',
        'https://postdee.link/social-connections/tiktok/callback?x=1',
        'https://postdee.link/social-connections/tiktok/callback#top',
        'https://user:pass@postdee.link/tiktok/callback',
        `https://postdee.link/${'a'.repeat(512)}`
      ]) {
        expect(() => readServerConfig({ TIKTOK_REDIRECT_URI: value }))
          .toThrow('TIKTOK_REDIRECT_URI must be an https URL without query or fragment');
      }
      expect(readServerConfig({ TIKTOK_REDIRECT_URI: 'http://localhost:4000/social-connections/tiktok/callback' }).tikTokRedirectUri)
        .toBe('http://localhost:4000/social-connections/tiktok/callback');
      expect(() => readServerConfig({
        NODE_ENV: 'production', TIKTOK_REDIRECT_URI: 'http://postdee.link/tiktok/callback'
      })).toThrow('TIKTOK_REDIRECT_URI must be an https URL without query or fragment');
    });

    it('requires the redirect URI to point at the TikTok callback route, on either host', () => {
      for (const value of [
        'https://postdee.link/tiktok/callback',
        'https://postdee.link/social-connections/tiktok/callback/',
        'https://postdee.link/social-connections/TIKTOK/callback',
        'https://postdee.link/'
      ]) {
        expect(() => readServerConfig({ TIKTOK_REDIRECT_URI: value }))
          .toThrow('TIKTOK_REDIRECT_URI must use the path /social-connections/tiktok/callback');
      }
      expect(readServerConfig({ TIKTOK_REDIRECT_URI: 'https://postdee-api-staging.onrender.com/social-connections/tiktok/callback' })
        .tikTokRedirectUri).toBe('https://postdee-api-staging.onrender.com/social-connections/tiktok/callback');
    });

    it('treats the TikTok app as unaudited unless TIKTOK_APP_AUDITED=true', () => {
      expect(readServerConfig({}).tikTokAppAudited).toBe(false);
      expect(readServerConfig({ TIKTOK_APP_AUDITED: 'true' }).tikTokAppAudited).toBe(true);
      expect(readServerConfig({ TIKTOK_APP_AUDITED: 'false' }).tikTokAppAudited).toBe(false);
      expect(() => readServerConfig({ TIKTOK_APP_AUDITED: 'yes' })).toThrow('TIKTOK_APP_AUDITED must be true or false');
    });
  });
});
