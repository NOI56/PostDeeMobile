part of 'profile_screen.dart';

// The free plan's one-time welcome credits on Account's plan card (phone
// and website), owner decision 2026-12-07: what is left out of the grant
// and until when, never a monthly allowance or reset date.

/// The welcome posts left out of the grant, while the grant runs and still
/// has some. Null otherwise (the notice below takes the place).
({int remaining, int total})? _profileWelcomeBalance(FreeWelcome? welcome) {
  if (welcome == null ||
      !welcome.isActive ||
      welcome.remainingPostUnits <= 0) {
    return null;
  }
  return (remaining: welcome.remainingPostUnits, total: welcome.postUnits);
}

/// The offer before the phone is verified, or why the welcome credits
/// cannot pay any more. Null while they can, and without a grant.
String? _profileWelcomeNotice(BuildContext context, FreeWelcome? welcome) {
  if (welcome == null || _profileWelcomeBalance(welcome) != null) return null;
  return freeWelcomeSummaryText(postDeeLanguageCode(context), welcome);
}

/// "Free post credits left: 3, until 6 Jan 2027" under the bar.
String _profileWelcomeLine(
        BuildContext context, FreeWelcome welcome, int? remaining) =>
    freeWelcomePostsLeftText(postDeeLanguageCode(context),
        remaining ?? welcome.remainingPostUnits, welcome.expiresAt);
