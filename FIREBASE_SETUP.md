# FIREBASE_SETUP.md

Firebase setup checklist for PostDee.

## Goal

Use Firebase Auth with Google Sign-In on the Flutter app. Basic free posting also requires Firebase Phone Auth so the verified ID token includes `phone_number`. The Flutter app then sends the Firebase ID token to the PostDee backend through:

```text
Authorization: Bearer <Firebase ID token>
```

The backend verifies that token when `AUTH_PROVIDER=firebase`.

## What Must Stay Secret

Do not put service account keys or backend secrets in the mobile app.

Keep these on the backend only:

- Firebase service account JSON, if one is ever needed for backend admin tasks.
- Social platform client secrets.
- Gemini API keys.
- Cloudflare R2 secret keys.
- Apple and Google Play private keys.

Firebase mobile project config files are allowed in the mobile app, but production access must still be protected with Firebase Security Rules, App Check where appropriate, and backend token verification.

## Mobile Checklist

1. Create a Firebase project.
2. Enable Authentication.
3. Enable Google as a sign-in provider.
4. Enable Phone as a sign-in provider for SMS OTP verification.
4c. Enable Cloud Messaging for push notifications. The mobile code is already
   wired (`FirebasePushMessagingGateway` + in-app notification center); it stays
   a no-op until Firebase is enabled. To deliver pushes you also need:
   - iOS: an APNs auth key uploaded to Firebase and the "Push Notifications"
     capability on the Runner target.
   - Current backend status: `POST /devices` stores per-user tokens and the
     firebase-admin sender is implemented. Securely set
     `FIREBASE_SERVICE_ACCOUNT_JSON`, switch `PUSH_SENDER=firebase`, and test on
     a real device. The default remains `mock`.
   - For complete in-app account deletion, also set
     `FIREBASE_AUTH_DELETE_ENABLED=true`. This makes the backend delete the
     Firebase UID last and reject deleted/revoked ID tokens through Firebase
     Admin. Test with a dedicated account before production.
   - Native Apple token revocation is available only on iOS/macOS. Do not expose
     Apple Sign-In on Android/web until PostDee has a server-side Apple token
     revocation flow.
4b. Enable Apple as a sign-in provider (App Store policy requires Apple Sign-In
   whenever Google Sign-In is offered). The mobile code is already wired
   (`FirebaseAppleAuthGateway` via `signInWithProvider('apple.com')`); it only
   needs this provider enabled plus the platform setup below:
   - iOS: add the "Sign in with Apple" capability to the Runner target in Xcode
     and configure the App ID in the Apple Developer portal.
   - Android/Web (optional, only if you support them): create an Apple Service ID
     and set its return URL to the Firebase auth handler.
5. Add the Android app with package name:

```text
com.postdee.postdee_mobile
```

5a. Register the certificate fingerprints from the exact keystore used to sign
the release build. The current PostDee upload/release certificate is:

```text
SHA-1   42:1E:22:8A:13:03:5C:D1:5F:54:83:07:69:76:BB:BD:25:44:68:07
SHA-256 1B:75:C5:A9:24:D1:2E:F0:76:50:DD:2A:EC:5D:C7:3A:A5:58:AE:04:C5:0A:C5:8E:F1:4F:7D:3D:28:C1:6C:9D
```

After adding or changing a fingerprint, download `google-services.json` again.
Google Sign-In can reject an otherwise valid release APK when its signing
certificate is missing from Firebase/OAuth.

Completed on 2026-07-14: both Release fingerprints are registered in Firebase,
and the local Android config includes the generated Release OAuth client
`121898224944-6rcv02n4mq2a33tbem8leeptvoisb1ir.apps.googleusercontent.com` for
package `com.postdee.postdee_mobile` and certificate hash
`421e228a13035cd15f5483076976bbbd25446807`.

5b. Play App Signing re-signs every store install, so Firebase must also know
each certificate on Play Console → App integrity → App signing, including the
"previous" key and the post-quantum key, not only the active classic one.
On 2026-11-25 Play sent Android 12–16 phones APKs signed with the previous key
while the page showed a newer quantum-ready key, and Google sign-in failed with
`[16] Account reauth failed` right after the account picker. Registered now:

```text
Previous app signing key   SHA-1   2A:28:FD:18:FE:B6:A1:05:3E:13:31:45:BA:82:72:22:C3:E0:5E:86
                           SHA-256 1C:1F:9C:49:B8:AF:09:44:62:FB:40:92:AA:49:68:4A:F0:C7:1B:8A:9D:E4:BE:00:65:7C:56:89:47:35:07:C6
Active key, classic        SHA-1   A0:75:CA:72:F7:72:03:92:35:1D:DE:0F:47:CF:42:A1:3D:98:D5:E5
                           SHA-256 BD:3A:11:40:18:B7:69:47:1D:A9:5D:DB:62:06:6D:8A:B5:44:2A:02:69:4A:1C:82:C9:17:F8:84:A3:4A:A9:AC
Active key, post-quantum   SHA-1   3D:B9:A0:F2:E8:3A:3A:E2:22:7D:98:76:9F:34:D3:E0:DB:1D:E9:23
                           SHA-256 61:01:B0:E0:38:61:F6:64:50:EE:CF:79:32:28:BD:45:FF:16:D0:73:9C:40:08:2D:74:CF:42:BB:D3:F7:FD:CA
```

To see which certificate a store install really uses, pull `base.apk` from the
phone (`adb shell pm path com.postdee.postdee_mobile`) and run
`apksigner verify --print-certs --max-sdk-version 36 base.apk`. Without the SDK
limit, apksigner 37 stops on the ML-DSA post-quantum signer. Adding a
fingerprint takes effect without a new build; `test/production_config_files_test.dart`
checks that `google-services.json` keeps all of these certificates.

6. Download Android config to:

```text
apps/mobile/android/app/google-services.json
```

7. Add the iOS app with bundle id:

```text
com.postdee.postdeeMobile
```

8. Download iOS config to:

```text
apps/mobile/ios/Runner/GoogleService-Info.plist
```

9. Set the Web client id as the mobile server client id:

```powershell
--dart-define=GOOGLE_SERVER_CLIENT_ID=121898224944-1hkh1mrfb5lc1ltraapu10lj1ib465vj.apps.googleusercontent.com
```

10. Run the app with Firebase enabled:

```powershell
cd apps/mobile
..\..\.tools\flutter\bin\flutter.bat run --dart-define=ENABLE_FIREBASE_AUTH=true --dart-define=GOOGLE_SERVER_CLIENT_ID=121898224944-1hkh1mrfb5lc1ltraapu10lj1ib465vj.apps.googleusercontent.com
```

11. Test Google Sign-In on a real Android or iOS device.
12. Use the Home screen Phone verification card to send an SMS OTP, verify the code, link the phone number to the Firebase user, and refresh the Firebase ID token before testing Basic posting.

## Phone verification countries (SMS region policy)

Launch scope is Thailand and the other ASEAN member states except Brunei and
Timor-Leste (owner decision 2026-11-13; Brunei and Timor-Leste closed on
2026-12-04 because Google Play cannot sell subscriptions there, and the owner's
rule is no verification SMS where plans cannot be bought), Australia and New
Zealand (owner decision 2026-11-28), the United Arab Emirates, Qatar, Kuwait
and Sri Lanka (owner decision 2026-11-29), Japan (owner decision 2026-12-03),
Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua
New Guinea and Belize (owner decision 2026-12-03), and Mexico, Colombia,
Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador,
Bolivia, Paraguay, Ecuador, Nicaragua and Brazil (owner decision
2026-12-09), 36 countries in all. The app's phone
verification screen offers only these countries in its country picker and
refuses a typed `+` number from anywhere else
(`apps/mobile/lib/features/auth/phone_verification_countries.dart`):

| Country | ISO | Code |
| --- | --- | --- |
| Thailand | TH | +66 |
| Cambodia | KH | +855 |
| Indonesia | ID | +62 |
| Laos | LA | +856 |
| Malaysia | MY | +60 |
| Myanmar | MM | +95 |
| Philippines | PH | +63 |
| Singapore | SG | +65 |
| Vietnam | VN | +84 |
| Australia | AU | +61 |
| New Zealand | NZ | +64 |
| United Arab Emirates | AE | +971 |
| Qatar | QA | +974 |
| Kuwait | KW | +965 |
| Sri Lanka | LK | +94 |
| Japan | JP | +81 |
| Hong Kong | HK | +852 |
| Bahamas | BS | +1 242 |
| Solomon Islands | SB | +677 |
| Vanuatu | VU | +678 |
| Micronesia | FM | +691 |
| Papua New Guinea | PG | +675 |
| Belize | BZ | +501 |
| Mexico | MX | +52 |
| Colombia | CO | +57 |
| Chile | CL | +56 |
| Dominican Republic | DO | +1 809, +1 829, +1 849 |
| Panama | PA | +507 |
| Guatemala | GT | +502 |
| Honduras | HN | +504 |
| El Salvador | SV | +503 |
| Bolivia | BO | +591 |
| Paraguay | PY | +595 |
| Ecuador | EC | +593 |
| Nicaragua | NI | +505 |
| Brazil | BR | +55 |

The Bahamas share `+1` with the United States and Canada. The app keeps the
area code 242 inside the Bahamas' code, so a `+1` number from anywhere else is
refused; the Firebase policy can only allow the whole of `BS`. The Dominican
Republic shares `+1` too: the app accepts a `+1` number only with its area
codes 809, 829 or 849 (and drops a leading long-distance `1` from a locally
typed number), while the Firebase policy allows the whole of `DO`.

The app check runs on the phone and can be bypassed, so set the same list in
every Firebase project that sends real SMS:

Sale-only countries (owner decision 2026-12-10): Google Play also sells plans
in Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada, but they stay out of this table and
out of the SMS region policy because their fake-SMS fraud risk is high. The
app reads their `+` prefixes (`phoneSaleOnlyCountryPrefixes`) only to tell
the seller that free credits are not offered there and to open the plans
page; it requests no SMS. Opening one of them for SMS means moving it into
the table, the app list and the policy together.

1. Firebase Console > Authentication > Settings > SMS region policy.
2. Choose "Allow" and select exactly the countries in the table.
3. Save, then send one OTP to an allowed number and confirm a number from a
   country outside the list is refused.

Current state:

- **Production (`postdee-3c163`):** "Allow" with exactly the 36 countries in
  the table. The first 13 were set on 2026-11-28 (before that day it allowed
  Thailand only), the UAE, Qatar, Kuwait and Sri Lanka were added on
  2026-11-29, Japan on 2026-12-03, the seven from Hong Kong to Belize on
  2026-12-03, Brunei and Timor-Leste were removed on 2026-12-04, and the
  thirteen from Mexico to Brazil were added on 2026-12-10. Firebase
  names Myanmar "Myanmar (Burma)". Installed builds up to 2013 still list
  Brunei and Timor-Leste and not the seven; from those builds an SMS to Brunei
  or Timor-Leste is refused by the policy. Installed builds up to 2020 do not
  list the thirteen Latin-American countries; 2021 is the first build that
  does, so until it ships nobody there can verify a phone. Every added
  country widens the room for SMS-pumping fraud: the monthly SMS budget alert
  watches the cost, and reCAPTCHA SMS defense (below) is still off. No real
  OTP has been sent to a newly added country yet.
- **Staging (`project-798caf7e-85b8-45e3-af7`):** "Allow" with an empty list.
  It was not changed.

To open or close a country, change the list in
`phone_verification_countries.dart`, this table and the Firebase policy in the
same change. Changing the policy is a Firebase setting and needs the owner's
approval.

### SMS fraud check (reCAPTCHA SMS defense)

SMS pumping (bots requesting codes to premium numbers) is the main cost risk of
phone verification. reCAPTCHA SMS defense lets the sign-in system score every
SMS request from 0.0 (looks genuine) to 1.0 (looks like toll fraud) before it
sends the code. Owner approval (2026-12-03): turn it on in audit mode first,
Staging before Production, then decide on blocking from the scores.

- **App:** the Android app depends on
  `com.google.android.recaptcha:recaptcha` 18.7.1 (`android/app/build.gradle.kts`,
  checked by `test/sms_defense_config_test.dart`); Firebase Auth Android
  24.x comes from the plugin's BoM. Google requires 18.5.1 or later and Firebase
  Auth 23.1.0 or later. The first build with it is 2014. iOS would need the
  reCAPTCHA iOS SDK (Firebase iOS 11.6.0 or later) and is not set up; phone
  verification runs in the Android app only today.
- **Project setting** (Identity Toolkit `projects.updateConfig`, field
  `recaptchaConfig`): `phoneEnforcementState` is `OFF`, `AUDIT` ("assessment is
  created, result is not used to enforce") or `ENFORCE`;
  `useSmsTollFraudProtection: true` turns on the toll fraud score;
  `tollFraudManagedRules: [{ startScore, action: BLOCK }]` blocks requests whose
  score is above `startScore` (0.0 to 0.9; Google suggests starting at 0.8)
  and only acts in `ENFORCE`. It needs the reCAPTCHA Enterprise API enabled in
  the same Google Cloud project.
- **Audit first:** `AUDIT` blocks nothing, so builds without the SDK keep
  working. `ENFORCE` refuses requests from app versions without reCAPTCHA
  (Google: enforcing "breaks prior app versions that are not integrated with
  reCAPTCHA"), so switch to it only after almost every installed build is 2014
  or later, and only with the owner's approval.
- **Reading the scores:** Cloud Monitoring, resource "Identity Toolkit Tenant",
  metrics `identitytoolkit.googleapis.com/recaptcha/sms_tf_risk_scores`
  (score spread), `.../recaptcha/token_count` (`MISSING` = an old build) and
  `.../recaptcha/verdict_count`.
- **Billing account:** Firebase enables SMS defense only in a project linked
  to a billing account ("reCAPTCHA Enterprise integration can only be enabled
  with a valid billing account").
- **State (2026-12-04):** not switched on in any project. In Staging the
  reCAPTCHA Enterprise API is enabled, but the Firebase console's "Enable
  reCAPTCHA SMS defense for your project" button stays disabled because the
  Staging project has no billing account; linking one needs the owner.
  Production is untouched.

## Backend Checklist

Set backend auth to Firebase after mobile sign-in works:

```env
AUTH_PROVIDER="firebase"
FIREBASE_PROJECT_ID="postdee-3c163"
```

Then test:

- `GET /auth/me` with a real Firebase ID token.
- `POST /posts` with the same token after phone verification. Basic should be blocked until the token includes `phone_number`.
- `POST /captions/generate` with the same token and Starter or Pro entitlement.

## App Check (only the genuine app may call the API)

Since 2026-11-25 the app sends an App Check token with signed-in API requests
and the API can check it (`APP_CHECK_MODE`, see API.md "Firebase App Check").
The code ships with the API in `off`; the console steps below and each mode
change need the owner's approval. Plan and rollout order:
`docs/superpowers/plans/2026-11-23-app-check.md`.

Providers used by the app:

| Build | Provider |
| --- | --- |
| Android Release (`com.postdee.postdee_mobile`) | Play Integrity |
| Android Debug and Profile (Staging, `.staging`) | Debug provider |
| iOS Release | DeviceCheck (App Attest later: it needs the App Attest capability in the provisioning profile used by CI) |
| iOS Debug | Debug provider |

Production `postdee-3c163`:

1. Play Console → App integrity → Play Integrity API: link the app to the
   Google Cloud project of `postdee-3c163`.
2. Firebase console → App Check → Apps → Android app
   `1:121898224944:android:c0d6b95e19db2a60a6ccf5`: register Play Integrity.
   Its SHA-256 list must contain every Play app signing certificate (the
   previous key `1C:1F:9C:49:…:07:C6` and the active key `BD:3A:11:40:…:A9:AC`,
   see 5b above), which are already registered.
3. iOS app: register DeviceCheck (needs a DeviceCheck key from the Apple
   developer account).
4. Do not turn on console enforcement for Firebase Authentication or other
   Firebase products; the API decides through `APP_CHECK_MODE`.

Staging project:

1. Firebase console → App Check → the Android Staging app: register the debug
   provider.
2. Each test device prints a debug token in logcat the first time the Staging
   app asks for one, or uses the one in `APP_CHECK_DEBUG_TOKEN`
   (an optional key in the ignored `staging.local.json`, passed as a build
   define by `tool/postdee-staging.ps1`). Register each token under
   "Manage debug tokens". Never register debug tokens in Production.

API environment per service: `APP_CHECK_ALLOWED_APP_IDS` = that project's
PostDee Android and iOS Firebase app ids; `APP_CHECK_MODE` starts at
`monitor`, and moves to `enforce` only after the monitor numbers show valid
tokens on nearly all signed-in requests.

## Staging Firebase Project

Added 2026-11-01. Staging uses its own Firebase project, separate from
Production (`postdee-3c163`), so test accounts, tokens, and push never mix with
real users.

| Item | Staging | Production |
| --- | --- | --- |
| Android package | `com.postdee.postdee_mobile.staging` (Debug builds) | `com.postdee.postdee_mobile` (Release) |
| Android config file | `apps/mobile/android/app/src/debug/google-services.json` | `apps/mobile/android/app/google-services.json` |
| Firebase project id | the `project_id` in the debug config file | `postdee-3c163` |
| Mobile defines | `apps/mobile/staging.local.example.json` (`GOOGLE_SERVER_CLIENT_ID`, `ENABLE_FIREBASE_AUTH=true`, `ALLOW_LOCAL_MOCK_AUTH=false`) | ignored `apps/mobile/production.local.json` |
| API service | `postdee-api-staging` (`render.staging.yaml`) | `postdee-api` (`render.yaml`) |

- Build installed Staging apps only through `apps/mobile/tool/postdee-staging.ps1`;
  see `apps/mobile/README.md` → "Android Debug Staging". A raw build without its
  defines disables Firebase Auth.
- On the Staging API, set `FIREBASE_PROJECT_ID` to the Staging project and
  `FIREBASE_SERVICE_ACCOUNT_JSON` to that project's own service account (both
  Dashboard secrets). With the service account the API also rejects revoked or
  disabled users. `FIREBASE_AUTH_DELETE_ENABLED` (on for Staging since
  2026-11-23) and `PUSH_SENDER` decide whether account deletion and push
  actually call Firebase; confirm their live values in the Dashboard rather than
  assuming the Blueprint defaults. Deletion also needs the Firebase
  Authentication Admin role on the Staging service account
  (`postdee-admin-verifier`).
- A machine or CI that signs Debug builds with a different keystore must register
  its SHA-1 and SHA-256 in the Staging Firebase project.
- The admin console's `ADMIN_FIREBASE_WEB_CONFIG` must point to the same Firebase
  project as the API it runs on.
- Website (2026-11-29): the Staging project has a second web app, "PostDee Web
  Staging", whose public settings are in
  `apps/mobile/lib/core/auth/firebase_web_options.dart`; Staging website builds
  (`POSTDEE_STAGING_BUILD=true`) use it. Its authorized domains include
  `app.postdee.link` and `postdee-web-staging.pages.dev`. The same two domains
  were first added to the Production project by mistake that day and removed
  again on the owner's OK.
- Production website (2026-12-01, owner approval): the Production project's
  web app "PostDee Web" (also in `firebase_web_options.dart`) serves
  `postdee.app` (since 2026-12-02) and `app.postdee.link`. The Production
  project's authorized domains are `localhost`, its `firebaseapp.com` and
  `web.app` hosts, `postdee-api.onrender.com`, `postdee.link`,
  `app.postdee.link`, `postdee-web.pages.dev` and `postdee.app`. The Staging site moved to `staging.postdee.link`,
  which the Staging project authorizes; `app.postdee.link` was then removed
  from the Staging project.

## Local Development Mode

Firebase Auth is off by default in local scaffolding. In that mode, the Flutter app uses mock development headers such as:

```text
x-postdee-user-id: local-dev-user
x-postdee-subscription-plan: PRO
x-postdee-phone-verified: true
x-postdee-phone-number: +66812345678
```

This is useful for development only. Production must use Firebase ID tokens.

## Current Project Behavior

- If Firebase Auth is disabled, the app shows a local mock auth message.
- If Firebase Auth is enabled but project files are missing, the app keeps running and shows the setup issue instead of crashing.
- If Firebase Auth is initialized, the Google Sign-In gateway can create a Firebase session and the API client sends the ID token automatically.
- The Apple Sign-In gateway is implemented the same way. With Firebase
  initialized it presents the native Apple sheet on iOS; it still needs the Apple
  provider enabled and the iOS "Sign in with Apple" capability to work on device.
- The Home screen can send and confirm Firebase Phone OTP codes after the user signs in with Google.
- The backend unlocks the Basic 3-post free quota only when the authenticated user has a verified phone number.

## Email and SMS templates (language and sender)

Firebase itself sends the password reset email, the email verification email
and the phone sign-in SMS code; PostDee has no email service of its own.

- **Language (app, 2026-12-17):** start-up calls
  `followAppLanguageInFirebaseAuth` (`features/auth/firebase_auth_language.dart`),
  which sets the Firebase Auth language to the member's interface language and
  follows every change: `th`, `en`, `vi`, `fil`, `ja`, `es-419`, `pt-BR`. A
  language Firebase has no template for falls back to the console's
  "Template language" (English).
- **Keep the default subject and message.** Firebase translates only its own
  default text; it asks for a template to be reset to the default before its
  language changes. Change the sender, not the wording.
- **Production `postdee-3c163` now (changed 2026-12-17 with the owner's
  yes):** Project settings > General > **Public-facing name `PostDee`**,
  which every template prints through `%APP_NAME%`: the subjects ("Reset
  your password for %APP_NAME%"), the sign-off ("Your %APP_NAME% team") and
  the SMS ("%LOGIN_CODE% is your verification code for %APP_NAME%.").
  Authentication > Templates > all four emails (verification, password
  reset, email change, multi-factor enrollment): **Sender name `PostDee`**.
  Unchanged: Template language English; subjects and messages at Firebase's
  default text; From `noreply@postdee-3c163.firebaseapp.com`; Reply to
  `noreply`; the Support email is the owner's personal Gmail.
- **Before 2026-12-17** the public-facing name was `project-121898224944`
  and no sender name was set, so emails and SMS codes named the project
  number instead of PostDee. To undo, set those two fields back in the same
  places. The Staging project was not checked or changed.
- **Not done (owner decision needed):** Customize domain, so the mail comes
  from a `postdee.link` address. It needs DNS records in Cloudflare, so it
  is a DNS change as well, and mail can land in spam until they are right.

## Sign-In Recovery

- Google initialization and the account picker may take up to 120 seconds. After
  Google returns a token, Firebase credential exchange and ID-token retrieval
  have a separate 30-second deadline. The controller also bounds the whole
  interactive sign-in to 150 seconds; email sign-in is bounded to 30 seconds.
- If sign-in times out, the app shows a Thai error and enables the login buttons
  again, so the user can retry Google or use email. Analytics events do not block
  sign-in, sign-out, or recovery. Duplicate login/logout requests are guarded.
- A Google result arriving after its deadline does not start Firebase sign-in.
  The controller ignores results from expired attempts, after sign-out, and after
  disposal. Firebase credential refresh rejects a live UID that differs from
  the app session instead of sending a token for another account.
- These deadlines stop the app waiting; they cannot cancel an in-flight native
  Google/Firebase SDK operation. If Google Play Services itself stops responding
  on an emulator, reopen PostDee and retry with the Google account already on the
  device. Do not clear emulator or Google Play Services data as a login fix.
