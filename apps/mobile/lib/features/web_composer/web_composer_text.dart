import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_text.dart';

/// App-owned copy of the website's create-post page: the Thai text, or the
/// English text translated for Vietnamese and Filipino from
/// `postdee_copy_uploader.dart`. Never pass customer content here.
///
/// Keep each literal on one line (a test reads them from the source to check
/// every language has its text) and name interpolations the same as the
/// `{placeholders}` in the catalog.
String webComposerText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);
