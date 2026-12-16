import { readAdminConsoleConfig, type AdminConsoleConfig } from '../modules/admin/adminConfig.js';
import { readSentryConfig, type SentryMonitoringConfig } from '../monitoring/sentryConfig.js';
import { readSentrySignalsConfig, type SentrySignalsConfig } from '../monitoring/sentrySignals.js';
import { addonTierProducts, legacyAddonProductId } from '../modules/billing/addonProductCatalog.js';
import { readSubscriptionProductBaseId } from '../modules/billing/subscriptionProductCatalog.js';
import { captionSlotsMax } from '../modules/captions/captionCapacity.js';
import {
  defaultExtraAccountSetEntitlementId,
  extraAccountSetProductIds
} from '../modules/billing/extraAccountSetCatalog.js';
type EnvSource = Record<string, string | undefined>;
export type TemplateStoreKind = 'memory' | 'prisma';
export type PostStoreKind = 'memory' | 'prisma';
export type SubscriptionStoreKind = 'memory' | 'prisma';
export type AnalyticsStoreKind = 'memory' | 'prisma';
export type CaptionUsageStoreKind = 'memory' | 'prisma';
export type AiEditUsageStoreKind = 'memory' | 'prisma';
export type PublishQueueKind = 'memory' | 'bullmq';
export type VideoStorageKind = 'mock' | 's3' | 'r2';
export type UploadProtocolMode = 'legacy' | 'dual' | 'multipart';
export type CaptionProviderKind = 'mock' | 'openai' | 'gemini';
export type SupportBotProviderKind = 'off' | 'mock' | 'openai' | 'gemini';
export type AuthProviderKind = 'mock' | 'firebase';
export type BillingProviderKind = 'mock' | 'store' | 'revenuecat';
export type PushSenderKind = 'mock' | 'firebase';
// postproxy: social accounts connect through PostProxy and posts are handed
// to PostProxy, which holds the schedule and publishes at the scheduled time.
export type SocialPublisherKind = 'mock' | 'disabled' | 'postpeer' | 'postproxy';
// SOCIAL_FREE_PLAN_PUBLISHER: with SOCIAL_PUBLISHER=postproxy, `postpeer`
// connects and posts free (BASIC) members through PostPeer while paid plans
// stay on PostProxy (memberPostingProvider.ts). `off` keeps everyone on
// SOCIAL_PUBLISHER.
export type SocialFreePlanPublisherKind = 'off' | 'postpeer';
// Automatic PostProxy group cleanup: off, log what would happen, or act.
export type SocialGroupCleanupMode = 'off' | 'dry_run' | 'on';
export type PostStatsSyncMode = 'off' | 'on';
export type ReminderChannelsMode = 'off' | 'on';
// Who handles TikTok: PostProxy like every other platform (default), or
// PostDee's own TikTok for Developers app (Login Kit + Content Posting API).
export type TikTokPublisherKind = 'postproxy' | 'direct';
// 'disabled' builds no transcription client and needs no key. AI captions
// with CAPTION_PROVIDER=gemini send the clip to Gemini directly and never use it.
export type TranscriptionProviderKind =
  | 'mock'
  | 'openai'
  | 'elevenlabs'
  | 'disabled';
export type AppleAppStoreEnvironmentKind = 'sandbox' | 'production';
// Firebase App Check on signed-in routes: off, verify and record without
// refusing (monitor), or refuse a missing or invalid token (enforce).
export type AppCheckMode = 'off' | 'monitor' | 'enforce';

export type ServerConfig = {
  sentry?: SentryMonitoringConfig;
  // Read access to recent Sentry issues for Dot and the admin console.
  sentrySignals?: SentrySignalsConfig;
  adminConsole?: AdminConsoleConfig;
  // Origin of the short public store links (for example https://postdee.link).
  // Unset keeps every store link on the API host under /p/<slug>.
  publicStoreLinkBaseUrl?: string;
  // Public origin of this API (for example https://postdee-api.onrender.com).
  // PostProxy sends the browser back to <origin>/social-connections/postproxy/return
  // after a connect. Required when SOCIAL_PUBLISHER=postproxy.
  publicApiBaseUrl?: string;
  trialAccessEnabled?: boolean;
  port: number;
  nodeEnv: string;
  databaseUrl?: string;
  /**
   * Prisma connection pool size for this process (DATABASE_CONNECTION_LIMIT,
   * 1-100). Unset keeps Prisma's default, which depends on the CPUs the host
   * reports. A `connection_limit` already in DATABASE_URL wins.
   */
  databaseConnectionLimit?: number;
  redisUrl: string;
  awsRegion: string;
  awsS3Bucket?: string;
  awsS3UploadExpiresSeconds: number;
  cloudflareR2Bucket?: string;
  cloudflareR2AccountId?: string;
  cloudflareR2AccessKeyId?: string;
  cloudflareR2SecretAccessKey?: string;
  cloudflareR2Endpoint?: string;
  cloudflareR2UploadExpiresSeconds: number;
  uploadMaxSizeBytes: number;
  uploadProtocolMode: UploadProtocolMode;
  multipartUploadPartSizeBytes: number;
  multipartUploadSessionExpiresSeconds: number;
  rateLimitWindowMs: number;
  /**
   * Requests per window (RATE_LIMIT_MAX_REQUESTS, default 300): per address for
   * anonymous API requests, and per account for signed-in requests.
   */
  rateLimitMaxRequests: number;
  /**
   * Requests per window from one address for traffic that carries a sign-in
   * token, and separately for public store pages (RATE_LIMIT_ADDRESS_MAX_REQUESTS,
   * default 3000). Many customers on one mobile network share an address, so
   * this ceiling only stops floods; each account still has its own limit.
   */
  rateLimitAddressMaxRequests: number;
  openAiApiKey?: string;
  elevenLabsApiKey?: string;
  geminiApiKey?: string;
  billingProvider: BillingProviderKind;
  billingBusinessEnabled?: boolean;
  revenueCatWebhookAuthToken?: string;
  revenueCatRestApiV1Key?: string;
  revenueCatSubscriptionEnvironment: 'SANDBOX' | 'PRODUCTION';
  billingAddonsEnabled: boolean;
  billingAddonTiersEnabled: boolean;
  revenueCatAddonProductId: string;
  revenueCatAddonEnvironment: 'SANDBOX' | 'PRODUCTION';
  revenueCatStarterEntitlementId: string;
  revenueCatProEntitlementId: string;
  revenueCatBusinessEntitlementId?: string;
  revenueCatStarterProductId: string;
  revenueCatProProductId: string;
  revenueCatBusinessProductId?: string;
  revenueCatStarterYearlyProductId?: string;
  revenueCatProYearlyProductId?: string;
  revenueCatBusinessYearlyProductId?: string;
  storeStarterMonthlyProductId: string;
  storeProMonthlyProductId: string;
  storeBusinessMonthlyProductId?: string;
  googlePlayPackageName?: string;
  googlePlayServiceAccountKeyJson?: string;
  googlePlayAccessToken?: string;
  googlePlayNotificationAuthToken?: string;
  appleAppBundleId?: string;
  appleAppStoreIssuerId?: string;
  appleAppStoreKeyId?: string;
  appleAppStorePrivateKey?: string;
  appleAppStoreRootCertificatesBase64?: string;
  appleAppAppleId?: number;
  appleAppStoreEnvironment: AppleAppStoreEnvironmentKind;
  firebaseProjectId?: string;
  pushSender: PushSenderKind;
  firebaseServiceAccountJson?: string;
  firebaseAuthDeleteEnabled: boolean;
  /**
   * Firebase App Check on signed-in routes (APP_CHECK_MODE, default off).
   * monitor and enforce need FIREBASE_SERVICE_ACCOUNT_JSON and
   * APP_CHECK_ALLOWED_APP_IDS. Missing means off.
   */
  appCheckMode?: AppCheckMode;
  /**
   * Firebase app ids whose App Check tokens are accepted
   * (APP_CHECK_ALLOWED_APP_IDS, comma-separated). A genuine token from any
   * other app counts as invalid.
   */
  appCheckAllowedAppIds?: string[];
  templateStore: TemplateStoreKind;
  templateStoreUserId: string;
  postStore: PostStoreKind;
  subscriptionStore: SubscriptionStoreKind;
  analyticsStore: AnalyticsStoreKind;
  captionUsageStore: CaptionUsageStoreKind;
  publishQueue: PublishQueueKind;
  videoStorage: VideoStorageKind;
  captionProvider: CaptionProviderKind;
  openAiCaptionModel: string;
  supportBotProvider: SupportBotProviderKind;
  openAiSupportBotModel: string;
  /** Dot's model when SUPPORT_BOT_PROVIDER=gemini. */
  geminiSupportBotModel: string;
  /** Dot's backup model on Gemini; "none" disables it. */
  geminiSupportBotFallbackModel?: string;
  geminiCaptionModel: string;
  /** Smart tier primary model (two credits per channel). */
  geminiCaptionSmartModel: string;
  /** Backup for both tiers; "none" disables it. */
  geminiCaptionFallbackModel: string;
  geminiCaptionHedgeDelayMs: number;
  geminiCaptionSmartHedgeDelayMs: number;
  captionGenerationTimeoutMs: number;
  captionSmartGenerationTimeoutMs: number;
  /** Posts the in-process scheduler publishes at once (PUBLISH_MAX_CONCURRENT, 1-32, default 4). */
  publishMaxConcurrent: number;
  /**
   * AI caption requests that may hold clip media at once on one instance
   * (AI_CAPTION_MAX_CONCURRENT, 1-64 since 2026-12-07, was 1-16). Unset (the
   * default since 2026-11-28), the app sizes it from the instance's memory
   * limit: about 80 MB per request, so 3 on a 512 MB instance, 22 on 2 GB and
   * 48 on 4 GB; 3 when the limit cannot be read (captionCapacity.ts).
   * Setting it overrides that.
   */
  aiCaptionMaxConcurrent?: number;
  /**
   * How the clip reaches Gemini (AI_CAPTION_MEDIA_INPUT, default inline):
   * `inline` downloads it and sends its bytes; `url` sends a signed storage
   * link Gemini fetches itself, so the server holds no clip bytes. Still
   * frames stay inline either way.
   */
  aiCaptionMediaInput: 'inline' | 'url';
  aiCaptionSmartEnabled: boolean;
  /** Offers and accepts member-chosen TikTok Direct Post; off until the TikTok audit is approved. */
  tikTokDirectPostEnabled: boolean;
  /**
   * POSTPROXY_TIKTOK_PRIVATE_ONLY (default false). With SOCIAL_PUBLISHER=postproxy
   * and PostDee's own TikTok app saved at PostProxy (BYOK) before TikTok has
   * audited it, TikTok accepts only private posts: Direct Post is offered and
   * sent as Only me (SELF_ONLY) instead of public.
   */
  postProxyTikTokPrivateOnly: boolean;
  /**
   * POSTPROXY_INSTAGRAM_ONBOARDING (unset by default). With
   * SOCIAL_PUBLISHER=postproxy, `facebook` connects Instagram through
   * Facebook sign-in (an Instagram account linked to a Facebook Page the
   * member manages) and `instagram` through Instagram's own sign-in. Unset
   * leaves the choice to PostProxy.
   */
  postProxyInstagramOnboarding?: 'instagram' | 'facebook';
  /**
   * Lets members use more than one account set ("account 1", "account 2",
   * ...). Every plan includes one set; more are bought (extra account sets,
   * 2026-11-24). Off means one account per platform for every plan.
   */
  socialMultiAccountEnabled?: boolean;
  /**
   * Sells extra account sets as a monthly add-on (SOCIAL_EXTRA_SETS_ENABLED,
   * default false). Takes effect only with SOCIAL_MULTI_ACCOUNT_ENABLED=true,
   * BILLING_PROVIDER=revenuecat and REVENUECAT_REST_API_V1_KEY
   * (readExtraAccountSetsEnabled). Missing means off.
   */
  socialExtraSetsEnabled?: boolean;
  /** RevenueCat entitlement of the extra-sets products (default extra_account_sets). */
  revenueCatExtraSetsEntitlementId?: string;
  authProvider: AuthProviderKind;
  socialPublisher: SocialPublisherKind;
  socialPublishRequireEmptyBacklog: boolean;
  postPeerApiKey?: string;
  postPeerApiBaseUrl: string;
  postPeerLegacyRecoveryFingerprint?: string;
  postPeerLegacyRecoveryProfileId?: string;
  postPeerTiktokAccountId?: string;
  postPeerYoutubeAccountId?: string;
  postPeerInstagramAccountId?: string;
  postPeerFacebookAccountId?: string;
  // SOCIAL_FREE_PLAN_PUBLISHER (default off; missing means off). `postpeer`
  // needs SOCIAL_PUBLISHER=postproxy and POSTPEER_API_KEY.
  socialFreePlanPublisher?: SocialFreePlanPublisherKind;
  // POSTPEER_TIKTOK_APP_ID (optional): PostDee's own TikTok app saved at
  // PostPeer (BYOK). PostPeer TikTok connect URLs then carry `appId`, so
  // TikTok's consent page names PostDee. Missing uses PostPeer's own app.
  postPeerTikTokAppId?: string;
  // PostProxy (replacement for PostPeer). SOCIAL_PUBLISHER=postproxy connects
  // accounts and publishes through it; results arrive by signed webhook.
  postProxyApiKey?: string;
  postProxyApiBaseUrl: string;
  postProxyWebhookSecret?: string;
  // SOCIAL_GROUP_CLEANUP (default off): deletes the PostProxy groups of
  // customers who stopped using PostDee (postProxyGroupCleanup.ts). Applies
  // only when SOCIAL_PUBLISHER=postproxy. Missing means off.
  socialGroupCleanup?: SocialGroupCleanupMode;
  // POST_STATS_SYNC (default off): post stats on Home for paid plans
  // (modules/postStats). `on` reads published posts' numbers from PostProxy
  // hourly and opens /post-stats/*; needs SOCIAL_PUBLISHER=postproxy.
  // Missing means off.
  postStatsSync?: PostStatsSyncMode;
  // REMINDER_CHANNELS (default off): reminder channels (Instagram personal
  // accounts, Facebook profiles and groups saved by name only, posted by the
  // member after a push; modules/reminders). `on` lets members save them and
  // create posts to them; reminders already scheduled still go out when it
  // is off. Needs PUBLISH_QUEUE=memory (the in-process scheduler runs the
  // reminders). Missing means off.
  reminderChannels?: ReminderChannelsMode;
  // TIKTOK_PUBLISHER (default postproxy). `direct` connects TikTok through
  // PostDee's own TikTok app while the other platforms stay on PostProxy.
  // Posting to a direct TikTok account is delivered in a later step; until
  // then it is refused before anything is stored.
  tikTokPublisher: TikTokPublisherKind;
  // TIKTOK_APP_AUDITED (default false): TikTok approved PostDee's app. Until
  // then TikTok accepts only private (SELF_ONLY) posts, so only that privacy
  // level is offered for direct TikTok accounts.
  tikTokAppAudited: boolean;
  tikTokClientKey?: string;
  tikTokClientSecret?: string;
  // Base64 of 32 random bytes: the AES-256-GCM key that seals stored TikTok
  // tokens (tikTokTokenBox.ts). Losing it means every member reconnects TikTok.
  tikTokTokenKey?: string;
  // The Login Kit redirect URI registered in the TikTok developer portal.
  tikTokRedirectUri?: string;
  transcriptionProvider: TranscriptionProviderKind;
  whisperModel: string;
  elevenLabsTranscriptionModel: string;
  elevenLabsTranscriptionKeyterms: string[];
  // Historical AI-edit usage rows that account deletion still clears.
  aiEditUsageStore: AiEditUsageStoreKind;
  mockUserId: string;
};

const readOptional = (env: EnvSource, key: string) => {
  const value = env[key]?.trim();
  return value && value.length > 0 ? value : undefined;
};

const readElevenLabsTranscriptionKeyterms = (env: EnvSource) => {
  const rawValue = readOptional(env, 'ELEVENLABS_TRANSCRIPTION_KEYTERMS');
  if (!rawValue) return [];

  const keyterms = rawValue
    .split(/[,\r\n]+/u)
    .map((value) => value.normalize('NFC').trim())
    .filter((value) => value.length > 0)
    .filter(
      (value, index, values) =>
        values.findIndex(
          (candidate) =>
            candidate.toLocaleLowerCase() === value.toLocaleLowerCase()
        ) === index
    );

  if (keyterms.length > 100) {
    throw new Error(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS supports at most 100 entries'
    );
  }
  if (keyterms.some((value) => /[<>{}\[\]\\]/u.test(value))) {
    throw new Error(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS contains unsupported characters'
    );
  }
  if (keyterms.some((value) => Array.from(value).length >= 50)) {
    throw new Error(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS entries must be shorter than 50 characters'
    );
  }
  if (keyterms.some((value) => value.split(/\s+/u).length > 5)) {
    throw new Error(
      'ELEVENLABS_TRANSCRIPTION_KEYTERMS entries must contain at most 5 words'
    );
  }

  return keyterms;
};

// A DNS name with at least two labels whose last label starts with a letter,
// so IP literals, localhost, wildcards and empty labels are refused.
const publicStoreLinkHostnamePattern =
  /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$/;

const readPublicStoreLinkBaseUrl = (env: EnvSource) => {
  const raw = readOptional(env, 'PUBLIC_STORE_LINK_BASE_URL');
  if (!raw) return undefined;
  const candidate = raw.toLowerCase().replace(/\/$/, '');
  let url: URL | undefined;
  try { url = new URL(candidate); } catch { url = undefined; }
  // Only a bare https origin is accepted: no credentials, port, path, query
  // or fragment. Comparing with the parsed origin also refuses an explicit
  // default port and anything the URL parser would silently rewrite.
  if (!url || url.protocol !== 'https:' || url.port !== '' || url.origin !== candidate ||
      !publicStoreLinkHostnamePattern.test(url.hostname)) {
    throw new Error('PUBLIC_STORE_LINK_BASE_URL must be an https origin with a domain name, such as https://postdee.link');
  }
  return url.origin;
};

// A bare origin, like the bounded PostPeer reads require: no credentials,
// path, query or fragment. Production must use https; plain http is only for
// local fakes.
const readBareOrigin = (env: EnvSource, key: string, example: string): string | undefined => {
  const raw = readOptional(env, key);
  if (!raw) return undefined;
  const candidate = raw.replace(/\/$/, '');
  const production = (readOptional(env, 'NODE_ENV') ?? 'development') === 'production';
  let url: URL | undefined;
  try { url = new URL(candidate); } catch { url = undefined; }
  const allowedProtocol = url?.protocol === 'https:' || (!production && url?.protocol === 'http:');
  if (!url || !allowedProtocol || url.username || url.password || url.search || url.hash ||
      url.pathname !== '/' || candidate.includes('@') || candidate.includes('\\') ||
      url.origin !== candidate.toLowerCase()) {
    throw new Error(production
      ? `${key} must be an https origin, such as ${example}`
      : `${key} must be an http(s) origin, such as ${example}`);
  }
  return url.origin;
};

const readPostProxyApiBaseUrl = (env: EnvSource) =>
  readBareOrigin(env, 'POSTPROXY_API_BASE_URL', 'https://api.postproxy.dev') ?? 'https://api.postproxy.dev';

// The public origin of this API, where PostProxy returns the browser after a
// connect. Same bare-origin rule as the PostProxy base URL.
const readPublicApiBaseUrl = (env: EnvSource) =>
  readBareOrigin(env, 'PUBLIC_API_BASE_URL', 'https://postdee-api.onrender.com');

const readBoolean = (env: EnvSource, key: string, fallback: boolean) => {
  const value = readOptional(env, key)?.toLowerCase();

  if (!value) {
    return fallback;
  }

  if (value === 'true') {
    return true;
  }

  if (value === 'false') {
    return false;
  }

  throw new Error(`${key} must be true or false`);
};

const readPort = (env: EnvSource) => {
  const rawPort = readOptional(env, 'PORT') ?? '4000';
  const port = Number(rawPort);

  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT must be a number between 1 and 65535');
  }

  return port;
};

const readPositiveInteger = (env: EnvSource, key: string, fallback: number) => {
  const rawValue = readOptional(env, key);
  const value = rawValue ? Number(rawValue) : fallback;

  if (!Number.isInteger(value) || value < 1) {
    throw new Error(`${key} must be a positive number`);
  }

  return value;
};

// An upper bound keeps a typo from overloading the instance or a provider.
const readBoundedPositiveInteger = (env: EnvSource, key: string, fallback: number, max: number) => {
  const value = readPositiveInteger(env, key, fallback);

  if (value > max) {
    throw new Error(`${key} must be at most ${max}`);
  }

  return value;
};

const readOptionalPositiveInteger = (env: EnvSource, key: string) => {
  const rawValue = readOptional(env, key);

  if (!rawValue) {
    return undefined;
  }

  const value = Number(rawValue);

  if (!Number.isInteger(value) || value < 1) {
    throw new Error(`${key} must be a positive number`);
  }

  return value;
};

const readOptionalBoundedPositiveInteger = (env: EnvSource, key: string, max: number) => {
  const value = readOptionalPositiveInteger(env, key);

  if (value !== undefined && value > max) {
    throw new Error(`${key} must be at most ${max}`);
  }

  return value;
};

const readTemplateStore = (env: EnvSource): TemplateStoreKind => {
  const value = readOptional(env, 'TEMPLATE_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('TEMPLATE_STORE must be memory or prisma');
  }

  return value;
};

const readPostStore = (env: EnvSource): PostStoreKind => {
  const value = readOptional(env, 'POST_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('POST_STORE must be memory or prisma');
  }

  return value;
};

const readSubscriptionStore = (env: EnvSource): SubscriptionStoreKind => {
  const value = readOptional(env, 'SUBSCRIPTION_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('SUBSCRIPTION_STORE must be memory or prisma');
  }

  return value;
};

const readAnalyticsStore = (env: EnvSource): AnalyticsStoreKind => {
  const value = readOptional(env, 'ANALYTICS_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('ANALYTICS_STORE must be memory or prisma');
  }

  return value;
};

const readCaptionUsageStore = (env: EnvSource): CaptionUsageStoreKind => {
  const value = readOptional(env, 'CAPTION_USAGE_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('CAPTION_USAGE_STORE must be memory or prisma');
  }

  return value;
};

const readPublishQueue = (env: EnvSource): PublishQueueKind => {
  const value = readOptional(env, 'PUBLISH_QUEUE') ?? 'memory';

  if (value !== 'memory' && value !== 'bullmq') {
    throw new Error('PUBLISH_QUEUE must be memory or bullmq');
  }

  return value;
};

const readVideoStorage = (env: EnvSource): VideoStorageKind => {
  const value = readOptional(env, 'VIDEO_STORAGE') ?? 'mock';

  if (value !== 'mock' && value !== 's3' && value !== 'r2') {
    throw new Error('VIDEO_STORAGE must be mock, s3, or r2');
  }

  return value;
};

const readUploadProtocolMode = (env: EnvSource): UploadProtocolMode => {
  const value = readOptional(env, 'UPLOAD_PROTOCOL_MODE') ?? 'legacy';

  if (value !== 'legacy' && value !== 'dual' && value !== 'multipart') {
    throw new Error('UPLOAD_PROTOCOL_MODE must be legacy, dual, or multipart');
  }

  return value;
};

const readCaptionProvider = (env: EnvSource): CaptionProviderKind => {
  const value = readOptional(env, 'CAPTION_PROVIDER') ?? 'mock';

  if (value !== 'mock' && value !== 'openai' && value !== 'gemini') {
    throw new Error('CAPTION_PROVIDER must be mock, openai, or gemini');
  }

  return value;
};

// Dot's backup Gemini model, tried once when the main model fails. "none"
// turns it off; the same model as the main one is pointless and dropped.
const readGeminiSupportBotFallbackModel = (env: EnvSource): string | undefined => {
  const value = readOptional(env, 'GEMINI_SUPPORT_BOT_FALLBACK_MODEL') ?? 'gemini-3.1-flash-lite';
  const main = readOptional(env, 'GEMINI_SUPPORT_BOT_MODEL') ?? 'gemini-3.5-flash-lite';
  return value === 'none' || value === main ? undefined : value;
};

// Dot, the AI support helper, is off unless explicitly configured.
const readSupportBotProvider = (env: EnvSource): SupportBotProviderKind => {
  const value = readOptional(env, 'SUPPORT_BOT_PROVIDER') ?? 'off';

  if (value !== 'off' && value !== 'mock' && value !== 'openai' && value !== 'gemini') {
    throw new Error('SUPPORT_BOT_PROVIDER must be off, mock, openai, or gemini');
  }
  if (value === 'openai' && !readOptional(env, 'OPENAI_API_KEY')) {
    throw new Error('OPENAI_API_KEY is required when SUPPORT_BOT_PROVIDER=openai');
  }
  if (value === 'gemini' && !readOptional(env, 'GEMINI_API_KEY')) {
    throw new Error('GEMINI_API_KEY is required when SUPPORT_BOT_PROVIDER=gemini');
  }

  return value;
};

const readAuthProvider = (env: EnvSource): AuthProviderKind => {
  const value = readOptional(env, 'AUTH_PROVIDER') ?? 'mock';

  if (value !== 'mock' && value !== 'firebase') {
    throw new Error('AUTH_PROVIDER must be mock or firebase');
  }

  return value;
};

const readBillingProvider = (env: EnvSource): BillingProviderKind => {
  const value = readOptional(env, 'BILLING_PROVIDER') ?? 'mock';

  if (value !== 'mock' && value !== 'store' && value !== 'revenuecat') {
    throw new Error('BILLING_PROVIDER must be mock, store, or revenuecat');
  }

  return value;
};

const readPushSender = (env: EnvSource): PushSenderKind => {
  const value = readOptional(env, 'PUSH_SENDER') ?? 'mock';

  if (value !== 'mock' && value !== 'firebase') {
    throw new Error('PUSH_SENDER must be mock or firebase');
  }

  return value;
};

const readAiEditUsageStore = (env: EnvSource): AiEditUsageStoreKind => {
  const value = readOptional(env, 'AI_EDIT_USAGE_STORE') ?? 'memory';

  if (value !== 'memory' && value !== 'prisma') {
    throw new Error('AI_EDIT_USAGE_STORE must be memory or prisma');
  }

  return value;
};

const readTranscriptionProvider = (env: EnvSource): TranscriptionProviderKind => {
  const value = readOptional(env, 'TRANSCRIPTION_PROVIDER') ?? 'mock';

  if (
    value !== 'mock' &&
    value !== 'openai' &&
    value !== 'elevenlabs' &&
    value !== 'disabled'
  ) {
    throw new Error(
      'TRANSCRIPTION_PROVIDER must be mock, openai, elevenlabs, or disabled'
    );
  }

  return value;
};

const readSocialPublisher = (env: EnvSource): SocialPublisherKind => {
  const value = readOptional(env, 'SOCIAL_PUBLISHER') ?? 'mock';

  if (value !== 'mock' && value !== 'disabled' && value !== 'postpeer' && value !== 'postproxy') {
    throw new Error('SOCIAL_PUBLISHER must be mock, disabled, postpeer, or postproxy');
  }

  return value;
};

const readSocialFreePlanPublisher = (env: EnvSource): SocialFreePlanPublisherKind | undefined => {
  const value = readOptional(env, 'SOCIAL_FREE_PLAN_PUBLISHER');

  if (value !== undefined && value !== 'off' && value !== 'postpeer') {
    throw new Error('SOCIAL_FREE_PLAN_PUBLISHER must be off or postpeer');
  }

  return value;
};

// Sent as an encoded query value; one printable token, so a pasted value
// with spaces or line breaks fails at startup instead of at every connect.
const readPostPeerTikTokAppId = (env: EnvSource) => {
  const value = readOptional(env, 'POSTPEER_TIKTOK_APP_ID');
  if (value !== undefined && !/^[!-~]{1,256}$/.test(value)) {
    throw new Error('POSTPEER_TIKTOK_APP_ID must be a PostPeer app id without spaces');
  }
  return value;
};

const readTikTokPublisher = (env: EnvSource): TikTokPublisherKind => {
  const value = readOptional(env, 'TIKTOK_PUBLISHER') ?? 'postproxy';

  if (value !== 'postproxy' && value !== 'direct') {
    throw new Error('TIKTOK_PUBLISHER must be postproxy or direct');
  }

  return value;
};

const tikTokTokenKeyBytes = 32;

// Standard or URL-safe base64 of exactly 32 bytes.
const readTikTokTokenKey = (env: EnvSource) => {
  const value = readOptional(env, 'TIKTOK_TOKEN_KEY');
  if (!value) return undefined;
  const valid = /^[A-Za-z0-9+/_-]+={0,2}$/.test(value) &&
    Buffer.from(value.replace(/-/g, '+').replace(/_/g, '/'), 'base64').length === tikTokTokenKeyBytes &&
    value.replace(/=+$/, '').length === 43;
  if (!valid) {
    throw new Error('TIKTOK_TOKEN_KEY must be base64 of 32 random bytes');
  }
  return value;
};

// The public callback route the redirect URI must point at (on the API host
// or the short-link host, which lets this path through).
export const tikTokRedirectUriPath = '/social-connections/tiktok/callback';

// TikTok Login Kit only accepts an absolute https redirect URI without query
// or fragment, under 512 characters (plain http only for local fakes).
const readTikTokRedirectUri = (env: EnvSource) => {
  const value = readOptional(env, 'TIKTOK_REDIRECT_URI');
  if (!value) return undefined;
  const production = (readOptional(env, 'NODE_ENV') ?? 'development') === 'production';
  let url: URL | undefined;
  try { url = new URL(value); } catch { url = undefined; }
  const allowedProtocol = url?.protocol === 'https:' || (!production && url?.protocol === 'http:');
  if (!url || !allowedProtocol || url.username || url.password || url.search || url.hash ||
      value.includes('?') || value.includes('#') || value.includes('\\') || value.length >= 512) {
    throw new Error('TIKTOK_REDIRECT_URI must be an https URL without query or fragment, such as https://postdee.link/social-connections/tiktok/callback');
  }
  if (url.pathname !== tikTokRedirectUriPath) {
    throw new Error(`TIKTOK_REDIRECT_URI must use the path ${tikTokRedirectUriPath}`);
  }
  return value;
};

const readSocialGroupCleanup = (env: EnvSource): SocialGroupCleanupMode => {
  const value = readOptional(env, 'SOCIAL_GROUP_CLEANUP') ?? 'off';

  if (value !== 'off' && value !== 'dry_run' && value !== 'on') {
    throw new Error('SOCIAL_GROUP_CLEANUP must be off, dry_run, or on');
  }

  return value;
};

const readReminderChannels = (env: EnvSource): ReminderChannelsMode => {
  const value = readOptional(env, 'REMINDER_CHANNELS') ?? 'off';

  if (value !== 'off' && value !== 'on') {
    throw new Error('REMINDER_CHANNELS must be off or on');
  }

  return value;
};

const readPostStatsSync = (env: EnvSource): PostStatsSyncMode => {
  const value = readOptional(env, 'POST_STATS_SYNC') ?? 'off';

  if (value !== 'off' && value !== 'on') {
    throw new Error('POST_STATS_SYNC must be off or on');
  }

  return value;
};

const readAppleAppStoreEnvironment = (env: EnvSource): AppleAppStoreEnvironmentKind => {
  const value = readOptional(env, 'APPLE_APP_STORE_ENVIRONMENT') ?? 'sandbox';

  if (value !== 'sandbox' && value !== 'production') {
    throw new Error('APPLE_APP_STORE_ENVIRONMENT must be sandbox or production');
  }

  return value;
};

const readAppCheckMode = (env: EnvSource): AppCheckMode => {
  const value = readOptional(env, 'APP_CHECK_MODE') ?? 'off';

  if (value !== 'off' && value !== 'monitor' && value !== 'enforce') {
    throw new Error('APP_CHECK_MODE must be off, monitor, or enforce');
  }

  return value;
};

const readPostProxyInstagramOnboarding = (env: EnvSource): ServerConfig['postProxyInstagramOnboarding'] => {
  const value = readOptional(env, 'POSTPROXY_INSTAGRAM_ONBOARDING');
  if (value === undefined) return undefined;
  if (value !== 'instagram' && value !== 'facebook') {
    throw new Error('POSTPROXY_INSTAGRAM_ONBOARDING must be instagram or facebook');
  }
  return value;
};

const readAiCaptionMediaInput = (env: EnvSource): ServerConfig['aiCaptionMediaInput'] => {
  const value = readOptional(env, 'AI_CAPTION_MEDIA_INPUT') ?? 'inline';

  if (value !== 'inline' && value !== 'url') {
    throw new Error('AI_CAPTION_MEDIA_INPUT must be inline or url');
  }

  return value;
};

// Firebase app ids have the shape 1:<project number>:<android|ios|web>:<hex>.
// Checking it catches a package name or bundle id pasted by mistake.
const firebaseAppIdPattern = /^\d+:\d+:(?:android|ios|web):[0-9a-f]+$/i;

const readAppCheckAllowedAppIds = (env: EnvSource) => {
  const rawValue = readOptional(env, 'APP_CHECK_ALLOWED_APP_IDS');
  if (!rawValue) return [];

  const appIds = [...new Set(rawValue.split(',').map((value) => value.trim()).filter((value) => value.length > 0))];

  if (appIds.some((appId) => !firebaseAppIdPattern.test(appId))) {
    throw new Error(
      'APP_CHECK_ALLOWED_APP_IDS must be comma-separated Firebase app ids, such as 1:123456789012:android:0123456789abcdef'
    );
  }

  return appIds;
};

// Verification uses the Firebase Admin key, and without allowed app ids every
// token would count as invalid, so enforce would refuse every request.
const assertAppCheckConfig = (config: ServerConfig) => {
  const mode = config.appCheckMode ?? 'off';

  if (mode === 'off') {
    return;
  }

  if (!config.firebaseServiceAccountJson) {
    throw new Error(`FIREBASE_SERVICE_ACCOUNT_JSON is required when APP_CHECK_MODE=${mode}`);
  }

  if (!config.appCheckAllowedAppIds?.length) {
    throw new Error(`APP_CHECK_ALLOWED_APP_IDS is required when APP_CHECK_MODE=${mode}`);
  }
};

const assertProductionSafeConfig = (config: ServerConfig) => {
  if (config.nodeEnv !== 'production') {
    return;
  }

  if (config.authProvider === 'mock') {
    throw new Error('AUTH_PROVIDER=mock is not allowed when NODE_ENV=production');
  }

  if (config.billingProvider === 'mock') {
    throw new Error('BILLING_PROVIDER=mock is not allowed when NODE_ENV=production');
  }

  // The server never injects a real App Store / Google Play verifier, so every
  // store purchase would answer 501 and no paying customer could activate a plan.
  if (config.billingProvider === 'store') {
    throw new Error(
      'BILLING_PROVIDER=store is not allowed when NODE_ENV=production: direct App Store / Google Play verification is not wired into the server. Use BILLING_PROVIDER=revenuecat.'
    );
  }

  if (config.billingProvider === 'revenuecat' && !config.revenueCatWebhookAuthToken) {
    throw new Error(
      'REVENUECAT_WEBHOOK_AUTH_TOKEN is required when BILLING_PROVIDER=revenuecat in production'
    );
  }

  // The mock publisher reports a fake PUBLISHED result without posting anywhere,
  // so shipping it to production would silently drop every post. Guard against it.
  if (config.socialPublisher === 'mock') {
    throw new Error('SOCIAL_PUBLISHER=mock is not allowed when NODE_ENV=production');
  }

  // The mock storage never persists the uploaded video, so a real publish would
  // have nothing to fetch. Require real object storage in production.
  if (config.videoStorage === 'mock') {
    throw new Error('VIDEO_STORAGE=mock is not allowed when NODE_ENV=production');
  }

  // The mock support bot gives canned answers that would mislead real members.
  if (config.supportBotProvider === 'mock') {
    throw new Error('SUPPORT_BOT_PROVIDER=mock is not allowed when NODE_ENV=production');
  }

  const postPeerAccountIds = [
    config.postPeerTiktokAccountId,
    config.postPeerYoutubeAccountId,
    config.postPeerInstagramAccountId,
    config.postPeerFacebookAccountId
  ];

  if (config.socialPublisher === 'postpeer' && postPeerAccountIds.some(Boolean)) {
    throw new Error(
      'POSTPEER_*_ACCOUNT_ID cannot be used in production; use user-owned social connections instead'
    );
  }

  // PostProxy reports every publish result by signed webhook. Without the
  // secret no result could be accepted and every post would wait forever.
  if (config.socialPublisher === 'postproxy' && !config.postProxyWebhookSecret) {
    throw new Error('POSTPROXY_WEBHOOK_SECRET is required when SOCIAL_PUBLISHER=postproxy in production');
  }
};

// PostProxy connections need the server key and the public origin PostProxy
// sends the browser back to. Shared PostPeer accounts never mix with them.
// The webhook secret is required in production only (see above).
const assertPostProxyConfig = (config: ServerConfig) => {
  if (config.socialPublisher !== 'postproxy') {
    return;
  }

  // The in-process PostProxy outbox, reconciler and result webhooks run in
  // the API process; the BullMQ worker would only ever see the disabled
  // publisher.
  if (config.publishQueue !== 'memory') {
    throw new Error('SOCIAL_PUBLISHER=postproxy requires PUBLISH_QUEUE=memory');
  }

  if (!config.postProxyApiKey) {
    throw new Error('POSTPROXY_API_KEY is required when SOCIAL_PUBLISHER=postproxy');
  }

  if (!config.publicApiBaseUrl) {
    throw new Error('PUBLIC_API_BASE_URL is required when SOCIAL_PUBLISHER=postproxy');
  }

  if ([
    config.postPeerTiktokAccountId,
    config.postPeerYoutubeAccountId,
    config.postPeerInstagramAccountId,
    config.postPeerFacebookAccountId
  ].some(Boolean)) {
    throw new Error(
      'POSTPEER_*_ACCOUNT_ID cannot be used with SOCIAL_PUBLISHER=postproxy; use user-owned social connections instead'
    );
  }
};

// The free plan on PostPeer runs beside PostProxy (paid plans), so it needs
// the PostProxy mode and a PostPeer key. Direct TikTok would make a third
// TikTok provider and is not combined with it.
const assertFreePlanPublisherConfig = (config: ServerConfig) => {
  if (config.socialFreePlanPublisher !== 'postpeer') {
    return;
  }

  if (config.socialPublisher !== 'postproxy') {
    throw new Error('SOCIAL_FREE_PLAN_PUBLISHER=postpeer requires SOCIAL_PUBLISHER=postproxy');
  }

  if (!config.postPeerApiKey) {
    throw new Error('SOCIAL_FREE_PLAN_PUBLISHER=postpeer requires POSTPEER_API_KEY');
  }

  if (config.tikTokPublisher === 'direct') {
    throw new Error('SOCIAL_FREE_PLAN_PUBLISHER=postpeer cannot be used with TIKTOK_PUBLISHER=direct');
  }
};

// Direct TikTok keeps the other platforms on PostProxy, so it needs the
// PostProxy mode, plus the TikTok app credentials and the token key.
const assertTikTokDirectConfig = (config: ServerConfig) => {
  if (config.tikTokPublisher !== 'direct') {
    return;
  }

  if (config.socialPublisher !== 'postproxy') {
    throw new Error('TIKTOK_PUBLISHER=direct requires SOCIAL_PUBLISHER=postproxy');
  }

  for (const [key, value] of [
    ['TIKTOK_CLIENT_KEY', config.tikTokClientKey],
    ['TIKTOK_CLIENT_SECRET', config.tikTokClientSecret],
    ['TIKTOK_TOKEN_KEY', config.tikTokTokenKey],
    ['TIKTOK_REDIRECT_URI', config.tikTokRedirectUri]
  ] as const) {
    if (!value) {
      throw new Error(`${key} is required when TIKTOK_PUBLISHER=direct`);
    }
  }
};

const usesPrismaBackedStore = (config: ServerConfig) =>
  config.trialAccessEnabled ||
  config.templateStore === 'prisma' ||
  config.postStore === 'prisma' ||
  config.subscriptionStore === 'prisma' ||
  config.analyticsStore === 'prisma' ||
  config.captionUsageStore === 'prisma' ||
  config.aiEditUsageStore === 'prisma' ||
  config.uploadProtocolMode !== 'legacy';

const assertRuntimeStoreConfig = (config: ServerConfig) => {
  if (config.rateLimitAddressMaxRequests < config.rateLimitMaxRequests) {
    throw new Error('RATE_LIMIT_ADDRESS_MAX_REQUESTS must be at least RATE_LIMIT_MAX_REQUESTS');
  }
  if (config.adminConsole && config.nodeEnv !== 'test' &&
      [config.postStore, config.subscriptionStore, config.captionUsageStore, config.aiEditUsageStore].some(store => store !== 'prisma')) {
    throw new Error('Admin console requires persistent Prisma post, subscription and usage stores');
  }
  if (config.publishQueue === 'bullmq' && config.postStore !== 'prisma') {
    throw new Error('PUBLISH_QUEUE=bullmq requires POST_STORE=prisma');
  }

  if (config.analyticsStore === 'prisma' && config.postStore !== 'prisma') {
    throw new Error('ANALYTICS_STORE=prisma requires POST_STORE=prisma');
  }

  if (usesPrismaBackedStore(config) && !config.databaseUrl) {
    throw new Error('DATABASE_URL is required when any Prisma-backed store is enabled');
  }

  if (config.socialPublishRequireEmptyBacklog && config.publishQueue !== 'memory') {
    throw new Error(
      'SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG requires PUBLISH_QUEUE=memory'
    );
  }
};

const assertPostPeerLegacyRecoveryConfig = (config: ServerConfig) => {
  const hasFingerprint = config.postPeerLegacyRecoveryFingerprint !== undefined;
  const hasProfileId = config.postPeerLegacyRecoveryProfileId !== undefined;

  if (hasFingerprint !== hasProfileId) {
    throw new Error(
      'POSTPEER_LEGACY_RECOVERY_FINGERPRINT and POSTPEER_LEGACY_RECOVERY_PROFILE_ID must be configured together'
    );
  }

  if (!hasFingerprint) {
    return;
  }

  if (!/^[a-f0-9]{64}$/i.test(config.postPeerLegacyRecoveryFingerprint ?? '')) {
    throw new Error(
      'POSTPEER_LEGACY_RECOVERY_FINGERPRINT must be 64 hexadecimal characters'
    );
  }

  if (!config.postPeerApiKey) {
    throw new Error('POSTPEER_API_KEY is required for PostPeer legacy recovery');
  }
};

export const readServerConfig = (env: EnvSource = process.env): ServerConfig => {
  const sentry = readSentryConfig(env);
  const sentrySignals = readSentrySignalsConfig(env);
  const config: ServerConfig = {
    ...(sentry ? { sentry } : {}),
    ...(sentrySignals ? { sentrySignals } : {}),
    adminConsole: readAdminConsoleConfig(env),
    publicStoreLinkBaseUrl: readPublicStoreLinkBaseUrl(env),
    publicApiBaseUrl: readPublicApiBaseUrl(env),
    trialAccessEnabled: env.TRIAL_ACCESS_ENABLED === 'true',
    port: readPort(env),
    nodeEnv: readOptional(env, 'NODE_ENV') ?? 'development',
    databaseUrl: readOptional(env, 'DATABASE_URL'),
    databaseConnectionLimit: readOptionalBoundedPositiveInteger(env, 'DATABASE_CONNECTION_LIMIT', 100),
    redisUrl: readOptional(env, 'REDIS_URL') ?? 'redis://localhost:6379',
    awsRegion: readOptional(env, 'AWS_REGION') ?? 'ap-southeast-1',
    awsS3Bucket: readOptional(env, 'AWS_S3_BUCKET'),
    awsS3UploadExpiresSeconds: readPositiveInteger(env, 'AWS_S3_UPLOAD_EXPIRES_SECONDS', 900),
    cloudflareR2Bucket: readOptional(env, 'CLOUDFLARE_R2_BUCKET'),
    cloudflareR2AccountId: readOptional(env, 'CLOUDFLARE_R2_ACCOUNT_ID'),
    cloudflareR2AccessKeyId: readOptional(env, 'CLOUDFLARE_R2_ACCESS_KEY_ID'),
    cloudflareR2SecretAccessKey: readOptional(env, 'CLOUDFLARE_R2_SECRET_ACCESS_KEY'),
    cloudflareR2Endpoint: readOptional(env, 'CLOUDFLARE_R2_ENDPOINT'),
    cloudflareR2UploadExpiresSeconds: readPositiveInteger(
      env,
      'CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS',
      300
    ),
    uploadMaxSizeBytes: readPositiveInteger(env, 'UPLOAD_MAX_SIZE_BYTES', 500 * 1024 * 1024),
    uploadProtocolMode: readUploadProtocolMode(env),
    multipartUploadPartSizeBytes: (() => {
      const value = readPositiveInteger(
        env,
        'MULTIPART_UPLOAD_PART_SIZE_BYTES',
        16 * 1024 * 1024
      );

      if (value < 5 * 1024 * 1024) {
        throw new Error('MULTIPART_UPLOAD_PART_SIZE_BYTES must be at least 5242880');
      }

      return value;
    })(),
    multipartUploadSessionExpiresSeconds: readPositiveInteger(
      env,
      'MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS',
      3600
    ),
    rateLimitWindowMs: readPositiveInteger(env, 'RATE_LIMIT_WINDOW_MS', 60_000),
    rateLimitMaxRequests: readPositiveInteger(env, 'RATE_LIMIT_MAX_REQUESTS', 300),
    // Unset, the ceiling never falls below the per-client limit, so a service
    // that already raised RATE_LIMIT_MAX_REQUESTS keeps starting.
    rateLimitAddressMaxRequests: readPositiveInteger(env, 'RATE_LIMIT_ADDRESS_MAX_REQUESTS',
      Math.max(3000, readPositiveInteger(env, 'RATE_LIMIT_MAX_REQUESTS', 300))),
    openAiApiKey: readOptional(env, 'OPENAI_API_KEY'),
    elevenLabsApiKey: readOptional(env, 'ELEVENLABS_API_KEY'),
    geminiApiKey: readOptional(env, 'GEMINI_API_KEY'),
    billingProvider: readBillingProvider(env),
    billingBusinessEnabled: readBoolean(env, 'BILLING_BUSINESS_ENABLED', false),
    revenueCatWebhookAuthToken: readOptional(env, 'REVENUECAT_WEBHOOK_AUTH_TOKEN'),
    revenueCatRestApiV1Key: readOptional(env, 'REVENUECAT_REST_API_V1_KEY'),
    revenueCatSubscriptionEnvironment: (() => {
      const value = readOptional(env, 'REVENUECAT_SUBSCRIPTION_ENVIRONMENT') ?? 'PRODUCTION';
      if (value !== 'SANDBOX' && value !== 'PRODUCTION') throw new Error('REVENUECAT_SUBSCRIPTION_ENVIRONMENT must be SANDBOX or PRODUCTION');
      return value;
    })(),
    billingAddonsEnabled: readBoolean(env, 'BILLING_ADDONS_ENABLED', false),
    billingAddonTiersEnabled: readBoolean(env, 'BILLING_ADDON_TIERS_ENABLED', false),
    revenueCatAddonProductId: readOptional(env, 'REVENUECAT_ADDON_PRODUCT_ID') ?? 'postdee_post100_caption50',
    revenueCatAddonEnvironment: (() => {
      const value = readOptional(env, 'REVENUECAT_ADDON_ENVIRONMENT') ?? 'PRODUCTION';
      if (value !== 'SANDBOX' && value !== 'PRODUCTION') throw new Error('REVENUECAT_ADDON_ENVIRONMENT must be SANDBOX or PRODUCTION');
      return value;
    })(),
    revenueCatStarterEntitlementId:
      readOptional(env, 'REVENUECAT_STARTER_ENTITLEMENT_ID') ?? 'starter',
    revenueCatProEntitlementId: readOptional(env, 'REVENUECAT_PRO_ENTITLEMENT_ID') ?? 'pro',
    revenueCatBusinessEntitlementId: readOptional(env, 'REVENUECAT_BUSINESS_ENTITLEMENT_ID') ?? 'business',
    revenueCatStarterProductId:
      readOptional(env, 'REVENUECAT_STARTER_PRODUCT_ID') ?? 'postdee_starter_monthly',
    revenueCatProProductId:
      readOptional(env, 'REVENUECAT_PRO_PRODUCT_ID') ?? 'postdee_pro_monthly',
    revenueCatBusinessProductId:
      readOptional(env, 'REVENUECAT_BUSINESS_PRODUCT_ID') ?? 'postdee_business_monthly',
    revenueCatStarterYearlyProductId:
      readOptional(env, 'REVENUECAT_STARTER_YEARLY_PRODUCT_ID') ?? 'postdee_starter_yearly',
    revenueCatProYearlyProductId:
      readOptional(env, 'REVENUECAT_PRO_YEARLY_PRODUCT_ID') ?? 'postdee_pro_yearly',
    revenueCatBusinessYearlyProductId:
      readOptional(env, 'REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID') ?? 'postdee_business_yearly',
    storeStarterMonthlyProductId:
      readOptional(env, 'STORE_STARTER_MONTHLY_PRODUCT_ID') ?? 'postdee_starter_monthly',
    storeProMonthlyProductId:
      readOptional(env, 'STORE_PRO_MONTHLY_PRODUCT_ID') ?? 'postdee_pro_monthly',
    storeBusinessMonthlyProductId:
      readOptional(env, 'STORE_BUSINESS_MONTHLY_PRODUCT_ID') ?? 'postdee_business_monthly',
    googlePlayPackageName: readOptional(env, 'GOOGLE_PLAY_PACKAGE_NAME'),
    googlePlayServiceAccountKeyJson: readOptional(env, 'GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON'),
    googlePlayAccessToken: readOptional(env, 'GOOGLE_PLAY_ACCESS_TOKEN'),
    googlePlayNotificationAuthToken: readOptional(env, 'GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN'),
    appleAppBundleId: readOptional(env, 'APPLE_APP_BUNDLE_ID'),
    appleAppStoreIssuerId: readOptional(env, 'APPLE_APP_STORE_ISSUER_ID'),
    appleAppStoreKeyId: readOptional(env, 'APPLE_APP_STORE_KEY_ID'),
    appleAppStorePrivateKey: readOptional(env, 'APPLE_APP_STORE_PRIVATE_KEY'),
    appleAppStoreRootCertificatesBase64: readOptional(
      env,
      'APPLE_APP_STORE_ROOT_CERTIFICATES_BASE64'
    ),
    appleAppAppleId: readOptionalPositiveInteger(env, 'APPLE_APP_APPLE_ID'),
    appleAppStoreEnvironment: readAppleAppStoreEnvironment(env),
    firebaseProjectId: readOptional(env, 'FIREBASE_PROJECT_ID'),
    pushSender: readPushSender(env),
    firebaseServiceAccountJson: readOptional(env, 'FIREBASE_SERVICE_ACCOUNT_JSON'),
    firebaseAuthDeleteEnabled: readBoolean(env, 'FIREBASE_AUTH_DELETE_ENABLED', false),
    appCheckMode: readAppCheckMode(env),
    appCheckAllowedAppIds: readAppCheckAllowedAppIds(env),
    templateStore: readTemplateStore(env),
    templateStoreUserId: readOptional(env, 'TEMPLATE_STORE_USER_ID') ?? 'local-dev-user',
    postStore: readPostStore(env),
    subscriptionStore: readSubscriptionStore(env),
    analyticsStore: readAnalyticsStore(env),
    captionUsageStore: readCaptionUsageStore(env),
    publishQueue: readPublishQueue(env),
    videoStorage: readVideoStorage(env),
    captionProvider: readCaptionProvider(env),
    openAiCaptionModel: readOptional(env, 'OPENAI_CAPTION_MODEL') ?? 'gpt-4o-mini',
    supportBotProvider: readSupportBotProvider(env),
    openAiSupportBotModel: readOptional(env, 'OPENAI_SUPPORT_BOT_MODEL') ?? 'gpt-4o-mini',
    geminiSupportBotModel: readOptional(env, 'GEMINI_SUPPORT_BOT_MODEL') ?? 'gemini-3.5-flash-lite',
    geminiSupportBotFallbackModel: readGeminiSupportBotFallbackModel(env),
    geminiCaptionModel: readOptional(env, 'GEMINI_CAPTION_MODEL') ?? 'gemini-2.5-flash-lite',
    geminiCaptionSmartModel: readOptional(env, 'GEMINI_CAPTION_SMART_MODEL') ?? 'gemini-3.5-flash-lite',
    geminiCaptionFallbackModel: readOptional(env, 'GEMINI_CAPTION_FALLBACK_MODEL') ?? 'gemini-3.1-flash-lite',
    geminiCaptionHedgeDelayMs: readPositiveInteger(env, 'GEMINI_CAPTION_HEDGE_DELAY_MS', 8_000),
    geminiCaptionSmartHedgeDelayMs: readPositiveInteger(env, 'GEMINI_CAPTION_SMART_HEDGE_DELAY_MS', 16_000),
    // 5 s inside the app's 60 s / 90 s limits from the tap (owner, 2026-11-28);
    // the app's clientTimeoutMs still shortens the deadline per request.
    captionGenerationTimeoutMs: readPositiveInteger(env, 'CAPTION_GENERATION_TIMEOUT_MS', 55_000),
    captionSmartGenerationTimeoutMs: readPositiveInteger(env, 'CAPTION_SMART_GENERATION_TIMEOUT_MS', 85_000),
    publishMaxConcurrent: readBoundedPositiveInteger(env, 'PUBLISH_MAX_CONCURRENT', 4, 32),
    // Unset: the app sizes it from the instance memory (captionCapacity.ts).
    aiCaptionMaxConcurrent: readOptional(env, 'AI_CAPTION_MAX_CONCURRENT') === undefined
      ? undefined : readBoundedPositiveInteger(env, 'AI_CAPTION_MAX_CONCURRENT', 3, captionSlotsMax),
    aiCaptionMediaInput: readAiCaptionMediaInput(env),
    aiCaptionSmartEnabled: readBoolean(env, 'AI_CAPTION_SMART_ENABLED', false),
    tikTokDirectPostEnabled: readBoolean(env, 'TIKTOK_DIRECT_POST_ENABLED', false),
    postProxyTikTokPrivateOnly: readBoolean(env, 'POSTPROXY_TIKTOK_PRIVATE_ONLY', false),
    postProxyInstagramOnboarding: readPostProxyInstagramOnboarding(env),
    socialMultiAccountEnabled: readBoolean(env, 'SOCIAL_MULTI_ACCOUNT_ENABLED', false),
    socialExtraSetsEnabled: readBoolean(env, 'SOCIAL_EXTRA_SETS_ENABLED', false),
    revenueCatExtraSetsEntitlementId:
      readOptional(env, 'REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID') ?? defaultExtraAccountSetEntitlementId,
    authProvider: readAuthProvider(env),
    socialPublisher: readSocialPublisher(env),
    socialPublishRequireEmptyBacklog: readBoolean(
      env,
      'SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG',
      false
    ),
    postPeerApiKey: readOptional(env, 'POSTPEER_API_KEY'),
    postPeerApiBaseUrl:
      readOptional(env, 'POSTPEER_API_BASE_URL') ?? 'https://api.postpeer.dev',
    postPeerLegacyRecoveryFingerprint: readOptional(
      env,
      'POSTPEER_LEGACY_RECOVERY_FINGERPRINT'
    )?.toLowerCase(),
    postPeerLegacyRecoveryProfileId: readOptional(
      env,
      'POSTPEER_LEGACY_RECOVERY_PROFILE_ID'
    ),
    postPeerTiktokAccountId: readOptional(env, 'POSTPEER_TIKTOK_ACCOUNT_ID'),
    postPeerYoutubeAccountId: readOptional(env, 'POSTPEER_YOUTUBE_ACCOUNT_ID'),
    postPeerInstagramAccountId: readOptional(env, 'POSTPEER_INSTAGRAM_ACCOUNT_ID'),
    postPeerFacebookAccountId: readOptional(env, 'POSTPEER_FACEBOOK_ACCOUNT_ID'),
    socialFreePlanPublisher: readSocialFreePlanPublisher(env),
    postPeerTikTokAppId: readPostPeerTikTokAppId(env),
    postProxyApiKey: readOptional(env, 'POSTPROXY_API_KEY'),
    postProxyApiBaseUrl: readPostProxyApiBaseUrl(env),
    postProxyWebhookSecret: readOptional(env, 'POSTPROXY_WEBHOOK_SECRET'),
    socialGroupCleanup: readSocialGroupCleanup(env),
    postStatsSync: readPostStatsSync(env),
    reminderChannels: readReminderChannels(env),
    tikTokPublisher: readTikTokPublisher(env),
    tikTokAppAudited: readBoolean(env, 'TIKTOK_APP_AUDITED', false),
    tikTokClientKey: readOptional(env, 'TIKTOK_CLIENT_KEY'),
    tikTokClientSecret: readOptional(env, 'TIKTOK_CLIENT_SECRET'),
    tikTokTokenKey: readTikTokTokenKey(env),
    tikTokRedirectUri: readTikTokRedirectUri(env),
    transcriptionProvider: readTranscriptionProvider(env),
    whisperModel: readOptional(env, 'WHISPER_MODEL') ?? 'whisper-1',
    elevenLabsTranscriptionModel:
      readOptional(env, 'ELEVENLABS_TRANSCRIPTION_MODEL') ?? 'scribe_v2',
    elevenLabsTranscriptionKeyterms:
      readElevenLabsTranscriptionKeyterms(env),
    aiEditUsageStore: readAiEditUsageStore(env),
    mockUserId: readOptional(env, 'MOCK_USER_ID') ?? 'local-dev-user'
  };

  const monthlySubscriptionProductIds = [config.revenueCatStarterProductId, config.revenueCatProProductId,
    config.revenueCatBusinessProductId!, config.storeStarterMonthlyProductId, config.storeProMonthlyProductId,
    config.storeBusinessMonthlyProductId!];
  const yearlySubscriptionProductIds = [config.revenueCatStarterYearlyProductId!,
    config.revenueCatProYearlyProductId!, config.revenueCatBusinessYearlyProductId!];
  const subscriptionProductIds = [...monthlySubscriptionProductIds, ...yearlySubscriptionProductIds];
  if (subscriptionProductIds.includes(config.revenueCatAddonProductId)) {
    throw new Error('REVENUECAT_ADDON_PRODUCT_ID must differ from subscription product identifiers');
  }
  if (addonTierProducts.some(product => product.productId === config.revenueCatAddonProductId)) {
    throw new Error('REVENUECAT_ADDON_PRODUCT_ID must not reuse a replacement tier identifier');
  }
  if (subscriptionProductIds.includes(legacyAddonProductId) ||
      addonTierProducts.some(product => subscriptionProductIds.includes(product.productId))) {
    throw new Error('Add-on tier identifiers must differ from subscription product identifiers');
  }
  // Keyed by the id without a Google Play base plan suffix, because RevenueCat
  // product ids are matched that way: two plans must never share one base id.
  const subscriptionProductPlans = new Map<string, string>();
  for (const [plan, productIds] of [
    ['STARTER', [config.revenueCatStarterProductId, config.storeStarterMonthlyProductId,
      config.revenueCatStarterYearlyProductId!]],
    ['PRO', [config.revenueCatProProductId, config.storeProMonthlyProductId, config.revenueCatProYearlyProductId!]],
    ['BUSINESS', [config.revenueCatBusinessProductId!, config.storeBusinessMonthlyProductId!,
      config.revenueCatBusinessYearlyProductId!]]
  ] as const) {
    for (const productId of productIds) {
      const baseProductId = readSubscriptionProductBaseId(productId);
      const mappedPlan = subscriptionProductPlans.get(baseProductId);
      if (mappedPlan && mappedPlan !== plan) {
        throw new Error('Subscription product identifiers must map to exactly one plan');
      }
      subscriptionProductPlans.set(baseProductId, plan);
    }
  }
  if (yearlySubscriptionProductIds.some(productId => monthlySubscriptionProductIds.includes(productId))) {
    throw new Error('Yearly subscription product identifiers must differ from monthly product identifiers');
  }
  if (new Set([config.revenueCatStarterEntitlementId, config.revenueCatProEntitlementId,
    config.revenueCatBusinessEntitlementId]).size !== 3) {
    throw new Error('RevenueCat entitlement identifiers must map to exactly one plan');
  }
  const addonProductIds = [legacyAddonProductId, config.revenueCatAddonProductId,
    ...addonTierProducts.map(product => product.productId)];
  if ([config.revenueCatStarterEntitlementId, config.revenueCatProEntitlementId,
    config.revenueCatBusinessEntitlementId!].some(id => addonProductIds.includes(id))) {
    throw new Error('RevenueCat subscription entitlement identifiers must differ from add-on identifiers');
  }
  // Extra account sets are their own subscription: their entitlement and
  // products must never read as a plan or a credit top-up (or the reverse).
  const planEntitlementIds = [config.revenueCatStarterEntitlementId, config.revenueCatProEntitlementId,
    config.revenueCatBusinessEntitlementId!];
  const extraSetsEntitlementId = config.revenueCatExtraSetsEntitlementId!;
  if (planEntitlementIds.includes(extraSetsEntitlementId)) {
    throw new Error('REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID must differ from plan entitlement identifiers');
  }
  if ([...subscriptionProductIds, ...addonProductIds].includes(extraSetsEntitlementId) ||
      extraAccountSetProductIds.includes(extraSetsEntitlementId)) {
    throw new Error('REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID must differ from product identifiers');
  }
  if ([...subscriptionProductIds, ...addonProductIds, ...planEntitlementIds].some((id) =>
    extraAccountSetProductIds.includes(id) || extraAccountSetProductIds.includes(readSubscriptionProductBaseId(id)))) {
    throw new Error('Extra account set product identifiers must differ from plan and add-on identifiers');
  }
  assertCaptionTimingConfig(config);
  assertRuntimeStoreConfig(config);
  assertPostPeerLegacyRecoveryConfig(config);
  assertAppCheckConfig(config);
  assertProductionSafeConfig(config);
  assertPostProxyConfig(config);
  assertTikTokDirectConfig(config);
  assertPostStatsConfig(config);
  assertReminderChannelsConfig(config);
  assertFreePlanPublisherConfig(config);
  return config;
};

// Reminders are sent by the in-process scheduler, which runs only with the
// memory publish queue.
const assertReminderChannelsConfig = (config: ServerConfig) => {
  if (config.reminderChannels === 'on' && config.publishQueue !== 'memory') {
    throw new Error('REMINDER_CHANNELS=on requires PUBLISH_QUEUE=memory');
  }
};

// Post stats are read from PostProxy only.
const assertPostStatsConfig = (config: ServerConfig) => {
  if (config.postStatsSync === 'on' && config.socialPublisher !== 'postproxy') {
    throw new Error('POST_STATS_SYNC=on requires SOCIAL_PUBLISHER=postproxy');
  }
};

// The provider keeps 3 s of each route deadline for download and reply, and a
// hedge must start early enough for the backup to finish inside that budget.
const assertCaptionTimingConfig = (config: ServerConfig) => {
  for (const [hedgeKey, hedgeMs, timeoutKey, timeoutMs] of [
    ['GEMINI_CAPTION_HEDGE_DELAY_MS', config.geminiCaptionHedgeDelayMs,
      'CAPTION_GENERATION_TIMEOUT_MS', config.captionGenerationTimeoutMs],
    ['GEMINI_CAPTION_SMART_HEDGE_DELAY_MS', config.geminiCaptionSmartHedgeDelayMs,
      'CAPTION_SMART_GENERATION_TIMEOUT_MS', config.captionSmartGenerationTimeoutMs]
  ] as const) {
    if (timeoutMs < 8_000) throw new Error(`${timeoutKey} must be at least 8000`);
    if (hedgeMs >= timeoutMs - 3_000) throw new Error(`${hedgeKey} must be shorter than ${timeoutKey} minus 3000`);
  }
};
