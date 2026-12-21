import 'package:cross_file/cross_file.dart';
import 'package:flutter/widgets.dart';

import 'web_composer_file_drop.dart';

/// Takes video files dragged from the computer onto the create-post page.
///
/// It listens for the whole time the page is open, so a file dropped while
/// the page is busy or covered (a sheet, a dialog, Connect channels) is
/// swallowed instead of opening in the browser, and only used while
/// [enabled] and this page's route is on top.
class WebComposerDropTarget extends StatefulWidget {
  const WebComposerDropTarget({
    super.key,
    required this.listen,
    required this.enabled,
    required this.onDraggingChanged,
    required this.onDrop,
    required this.child,
  });

  final WebComposerFileDropListener listen;
  final bool enabled;
  final ValueChanged<bool> onDraggingChanged;
  final ValueChanged<List<XFile>> onDrop;
  final Widget child;

  @override
  State<WebComposerDropTarget> createState() => _WebComposerDropTargetState();
}

class _WebComposerDropTargetState extends State<WebComposerDropTarget> {
  WebComposerFileDropSubscription? _subscription;
  ModalRoute<Object?>? _route;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(WebComposerDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listen != widget.listen) {
      _subscription?.cancel();
      _subscribe();
    }
    if (!widget.enabled && _dragging) {
      _dragging = false;
      // Reported after this build: the page is rebuilding right now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dragging) widget.onDraggingChanged(false);
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _subscribe() {
    _subscription = widget.listen(
      accepts: _accepts,
      onDragging: _setDragging,
      onDrop: _drop,
    );
  }

  bool _accepts() => mounted && widget.enabled && (_route?.isCurrent ?? true);

  void _setDragging(bool dragging) {
    final next = dragging && _accepts();
    if (!mounted || next == _dragging) return;
    _dragging = next;
    widget.onDraggingChanged(next);
  }

  void _drop(List<XFile> files) {
    _setDragging(false);
    if (_accepts() && files.isNotEmpty) widget.onDrop(files);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
