import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';

/// Whether Account lists the seller notice Japan's law asks for (特定商取引法,
/// `/tokushoho`): only for a member who reads the app in Japanese or whose
/// verified phone number is Japanese (+81). Other members do not buy under
/// that law, so the row would only puzzle them (launch audit 2026-12-08,
/// C14). The plans page keeps its own link for everyone.
bool showsJapanSellerNotice({
  required String languageCode,
  String? verifiedPhoneNumber,
}) =>
    languageCode == 'ja' ||
    (verifiedPhoneNumber?.trim().startsWith('+81') ?? false);

/// The phone number verified on the signed-in account, read from the sign-in
/// SDK's copy on this device (no network call). Null without Firebase (mock
/// sign-in, tests) or without a verified phone.
String? signedInVerifiedPhoneNumber() {
  try {
    if (Firebase.apps.isEmpty) return null;
    return firebase_auth.FirebaseAuth.instance.currentUser?.phoneNumber;
  } catch (_) {
    return null;
  }
}
