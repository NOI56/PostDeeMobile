part of 'web_calendar_page.dart';

/// Channel logos inside a chip.
const _chipLogoSize = 14.0;

/// A month chip shows this many logo slots; with more channels the last
/// slot reads "+N".
const _monthChipLogoSlots = 2;
const _weekChipLogoSlots = 3;

/// The caption start a chip's tooltip shows.
const _tooltipCaptionLength = 140;

/// How a chip draws its post's status. The four states a seller follows
/// differ by more than hue: waiting is an amber fill, sending a white chip
/// with a green outline, sent a green fill, and failed a red fill with a red
/// outline and a bolder time, so a failed post always stands out. Other
/// states (partly sent, result unknown) keep their status tint.
class _ChipStatusStyle {
  factory _ChipStatusStyle.of(CalendarPostResult post, PostStatusInfo info) {
    final sending = post.status.trim().toUpperCase() == 'PUBLISHING' &&
        !hasUnconfirmedDeliveryOutcome(post.platformResults) &&
        !info.waitsForMember;
    final failed = info.tone == PostStatusTone.problem;
    return _ChipStatusStyle._(
      background: sending ? AppTheme.glass : info.background,
      ink: info.foreground,
      outline: failed
          ? BorderSide(color: AppTheme.statusProblemInk, width: 1.5)
          : sending
              ? BorderSide(color: AppTheme.statusDoneInk)
              : BorderSide.none,
      strong: failed,
    );
  }

  const _ChipStatusStyle._({
    required this.background,
    required this.ink,
    required this.outline,
    required this.strong,
  });

  final Color background;
  final Color ink;
  final BorderSide outline;

  /// The time is bolder (failed posts).
  final bool strong;
}

List<SocialPlatform> _platformsOf(CalendarPostResult post) => post.platforms
    .toSet()
    .map(_platformFor)
    .whereType<SocialPlatform>()
    .toList();

/// "Caption start…" for a tooltip, cut at a word when it can be.
String _captionStart(String caption) {
  if (caption.length <= _tooltipCaptionLength) return caption;
  final cut = caption.substring(0, _tooltipCaptionLength);
  final space = cut.lastIndexOf(' ');
  return '${(space > _tooltipCaptionLength ~/ 2 ? cut.substring(0, space) : cut).trimRight()}…';
}

/// A post inside a day: its channel logos, time and caption on the status
/// colours. [twoLines] gives the week view's taller chip, which also names
/// the status. Hovering shows the time, the status word and the caption
/// start.
class _PostChip extends StatelessWidget {
  const _PostChip({
    required this.view,
    required this.post,
    this.twoLines = false,
  });

  final CalendarLayoutView view;
  final CalendarPostResult post;
  final bool twoLines;

  @override
  Widget build(BuildContext context) {
    final language = postDeeLanguageCode(context);
    final info = postStatusInfo(post, languageCode: language, compact: true);
    final style = _ChipStatusStyle.of(post, info);
    final time = _timeOf(view, post);
    final caption = _oneLineCaption(post);
    final platforms = _platformsOf(post);
    final ink = style.ink;
    final timeStyle = AppTheme.uiFont(
        fontSize: AppTheme.fontCaption,
        fontWeight: style.strong ? FontWeight.w700 : FontWeight.w600,
        color: ink);
    final captionStyle = AppTheme.uiFont(
        fontSize: AppTheme.fontCaption,
        fontWeight: FontWeight.w400,
        color: ink);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        side: style.outline);
    void open() => _openPost(context, view, post);
    final content = twoLines
        ? Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceXs + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // A Wrap, so a narrow column moves the logos under the time
                // instead of overflowing.
                Wrap(
                  spacing: AppTheme.spaceXs,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(time, maxLines: 1, style: timeStyle),
                    _ChipLogos(
                      post: post,
                      platforms: platforms,
                      slots: _weekChipLogoSlots,
                      ink: ink,
                    ),
                  ],
                ),
                if (caption.isNotEmpty)
                  PostDeeBalancedWrap(
                      child: Text(caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: captionStyle)),
                Text(
                  info.label,
                  key: ValueKey('web-calendar-chip-${post.id}-status'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiFont(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w600,
                      color: ink),
                ),
              ],
            ),
          )
        : SizedBox(
            height: MediaQuery.textScalerOf(context).scale(_chipHeight),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceXs + 2),
              child: Row(
                children: [
                  _ChipLogos(
                    post: post,
                    platforms: platforms,
                    slots: _monthChipLogoSlots,
                    ink: ink,
                  ),
                  if (platforms.isNotEmpty)
                    const SizedBox(width: AppTheme.spaceXs),
                  // One run of text, so a narrow cell cuts the caption (and
                  // at worst the time) instead of overflowing.
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: time, style: timeStyle),
                        if (caption.isNotEmpty)
                          TextSpan(text: ' $caption', style: captionStyle),
                      ]),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          );
    final channelNames = platforms
        .map((platform) => platform.localizedLabel(language))
        .join(', ');
    final shownCaption = caption.isEmpty
        ? postDeeText(context, '(ไม่มีแคปชั่น)', 'No caption')
        : _captionStart(caption);
    return Semantics(
      key: ValueKey('web-calendar-chip-${post.id}'),
      button: true,
      label: '$time $caption ${info.label} $channelNames',
      onTap: open,
      child: PostDeePressFeedback(
        child: ExcludeSemantics(
          child: Tooltip(
            key: ValueKey('web-calendar-chip-${post.id}-tooltip'),
            message: '$time  ${info.label}\n$shownCaption',
            excludeFromSemantics: true,
            waitDuration: PostDeeMotion.stateChange,
            child: Material(
              color: style.background,
              shape: shape,
              child: InkWell(
                onTap: open,
                customBorder: shape,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chip's channel logos: up to [slots] logos, the last slot reading "+N"
/// when the post goes to more channels.
class _ChipLogos extends StatelessWidget {
  const _ChipLogos({
    required this.post,
    required this.platforms,
    required this.slots,
    required this.ink,
  });

  final CalendarPostResult post;
  final List<SocialPlatform> platforms;
  final int slots;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    if (platforms.isEmpty) return const SizedBox.shrink();
    final overflow = platforms.length > slots;
    final shown = overflow ? platforms.take(slots - 1).toList() : platforms;
    final more = platforms.length - shown.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, platform) in shown.indexed) ...[
          if (index > 0) const SizedBox(width: 2),
          SocialPlatformLogo(
            key: ValueKey('web-calendar-chip-${post.id}-${platform.apiValue}'),
            platform: platform,
            size: _chipLogoSize,
            flat: true,
          ),
        ],
        if (more > 0) ...[
          const SizedBox(width: 2),
          Text(
            '+$more',
            key: ValueKey('web-calendar-chip-${post.id}-more-channels'),
            maxLines: 1,
            style: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: ink),
          ),
        ],
      ],
    );
  }
}
