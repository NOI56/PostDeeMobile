import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'postdee_layout.dart';

/// Names the page in the browser tab while [child] is shown: the tab reads
/// `'$page | $appTitle'`, where the app title comes from the nearest [Title]
/// above (MaterialApp's "PostDee" or "PostDee Staging").
///
/// Website only. In the phone app it does nothing at all, so the Android
/// recent-apps label stays the app's name. Flutter's [Title] sets the tab
/// once and does not restore it, so this widget puts the app title back
/// itself when it goes away.
class PostDeeWebTabTitle extends StatefulWidget {
  const PostDeeWebTabTitle(
      {super.key, required this.page, required this.child});

  /// The page's name, already in the interface language.
  final String page;

  final Widget child;

  @override
  State<PostDeeWebTabTitle> createState() => _PostDeeWebTabTitleState();
}

class _PostDeeWebTabTitleState extends State<PostDeeWebTabTitle> {
  /// What this widget last sent, so a rebuild with the same text and colour
  /// sends nothing.
  String? _sent;
  int? _sentColor;
  String _appTitle = _fallbackTitle;
  int? _appColor;

  static const _fallbackTitle = 'PostDee';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apply();
  }

  @override
  void didUpdateWidget(PostDeeWebTabTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _apply();
  }

  /// Titled pages on screen, oldest first. A page that replaces another in
  /// the same frame (the sign-in page moving between its wide and narrow
  /// layouts) mounts before the old one is disposed, so the old one must not
  /// put the app title back over the new one's.
  static final _active = <_PostDeeWebTabTitleState>[];

  void _apply() {
    if (!PostDeeLayout.isWeb) return;
    if (!_active.contains(this)) _active.add(this);
    final app = context.findAncestorWidgetOfExactType<Title>();
    final title = app?.title ?? '';
    _appTitle = title.isEmpty ? _fallbackTitle : title;
    _appColor = app?.color.toARGB32();
    final label = '${widget.page} | $_appTitle';
    // [Title] sends the app title again when its colour changes, so a new
    // colour needs this page's title again too.
    if (label == _sent && _appColor == _sentColor) return;
    _sent = label;
    _sentColor = _appColor;
    _send(label);
  }

  void _send(String label) {
    SystemChrome.setApplicationSwitcherDescription(
        ApplicationSwitcherDescription(label: label, primaryColor: _appColor));
  }

  @override
  void dispose() {
    final wasActive = _active.remove(this);
    if (wasActive && _sent != null) {
      if (_active.isEmpty) {
        _send(_appTitle);
      } else {
        // The newest page still on screen keeps the tab.
        final newest = _active.last;
        if (newest._sent != null) newest._send(newest._sent!);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
