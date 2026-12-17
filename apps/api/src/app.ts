import cors from 'cors';
import express, { type RequestHandler, type ErrorRequestHandler } from 'express';
import rateLimit, { ipKeyGenerator, type AugmentedRequest } from 'express-rate-limit';
import helmet from 'helmet';
import {
  createSentryErrorMiddleware,
  createSentryRequestMiddleware,
  reportMonitoringError,
  type MonitoringReporter
} from './monitoring/sentryMonitoring.js';
import type { PrismaClient } from '@prisma/client';
import { registerAdminConsole } from './modules/admin/adminRoutes.js';
import { createAdminExtensions } from './modules/admin/adminExtensions.js';
import { createMemoryAdminActionLog, createPrismaAdminActionLog } from './modules/admin/adminActionLog.js';
import { createPrismaAdminDataSource, type AdminDataSource } from './modules/admin/adminDataSource.js';
import { createPrismaTrialAccessStore } from './modules/admin/prismaTrialAccessStore.js';
import type { AdminAccountDeletionStore } from './modules/admin/adminAccountDeletion.js';
import { createPrismaAdminAccountDeletionStore } from './modules/admin/prismaAdminAccountDeletionStore.js';
import type { TrialAccessStore } from './modules/admin/trialAccess.js';

import { type ServerConfig, readServerConfig } from './config/env.js';
import { createPrismaClient } from './config/prisma.js';
import {
  type PrismaAccountClient,
  registerAccountRoutes
} from './modules/account/accountRoutes.js';
import {
  createOwnerMutationLock,
  type OwnerMutationCoordinator
} from './modules/account/ownerMutationLock.js';
import {
  type AccountIdentityDeleter,
  createFirebaseIdentityDeleterFromConfig
} from './modules/account/firebaseIdentityDeleter.js';
import { registerAnalyticsRoutes } from './modules/analytics/analyticsRoutes.js';
import {
  createAppCheckMiddleware,
  createAppCheckOutcomeRecorder,
  type AppCheckOutcomeRecorder
} from './modules/appCheck/appCheckMiddleware.js';
import { createFirebaseAppCheckVerifier, type AppCheckVerifier } from './modules/appCheck/appCheckVerifier.js';
import { registerLinkInBioRoutes } from './modules/linkInBio/linkInBioRoutes.js';
import { createLinkInBioStoreFromConfig } from './modules/linkInBio/linkInBioStoreFactory.js';
import type { LinkInBioStore } from './modules/linkInBio/linkInBioStore.js';
import { withPublishedPageCache } from './modules/linkInBio/publicStoreCache.js';
import type { PrismaLinkInBioClient } from './modules/linkInBio/prismaLinkInBioRepository.js';
import { createLinkInBioImageStoreFromConfig, type LinkInBioImageStore, type PrismaLinkInBioImageClient } from './modules/linkInBio/linkInBioImageStore.js';
import { createLinkInBioImageService } from './modules/linkInBio/linkInBioImageService.js';
import { registerLinkInBioImageRoutes } from './modules/linkInBio/linkInBioImageRoutes.js';
import { createPublicStoreLinkHostRouter, createPublicStorePageMatcher } from './modules/linkInBio/linkInBioPublicHost.js';
import { createAnalyticsStoreFromConfig } from './modules/analytics/analyticsStoreFactory.js';
import type { AnalyticsStore } from './modules/analytics/analyticsStore.js';
import type { PrismaAnalyticsClient } from './modules/analytics/prismaAnalyticsRepository.js';
import { createAuthMiddlewareFromConfig } from './modules/auth/authMiddlewareFactory.js';
import { registerAuthRoutes } from './modules/auth/authRoutes.js';
import { readAuthUser, type AuthUser } from './modules/auth/authTypes.js';
import type { FirebaseTokenVerifier } from './modules/auth/authTypes.js';
import {
  createFirebaseAdminAuth,
  type FirebaseAdminAuth
} from './modules/auth/firebaseAdminAuth.js';
import { createFirebaseAdminTokenVerifier } from './modules/auth/firebaseAdminTokenVerifier.js';
import {
  createFirebaseTokenVerifierFromConfig,
  type FirebaseCertificatesFetch
} from './modules/auth/firebaseTokenVerifier.js';
import { registerBillingRoutes } from './modules/billing/billingRoutes.js';
import { registerRevenueCatRestoreRoutes } from './modules/billing/revenueCatRestoreRoutes.js';
import {
  createRevenueCatSubscriberClient,
  type RevenueCatSubscriberClient
} from './modules/billing/revenueCatSubscriberClient.js';
import { registerRevenueCatWebhookRoutes } from './modules/billing/revenueCatWebhookRoutes.js';
import {
  registerPostProxyWebhookRoutes,
  type PostProxyWebhookHandlers
} from './modules/postProxy/postProxyWebhookRoutes.js';
import {
  createProviderWebhookEventStore,
  type PrismaProviderWebhookEventClient
} from './modules/postProxy/prismaProviderWebhookEventRepository.js';
import type { ProviderWebhookEventStore } from './modules/postProxy/providerWebhookEventStore.js';
import { createPostProxyClient, type PostProxyClient } from './modules/postProxy/postProxyClient.js';
import {
  createPostProxyPostSettler,
  createPostProxyPublishing,
  type PostProxyPublishing,
  type SettlePostProxyPost
} from './modules/postProxy/postProxyPublishing.js';
import { createPostProxyPostSync, type PostProxyPostSync } from './modules/postProxy/postProxyPostSync.js';
import { createPostProxyProfileWebhookHandlers } from './modules/postProxy/postProxyProfileWebhooks.js';
import {
  createInMemoryPostProxyPendingDeleteStore,
  createPrismaPostProxyPendingDeleteStore,
  type PostProxyPendingDeleteStore,
  type PrismaPostProxyPendingDeleteClient
} from './modules/postProxy/postProxyPendingDeleteStore.js';
import {
  createPostProxyScheduleGuard,
  type PostProxyScheduleGuard
} from './modules/postProxy/postProxyScheduleGuard.js';
import { createInMemoryMonthlyAddonStore, type MonthlyAddonStore } from './modules/billing/monthlyAddonStore.js';
import { createPrismaMonthlyAddonRepository, type PrismaMonthlyAddonClient } from './modules/billing/prismaMonthlyAddonRepository.js';
import {
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  type FreeWelcomeGrantStore
} from './modules/freeWelcome/freeWelcomeGrant.js';
import {
  createPrismaFreeWelcomeGrantRepository,
  type PrismaFreeWelcomeGrantClient
} from './modules/freeWelcome/prismaFreeWelcomeGrantRepository.js';
import { createRevenueCatAddonPurchaseClient, type RevenueCatAddonPurchaseClient } from './modules/billing/revenueCatAddonPurchaseClient.js';
import { registerAddonRoutes } from './modules/billing/addonRoutes.js';
import { createInMemoryExtraAccountSetStore, type ExtraAccountSetStore } from './modules/billing/extraAccountSetStore.js';
import {
  createPrismaExtraAccountSetRepository,
  type PrismaExtraAccountSetClient
} from './modules/billing/prismaExtraAccountSetRepository.js';
import {
  createExtraAccountSetMemberReader,
  registerExtraAccountSetRoutes
} from './modules/billing/extraAccountSetRoutes.js';
import { maxSocialAccountSetsWithExtras } from './modules/billing/extraAccountSetCatalog.js';
import { createExtraAccountSetRefresher } from './modules/billing/extraAccountSetReconcile.js';
import {
  createMemoryCapacitySettingsStore,
  createPrismaCapacitySettingsStore,
  type CapacitySettingsStore
} from './modules/capacity/capacitySettingsStore.js';
import {
  createMemorySalesCountsReader,
  createPlanSalesService,
  createPrismaSalesCountsReader,
  type SalesCountsReader
} from './modules/capacity/planSales.js';
import {
  createMemoryCapacityAlertSource,
  createMemoryCapacityAlertStore,
  createPrismaCapacityAlertSource,
  createPrismaCapacityAlertStore
} from './modules/capacity/capacityAlertSource.js';
import { createCapacityAlertMonitor } from './modules/capacity/capacityAlertMonitor.js';
import {
  createMemoryCapacityAlertPushStore,
  createPrismaCapacityAlertPushStore,
  type CapacityAlertPushStore
} from './modules/capacity/capacityAlertPush.js';
import { createCapacityReportReader } from './modules/capacity/capacityReportReader.js';
import type {
  AppleSignedNotificationDecoder
} from './modules/billing/storeNotificationRoutes.js';
import type { StorePurchaseVerifier } from './modules/billing/storePurchaseService.js';
import {
  type CaptionGenerator,
  createCaptionGeneratorFromConfig
} from './modules/captions/captionGeneratorFactory.js';
import { createRealClipCaptionUsageStoreFromConfig } from './modules/captions/captionUsageStoreFactory.js';
import type { RealClipCaptionUsageStore } from './modules/captions/captionUsageStore.js';
import { registerCaptionRoutes } from './modules/captions/captionRoutes.js';
import { readCaptionSlots, readContainerMemoryLimit } from './modules/captions/captionCapacity.js';
import { readCaptionTiersTakingClipLinks } from './modules/captions/captionClipLinks.js';
import {
  type RealClipCaptionProvider,
  type RealClipMediaLink,
  type RealClipMediaPart,
  createRealClipCaptionProviderFromConfig,
  isSmartCaptionModelConfigured
} from './modules/captions/realClipCaptionProvider.js';
import type { PrismaRealClipCaptionUsageClient } from './modules/captions/prismaRealClipCaptionUsageRepository.js';
import {
  postCoverUploadPolicy,
  postThumbnailUploadPolicy,
  registerPostRoutes
} from './modules/posts/postRoutes.js';
import { buildPlatformTarget, isSamePlatformTarget } from './modules/posts/platformTargets.js';
import { buildPostProxyTikTokCreatorInfo } from './modules/posts/tikTokDirectSettings.js';
import {
  createAccountSetNumberReader,
  createPrimaryAccountSetReader,
  createPostProxySocialAccountTargetResolver,
  createReminderAccountTargetResolver,
  createSocialAccountTargetResolver
} from './modules/socialConnections/socialAccountTargets.js';
import { createPostReminderNotifier } from './modules/notifications/reminderNotifier.js';
import {
  createReminderPostSettler,
  createReminderPublishing,
  type ReminderPublishing
} from './modules/reminders/reminderPublishing.js';
import { registerReminderRoutes } from './modules/reminders/reminderRoutes.js';
import type { PrismaPostClient } from './modules/posts/prismaPostRepository.js';
import {
  createInMemoryPlatformPublishStore,
  type PlatformPublishStore
} from './modules/platformPublishes/platformPublishStore.js';
import {
  type PrismaPlatformPublishClient,
  createPrismaPlatformPublishRepository
} from './modules/platformPublishes/prismaPlatformPublishRepository.js';
import { registerRetiredAiEditRoutes } from './modules/aiEdits/aiEditRetirement.js';
import { createAiEditUsageStoreFromConfig } from './modules/aiEdits/aiEditUsageStoreFactory.js';
import type { PrismaAiEditUsageClient } from './modules/aiEdits/prismaAiEditUsageRepository.js';
import {
  type FetchAudio,
  type TranscriptionProvider,
  createTranscriptionProviderFromConfig
} from './modules/transcription/transcriptionProvider.js';
import { createPostStoreFromConfig } from './modules/posts/postStoreFactory.js';
import { createPublishQueueFromConfig } from './modules/queue/publishQueueFactory.js';
import { createOwnerAwarePublishQueue } from './modules/queue/ownerAwarePublishQueue.js';
import { OwnerOperationBusyError } from './modules/account/ownerOperationQueue.js';
import { registerAgeConfirmationRoutes } from './modules/account/ageConfirmationRoutes.js';
import { createOwnerOperationRouter } from './modules/account/ownerOperationRouter.js';
import { createDeletionEvidenceSweeper } from './modules/account/deletionEvidenceRetention.js';
import { createPostMediaRetentionSweeper } from './modules/posts/postMediaRetention.js';
import { createPlatformPublisherFromConfig, createSignedVideoUrlResolver } from './workers/platformPublisherFactory.js';
import type { PlatformPublisher } from './workers/publishWorker.js';
import { createPublishScheduler } from './workers/publishScheduler.js';
import {
  allowsSubscriptionPlanOverride,
  createScheduledPublishPlanReader
} from './workers/scheduledPublishPlan.js';
import { registerPublishQueueRoutes } from './modules/queue/publishQueueRoutes.js';
import {
  MediaDownloadError,
  aiEditAudioDownloadMaxBytes,
  aiMediaDownloadMaxBytes,
  createAiMediaTooLargeError,
  readAiMediaResponseBytes,
  type AiMediaFetchOptions
} from './modules/storage/mediaDownload.js';
import type { S3VideoStorageClient, VideoStorage } from './modules/storage/videoStorage.js';
import { createVideoStorageFromConfig } from './modules/storage/videoStorageFactory.js';
import type { PrismaSubscriptionClient } from './modules/subscriptions/prismaSubscriptionRepository.js';
import { createSubscriptionStoreFromConfig } from './modules/subscriptions/subscriptionStoreFactory.js';
import { registerTemplateRoutes } from './modules/templates/templateRoutes.js';
import type { PrismaTemplateClient } from './modules/templates/prismaTemplateRepository.js';
import { createTemplateStoreFromConfig } from './modules/templates/templateStoreFactory.js';
import { registerChannelPresetRoutes } from './modules/channelPresets/channelPresetRoutes.js';
import type { PrismaChannelPresetClient } from './modules/channelPresets/prismaChannelPresetRepository.js';
import { createChannelPresetStoreFromConfig } from './modules/channelPresets/channelPresetStoreFactory.js';
import { registerCaptionStyleMemoryRoutes } from './modules/captionStyles/captionStyleMemoryRoutes.js';
import type { PrismaCaptionStyleMemoryClient } from './modules/captionStyles/prismaCaptionStyleMemoryRepository.js';
import { createCaptionStyleMemoryStoreFromConfig } from './modules/captionStyles/captionStyleMemoryStoreFactory.js';
import { registerUploadRoutes } from './modules/uploads/uploadRoutes.js';
import {
  ManagedUploadServiceError,
  createManagedUploadService,
  type ManagedUploadService
} from './modules/uploads/managedUploadService.js';
import {
  createInMemoryUploadSessionStore,
  UploadSessionConflictError,
  type UploadSessionStore
} from './modules/uploads/uploadSessionStore.js';
import {
  createPrismaUploadSessionRepository,
  type PrismaUploadSessionClient
} from './modules/uploads/prismaUploadSessionRepository.js';
import type { PrismaUserClient } from './modules/users/prismaUserRepository.js';
import { createUserStoreForPostStore } from './modules/users/userStoreFactory.js';
import type { PostStore } from './modules/posts/postStore.js';
import { createUserActivityTracker } from './modules/users/userActivityTracker.js';
import { registerDeviceRoutes } from './modules/devices/deviceRoutes.js';
import { createDeviceTokenStore } from './modules/devices/deviceTokenStoreFactory.js';
import type { PrismaDeviceTokenClient } from './modules/devices/prismaDeviceTokenRepository.js';
import { createPublishNotifier } from './modules/notifications/publishNotifier.js';
import { createPushSenderFromConfig } from './modules/notifications/pushSenderFactory.js';
import { createSocialConnectionMovedNotifier } from './modules/notifications/socialConnectionMovedNotifier.js';
import { createSocialConnectionDisconnectedNotifier } from './modules/notifications/socialConnectionDisconnectedNotifier.js';
import { createFirstCommentNotifier } from './modules/notifications/firstCommentNotifier.js';
import { createSocialAccountSetCleanupNotifier } from './modules/notifications/postProxyGroupCleanupNotifier.js';
import { createPostProxyGroupCleanupSweeper } from './modules/postProxy/postProxyGroupCleanup.js';
import { createOptionalPreviewUrlReader } from './modules/posts/optionalPreviewUrl.js';
import {
  createPostPlatformStatsReader,
  createPostStatsAccessReader,
  registerPostStatsRoutes
} from './modules/postStats/postStatsRoutes.js';
import { createInMemoryPostStatsStore, type PostStatsStore } from './modules/postStats/postStatsStore.js';
import { createPostStatsSyncSweeper } from './modules/postStats/postStatsSync.js';
import {
  createPrismaPostStatsRepository,
  type PrismaPostStatsClient
} from './modules/postStats/prismaPostStatsRepository.js';
import { createPrismaPostProxyGroupCleanupState } from './modules/postProxy/postProxyGroupCleanupState.js';
import { createPaidAccessEndReader } from './modules/postProxy/paidAccessEnd.js';
import { createPendingPlatformPostCanceller } from './modules/posts/pendingPlatformPostCanceller.js';
import {
  createPostPeerConnectClient,
  type PostPeerConnectClient
} from './modules/socialConnections/postPeerConnectClient.js';
import type { PrismaSocialConnectionClient } from './modules/socialConnections/prismaSocialConnectionRepository.js';
import { derivePostProxyNameSecret } from './modules/socialConnections/postProxyConnectionFlow.js';
import { registerSocialConnectionRoutes } from './modules/socialConnections/socialConnectionRoutes.js';
import { createPostPeerTikTokClient, TikTokPublishingError, type PostPeerTikTokClient } from './modules/socialConnections/postPeerTikTokClient.js';
import { registerTikTokPublishingOptionsRoutes } from './modules/socialConnections/tikTokPublishingOptionsRoutes.js';
import { registerPublishingReadinessRoutes } from './modules/socialConnections/publishingReadinessRoutes.js';
import {
  isSocialConnectionPlatform,
  readConnectionProvider,
  readConnectionSetNumber,
  type SocialConnectionStore
} from './modules/socialConnections/socialConnectionStore.js';
import { createSocialConnectionStore } from './modules/socialConnections/socialConnectionStoreFactory.js';
import { createSocialProviderRules } from './modules/socialConnections/socialConnectionProviders.js';
import {
  createMemberPostPublishingReader,
  createMemberPostingReader,
  freePlanPlatforms
} from './modules/socialConnections/memberPostingProvider.js';
import { createTikTokClient, type TikTokClient } from './modules/tikTok/tikTokClient.js';
import {
  createInMemoryTikTokCredentialStore,
  createPrismaTikTokCredentialStore,
  type PrismaTikTokCredentialDelegate,
  type TikTokCredentialStore
} from './modules/tikTok/tikTokCredentialStore.js';
import { readDirectTikTokCreatorInfo } from './modules/tikTok/tikTokCreatorInfo.js';
import { createSignedRangeMediaReader, type TikTokMediaReader } from './modules/tikTok/tikTokMediaReader.js';
import { createTikTokPublishing, type TikTokPublishing } from './modules/tikTok/tikTokPublishing.js';
import { createTikTokRefreshSweeper } from './modules/tikTok/tikTokRefreshSweeper.js';
import { createTikTokTokenBox } from './modules/tikTok/tikTokTokenBox.js';
import { createTikTokTokenService } from './modules/tikTok/tikTokTokenService.js';
import { createMemoryServiceIncidentStore, type ServiceIncidentStore } from './modules/serviceStatus/serviceIncident.js';
import { createPrismaServiceIncidentStore, type PrismaServiceIncidentClient } from './modules/serviceStatus/prismaServiceIncidentStore.js';
import { registerServiceStatusRoutes } from './modules/serviceStatus/serviceStatusRoutes.js';
import { registerLegalPageRoutes } from './modules/legal/legalPages.js';
import { createMemorySupportChatStore, type SupportChatStore } from './modules/supportChat/supportChat.js';
import { createPrismaSupportChatStore } from './modules/supportChat/prismaSupportChatStore.js';
import { registerSupportChatRoutes } from './modules/supportChat/supportChatRoutes.js';
import { createSupportChatAccess } from './modules/supportChat/supportChatAccess.js';
import { createSupportImageFiles } from './modules/supportChat/supportImageFiles.js';
import { createSupportImageRetentionSweeper } from './modules/supportChat/supportImageRetention.js';
import { createSupportReplyNotifier } from './modules/notifications/supportReplyNotifier.js';
import {
  createCapacityTeamNotifier,
  createPublisherRefusingTeamNotifier,
  createPublishingPausedTeamNotifier,
  createSupportTeamNotifier
} from './modules/notifications/supportTeamNotifier.js';
import type { PushSender } from './modules/notifications/pushSender.js';
import {
  cacheSupportBotSettings, createMemorySupportBotSettingsStore, createPrismaSupportBotSettingsStore, createSupportBot,
  createSupportBotScheduler, createDeviceLanguageReader, type SupportBotSettingsStore
} from './modules/supportBot/supportBot.js';
import {
  createMockSupportBotProvider, createOpenAiSupportBotProvider, type SupportBotProvider
} from './modules/supportBot/supportBotProvider.js';
import { createGeminiSupportBotProvider } from './modules/supportBot/geminiSupportBotProvider.js';
import type { SupportBotContext } from './modules/supportBot/supportBotKnowledge.js';
import { adminPublishFailure } from './modules/admin/adminPublishFailure.js';
import { createSentrySignalSource, type SentrySignalSource } from './monitoring/sentrySignals.js';
import { createProxyChainCheck } from './modules/security/proxyChainCheck.js';
import { createRateLimitMiddleware, runInOrder } from './modules/security/rateLimit.js';
import { createReadinessHandler } from './readiness.js';

type AppPrismaClient = PrismaTemplateClient &
  PrismaPostClient &
  PrismaUserClient &
  PrismaSubscriptionClient &
  PrismaAnalyticsClient &
  PrismaRealClipCaptionUsageClient &
  PrismaAiEditUsageClient &
  PrismaDeviceTokenClient &
  PrismaSocialConnectionClient &
  PrismaUploadSessionClient &
  // The shared client's $transaction is typed by the stores above.
  Partial<Omit<PrismaLinkInBioClient, '$transaction'> & PrismaLinkInBioImageClient>;

type AppOptions = {
  adminDataSource?: AdminDataSource;
  trialAccessStore?: TrialAccessStore;
  adminAccountDeletionStore?: AdminAccountDeletionStore;
  adminFirebaseVerifier?: FirebaseTokenVerifier;
  adminTestPreviewToken?: string;
  config?: ServerConfig;
  monitoringReporter?: MonitoringReporter;
  prisma?: AppPrismaClient;
  s3Client?: S3VideoStorageClient;
  r2Client?: S3VideoStorageClient;
  firebaseVerifier?: FirebaseTokenVerifier;
  accountDeletionFirebaseVerifier?: FirebaseTokenVerifier;
  firebaseCertsFetch?: FirebaseCertificatesFetch;
  // Firebase App Check (APP_CHECK_MODE). Tests inject the verifier so no
  // request reaches Google, and the recorder to read the outcomes.
  appCheckVerifier?: AppCheckVerifier;
  appCheckOutcomes?: AppCheckOutcomeRecorder;
  analyticsStore?: AnalyticsStore;
  linkInBioStore?: LinkInBioStore;
  linkInBioImageStore?: LinkInBioImageStore;
  captionGenerator?: CaptionGenerator;
  realClipCaptionUsageStore?: RealClipCaptionUsageStore;
  realClipCaptionProvider?: RealClipCaptionProvider;
  fetchClipMedia?: (videoS3Key: string, options?: AiMediaFetchOptions) => Promise<RealClipMediaPart>;
  // AI_CAPTION_MEDIA_INPUT=url: the clip as a signed link Gemini fetches itself.
  linkClipMedia?: (videoS3Key: string, options?: AiMediaFetchOptions) => Promise<RealClipMediaLink>;
  maxConcurrentAiMediaRequests?: number;
  // The container memory limit that sizes AI caption slots (tests pass a fixed one).
  readContainerMemoryLimit?: () => number | undefined;
  // How long an AI caption waits for a busy media slot (tests use 0 to refuse at once).
  aiMediaSlotWaitMs?: number;
  captionGenerationTimeoutMs?: number;
  smartCaptionGenerationTimeoutMs?: number;
  transcriptionProvider?: TranscriptionProvider;
  storePurchaseVerifier?: StorePurchaseVerifier;
  revenueCatSubscriberClient?: RevenueCatSubscriberClient;
  monthlyAddonStore?: MonthlyAddonStore;
  // Free-plan welcome grants (tests inject the memory store; the default
  // follows the database).
  freeWelcomeGrantStore?: FreeWelcomeGrantStore;
  // Paid extra account sets (tests inject the memory store).
  extraAccountSetStore?: ExtraAccountSetStore;
  // Plan sales limits: the owner's switches and the paying-member counts
  // (tests inject memory ones; defaults follow the database).
  capacitySettingsStore?: CapacitySettingsStore;
  salesCountsReader?: SalesCountsReader;
  // Which capacity alert levels are pushed to the team (tests inject memory).
  capacityAlertPushStore?: CapacityAlertPushStore;
  revenueCatAddonPurchaseClient?: RevenueCatAddonPurchaseClient;
  appleSignedNotificationDecoder?: AppleSignedNotificationDecoder;
  socialConnectionStore?: SocialConnectionStore;
  postPeerConnectClient?: PostPeerConnectClient;
  postPeerTikTokClient?: PostPeerTikTokClient;
  // PostProxy API client (tests inject the fake). Built from
  // POSTPROXY_API_KEY otherwise; connections use it with SOCIAL_PUBLISHER=postproxy.
  postProxyClient?: PostProxyClient;
  // Post stats rows (POST_STATS_SYNC); tests inject the memory store.
  postStatsStore?: PostStatsStore;
  // TIKTOK_PUBLISHER=direct: PostDee's own TikTok app (tests inject the fake)
  // and the stored TikTok tokens (the memory store's by default without a database).
  tikTokClient?: TikTokClient;
  tikTokCredentialStore?: TikTokCredentialStore;
  // Reads stored videos in ranges for TikTok uploads (tests inject one);
  // default: ranged GETs on signed storage URLs.
  tikTokMediaReader?: TikTokMediaReader;
  // PostProxy webhook receiver: de-duplication store and per-event handlers.
  // With SOCIAL_PUBLISHER=postproxy the publishing result handlers are
  // registered; injected handlers replace them (tests).
  providerWebhookEventStore?: ProviderWebhookEventStore;
  postProxyWebhookHandlers?: PostProxyWebhookHandlers;
  // PostProxy deletes owed after a failure (tests inject the memory store).
  postProxyPendingDeleteStore?: PostProxyPendingDeleteStore;
  // Tests that need posts made under another publishing mode inject the store.
  postStore?: PostStore;
  // The in-process publisher of the due-post loop (tests inject a fake);
  // built from SOCIAL_PUBLISHER otherwise.
  platformPublisher?: PlatformPublisher;
  videoStorage?: VideoStorage;
  firebaseAdminAuth?: FirebaseAdminAuth;
  accountIdentityDeleter?: AccountIdentityDeleter;
  platformPublishStore?: PlatformPublishStore;
  uploadSessionStore?: UploadSessionStore;
  managedUploadService?: ManagedUploadService;
  ownerMutationLock?: OwnerMutationCoordinator;
  serviceIncidentStore?: ServiceIncidentStore;
  supportChatStore?: SupportChatStore;
  supportPushSender?: PushSender;
  supportBotProvider?: SupportBotProvider;
  supportBotSettingsStore?: SupportBotSettingsStore;
  sentrySignalSource?: SentrySignalSource;
  now?: () => Date;
};

// The same test the auth middleware applies before it checks a token.
const carriesSignInToken = (value: string | string[] | undefined) => {
  const header = (Array.isArray(value) ? value[0] : value)?.trim();
  return header !== undefined && header.startsWith('Bearer ') && header.slice('Bearer '.length).trim().length > 0;
};

const readFileNameFromStorageKey = (videoS3Key: string) =>
  videoS3Key.split('/').filter(Boolean).at(-1) ?? 'clip.mp4';

export const createAccountAwareAuthMiddleware = ({
  authMiddleware,
  managedUploadService,
  ownerMutationLock,
  assertOwnerActive
}: {
  authMiddleware: RequestHandler;
  managedUploadService?: ManagedUploadService;
  ownerMutationLock?: OwnerMutationCoordinator;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
}): RequestHandler => {
  if (!managedUploadService && !ownerMutationLock && !assertOwnerActive) {
    return authMiddleware;
  }

  return (request, response, next) => {
    authMiddleware(request, response, (authError?: unknown) => {
      if (authError) {
        next(authError);
        return;
      }

      // Match Express's default case-insensitive, non-strict route behavior.
      // Alternate spellings must retain the same deletion/write boundary.
      const normalizedPath = request.path.toLowerCase().replace(/\/+$/, '');
      const mutatingReadRoute =
        (request.method === 'GET' || request.method === 'HEAD') &&
        (normalizedPath === '/social-connections' ||
          normalizedPath === '/billing/subscription' ||
          /^\/uploads\/[^/]+$/.test(normalizedPath));
      if (
        !mutatingReadRoute &&
        (request.method === 'GET' || request.method === 'HEAD' || request.method === 'OPTIONS')
      ) {
        next();
        return;
      }

      const authUser = readAuthUser(response.locals);

      if (!authUser) {
        next();
        return;
      }

      void (async () => {
        const releaseOwner = ownerMutationLock
          ? await ownerMutationLock.acquireMutation(authUser.id)
          : () => undefined;
        let released = false;
        const releaseOnce = () => {
          if (!released) {
            released = true;
            releaseOwner();
          }
        };

        try {
          if (ownerMutationLock && !ownerMutationLock.isActive(authUser.id)) {
            throw new ManagedUploadServiceError(
              409,
              'ACCOUNT_DELETION_IN_PROGRESS',
              'Account deletion is in progress. New mutations are disabled.'
            );
          }
          if (assertOwnerActive) {
            await assertOwnerActive(authUser.id);
          } else {
            await managedUploadService?.assertOwnerActive(authUser.id);
          }
          const originalEnd = response.end;
          response.end = function (this: typeof response, ...args: unknown[]) {
            try {
              return originalEnd.apply(this, args as never);
            } finally {
              // `close` may fire as soon as the client disconnects while an
              // async route is still writing durable state. `end` is the
              // handler completion boundary even when the socket is gone.
              releaseOnce();
            }
          } as typeof response.end;
          response.once('finish', releaseOnce);
          next();
        } catch (error) {
          releaseOnce();
          throw error;
        }
      })().catch((error: unknown) => {
        if (error instanceof ManagedUploadServiceError) {
          response.status(error.statusCode).json({
            status: 'error',
            code: error.code,
            message: error.message
          });
          return;
        }
        if (error instanceof UploadSessionConflictError) {
          response.status(409).json({ status: 'error', code: error.code, message: error.message });
          return;
        }

        next(error);
      });
    });
  };
};

const createFetchAudioFromVideoStorage =
  (videoStorage: VideoStorage): FetchAudio =>
  async ({ mediaS3Key, mediaKind }) => {
    const access = await videoStorage.createDownloadAccess(mediaS3Key);

    if (access.accessType !== 'signed-url' || !access.downloadUrl) {
      throw new Error('Signed media download access is required for real transcription');
    }

    const response = await fetch(access.downloadUrl);

    if (!response.ok) {
      throw new Error(`Media download failed with status ${response.status}`);
    }

    const responseContentType = response.headers.get('content-type');
    const normalizedContentType = responseContentType?.split(';', 1)[0]?.trim().toLowerCase();

    if (mediaKind === 'audio' && normalizedContentType !== 'audio/mp4') {
      throw new MediaDownloadError(
        'AI edit audio must use the audio/mp4 content type',
        415,
        'AI_EDIT_AUDIO_CONTENT_TYPE_INVALID'
      );
    }

    const maxBytes =
      mediaKind === 'audio' ? aiEditAudioDownloadMaxBytes : aiMediaDownloadMaxBytes;

    return {
      data: await readAiMediaResponseBytes(response, maxBytes),
      filename: readFileNameFromStorageKey(mediaS3Key),
      contentType: mediaKind === 'audio' ? 'audio/mp4' : (responseContentType ?? 'video/mp4')
    };
  };

// Opens a stored object (clip or frame) through a signed link and checks its
// content type for the caption media kind. `headers` lets a caller ask for
// one byte only.
const openAiMediaFromVideoStorage = async (
  videoStorage: VideoStorage,
  fetchImpl: typeof fetch,
  videoS3Key: string,
  mediaOptions?: AiMediaFetchOptions,
  headers?: Record<string, string>
) => {
  mediaOptions?.signal?.throwIfAborted();
  const access = await videoStorage.createDownloadAccess(videoS3Key);
  mediaOptions?.signal?.throwIfAborted();

  if (access.accessType !== 'signed-url' || !access.downloadUrl) {
    throw new Error('Signed download access is required for real-clip captioning');
  }

  const init = { ...(headers ? { headers } : {}), ...(mediaOptions?.signal ? { signal: mediaOptions.signal } : {}) };
  const response = await fetchImpl(access.downloadUrl, Object.keys(init).length > 0 ? init : undefined);

  if (!response.ok) {
    throw new Error(`Media download failed with status ${response.status}`);
  }

  const contentType = response.headers.get('content-type');

  if (mediaOptions?.kind === 'frame' && !contentType?.trim().toLowerCase().startsWith('image/')) {
    await response.body?.cancel().catch(() => undefined);
    throw new MediaDownloadError(
      'AI caption frames must be images',
      415,
      'AI_CAPTION_FRAME_INVALID'
    );
  }

  if (
    mediaOptions?.kind === 'audio' &&
    contentType?.split(';', 1)[0]?.trim().toLowerCase() !== 'audio/mp4'
  ) {
    await response.body?.cancel().catch(() => undefined);
    throw new MediaDownloadError(
      'AI caption audio must use the audio/mp4 content type',
      415,
      'AI_CAPTION_MEDIA_TYPE_INVALID'
    );
  }

  return { response, contentType, downloadUrl: access.downloadUrl };
};

// Downloads a stored object (clip or frame) as bytes + mime, for sending to a
// multimodal caption provider (Gemini).
export const createFetchMediaFromVideoStorage =
  (videoStorage: VideoStorage, fetchImpl: typeof fetch = fetch) =>
  async (videoS3Key: string, mediaOptions?: AiMediaFetchOptions): Promise<RealClipMediaPart> => {
    const { response, contentType } = await openAiMediaFromVideoStorage(videoStorage, fetchImpl, videoS3Key, mediaOptions);
    return {
      data: await readAiMediaResponseBytes(response, mediaOptions?.maxBytes, mediaOptions?.signal),
      mimeType: contentType ?? 'video/mp4'
    };
  };

// The object's total size from `Content-Range: bytes 0-0/<total>`.
const readContentRangeTotal = (value: string | null) => {
  const total = /\/(\d+)\s*$/u.exec(value ?? '')?.[1];
  return total === undefined ? undefined : Number(total);
};

// AI_CAPTION_MEDIA_INPUT=url: the clip as its signed link, for Gemini to fetch
// itself. Reads one byte to apply the same content-type and size checks as a
// download (same errors), without holding the clip.
export const createLinkMediaFromVideoStorage =
  (videoStorage: VideoStorage, fetchImpl: typeof fetch = fetch) =>
  async (videoS3Key: string, mediaOptions?: AiMediaFetchOptions): Promise<RealClipMediaLink> => {
    const { response, contentType, downloadUrl } = await openAiMediaFromVideoStorage(
      videoStorage, fetchImpl, videoS3Key, mediaOptions, { Range: 'bytes=0-0' });
    await response.body?.cancel().catch(() => undefined);
    // 206 names the total; a store that ignored the range answered 200 with
    // the full length.
    const declared = response.status === 206
      ? readContentRangeTotal(response.headers.get('content-range'))
      : Number(response.headers.get('content-length') ?? Number.NaN);
    if (declared === undefined || !Number.isFinite(declared) || declared < 0) {
      throw new Error('AI caption media size could not be read');
    }
    if (mediaOptions?.maxBytes !== undefined && declared > mediaOptions.maxBytes) {
      throw createAiMediaTooLargeError(declared);
    }
    return { uri: downloadUrl, mimeType: contentType ?? 'video/mp4', sizeBytes: declared };
  };

export const createApp = (options: AppOptions = {}) => {
  const config = options.config ?? readServerConfig();
  const app = express();

  // Two trusted hops, measured on Staging on 2026-11-15 with the "Proxy chain
  // shape" log: Render's load balancer is the socket peer and the edge network
  // adds one X-Forwarded-For entry, so the caller's address is always second
  // from the right, also when the caller forges entries (those land further
  // left). With one hop req.ip was the edge's address and address-keyed limits
  // were shared between customers. Do not change this without fresh "Proxy
  // chain shape" evidence (`resolved` must equal the `cf-connecting-ip`
  // position): too many hops lets a caller choose its own address, too few
  // shares the limits again.
  app.set('trust proxy', 2);
  app.use(createSentryRequestMiddleware(options.monitoringReporter));
  // Records which proxy hops sit in front of the API (kinds and positions
  // only), so the trusted hop count above can be verified against evidence.
  const proxyChainCheck = createProxyChainCheck();
  app.use((request, response, next) => {
    if (request.path === '/health') {
      next();
      return;
    }
    proxyChainCheck(request, response, next);
  });
  app.use(helmet());
  app.use(cors());
  // Many customers on one mobile network can share an address, so each
  // address is counted in three separate groups: anonymous API requests
  // (RATE_LIMIT_MAX_REQUESTS), requests that carry a sign-in token, and store
  // visitors (both RATE_LIMIT_ADDRESS_MAX_REQUESTS, a flood ceiling). Signed-in
  // requests also count per account once the token is checked (accountRateLimit).
  const isPublicStorePage = createPublicStorePageMatcher(config.publicStoreLinkBaseUrl);
  const readGlobalGroup = (request: express.Request) =>
    isPublicStorePage(request) ? 'store-page' : carriesSignInToken(request.headers.authorization) ? 'signed-in' : 'address';
  const globalBuckets = { address: 'global', 'signed-in': 'global-signed-in', 'store-page': 'global-store-page' } as const;
  app.use(
    rateLimit({
      windowMs: config.rateLimitWindowMs,
      limit: (request) => readGlobalGroup(request) === 'address'
        ? config.rateLimitMaxRequests : config.rateLimitAddressMaxRequests,
      keyGenerator: (request) =>
        `${readGlobalGroup(request)}:${ipKeyGenerator(request.ip || request.socket.remoteAddress || 'unknown-client')}`,
      standardHeaders: true,
      legacyHeaders: false,
      skip: (request) => request.path === '/health',
      handler: (request, response) => {
        // Report only the first refusal of an address's window, so a flood
        // cannot flood the log. The line never carries the address.
        const limitInfo = (request as AugmentedRequest).rateLimit;
        if (limitInfo && limitInfo.used === limitInfo.limit + 1) {
          console.warn('Rate limit trace', JSON.stringify({
            bucket: globalBuckets[readGlobalGroup(request)],
            keyedBy: 'address',
            limit: limitInfo.limit,
            windowSeconds: Math.round(config.rateLimitWindowMs / 1000)
          }));
        }
        response.status(429).json({
          status: 'error',
          code: 'RATE_LIMITED',
          message: 'Too many requests. Please try again shortly.'
        });
      }
    })
  );
  app.use(
    express.json({
      limit: '1mb',
      verify: (request, _response, buffer) => {
        (request as express.Request & { rawBody?: string }).rawBody = buffer.toString('utf8');
      }
    })
  );

  // Off unless PUBLIC_STORE_LINK_BASE_URL is set: then that host serves only
  // store pages (/<slug>) and their assets, and the API host is unchanged.
  if (config.publicStoreLinkBaseUrl) {
    app.use(createPublicStoreLinkHostRouter(config.publicStoreLinkBaseUrl));
  }

  app.get('/health', (_request, response) => {
    response.json({
      status: 'ok',
      service: 'postdee-api'
    });
  });

  let router = express.Router();
  const ownerMutationLock = options.ownerMutationLock ?? createOwnerMutationLock();
  const accountRateLimit = createRateLimitMiddleware({
    bucket: 'account',
    windowMs: config.rateLimitWindowMs,
    maxRequests: config.rateLimitMaxRequests
  });
  const authRateLimit = createRateLimitMiddleware({
    bucket: 'auth',
    windowMs: 10 * 60 * 1000,
    maxRequests: 30
  });
  // Retired AI editing keeps its own address-keyed limit in front of the 410
  // answer, separate from AI captions.
  const aiEditRateLimit = createRateLimitMiddleware({
    bucket: 'ai-edits',
    windowMs: 60 * 60 * 1000,
    maxRequests: 60
  });
  // The limits below run after sign-in and count per account. They are sized
  // to real use: one AI caption with frames uploads up to 11 files at three
  // /uploads requests each.
  const uploadRateLimit = createRateLimitMiddleware({
    bucket: 'uploads',
    windowMs: 60 * 60 * 1000,
    maxRequests: 1200
  });
  const profileImageRateLimit = createRateLimitMiddleware({
    bucket: 'profile-images',
    windowMs: 60 * 60 * 1000,
    maxRequests: 60
  });
  const isRead = (request: express.Request) => request.method === 'GET' || request.method === 'HEAD';
  // Reading the caption quota costs nothing, so only generation counts. A
  // seller's cancel is free too: refusing it would turn a paid cancel into a
  // closed connection, which is refunded.
  const isCaptionCancel = (request: express.Request) =>
    request.method === 'POST' && request.path.toLowerCase().replace(/\/+$/, '') === '/captions/generate-from-clip/cancel';
  const aiRateLimit = createRateLimitMiddleware({
    bucket: 'ai',
    windowMs: 60 * 60 * 1000,
    maxRequests: 60,
    counts: (request) => !isRead(request) && !isCaptionCancel(request)
  });
  // The app re-reads connection state on every open of the create-post screen
  // and every return from a connect page, so reads get their own, larger
  // limit and cannot use up the limit for connecting or refreshing accounts.
  const socialConnectionWriteRateLimit = createRateLimitMiddleware({
    bucket: 'social-connections',
    windowMs: 10 * 60 * 1000,
    maxRequests: 30,
    counts: (request) => !isRead(request)
  });
  const socialConnectionReadRateLimit = createRateLimitMiddleware({
    bucket: 'social-connections-read',
    windowMs: 10 * 60 * 1000,
    maxRequests: 120,
    counts: isRead
  });
  const revenueCatResyncRateLimit = createRateLimitMiddleware({
    bucket: 'revenuecat-resync',
    windowMs: 10 * 60 * 1000,
    maxRequests: 10
  });
  if (config.adminConsole && (!config.trialAccessEnabled || config.authProvider !== 'firebase')) {
    throw new Error('Administrator access requires Firebase and enabled trial access');
  }
  if ((config.adminConsole || config.authProvider === 'firebase') && config.firebaseServiceAccountJson &&
      JSON.parse(config.firebaseServiceAccountJson).project_id !== config.firebaseProjectId) {
    throw new Error('Firebase service account must match the API Firebase project');
  }
  // Whenever an Admin key is available, verify tokens through Firebase Admin so
  // revoked or disabled accounts are rejected, not only when deletion is on.
  const shouldCreateFirebaseAdminAuth = Boolean(config.adminConsole) ||
    (config.authProvider === 'firebase' && !options.firebaseVerifier) ||
    (config.firebaseAuthDeleteEnabled && (!options.firebaseVerifier || !options.accountIdentityDeleter));
  const firebaseAdminAuth =
    options.firebaseAdminAuth ??
    (shouldCreateFirebaseAdminAuth && config.firebaseServiceAccountJson
      ? createFirebaseAdminAuth({
          serviceAccountJson: config.firebaseServiceAccountJson
        })
      : undefined);
  const firebaseVerifier =
    options.firebaseVerifier ??
    (firebaseAdminAuth
      ? createFirebaseAdminTokenVerifier(firebaseAdminAuth)
      : createFirebaseTokenVerifierFromConfig({
          config,
          fetchCertificates: options.firebaseCertsFetch
        }));
  // Records User.lastActiveAt once per UTC day after a signed-in response has
  // finished. userStore is created below; it is read only after a response.
  const userActivityTracker = createUserActivityTracker({
    recordActivity: (userId, at) => userStore.recordActivity?.(userId, at) ?? Promise.resolve(false),
    isOwnerActive: (ownerId) => ownerMutationLock.isActive(ownerId),
    now: options.now
  });
  // Firebase App Check runs right after the sign-in check and before the
  // account limit, so only signed-in routes get it: never account deletion
  // (its own middleware below), webhooks, public pages or the admin console.
  // Off (the default) adds nothing to the chain.
  const appCheckMode = config.appCheckMode ?? 'off';
  let appCheckMiddleware: RequestHandler | undefined;
  if (appCheckMode !== 'off') {
    if (!options.appCheckVerifier && !config.firebaseServiceAccountJson) {
      throw new Error(`FIREBASE_SERVICE_ACCOUNT_JSON is required when APP_CHECK_MODE=${appCheckMode}`);
    }
    const appCheckOutcomes = options.appCheckOutcomes ?? createAppCheckOutcomeRecorder();
    // Outcome totals since start, for a later admin view.
    app.locals.appCheckOutcomes = appCheckOutcomes;
    appCheckMiddleware = createAppCheckMiddleware({
      mode: appCheckMode,
      verifier: options.appCheckVerifier ?? createFirebaseAppCheckVerifier({
        serviceAccountJson: config.firebaseServiceAccountJson!,
        allowedAppIds: config.appCheckAllowedAppIds ?? []
      }),
      recorder: appCheckOutcomes
    });
  }
  // Every signed-in request also counts against its own account, so customers
  // who share an address no longer share one limit.
  const authMiddleware = runInOrder(createAuthMiddlewareFromConfig({
    config,
    firebaseVerifier
  }), ...(appCheckMiddleware ? [appCheckMiddleware] : []), accountRateLimit, userActivityTracker.middleware);
  const accountDeletionFirebaseVerifier =
    options.accountDeletionFirebaseVerifier ??
    (firebaseAdminAuth
      ? createFirebaseAdminTokenVerifier(firebaseAdminAuth, {
          allowDeletedIdentityRetry: true
        })
      : firebaseVerifier);
  const accountDeletionAuthMiddleware = createAuthMiddlewareFromConfig({
    config,
    firebaseVerifier: accountDeletionFirebaseVerifier
  });
  const requiresPrismaClient =
    (config.trialAccessEnabled && !options.trialAccessStore) ||
    config.templateStore === 'prisma' ||
    config.postStore === 'prisma' ||
    config.subscriptionStore === 'prisma' ||
    config.analyticsStore === 'prisma' ||
    config.captionUsageStore === 'prisma' ||
    config.aiEditUsageStore === 'prisma' ||
    (config.uploadProtocolMode !== 'legacy' &&
      !options.managedUploadService &&
      !options.uploadSessionStore);
  const prismaClient =
    options.prisma ??
    (requiresPrismaClient
      ? createPrismaClient({
          databaseUrl: config.databaseUrl,
          connectionLimit: config.databaseConnectionLimit
        })
      : undefined);
  // The owner tombstone must remain available even with legacy uploads.
  const uploadSessionStore =
    options.uploadSessionStore ??
    (prismaClient
      ? createPrismaUploadSessionRepository({ prisma: prismaClient as unknown as PrismaUploadSessionClient })
      : createInMemoryUploadSessionStore());
  const runWithActiveOwner = uploadSessionStore.runWithActiveOwner;
  const runWithOwnerLifetime = uploadSessionStore.runWithOwnerLifetime;
  router = createOwnerOperationRouter(router, runWithOwnerLifetime);
  const monthlyAddonStore = options.monthlyAddonStore ?? (prismaClient
    ? createPrismaMonthlyAddonRepository({ prisma: prismaClient as unknown as PrismaMonthlyAddonClient })
    : createInMemoryMonthlyAddonStore({ runWithActiveOwner }));
  // Basic's one-time welcome grant, shared by billing status, posts and AI
  // captions. Durable whenever a database is configured. The phone code is
  // keyed by a subkey of the RevenueCat webhook secret (required in
  // production), with a fixed development key without it.
  const freeWelcomeGrantStore = options.freeWelcomeGrantStore ?? (prismaClient
    ? createPrismaFreeWelcomeGrantRepository({ prisma: prismaClient as unknown as PrismaFreeWelcomeGrantClient })
    : createInMemoryFreeWelcomeGrantStore());
  const freeWelcome = createFreeWelcomeService({
    store: freeWelcomeGrantStore,
    phoneKeySecret: config.revenueCatWebhookAuthToken
  });
  const postStore = options.postStore ?? createPostStoreFromConfig({
    config,
    prisma: prismaClient as unknown as PrismaPostClient | undefined,
    runWithActiveOwner,
    monthlyAddonStore
  });
  const userStore = createUserStoreForPostStore({
    config,
    prisma: prismaClient,
    runWithActiveOwner
  });
  const trialAccessStore = config.trialAccessEnabled
    ? options.trialAccessStore ?? createPrismaTrialAccessStore(prismaClient as unknown as PrismaClient, options.now)
    : undefined;
  const subscriptionStore = createSubscriptionStoreFromConfig({
    config,
    prisma: prismaClient,
    runWithActiveOwner,
    trialStore: trialAccessStore,
    now: options.now
  });
  // Plan sales limits (admin "capacity and sales" page): one settings store
  // and one per-process service that caches the settings and paying-member
  // counts. No saved row means every plan is open, as before. Counts come
  // from the Subscription table only when purchases are stored there; the
  // memory subscription store cannot list plans, so without it they are 0.
  const capacitySettingsStore = options.capacitySettingsStore ?? (prismaClient
    ? createPrismaCapacitySettingsStore(prismaClient as unknown as PrismaClient, options.now)
    : createMemoryCapacitySettingsStore({ now: options.now }));
  const planSales = createPlanSalesService({
    settings: capacitySettingsStore,
    readCounts: options.salesCountsReader ?? (config.subscriptionStore === 'prisma' && prismaClient
      ? createPrismaSalesCountsReader(prismaClient as unknown as PrismaClient)
      : createMemorySalesCountsReader()),
    ...(options.now ? { now: options.now } : {})
  });
  // Paid extra account sets (SOCIAL_EXTRA_SETS_ENABLED). The member reader
  // gives every call site the same set limit: the plan's sets plus counted
  // bought sets. With the switch off it reads nothing new and every limit is
  // the plan's, as before. Eligibility also follows the extra-sets sales switch.
  const extraAccountSetStore = options.extraAccountSetStore ?? (prismaClient
    ? createPrismaExtraAccountSetRepository({ prisma: prismaClient as unknown as PrismaExtraAccountSetClient })
    : createInMemoryExtraAccountSetStore({ runWithActiveOwner }));
  const extraAccountSets = createExtraAccountSetMemberReader({
    config, store: extraAccountSetStore, subscriptionStore, planSales, ...(options.now ? { now: options.now } : {})
  });
  const readOwnerAccountSetLimit = extraAccountSets.enabled ? extraAccountSets.allowanceReader.readLimit : undefined;
  // Scheduled publishing (PostProxy outbox and schedule guard, direct TikTok,
  // the in-process publisher): a renewing add-on keeps counting for 24 hours
  // past its access end while RevenueCat's renewal is late. Routes keep the
  // limit above.
  const readScheduledPublishAccountSetLimit = extraAccountSets.enabled
    ? extraAccountSets.allowanceReader.readScheduledPublishLimit
    : undefined;
  const accountSetMax = extraAccountSets.enabled ? maxSocialAccountSetsWithExtras : undefined;
  const publishQueue = createOwnerAwarePublishQueue(createPublishQueueFromConfig({ config }), runWithActiveOwner);
  const platformPublishStore =
    options.platformPublishStore ??
    (config.postStore === 'prisma' && prismaClient
      ? createPrismaPlatformPublishRepository({
          prisma: prismaClient as unknown as PrismaPlatformPublishClient
        })
      // Reminder posts: the memory store claims the post through the memory
      // post store (the Prisma store does it in one statement).
      : createInMemoryPlatformPublishStore(
          postStore.claimReminderPost ? { claimReminderPost: postStore.claimReminderPost } : {}
        ));
  const socialConnectionStore =
    options.socialConnectionStore ??
    createSocialConnectionStore({
      prisma: prismaClient
        ? (prismaClient as unknown as PrismaSocialConnectionClient)
        : undefined
    });
  const captionGenerator =
    options.captionGenerator ?? createCaptionGeneratorFromConfig({ config });
  const postPeerTikTokClient = options.postPeerTikTokClient ?? createPostPeerTikTokClient({
    apiKey: config.postPeerApiKey, baseUrl: config.postPeerApiBaseUrl
  });
  // SOCIAL_PUBLISHER=postproxy connects accounts and publishes through
  // PostProxy, which holds the schedule (see postProxyPublishing.ts).
  const postProxyMode = config.socialPublisher === 'postproxy';
  // Any mode with a key gets a client, so account deletion can still remove
  // groups made while PostProxy was active (a rollback to PostPeer).
  const postProxyClient = options.postProxyClient ?? (config.postProxyApiKey
    ? createPostProxyClient({ apiKey: config.postProxyApiKey, baseUrl: config.postProxyApiBaseUrl })
    : undefined);
  if (postProxyMode && (!postProxyClient || !config.postProxyApiKey || !config.publicApiBaseUrl)) {
    throw new Error('SOCIAL_PUBLISHER=postproxy requires POSTPROXY_API_KEY and PUBLIC_API_BASE_URL');
  }
  // Post stats on Home for paid plans (POST_STATS_SYNC=on, PostProxy only).
  // Off: the routes answer NOT_ENABLED, post detail has no stats, no sync.
  const postStatsEnabled = config.postStatsSync === 'on' && postProxyMode;
  const postStatsStore = options.postStatsStore ?? (config.postStore === 'prisma' && prismaClient
    ? createPrismaPostStatsRepository({ prisma: prismaClient as unknown as PrismaPostStatsClient })
    : createInMemoryPostStatsStore());
  const readPostStatsAccess = createPostStatsAccessReader({ enabled: postStatsEnabled, subscriptionStore });
  // SOCIAL_FREE_PLAN_PUBLISHER=postpeer (postproxy mode only, checked in
  // env.ts): free members connect and post through PostPeer, paid members
  // through PostProxy (memberPostingProvider.ts). Both pipelines run in this
  // process. Off: every member uses PostProxy, exactly as before.
  const freePlanOnPostPeer = postProxyMode && config.socialFreePlanPublisher === 'postpeer';
  const memberPosting = freePlanOnPostPeer
    ? createMemberPostingReader({ readPlan: (authUser) => subscriptionStore.getPlan(authUser), store: socialConnectionStore })
    : undefined;
  const readMemberProvider = memberPosting
    ? async (authUser: AuthUser) => (await memberPosting.read(authUser)).provider
    : undefined;
  // TIKTOK_PUBLISHER=direct: TikTok connects through PostDee's own TikTok app
  // (the other platforms stay on PostProxy). Built only in that mode, so the
  // default postproxy mode never creates a TikTok client or token key.
  const tikTokDirect = (() => {
    if (config.tikTokPublisher !== 'direct') return undefined;
    if (!postProxyMode || !config.tikTokClientKey || !config.tikTokClientSecret || !config.tikTokTokenKey ||
        !config.tikTokRedirectUri) {
      throw new Error('TIKTOK_PUBLISHER=direct requires SOCIAL_PUBLISHER=postproxy and every TIKTOK_* key');
    }
    const client = options.tikTokClient ?? createTikTokClient({
      clientKey: config.tikTokClientKey, clientSecret: config.tikTokClientSecret, redirectUri: config.tikTokRedirectUri
    });
    const tokenBox = createTikTokTokenBox({ key: config.tikTokTokenKey });
    // Stored with the connections: the database's table, or the memory
    // social connection store's own map.
    const credentials = options.tikTokCredentialStore ?? (!options.socialConnectionStore && prismaClient
      ? createPrismaTikTokCredentialStore({
          prisma: prismaClient as unknown as { tikTokCredential: PrismaTikTokCredentialDelegate }
        })
      : createInMemoryTikTokCredentialStore({ socialConnectionStore }));
    const tokens = createTikTokTokenService({ client, tokenBox, credentials, ...(options.now ? { now: options.now } : {}) });
    return { client, tokenBox, credentials, tokens, rules: createSocialProviderRules({ tikTokDirect: true, tikTokCredentials: credentials }) };
  })();
  // Which provider can post for each platform in postproxy mode.
  const socialProviderRules = tikTokDirect?.rules ?? createSocialProviderRules();
  // Settles PostProxy posts cancelled by a hook or the schedule guard (post
  // status and the one push). Created on first use: the push sender below is
  // built lazily too.
  let postProxySettler: SettlePostProxyPost | undefined;
  const settlePostProxyPost: SettlePostProxyPost = (postId, userId) =>
    (postProxySettler ??= createPostProxyPostSettler({
      postStore,
      platformPublishStore,
      notifier: readPublishNotifier(),
      onPostSettled: async (settledPostId) => { await publishQueue.remove(settledPostId); }
    }))(postId, userId);
  // PostProxy deletes owed after a failure (any mode with a client), retried
  // by the PostProxy outbox until PostProxy confirms.
  const postProxyPendingDeletes: PostProxyPendingDeleteStore | undefined = postProxyClient
    ? options.postProxyPendingDeleteStore ?? (prismaClient
      ? createPrismaPostProxyPendingDeleteStore(prismaClient as unknown as PrismaPostProxyPendingDeleteClient)
      : createInMemoryPostProxyPendingDeleteStore())
    : undefined;
  // Keeps PostProxy's copy of a PostProxy post in step with caption edits,
  // reschedules, publish now, cancels and account changes. Any mode with a
  // client gets it, so PostProxy posts stay in step after a rollback too.
  const postProxyPostSync: PostProxyPostSync | undefined = postProxyClient && platformPublishStore.provider
    ? createPostProxyPostSync({
        client: postProxyClient, platformPublishStore, settlePost: settlePostProxyPost,
        ...(postProxyPendingDeletes ? { pendingDeletes: postProxyPendingDeletes } : {}),
        now: options.now
      })
    : undefined;
  const realClipCaptionUsageStore =
    options.realClipCaptionUsageStore ??
    createRealClipCaptionUsageStoreFromConfig({
      config,
      monthlyAddonStore,
      runWithActiveOwner,
      prisma: prismaClient as unknown as PrismaRealClipCaptionUsageClient | undefined
    });
  const videoStorage =
    options.videoStorage ??
    createVideoStorageFromConfig({
      config,
      s3Client: options.s3Client,
      r2Client: options.r2Client
    });
  const managedUploadService =
    options.managedUploadService ??
    (videoStorage.multipart
      ? createManagedUploadService({
          storage: videoStorage.multipart,
          store: uploadSessionStore,
          partSizeBytes: config.multipartUploadPartSizeBytes,
          sessionExpiresSeconds: config.multipartUploadSessionExpiresSeconds
        })
      : undefined);

  if (config.uploadProtocolMode !== 'legacy' && !managedUploadService) {
    throw new Error(
      'UPLOAD_PROTOCOL_MODE requires multipart-capable object storage'
    );
  }
  const assertOwnerActive = async (ownerId: string) => {
    if (!ownerMutationLock.isActive(ownerId)) {
      throw new ManagedUploadServiceError(
        409,
        'ACCOUNT_DELETION_IN_PROGRESS',
        'Account deletion is in progress. New mutations are disabled.'
      );
    }
    await uploadSessionStore.assertOwnerActive(ownerId);
    await managedUploadService?.assertOwnerActive(ownerId);
  };
  const accountAwareAuthMiddleware = createAccountAwareAuthMiddleware({
    authMiddleware,
    managedUploadService,
    ownerMutationLock,
    assertOwnerActive
  });
  // Signed-in limiters run after the token check, so they count per account,
  // and before the account lock and active check, so a refused request does no account work.
  const accountAwareAuthWithLimits = (...limiters: RequestHandler[]) => createAccountAwareAuthMiddleware({
    authMiddleware: runInOrder(authMiddleware, ...limiters),
    managedUploadService, ownerMutationLock, assertOwnerActive
  });
  const transcriptionProvider =
    options.transcriptionProvider ??
    createTranscriptionProviderFromConfig({
      config,
      fetchAudio: createFetchAudioFromVideoStorage(videoStorage)
    });
  const templateStore = createTemplateStoreFromConfig({
    config,
    prisma: prismaClient
  });
  // Shares TEMPLATE_STORE, so requiresPrismaClient above already covers it.
  const channelPresetStore = createChannelPresetStoreFromConfig({
    config,
    prisma: prismaClient as unknown as PrismaChannelPresetClient | undefined,
    now: options.now
  });
  // Also shares TEMPLATE_STORE.
  const captionStyleMemoryStore = createCaptionStyleMemoryStoreFromConfig({
    config,
    prisma: prismaClient as unknown as PrismaCaptionStyleMemoryClient | undefined,
    now: options.now
  });
  const analyticsStore =
    options.analyticsStore ??
    createAnalyticsStoreFromConfig({
      config,
      prisma: prismaClient as unknown as PrismaAnalyticsClient | undefined
    });
  // Public store pages read through a short cache that every write through
  // this store clears (see publicStoreCache.ts).
  const linkInBioStore = withPublishedPageCache(options.linkInBioStore ?? createLinkInBioStoreFromConfig({
    config,
    prisma: prismaClient as unknown as Partial<PrismaLinkInBioClient> | undefined,
    now: options.now
  }));
  const linkInBioImageStore = options.linkInBioImageStore ?? createLinkInBioImageStoreFromConfig({
    postStore: config.postStore,
    prisma: prismaClient as unknown as Partial<PrismaLinkInBioImageClient> | undefined
  });
  const linkInBioImages = createLinkInBioImageService({
    store: linkInBioImageStore, storage: videoStorage, profiles: linkInBioStore, now: options.now
  });
  router.use('/auth', authRateLimit);
  router.use('/ai-edits', aiEditRateLimit);

  registerAuthRoutes(router, accountAwareAuthMiddleware);
  registerUploadRoutes(router, accountAwareAuthWithLimits(uploadRateLimit), videoStorage, {
    uploadMaxSizeBytes: config.uploadMaxSizeBytes,
    uploadProtocolMode: config.uploadProtocolMode,
    managedUploadService
  });
  const fetchClipMedia =
    options.fetchClipMedia ?? createFetchMediaFromVideoStorage(videoStorage);
  // AI_CAPTION_MAX_CONCURRENT, or sized from this instance's memory; the
  // server logs it at startup.
  const aiCaptionCapacity = readCaptionSlots({
    configured: config.aiCaptionMaxConcurrent,
    memoryLimitBytes: (options.readContainerMemoryLimit ?? readContainerMemoryLimit)()
  });
  app.locals.aiCaptionCapacity = aiCaptionCapacity;
  const linkClipMedia =
    options.linkClipMedia ?? createLinkMediaFromVideoStorage(videoStorage);
  registerCaptionRoutes(
    router,
    captionGenerator,
    accountAwareAuthWithLimits(aiRateLimit),
    subscriptionStore,
    transcriptionProvider,
    realClipCaptionUsageStore,
    options.realClipCaptionProvider ??
      createRealClipCaptionProviderFromConfig({
        config,
        // One report per request whose primary model stalled or failed. The
        // event carries model names and the error only, never media or text.
        onBackupStarted: ({ reason, model, backupModel, error }) => reportMonitoringError(
          error ?? new Error(`Caption primary ${model} passed the hedge delay; started ${backupModel}`),
          { operation: `captions.provider.backup.${reason}` }
        )
      }),
    fetchClipMedia,
    videoStorage.deleteVideo,
    userStore,
    {
      monthlyAddonStore,
      billingAddonsEnabled: config.billingAddonsEnabled,
      now: options.now,
      maxConcurrentMediaRequests: options.maxConcurrentAiMediaRequests ?? aiCaptionCapacity.slots,
      // Off (inline) unless AI_CAPTION_MEDIA_INPUT=url, and then only for
      // tiers whose primary model reads links quickly (Smart on Gemini 3;
      // Standard on 2.5 keeps downloading the clip).
      ...(config.aiCaptionMediaInput === 'url'
        ? { linkClipMedia, linkClipTiers: readCaptionTiersTakingClipLinks(config) }
        : {}),
      mediaSlotWaitMs: options.aiMediaSlotWaitMs,
      captionGenerationTimeoutMs: options.captionGenerationTimeoutMs ?? config.captionGenerationTimeoutMs,
      smartCaptionGenerationTimeoutMs: options.smartCaptionGenerationTimeoutMs ?? config.captionSmartGenerationTimeoutMs,
      // Smart is offered only with a configured Smart model ("none" hides it).
      smartCaptionsEnabled: config.aiCaptionSmartEnabled &&
        isSmartCaptionModelConfigured(config.geminiCaptionSmartModel),
      freeWelcome,
      postStore
    }
  );
  // Account deletion still clears historical AI-edit usage rows.
  const aiEditUsageStore = createAiEditUsageStoreFromConfig({
    config,
    prisma: prismaClient
  });
  // AI video editing was removed from the app. Answer every legacy route
  // without reaching paid transcription or planning providers.
  registerRetiredAiEditRoutes(router);
  // Short-lived links to stored files, for the post list, post detail and
  // the post stats list.
  const createMediaDownloadUrl = async (storageKey: string) => {
    const access = await videoStorage.createDownloadAccess(storageKey);
    return access.accessType === 'signed-url' ? access.downloadUrl : undefined;
  };
  registerPostRoutes(
    router,
    postStore,
    publishQueue,
    accountAwareAuthMiddleware,
    userStore,
    subscriptionStore,
    platformPublishStore,
    {
      allowSubscriptionPlanOverride: allowsSubscriptionPlanOverride(config),
      monthlyAddonStore,
      billingAddonsEnabled: config.billingAddonsEnabled,
      socialPublishingEnabled: config.socialPublisher !== 'disabled',
      tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
      socialMultiAccountEnabled: config.socialMultiAccountEnabled === true,
      ...(readOwnerAccountSetLimit ? { readSocialAccountSetLimit: readOwnerAccountSetLimit } : {}),
      ...(accountSetMax ? { socialAccountSetMax: accountSetMax } : {}),
      assertOwnerActive,
      runWithOwnerLifetime,
      resolvePlatformTarget:
        config.socialPublisher === 'postpeer'
          ? createSocialAccountTargetResolver(socialConnectionStore)
          : postProxyMode
            ? createPostProxySocialAccountTargetResolver(socialConnectionStore, socialProviderRules)
            : undefined,
      ...(postProxyMode ? { publishProvider: 'POSTPROXY' as const } : {}),
      // The free plan on PostPeer: the member's provider picks both per post.
      ...(freePlanOnPostPeer ? { readMemberPublishing: createMemberPostPublishingReader(socialConnectionStore) } : {}),
      ...(postProxyPostSync ? { postProxyPostSync } : {}),
      ...(postStatsEnabled
        ? { readPostPlatformStats: createPostPlatformStatsReader({ readAccess: readPostStatsAccess, store: postStatsStore }) }
        : {}),
      // Direct TikTok accounts' rows go to PostDee's own TikTok runner.
      ...(tikTokDirect ? { tikTokDirectDelivery: true } : {}),
      // The daily per-platform limit answer names the account set.
      readAccountSetNumber: async ({ userId, platform, accountId }) => {
        if (!isSocialConnectionPlatform(platform)) return undefined;
        const connection = (await socialConnectionStore.listConnections({ userId, platform }))
          .find((account) => account.postPeerAccountId === accountId);
        return connection ? readConnectionSetNumber(connection) : undefined;
      },
      // Post answers and new posts name the account set (per-account calendar).
      readAccountSetNumbers: createAccountSetNumberReader(socialConnectionStore),
      // Basic's post allowance.
      freeWelcome,
      // Reminder platforms: detected whatever the switch, so a post to one
      // is refused clearly while REMINDER_CHANNELS is off.
      reminderChannels: {
        enabled: config.reminderChannels === 'on',
        resolvePlatformTarget: createReminderAccountTargetResolver(socialConnectionStore)
      },
      resolveTikTokCreatorInfo: async ({ userId, target }) => {
        // The TikTok account this post is bound to, in any account set.
        const connection = (await socialConnectionStore.listConnections({ userId, platform: 'TIKTOK' }))
          .find((account) => account.postPeerAccountId === target.accountId);
        if (!connection || !isSamePlatformTarget(target, buildPlatformTarget(connection))) {
          throw new TikTokPublishingError(
            'TIKTOK_CONNECTION_CHANGED', 409, 'The connected TikTok account changed. Review the post again.'
          );
        }
        // A direct TikTok account: TikTok's own creator info (SELF_ONLY until
        // the app is audited), as the publishing-options route answers.
        if (tikTokDirect && readConnectionProvider(connection) === 'TIKTOK') {
          return readDirectTikTokCreatorInfo({
            tokens: tikTokDirect.tokens, client: tikTokDirect.client, appAudited: config.tikTokAppAudited === true
          }, connection);
        }
        // PostProxy has no creator info and PostPeer is never asked in this
        // mode: the fixed public-only options of its TikTok accounts. With
        // the free plan on PostPeer a PostPeer account asks PostPeer.
        if (postProxyMode && !(freePlanOnPostPeer && readConnectionProvider(connection) === 'POSTPEER')) {
          return buildPostProxyTikTokCreatorInfo(connection.displayName, { privateOnly: config.postProxyTikTokPrivateOnly });
        }
        return postPeerTikTokClient.getCreatorInfo({ accountId: connection.postPeerAccountId });
      },
      assertUploadReady: managedUploadService
        ? (ownerId, videoS3Key) =>
            managedUploadService.assertReadyForUse(ownerId, videoS3Key, {
              allowLegacy: config.uploadProtocolMode !== 'multipart'
            })
        : undefined,
      assertCoverUploadReady: managedUploadService
        ? (ownerId, coverImageS3Key) =>
            managedUploadService.assertReadyForUse(ownerId, coverImageS3Key, {
              allowLegacy: config.uploadProtocolMode === 'legacy',
              acceptedContentTypes: postCoverUploadPolicy.acceptedContentTypes,
              maxSizeBytes: postCoverUploadPolicy.maxSizeBytes
            })
        : undefined,
      assertThumbnailUploadReady: managedUploadService
        ? (ownerId, thumbnailS3Key) =>
            managedUploadService.assertReadyForUse(ownerId, thumbnailS3Key, {
              allowLegacy: config.uploadProtocolMode === 'legacy',
              acceptedContentTypes: postThumbnailUploadPolicy.acceptedContentTypes,
              maxSizeBytes: postThumbnailUploadPolicy.maxSizeBytes
            })
        : undefined,
      createMediaDownloadUrl,
      now: options.now
    }
  );
  registerPublishQueueRoutes(router, accountAwareAuthMiddleware, publishQueue);
  registerTemplateRoutes(router, accountAwareAuthMiddleware, templateStore, userStore);
  registerChannelPresetRoutes(router, accountAwareAuthMiddleware, channelPresetStore, userStore);
  registerCaptionStyleMemoryRoutes(router, accountAwareAuthMiddleware, captionStyleMemoryStore, userStore);
  registerLinkInBioRoutes(router, accountAwareAuthMiddleware, linkInBioStore, userStore, {
    subscriptionStore,
    withImageMutation: linkInBioImages.withOwnerLock,
    validateImages: linkInBioImages.validateImages,
    releasePublicationGuards: linkInBioImages.releasePublicationGuards,
    onPublished: async (userId) => linkInBioImages.prune(userId),
    publicStoreLinkBaseUrl: config.publicStoreLinkBaseUrl
  });
  registerLinkInBioImageRoutes(router, accountAwareAuthMiddleware, linkInBioImages, linkInBioStore, userStore, profileImageRateLimit);
  registerAnalyticsRoutes(
    router,
    accountAwareAuthMiddleware,
    subscriptionStore,
    analyticsStore
  );
  registerPostStatsRoutes(router, accountAwareAuthMiddleware, {
    readAccess: readPostStatsAccess,
    store: postStatsStore,
    // `?accountSet=`: posts stored without a set count in the primary set.
    readPrimaryAccountSet: createPrimaryAccountSetReader(socialConnectionStore),
    // Each listed post's server still as `thumbnailUrl`.
    createPreviewUrl: createOptionalPreviewUrlReader(createMediaDownloadUrl),
    ...(options.now ? { now: options.now } : {})
  });
  registerBillingRoutes(
    router,
    accountAwareAuthMiddleware,
    userStore,
    subscriptionStore,
    postStore,
    {
      config,
      monthlyAddonStore,
      billingAddonsEnabled: config.billingAddonsEnabled,
      realClipCaptionUsageStore,
      storePurchaseVerifier: options.storePurchaseVerifier,
      now: options.now,
      appleSignedNotificationDecoder: options.appleSignedNotificationDecoder,
      ...(extraAccountSets.enabled ? { readExtraAccountSets: extraAccountSets.read } : {}),
      ...(freePlanOnPostPeer ? { freePlanPlatforms } : {}),
      // `planSales` on the subscription answer and the purchase-readiness check.
      planSales,
      // `freeWelcome` and Basic's legacy allowance fields.
      freeWelcome
    }
  );
  const revenueCatSubscriberClient =
    options.revenueCatSubscriberClient ??
    createRevenueCatSubscriberClient({
      apiKey: config.revenueCatRestApiV1Key
    });
  registerRevenueCatRestoreRoutes({
    router,
    authMiddleware: accountAwareAuthWithLimits(revenueCatResyncRateLimit),
    config,
    subscriberClient: revenueCatSubscriberClient,
    userStore,
    subscriptionStore,
    assertOwnerActive,
    ownerMutationLock,
    extraAccountSetStore,
    extraAccountSetsEnabled: extraAccountSets.enabled,
    ...(options.now ? { now: options.now } : {})
  });
  registerRevenueCatWebhookRoutes({
    router,
    config,
    subscriberClient: revenueCatSubscriberClient,
    userStore,
    subscriptionStore,
    ownerMutationLock,
    monthlyAddonStore,
    extraAccountSetStore,
    ...(options.now ? { now: options.now } : {}),
    // A plan change or expiry checks the owner's waiting PostProxy posts at
    // once (the schedule guard, below), not only on its 10-minute sweep.
    onSubscriptionChanged: (userId) => postProxyScheduleGuard?.checkOwner(userId)
  });
  // GET answers `enabled: false` while extra sets are off; the refresh
  // shares the RevenueCat resync limit.
  registerExtraAccountSetRoutes({
    router,
    authMiddleware: accountAwareAuthMiddleware,
    refreshAuthMiddleware: accountAwareAuthWithLimits(revenueCatResyncRateLimit),
    config,
    memberReader: extraAccountSets,
    store: extraAccountSetStore,
    subscriberClient: revenueCatSubscriberClient,
    userStore,
    assertOwnerActive,
    ownerMutationLock,
    onSubscriptionChanged: (userId) => postProxyScheduleGuard?.checkOwner(userId)
  });
  const deviceTokenStore = createDeviceTokenStore({
    prisma: prismaClient
      ? (prismaClient as unknown as PrismaDeviceTokenClient)
      : undefined
  });
  // Publish-result pushes (publish scheduler and PostProxy results). Uses the
  // real FCM sender when PUSH_SENDER=firebase, otherwise a no-op mock.
  // Created on first use, so modes that never publish do not build a sender.
  let publishNotifier: ReturnType<typeof createPublishNotifier> | undefined;
  const readPublishNotifier = () => (publishNotifier ??= createPublishNotifier({
    deviceTokenStore,
    pushSender: createPushSenderFromConfig({ config })
  }));
  const providerWebhookEventStore = options.providerWebhookEventStore ?? createProviderWebhookEventStore({
    prisma: prismaClient as unknown as PrismaProviderWebhookEventClient | undefined
  });
  // Publishing checks of scheduled posts: an ACTIVE paid period counts for 24
  // hours past its stored end while RevenueCat's RENEWAL event is late
  // (scheduledPublishPlan.ts). Group cleanup and post stats keep the stored
  // end, as getPlan and every route do.
  const scheduledPublishPlanReader = createScheduledPublishPlanReader({
    config, subscriptionStore, ...(options.now ? { now: options.now } : {})
  });
  const ownerPlanReader = createScheduledPublishPlanReader({ config, subscriptionStore, renewalGraceMs: 0 });
  // An administrator push when PostProxy refuses calls and publishing
  // pauses (admin console only; members never see it). The sender is built
  // on first use, so a misconfigured sender cannot stop boot.
  let teamAlertPushSender: PushSender | undefined;
  const notifyPublishingPaused = config.adminConsole ? createPublishingPausedTeamNotifier({
    deviceTokenStore,
    pushSender: { send: (message) => (teamAlertPushSender ??= createPushSenderFromConfig({ config })).send(message) },
    adminUserIds: [...config.adminConsole.ownerUids, ...config.adminConsole.viewerUids],
    ...(options.now ? { now: options.now } : {})
  }) : undefined;
  // The same team push when the in-process publisher (the free plan on
  // PostPeer, or everyone after a rollback) keeps refusing posts; the
  // scheduler decides when (workers/providerRefusalAlerts.ts).
  const notifyPublisherRefusing = config.adminConsole ? createPublisherRefusingTeamNotifier({
    deviceTokenStore,
    pushSender: { send: (message) => (teamAlertPushSender ??= createPushSenderFromConfig({ config })).send(message) },
    adminUserIds: [...config.adminConsole.ownerUids, ...config.adminConsole.viewerUids],
    scope: freePlanOnPostPeer ? 'FREE_PLAN' : 'ALL'
  }) : undefined;
  // PostProxy's outbox, result webhooks, reconciler and owed deletes. With
  // SOCIAL_PUBLISHER=postproxy the scheduler runs it on every poll instead of
  // the due-post loop. After a rollback to another mode with the PostProxy
  // key kept, it still runs (next to the due-post loop) for the posts already
  // made for PostProxy; new posts follow SOCIAL_PUBLISHER.
  const canRunPostProxyPublishing = Boolean(platformPublishStore.provider && platformPublishStore.listForPostIds &&
    postStore.finalizeProviderPublish && socialConnectionStore.listPostProxyGroups);
  // A post's automatic first comment that did not go up or could not be
  // found (postProxyFirstCommentChecks.ts). The sender is built on first use,
  // so a misconfigured sender cannot stop boot.
  let firstCommentPushSender: PushSender | undefined;
  const notifyFirstComment = createFirstCommentNotifier({ deviceTokenStore, pushSender: {
    send: (message) => (firstCommentPushSender ??= options.supportPushSender ?? createPushSenderFromConfig({ config })).send(message)
  } });
  const postProxyPublishing: PostProxyPublishing | undefined =
    postProxyClient && (postProxyMode || canRunPostProxyPublishing)
      ? createPostProxyPublishing({
          client: postProxyClient,
          postStore,
          platformPublishStore,
          socialConnectionStore,
          resolveMediaUrl: createSignedVideoUrlResolver(videoStorage),
          notifier: readPublishNotifier(),
          assertOwnerActive,
          runWithOwnerLifetime,
          readOwnerPlan: scheduledPublishPlanReader,
          multiAccountEnabled: config.socialMultiAccountEnabled === true,
          tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
          tikTokPrivateOnly: config.postProxyTikTokPrivateOnly,
          ...(readScheduledPublishAccountSetLimit ? { readAccountSetLimit: readScheduledPublishAccountSetLimit } : {}),
          // Legacy PostPeer posts fail only in postproxy mode; otherwise (and
          // with the free plan on PostPeer) the PostPeer scheduler sends them.
          failLegacyPosts: postProxyMode && !freePlanOnPostPeer,
          webhookEventStore: providerWebhookEventStore,
          ...(postProxyPendingDeletes ? { pendingDeletes: postProxyPendingDeletes } : {}),
          onPostSettled: (postId) => publishQueue.remove(postId),
          ...(notifyPublishingPaused ? { onPauseStarted: notifyPublishingPaused } : {}),
          notifyFirstComment,
          now: options.now
        })
      : undefined;
  app.locals.postProxyPublishing = postProxyPublishing;
  // TIKTOK_PUBLISHER=direct: PostDee's own TikTok app sends the TIKTOK rows
  // marked for it, at their time, and polls their results. The PostProxy
  // outbox never reads those rows; its 24-hour give-up still covers them.
  const tikTokPublishing: TikTokPublishing | undefined = tikTokDirect && postProxyPublishing
    ? createTikTokPublishing({
        client: tikTokDirect.client,
        tokens: tikTokDirect.tokens,
        rules: tikTokDirect.rules,
        media: options.tikTokMediaReader ?? createSignedRangeMediaReader({
          createDownloadUrl: createSignedVideoUrlResolver(videoStorage)
        }),
        postStore,
        platformPublishStore,
        socialConnectionStore,
        settlePost: settlePostProxyPost,
        assertOwnerActive,
        runWithOwnerLifetime,
        readOwnerPlan: scheduledPublishPlanReader,
        multiAccountEnabled: config.socialMultiAccountEnabled === true,
        ...(readScheduledPublishAccountSetLimit ? { readAccountSetLimit: readScheduledPublishAccountSetLimit } : {}),
        tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
        appAudited: config.tikTokAppAudited === true,
        now: options.now
      })
    : undefined;
  app.locals.tikTokPublishing = tikTokPublishing;
  // Reminder channels: reminder posts get one push at their time and wait
  // for the member's answer (modules/reminders). Built whatever
  // REMINDER_CHANNELS says: reminders already scheduled still fire after the
  // switch is turned off. Without reminder rows each poll reads two empty
  // index ranges.
  const reminderStore = platformPublishStore.reminder;
  const settleReminderPost = reminderStore && postStore.finalizeProviderPublish
    ? createReminderPostSettler({
        postStore, reminderStore, onPostSettled: (postId) => publishQueue.remove(postId)
      })
    : undefined;
  let reminderPushSender: PushSender | undefined;
  const reminderPublishing: ReminderPublishing | undefined = reminderStore && settleReminderPost
    ? createReminderPublishing({
        postStore,
        reminderStore,
        socialConnectionStore,
        // The sender is built on first use, so a misconfigured sender cannot
        // stop boot.
        notify: createPostReminderNotifier({
          deviceTokenStore,
          pushSender: { send: (message) => (reminderPushSender ??= createPushSenderFromConfig({ config })).send(message) }
        }),
        settlePost: settleReminderPost,
        assertOwnerActive,
        runWithOwnerLifetime,
        readOwnerPlan: scheduledPublishPlanReader,
        multiAccountEnabled: config.socialMultiAccountEnabled === true,
        ...(readScheduledPublishAccountSetLimit ? { readAccountSetLimit: readScheduledPublishAccountSetLimit } : {}),
        ...(options.now ? { now: options.now } : {})
      })
    : undefined;
  app.locals.reminderPublishing = reminderPublishing;
  if (reminderStore && settleReminderPost) {
    registerReminderRoutes(router, accountAwareAuthMiddleware, {
      postStore,
      reminderStore,
      socialConnectionStore,
      settlePost: settleReminderPost,
      createMediaDownloadUrl,
      ...(options.now ? { now: options.now } : {})
    });
  }
  // Plan-end and locked account-set checks for waiting PostProxy posts, which
  // used to run when a scheduled post came due.
  const postProxyScheduleGuard: PostProxyScheduleGuard | undefined =
    postProxyPublishing && postProxyPostSync && postStore.findManyOwned
    ? createPostProxyScheduleGuard({
        postStore,
        platformPublishStore,
        socialConnectionStore,
        sync: postProxyPostSync,
        readOwnerPlan: scheduledPublishPlanReader,
        multiAccountEnabled: config.socialMultiAccountEnabled === true,
        tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
        ...(readScheduledPublishAccountSetLimit ? { readAccountSetLimit: readScheduledPublishAccountSetLimit } : {}),
        assertOwnerActive,
        runWithOwnerLifetime,
        isPaused: postProxyPublishing.isPaused,
        now: options.now
      })
    : undefined;
  app.locals.postProxyScheduleGuard = postProxyScheduleGuard;
  // profile.disconnected / profile.connected: a push when a platform rejected
  // a connected account's credentials (postProxyProfileWebhooks.ts). The
  // PostProxy webhook subscription is the switch. The sender is built on
  // first use, so a misconfigured sender cannot stop boot.
  let memberAlertPushSender: PushSender | undefined;
  const postProxyProfileWebhookHandlers = postProxyClient &&
    socialConnectionStore.findPostProxyConnectionByProfileId && socialConnectionStore.setProviderDisconnected
    ? createPostProxyProfileWebhookHandlers({
        client: postProxyClient,
        socialConnectionStore,
        notify: createSocialConnectionDisconnectedNotifier({ deviceTokenStore, pushSender: {
          send: (message) => (memberAlertPushSender ??= options.supportPushSender ?? createPushSenderFromConfig({ config })).send(message)
        } }),
        assertOwnerActive,
        runWithOwnerLifetime,
        now: options.now
      })
    : {};
  // Public like the RevenueCat webhook (no user auth; the global per-address
  // limit applies). It verifies PostProxy's signature over the raw body.
  registerPostProxyWebhookRoutes({
    router,
    config,
    store: providerWebhookEventStore,
    handlers: options.postProxyWebhookHandlers ??
      { ...(postProxyPublishing?.webhookHandlers ?? {}), ...postProxyProfileWebhookHandlers },
    now: options.now
  });
  registerAddonRoutes({ router, authMiddleware: accountAwareAuthMiddleware, config, userStore,
    subscriptionStore, monthlyAddonStore, postStore, captionUsageStore: realClipCaptionUsageStore, now: options.now,
    purchaseClient: options.revenueCatAddonPurchaseClient ?? createRevenueCatAddonPurchaseClient({ apiKey: config.revenueCatRestApiV1Key }) });
  const postPeerConnectClient =
    options.postPeerConnectClient ??
    createPostPeerConnectClient({
      apiKey: config.postPeerApiKey,
      baseUrl: config.postPeerApiBaseUrl,
      legacyRecovery:
        config.postPeerLegacyRecoveryFingerprint &&
        config.postPeerLegacyRecoveryProfileId
          ? {
              fingerprint: config.postPeerLegacyRecoveryFingerprint,
              profileId: config.postPeerLegacyRecoveryProfileId
            }
          : undefined
    });
  registerDeviceRoutes(
    router,
    accountAwareAuthMiddleware,
    deviceTokenStore,
    userStore
  );
  registerAgeConfirmationRoutes(router, accountAwareAuthMiddleware, { userStore, now: options.now });
  const serviceIncidentStore =
    options.serviceIncidentStore ??
    (prismaClient
      ? createPrismaServiceIncidentStore(prismaClient as unknown as PrismaServiceIncidentClient, options.now)
      : createMemoryServiceIncidentStore({ now: options.now }));
  registerServiceStatusRoutes(router, { store: serviceIncidentStore, now: options.now });
  // Public Privacy Policy and Terms pages; no sign-in.
  registerLegalPageRoutes(router);
  const supportChatStore =
    options.supportChatStore ??
    (prismaClient
      ? createPrismaSupportChatStore(prismaClient as unknown as PrismaClient, options.now)
      : createMemorySupportChatStore({ now: options.now }));
  // Dot, the AI support helper. It needs SUPPORT_BOT_PROVIDER and an owner's
  // switch in the admin console; until then it never answers.
  const supportBotProvider =
    options.supportBotProvider ??
    (config.supportBotProvider === 'openai'
      ? createOpenAiSupportBotProvider({ apiKey: config.openAiApiKey!, model: config.openAiSupportBotModel })
      : config.supportBotProvider === 'gemini'
        ? createGeminiSupportBotProvider({ apiKey: config.geminiApiKey!, model: config.geminiSupportBotModel,
          fallbackModel: config.geminiSupportBotFallbackModel })
        : config.supportBotProvider === 'mock' ? createMockSupportBotProvider() : undefined);
  const supportBotSettings = cacheSupportBotSettings(
    options.supportBotSettingsStore ??
      (prismaClient
        ? createPrismaSupportBotSettingsStore(prismaClient as unknown as PrismaClient, options.now)
        : createMemorySupportBotSettingsStore({ now: options.now }))
  );
  const sentrySignalSource = options.sentrySignalSource ?? createSentrySignalSource({ config: config.sentrySignals, now: options.now });
  // Only what Dot needs: open notices, Sentry areas with recent errors (fixed
  // labels, never error text), the plan, and the last five posts' statuses with
  // translated failure reasons. No captions or contact details.
  const loadSupportBotContext = async (member: AuthUser): Promise<Omit<SupportBotContext, 'teamAlreadyNotified'>> => {
    const [incidents, signals, posts, plan] = await Promise.all([
      serviceIncidentStore.active(),
      sentrySignalSource.read().catch(() => undefined),
      postStore.list({ userId: member.id, limit: 5 }),
      subscriptionStore.getPlan(member).catch(() => undefined)
    ]);
    const publishes = posts.length && platformPublishStore.listForPostIds
      ? await platformPublishStore.listForPostIds(posts.map((post) => post.id))
      : [];
    return {
      plan,
      incidents: incidents.map(({ title, message, platforms, stage }) => ({ title, message, platforms, stage })),
      automaticSignals: (signals?.signals ?? []).map(({ label, lastSeen }) => ({ area: label, lastSeen })),
      recentPosts: posts.map((post) => ({
        createdAt: post.createdAt,
        ...(post.scheduledAt ? { scheduledAt: post.scheduledAt } : {}),
        status: post.status,
        platforms: post.platforms,
        failures: publishes
          .filter((publish) => publish.postId === post.id && publish.status === 'FAILED')
          .map((publish) => `${publish.platform}: ${adminPublishFailure(publish.errorMessage ?? null)}`)
      }))
    };
  };
  const supportBotScheduler = createSupportBotScheduler(
    createSupportBot({
      store: supportChatStore,
      settings: supportBotSettings,
      provider: supportBotProvider,
      loadContext: loadSupportBotContext,
      runWithOwner: runWithOwnerLifetime,
      readMemberLanguage: createDeviceLanguageReader(deviceTokenStore),
      now: options.now
    }),
    { onError: (error) => console.warn('Support bot reply failed', error instanceof Error ? error.name : 'unknown') }
  );
  app.locals.supportBotScheduler = supportBotScheduler;
  // Created on the first support push, so a misconfigured sender cannot stop boot.
  let supportPushSender = options.supportPushSender;
  const lazySupportPushSender: PushSender = {
    send: message => (supportPushSender ??= createPushSenderFromConfig({ config })).send(message)
  };
  const notifySupportReply = createSupportReplyNotifier({ deviceTokenStore, pushSender: lazySupportPushSender });
  const notifySupportTeam = config.adminConsole ? createSupportTeamNotifier({
    deviceTokenStore, pushSender: lazySupportPushSender,
    adminUserIds: [...config.adminConsole.ownerUids, ...config.adminConsole.viewerUids]
  }) : undefined;
  // Support chat pictures live in the same private storage as videos, under
  // the member's own prefix; the retention sweep below deletes them after
  // supportImageRetentionDays.
  const supportImageFiles = createSupportImageFiles({ storage: videoStorage });
  registerSupportChatRoutes(router, accountAwareAuthMiddleware, {
    store: supportChatStore,
    userStore,
    notifySupportTeam,
    sendRateLimit: createRateLimitMiddleware({ bucket: 'support-chat', windowMs: 60_000, maxRequests: 20 }),
    // The app pings about every 4 seconds while the member types.
    typingRateLimit: createRateLimitMiddleware({ bucket: 'support-typing', windowMs: 60_000, maxRequests: 30 }),
    images: supportImageFiles,
    // Paid plans only (owner, 2026-12-09); the free plan emails the team.
    chatAccess: createSupportChatAccess(subscriptionStore),
    now: options.now,
    bot: {
      available: async () => Boolean(supportBotProvider) && (await supportBotSettings.read()).enabled,
      onMemberMessage: supportBotScheduler.schedule
    }
  });
  // Account sets for the member's plan plus counted bought extra sets. With
  // the multi-account switch off every plan gets one, without reading the
  // plan.
  const readMemberSocialAccountSets = async (authUser: AuthUser) => {
    const member = await extraAccountSets.read(authUser);
    return { ...member.allowance, purchasable: member.eligible };
  };
  const readMemberSocialAccountLimit = async (authUser: AuthUser) =>
    config.socialMultiAccountEnabled === true
      ? (await extraAccountSets.allowanceReader.read(authUser.id, await subscriptionStore.getPlan(authUser))).limit
      : 1;
  // One shared chain, so the three route groups count against the same
  // per-account social connection limits.
  const socialConnectionAuthMiddleware = accountAwareAuthWithLimits(
    socialConnectionWriteRateLimit,
    socialConnectionReadRateLimit
  );
  // Disconnect, transfer and reconnect hooks, and automatic group cleanup.
  const cancelPendingPlatformPosts = createPendingPlatformPostCanceller({
    postStore, publishQueue, ...(postProxyPostSync ? { postProxyPostSync } : {})
  });
  // Public, so keyed by address. A connect returns here once, but many
  // members can share one carrier NAT address: generous yet bounded. The
  // PostProxy return route and the direct TikTok callback share it.
  const socialConnectReturnRateLimit = createRateLimitMiddleware({
    bucket: 'social-connect-return', windowMs: 10 * 60 * 1000, maxRequests: 300
  });
  registerSocialConnectionRoutes(router, socialConnectionAuthMiddleware, {
    store: socialConnectionStore,
    connectClient: postPeerConnectClient,
    ...(postProxyMode && postProxyClient && config.postProxyApiKey && config.publicApiBaseUrl ? {
      postProxy: {
        client: postProxyClient,
        publicApiBaseUrl: config.publicApiBaseUrl,
        // A dedicated subkey: the API key itself is never an HMAC key.
        nameSecret: derivePostProxyNameSecret(config.postProxyApiKey),
        ...(config.postProxyInstagramOnboarding ? { instagramOnboarding: config.postProxyInstagramOnboarding } : {}),
        returnRateLimit: socialConnectReturnRateLimit
      }
    } : {}),
    ...(tikTokDirect ? {
      tikTokDirect: {
        client: tikTokDirect.client,
        tokenBox: tikTokDirect.tokenBox,
        tokens: tikTokDirect.tokens,
        credentials: tikTokDirect.credentials,
        rules: tikTokDirect.rules,
        callbackRateLimit: socialConnectReturnRateLimit
      }
    } : {}),
    // PostPeer mode after a rollback with the PostProxy key kept: disconnect
    // and transfer delete a PostProxy row's profile there.
    ...(!postProxyMode && postProxyClient ? { legacyPostProxyClient: postProxyClient } : {}),
    userStore,
    assertOwnerActive,
    cancelPendingPlatformPosts,
    // Same lazily created sender as support pushes: a misconfigured sender
    // cannot stop boot, and a failed push never undoes a transfer.
    notifyConnectionMoved: createSocialConnectionMovedNotifier({ deviceTokenStore, pushSender: lazySupportPushSender }),
    tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
    postProxyTikTokPrivateOnly: config.postProxyTikTokPrivateOnly,
    multiAccountEnabled: config.socialMultiAccountEnabled === true,
    readAccountLimit: readMemberSocialAccountLimit,
    readAccountSetAllowance: readMemberSocialAccountSets,
    ...(accountSetMax ? { accountSetMax } : {}),
    groupCleanupWarningsEnabled: config.socialGroupCleanup === 'on',
    reminderChannelsEnabled: config.reminderChannels === 'on',
    ...(memberPosting ? { memberPosting } : {}),
    ...(config.postPeerTikTokAppId ? { postPeerTikTokAppId: config.postPeerTikTokAppId } : {})
  });
  registerTikTokPublishingOptionsRoutes(router, socialConnectionAuthMiddleware, {
    store: socialConnectionStore, client: postPeerTikTokClient,
    assertOwnerActive, runWithOwnerLifetime,
    tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
    // PostProxy has no creator info: fixed public-only options instead
    // (Only me while POSTPROXY_TIKTOK_PRIVATE_ONLY is on).
    publisher: postProxyMode ? 'postproxy' : 'postpeer',
    postProxyPrivateOnly: config.postProxyTikTokPrivateOnly,
    // Direct TikTok: TikTok's own creator info (SELF_ONLY until audited).
    ...(tikTokDirect ? {
      direct: { tokens: tikTokDirect.tokens, client: tikTokDirect.client, appAudited: config.tikTokAppAudited === true }
    } : {}),
    ...(readMemberProvider ? { readMemberProvider } : {}),
    readAccountLimit: readMemberSocialAccountLimit
  });
  registerPublishingReadinessRoutes(router, socialConnectionAuthMiddleware, {
    store: socialConnectionStore, client: postPeerConnectClient,
    ...(postProxyMode && postProxyClient ? { postProxyClient } : {}),
    ...(tikTokDirect ? { providerRules: tikTokDirect.rules } : {}),
    assertOwnerActive, runWithOwnerLifetime, now: options.now,
    multiAccountEnabled: config.socialMultiAccountEnabled === true,
    readAccountLimit: readMemberSocialAccountLimit,
    ...(readMemberProvider ? { readMemberProvider } : {})
  });
  const accountRoutes = registerAccountRoutes(router, accountDeletionAuthMiddleware, {
    monthlyAddonStore,
    extraAccountSetStore,
    freeWelcomeGrantStore,
    postStore,
    templateStore,
    channelPresetStore,
    captionStyleMemoryStore,
    subscriptionStore,
    analyticsStore,
    realClipCaptionUsageStore,
    aiEditUsageStore,
    deviceTokenStore,
    supportChatStore,
    linkInBioStore,
    linkInBioImageStore,
    socialConnectionStore,
    postPeerConnectClient,
    ...(postProxyClient ? { postProxyClient } : {}),
    // With the free plan on PostPeer, PostPeer holds live member accounts.
    postPeerCleanupOptional: postProxyMode && !freePlanOnPostPeer,
    ...(tikTokDirect ? { revokeTikTokCredentials: tikTokDirect.tokens.revokeAllForUser } : {}),
    userStore,
    publishQueue,
    platformPublishStore,
    videoStorage,
    managedUploadService,
    ownerMutationLock,
    ownerLifecycleStore: uploadSessionStore,
    accountIdentityDeleter:
      options.accountIdentityDeleter ??
      createFirebaseIdentityDeleterFromConfig({
        config,
        firebaseAuth: firebaseAdminAuth
      }),
    prisma: prismaClient
      ? (prismaClient as unknown as PrismaAccountClient)
      : undefined
  });
  // Built with any database, not only with the console on: the deletion
  // evidence sweeper below must still prune records written while it was on.
  const adminAccountDeletionStore = options.adminAccountDeletionStore ??
    (prismaClient ? createPrismaAdminAccountDeletionStore(prismaClient as unknown as PrismaClient, options.now) : undefined);
  // Capacity alerts (admin "capacity and sales" page, health page and team
  // push): deliveries per channel and publishing provider from the database,
  // the last push per check, and the report built from them with the owner's
  // alert levels and the paying-member counts of capped plans.
  const capacityAlertStore = prismaClient
    ? createPrismaCapacityAlertStore(prismaClient as unknown as PrismaClient, options.now)
    : createMemoryCapacityAlertStore({ now: options.now });
  const readCapacityReport = createCapacityReportReader({
    planSales,
    source: prismaClient ? createPrismaCapacityAlertSource(prismaClient as unknown as PrismaClient) : createMemoryCapacityAlertSource(),
    alertStore: capacityAlertStore
  });
  // The owner's push mode (ALL, PROBLEM_ONLY or OFF): one store for the
  // capacity page that saves it and the monitor below that follows it.
  const capacityAlertPushStore = options.capacityAlertPushStore ?? (prismaClient
    ? createPrismaCapacityAlertPushStore(prismaClient as unknown as PrismaClient, options.now)
    : createMemoryCapacityAlertPushStore({ now: options.now }));
  if (config.adminConsole) {
    const adminVerifier = options.adminFirebaseVerifier ??
      (firebaseAdminAuth ? createFirebaseAdminTokenVerifier(firebaseAdminAuth) : undefined);
    if (!adminVerifier) throw new Error('Admin console requires revocation-checked Firebase Admin authentication');
    // One action log for the built-in admin routes and the extensions (history page).
    const adminActionLog = prismaClient ? createPrismaAdminActionLog(prismaClient as unknown as PrismaClient, options.now)
      : createMemoryAdminActionLog({ now: options.now });
    registerAdminConsole(app, {
      config: config.adminConsole,
      authenticate: createAuthMiddlewareFromConfig({ config, firebaseVerifier: adminVerifier }),
      trials: trialAccessStore,
      data: options.adminDataSource ?? createPrismaAdminDataSource(prismaClient as unknown as PrismaClient, config.adminConsole, options.now),
      now: options.now, runWithTarget: runWithOwnerLifetime, incidents: serviceIncidentStore,
      support: supportChatStore, supportImages: supportImageFiles, notifySupportReply, signals: sentrySignalSource,
      supportBot: { provider: supportBotProvider?.kind ?? 'off', settings: supportBotSettings },
      accountDeletions: adminAccountDeletionStore,
      deleteAccount: accountRoutes.deleteAccountAsOperator,
      storePages: linkInBioStore, actionLog: adminActionLog,
      extensions: createAdminExtensions({ prisma: prismaClient ? prismaClient as unknown as PrismaClient : undefined, now: options.now,
        actionLog: adminActionLog,
        // The same store and service the member routes read, so an owner's save can clear their cache.
        capacity: { settings: capacitySettingsStore, planSales, readReport: readCapacityReport, alertPush: capacityAlertPushStore } }),
      testOnly: config.nodeEnv === 'test', testPreviewToken: options.adminTestPreviewToken
    });
  }
  app.use(router);

  // In-memory queue has no external worker, so attach an in-process scheduler.
  // It is created but NOT started here; server.ts starts it so tests that only
  // build the app never leave a timer running. (BullMQ uses a separate worker.)
  if (config.publishQueue === 'memory') {
    // PostProxy's outbox, sweeps and schedule guard for one poll. Its own
    // failures are reported inside; the guard never marks the poll unhealthy.
    // Reminder posts (reminder channels): their failures are reported inside
    // and never mark the poll unhealthy.
    const runReminderWork = reminderPublishing
      ? () => reminderPublishing.runOnce().catch(() => undefined)
      : undefined;
    const runPostProxyWork = postProxyPublishing ? async () => {
      // Direct TikTok sends and reminder pushes run next to PostProxy's work;
      // their failures are reported inside and never mark the poll unhealthy.
      const tikTokRun = tikTokPublishing?.runOnce().catch(() => undefined);
      const reminderRun = runReminderWork?.();
      try {
        await postProxyPublishing.runOnce();
      } finally {
        await postProxyScheduleGuard?.runIfDue().catch((error: unknown) => {
          reportMonitoringError(error, { operation: 'postproxy.scheduleGuard' });
        });
        await tikTokRun;
        await reminderRun;
      }
    } : undefined;
    app.locals.publishScheduler = createPublishScheduler({
      postStore,
      platformPublishStore,
      publisher: options.platformPublisher ?? createPlatformPublisherFromConfig({
        config,
        videoStorage,
        socialConnectionStore,
        assertOwnerActive,
        readOwnerPlan: scheduledPublishPlanReader,
        ...(readScheduledPublishAccountSetLimit ? { readAccountSetLimit: readScheduledPublishAccountSetLimit } : {})
      }),
      storage: videoStorage,
      // Push a publish-result notification to the user's devices.
      notifier: readPublishNotifier(),
      assertOwnerActive,
      runWithActiveOwner: runWithOwnerLifetime,
      ...(managedUploadService
        ? { sweepExpiredUploads: () => managedUploadService.sweepExpiredSessions() }
        : {}),
      readOwnerPlan: scheduledPublishPlanReader,
      requireEmptyBacklogOnStart:
        config.socialPublisher === 'postpeer' &&
        config.socialPublishRequireEmptyBacklog,
      maxConcurrentPublishes: config.publishMaxConcurrent,
      onPostSettled: (postId) => publishQueue.remove(postId),
      ...(notifyPublisherRefusing ? { onProviderRefusing: notifyPublisherRefusing } : {}),
      // PostProxy holds the schedule: in postproxy mode the poll runs its
      // outbox and never the due-post loop (legacy queued posts fail with
      // reconnect required). After a rollback with the PostProxy key kept,
      // the due-post loop sends new posts and the PostProxy work keeps
      // serving the posts made for PostProxy. The free plan on PostPeer runs
      // the same pair: the due-post loop sends the free members' PostPeer
      // posts and the PostProxy work the paid members' posts. The two run
      // side by side, so slow PostPeer publishes never delay paid posts.
      // Without PostProxy the reminder work runs alone beside the loop.
      ...(runPostProxyWork
        ? postProxyMode && !freePlanOnPostPeer ? { runDueWork: runPostProxyWork } : { runSideWork: runPostProxyWork }
        : runReminderWork ? { runSideWork: async () => { await runReminderWork(); } } : {})
    });
  }

  // Prunes account-deletion evidence past its retention (Privacy Policy
  // section 8) wherever a database is used, whatever the queue. Like the
  // scheduler it is created but NOT started here; server.ts starts it.
  if (prismaClient) {
    app.locals.deletionEvidenceSweeper = createDeletionEvidenceSweeper({
      pruneDeletedOwners: uploadSessionStore.pruneDeletedOwners,
      pruneCompletedAdminDeletions: adminAccountDeletionStore?.pruneCompleted,
      now: options.now
    });
  }

  // Pushes owners and viewers when a capacity check reaches WATCH or PROBLEM
  // and the owner's push mode allows that level (admin console only: they are
  // its allowlisted UIDs). Created but NOT started here; server.ts starts it.
  if (config.adminConsole) {
    app.locals.capacityAlertMonitor = createCapacityAlertMonitor({
      readReport: readCapacityReport,
      alertStore: capacityAlertStore,
      readPushMode: async () => (await capacityAlertPushStore.read()).mode,
      notify: createCapacityTeamNotifier({
        deviceTokenStore,
        pushSender: { send: (message) => (teamAlertPushSender ??= createPushSenderFromConfig({ config })).send(message) },
        adminUserIds: [...config.adminConsole.ownerUids, ...config.adminConsole.viewerUids]
      }),
      ...(options.now ? { now: options.now } : {})
    });
  }

  // Deletes the video and cover files of finished posts after the media
  // retention period (postMediaRetentionDays), and the files of deleted posts
  // a day after the delete (releasedPostMediaGraceHours), whatever the queue.
  // Like the scheduler it is created but NOT started here; server.ts starts it.
  if (postStore.listExpiredMedia && postStore.claimExpiredMedia &&
    postStore.listUnpurgedMedia && postStore.markMediaPurged) {
    app.locals.postMediaSweeper = createPostMediaRetentionSweeper({
      store: {
        listExpiredMedia: postStore.listExpiredMedia,
        claimExpiredMedia: postStore.claimExpiredMedia,
        listUnpurgedMedia: postStore.listUnpurgedMedia,
        markMediaPurged: postStore.markMediaPurged,
        listReleasedMedia: postStore.listReleasedMedia,
        claimReleasedMedia: postStore.claimReleasedMedia,
        listUnpurgedReleasedMedia: postStore.listUnpurgedReleasedMedia,
        markReleasedMediaPurged: postStore.markReleasedMediaPurged
      },
      deleteObject: (storageKey) => videoStorage.deleteVideo(storageKey),
      now: options.now
    });
  }

  // Deletes support chat picture files after supportImageRetentionDays; the
  // messages stay and show the picture as expired. Created but NOT started
  // here; server.ts starts it.
  app.locals.supportImageSweeper = createSupportImageRetentionSweeper({
    store: supportChatStore, files: supportImageFiles, now: options.now
  });

  // Refreshes direct TikTok tokens before their refresh token expires
  // (TIKTOK_PUBLISHER=direct only). Like the scheduler it is created but NOT
  // started here; server.ts starts it.
  if (tikTokDirect) {
    app.locals.tikTokRefreshSweeper = createTikTokRefreshSweeper({
      credentials: tikTokDirect.credentials, tokens: tikTokDirect.tokens, ...(options.now ? { now: options.now } : {})
    });
  }

  // Deletes the PostProxy groups of customers who stopped using PostDee
  // (SOCIAL_GROUP_CLEANUP, PostProxy only). Like the scheduler it is created
  // but NOT started here; server.ts starts it.
  const socialGroupCleanupMode = config.socialGroupCleanup ?? 'off';
  const {
    listPostProxyGroupsForCleanup, updatePostProxyGroupCleanup, removePostProxyGroupSet, hasLivePostProxyConnectAttempt
  } = socialConnectionStore;
  if (postProxyMode && postProxyClient && socialGroupCleanupMode !== 'off' &&
    listPostProxyGroupsForCleanup && updatePostProxyGroupCleanup && removePostProxyGroupSet && hasLivePostProxyConnectAttempt) {
    const cleanupPrisma = prismaClient as unknown as (Parameters<typeof createPrismaPostProxyGroupCleanupState>[0] & {
      subscription?: NonNullable<Parameters<typeof createPaidAccessEndReader>[0]['subscriptions']>;
    }) | undefined;
    app.locals.postProxyGroupCleanupSweeper = createPostProxyGroupCleanupSweeper({
      mode: socialGroupCleanupMode,
      client: postProxyClient,
      store: {
        listPostProxyGroupsForCleanup, updatePostProxyGroupCleanup, removePostProxyGroupSet, hasLivePostProxyConnectAttempt,
        listConnections: socialConnectionStore.listConnections,
        listAccountSets: socialConnectionStore.listAccountSets
      },
      userStore,
      postStore,
      cancelPendingPlatformPosts,
      notify: createSocialAccountSetCleanupNotifier({ deviceTokenStore, pushSender: lazySupportPushSender }),
      readOwnerPlan: ownerPlanReader,
      // Bought extra sets: rule 4 and the sets kept (also while selling is
      // off, so nobody loses a set they still pay for). Nothing is warned or
      // deleted for a member who bought sets without a fresh RevenueCat read.
      readExtraAccountSets: extraAccountSetStore.read,
      refreshExtraAccountSets: createExtraAccountSetRefresher({
        store: extraAccountSetStore, subscriberClient: revenueCatSubscriberClient, config
      }),
      // Rule 3's grace after paid access ends, and the 'every_set' scope.
      readPaidAccessEnd: createPaidAccessEndReader({
        ...(cleanupPrisma?.subscription ? { subscriptions: cleanupPrisma.subscription } : {}),
        ...(trialAccessStore ? { trials: trialAccessStore } : {})
      }),
      // Stored cursor and admin records (Prisma); in memory otherwise.
      ...(cleanupPrisma?.backgroundJobCursor && cleanupPrisma.socialGroupCleanupEvent
        ? { state: createPrismaPostProxyGroupCleanupState(cleanupPrisma) } : {}),
      multiAccountEnabled: config.socialMultiAccountEnabled === true,
      assertOwnerActive,
      runWithOwnerLifetime,
      ...(postProxyPublishing ? { isPaused: postProxyPublishing.isPaused } : {}),
      // The free plan on PostPeer: a member whose paid plan ended loses every
      // PostProxy set after the grace and posts through PostPeer again.
      ...(freePlanOnPostPeer ? { scope: 'every_set' as const } : {}),
      now: options.now
    });
  }

  // Reads post stats from PostProxy (POST_STATS_SYNC=on). Created but NOT
  // started here; server.ts starts it.
  if (postStatsEnabled && postProxyClient) {
    app.locals.postStatsSyncSweeper = createPostStatsSyncSweeper({
      client: postProxyClient,
      store: postStatsStore,
      ...(ownerPlanReader ? { readOwnerPlan: ownerPlanReader } : {}),
      ...(postProxyPublishing ? { isPaused: postProxyPublishing.isPaused } : {}),
      ...(options.now ? { now: options.now } : {})
    });
  }

  const operationalPrisma = prismaClient as unknown as {
    $queryRawUnsafe?: (query: string) => Promise<unknown>;
    $disconnect?: () => Promise<void>;
  } | undefined;
  app.get('/ready', createReadinessHandler({
    database: async () => {
      if (!operationalPrisma) return;
      if (!operationalPrisma.$queryRawUnsafe) {
        throw new Error('Database probe unavailable');
      }
      await operationalPrisma.$queryRawUnsafe('SELECT 1');
    },
    queue: async () => {
      if (config.publishQueue === 'bullmq') {
        await publishQueue.checkReady();
      } else {
        await app.locals.publishScheduler.checkReady();
      }
    },
    isShuttingDown: () => app.locals.shuttingDown === true
  }));
  app.locals.closeResources = async () => {
    const results = await Promise.allSettled([
      Promise.resolve().then(() => publishQueue.close()),
      Promise.resolve().then(() => operationalPrisma?.$disconnect?.())
    ]);
    if (results.some((result) => result.status === 'rejected')) {
      throw new Error('API resource shutdown failed');
    }
  };

  const handleOwnerLifecycleError: ErrorRequestHandler = (error, _request, response, next) => {
    if (response.headersSent) { next(error); return; }
    if (error instanceof UploadSessionConflictError || error instanceof OwnerOperationBusyError) {
      response.status(error instanceof UploadSessionConflictError ? 409 : 503)
        .json({ status: 'error', code: error.code, message: error.message });
      return;
    }
    next(error);
  };
  app.use(handleOwnerLifecycleError);
  app.use(createSentryErrorMiddleware(options.monitoringReporter));
  return app;
};
