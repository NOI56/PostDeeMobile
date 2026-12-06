import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/postdee_line_breaks.dart';
import 'publish_post_preview.dart';

/// The full-screen look every clip viewer shares with the review preview:
/// the clip edge to edge under the post mock-up, a tap anywhere plays or
/// pauses, and only a back button, a title and an optional [trailing]
/// button sit on top.
///
/// Playback stays with the caller. Every label is already localized.
class PostVideoImmersiveFrame extends StatelessWidget {
  const PostVideoImmersiveFrame({
    super.key,
    required this.title,
    required this.preview,
    required this.video,
    required this.ready,
    required this.playing,
    required this.enabled,
    required this.playbackLabel,
    required this.onTogglePlayback,
    this.subtitle,
    this.hasStartedPlayback = false,
    this.onShowCover,
    this.message,
    this.trailing,
  });

  /// A clip with no caption or channel yet still gets the same mock-up.
  static final clipOnly = PublishPostPreviewData(channels: const [], caption: '');

  final String title;
  final String? subtitle;
  final PublishPostPreviewData preview;
  final Widget video;
  final bool ready;
  final bool playing;
  final bool enabled;
  final String playbackLabel;
  final VoidCallback onTogglePlayback;
  final bool hasStartedPlayback;
  final VoidCallback? onShowCover;
  final String? message;

  /// A 48-wide button in the top-right corner, such as the composer's
  /// "edit clip" scissors. Null keeps the space empty so the title stays
  /// centred.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final outer = Theme.of(context);
    // Staging's outer banner uses the app theme above this dark route.
    final lightStagingBar =
        const bool.fromEnvironment('POSTDEE_STAGING_BUILD') &&
            outer.brightness == Brightness.light;
    final systemBars = lightStagingBar
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;
    final message = this.message;
    final subtitle = this.subtitle;
    return Theme(
      data: outer.copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          surface: Color(0xFF202020),
        ),
        textTheme: outer.textTheme.apply(
          bodyColor: Colors.white,
          displayColor: Colors.white,
        ),
      ),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.black,
        ),
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            key: const ValueKey('post-video-preview-immersive'),
            fit: StackFit.expand,
            children: [
              Tooltip(
                message: playbackLabel,
                child: Semantics(
                  button: true,
                  enabled: enabled,
                  label: playbackLabel,
                  child: GestureDetector(
                    key: const ValueKey('post-video-preview-play'),
                    behavior: HitTestBehavior.opaque,
                    onTap: enabled ? onTogglePlayback : null,
                    child: PublishPostPreviewPane(
                      immersive: true,
                      data: preview,
                      video: Stack(fit: StackFit.expand, children: [
                        video,
                        if (ready && !playing)
                          const Center(
                            child: IgnorePointer(
                              child: ExcludeSemantics(
                                child: Icon(Icons.play_arrow_rounded,
                                    size: 76, color: Colors.white70),
                              ),
                            ),
                          ),
                      ]),
                      hasStartedPlayback: hasStartedPlayback,
                      isPlaying: playing,
                      onShowCover: onShowCover,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 8,
                right: 8,
                child: SafeArea(
                  bottom: false,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(children: [
                      IconButton(
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        color: Colors.white,
                        icon: const Icon(Icons.arrow_back_ios_new, size: 26),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600)),
                            if (subtitle != null)
                              Text(subtitle,
                                  key: const ValueKey(
                                      'post-video-preview-subtitle'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 13)),
                          ],
                        ),
                      ),
                      // Balances the back button so the title stays centred.
                      SizedBox(width: 48, child: trailing),
                    ]),
                  ),
                ),
              ),
              if (message != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 16,
                  child: Material(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: PostDeeBalancedWrap(child: Text(message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white))),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
