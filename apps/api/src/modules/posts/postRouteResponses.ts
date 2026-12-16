// Error answers shared by the post routes (postRoutes.ts) and the modules
// they call into, such as reminder-post routing (modules/reminders).

export const socialAccountLockedResponse = {
  status: 'error',
  code: 'SOCIAL_ACCOUNT_LOCKED',
  message: 'The chosen account set is over your plan. Choose another set or upgrade.'
} as const;

// SOCIAL_PUBLISHER=postproxy publishes Facebook Reels at once; there is no
// unpublished Page draft.
export const facebookPageDraftUnavailableResponse = {
  status: 'error',
  code: 'FACEBOOK_PAGE_DRAFT_UNAVAILABLE',
  message: 'Facebook Page drafts are not available. Publish the Reel instead.'
} as const;

export const platformTargetLookupFailedResponse = {
  status: 'error',
  code: 'PLATFORM_TARGET_LOOKUP_FAILED',
  message: 'Connected accounts could not be checked. Please try again.'
} as const;
