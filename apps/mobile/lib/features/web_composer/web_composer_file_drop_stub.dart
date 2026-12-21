import 'package:cross_file/cross_file.dart';

import 'web_composer_file_drop_types.dart';

/// Android and iOS have no browser page to drop files on.
WebComposerFileDropSubscription listenForWebComposerFileDrops({
  required bool Function() accepts,
  required void Function(bool dragging) onDragging,
  required void Function(List<XFile> files) onDrop,
}) =>
    const NoWebComposerFileDrops();
