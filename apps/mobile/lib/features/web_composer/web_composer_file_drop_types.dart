import 'package:cross_file/cross_file.dart';

/// A listener for files dragged onto the browser page; [cancel] stops it.
abstract interface class WebComposerFileDropSubscription {
  void cancel();
}

/// Starts listening for files dragged onto the whole browser page.
///
/// [accepts] says whether a drop would be used right now; while it is false
/// the page still swallows the drop, so the browser never leaves the app to
/// open the file. [onDragging] reports a drag with files entering (true) or
/// leaving (false) the page; [onDrop] gets every dropped file.
typedef WebComposerFileDropListener = WebComposerFileDropSubscription Function({
  required bool Function() accepts,
  required void Function(bool dragging) onDragging,
  required void Function(List<XFile> files) onDrop,
});

/// The subscription of builds that have no browser page.
class NoWebComposerFileDrops implements WebComposerFileDropSubscription {
  const NoWebComposerFileDrops();

  @override
  void cancel() {}
}
