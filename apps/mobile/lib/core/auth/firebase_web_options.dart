import 'package:firebase_core/firebase_core.dart';

import '../config/app_config.dart';

/// Firebase project settings for the PostDee browser app.
///
/// Firebase web configuration values identify the public app; they are not
/// service-account credentials or server secrets.
///
/// Staging has its own Firebase project (see FIREBASE_SETUP.md, "Staging
/// Firebase Project"), so a Staging website build must sign in there: the
/// Staging API only accepts tokens from that project, and test accounts must
/// never be created among real users.
class PostDeeFirebaseWebOptions {
  const PostDeeFirebaseWebOptions._();

  /// The project of this build, chosen by `POSTDEE_STAGING_BUILD`.
  static FirebaseOptions get currentPlatform =>
      forBuild(isStaging: AppConfig.isStagingBuild);

  static FirebaseOptions forBuild({required bool isStaging}) =>
      isStaging ? staging : production;

  /// Web app "PostDee Web" in project `postdee-3c163`.
  static const production = FirebaseOptions(
    apiKey: 'AIzaSyD4Tavx7UVoQpz8Cqk4e_SIGxYkY4V2AGg',
    appId: '1:121898224944:web:010758af2b5bfeeaa6ccf5',
    messagingSenderId: '121898224944',
    projectId: 'postdee-3c163',
    authDomain: 'postdee-3c163.firebaseapp.com',
    storageBucket: 'postdee-3c163.firebasestorage.app',
  );

  /// Web app "PostDee Web Staging" (created 2026-11-29) in the Staging
  /// project.
  static const staging = FirebaseOptions(
    apiKey: 'AIzaSyC2Zt-pK03Q-OqodUWCgK9YokrzMfkkBzU',
    appId: '1:948899042298:web:b720cda88213d22f1a4a43',
    messagingSenderId: '948899042298',
    projectId: 'project-798caf7e-85b8-45e3-af7',
    authDomain: 'project-798caf7e-85b8-45e3-af7.firebaseapp.com',
    storageBucket: 'project-798caf7e-85b8-45e3-af7.firebasestorage.app',
  );
}
