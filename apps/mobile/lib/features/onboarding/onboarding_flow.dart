import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/localization/postdee_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_system_bars.dart';
import 'onboarding_localizations.dart';
import 'onboarding_step_art.dart';

/// Persists whether the user finished (or skipped) first-run onboarding, so
/// the flow shows exactly once after the first sign-in.
class OnboardingSeenStore {
  const OnboardingSeenStore();

  static const _seenKey = 'postdee_onboarding_seen';

  /// When storage is unavailable (e.g. plugin missing in tests) treat the flow
  /// as already seen so onboarding never blocks the app.
  Future<bool> loadSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_seenKey) ?? false;
    } catch (_) {
      return true;
    }
  }

  Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_seenKey, true);
    } catch (_) {
      // Non-fatal: worst case the flow shows again next launch.
    }
  }
}

class _OnboardingStep {
  const _OnboardingStep({
    required this.title,
    required this.description,
    this.webDescription,
  });

  final String title;
  final String description;

  /// The website's wording when it differs from the phone app's.
  final String? webDescription;

  /// The website's sign-in names Threads as a fifth channel
  /// (`signInWebChannelsSentence`), so its first step does too; the phone
  /// app keeps its four channels.
  String get shownDescription =>
      PostDeeLayout.isWeb ? webDescription ?? description : description;
}

// Copy comes verbatim from the design handoff's OB_STEPS.
const _steps = [
  _OnboardingStep(
    title: 'เชื่อมช่องทางครั้งเดียว',
    description:
        'เชื่อม TikTok, YouTube Shorts, Instagram Reels และ Facebook Reels บนเพจ ไม่ต้องสลับหลายแอป',
    webDescription: onboardingWebChannelsDescription,
  ),
  _OnboardingStep(
    title: 'คลิปเดียว โพสต์ได้ทุกที่',
    description:
        'เลือกวิดีโอหนึ่งคลิป แล้วส่งขึ้นทุกช่องทางพร้อมกัน มี AI ช่วยเขียนแคปชั่นให้',
  ),
  _OnboardingStep(
    title: 'วางแผนโพสต์ในที่เดียว',
    description:
        'วางแผนโพสต์ในปฏิทิน และตรวจสอบสถานะการส่งแต่ละช่องทางในที่เดียว',
  ),
];

/// Three-step first-run intro, per design screen #2.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow(
      {super.key, required this.onFinished, this.onLocaleChanged});

  final VoidCallback onFinished;
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  static const _pageDuration = Duration(milliseconds: 300);
  static const _fadeDuration = Duration(milliseconds: 150);
  static const _dotDuration = Duration(milliseconds: 250);
  static const _contentMaxWidth = 300.0;
  static const _artGap = AppTheme.spaceXl + AppTheme.spaceSm;
  static const _titleGap = AppTheme.spaceMd;
  static const _titleLineHeight = 1.3;
  static const _descriptionLineHeight = 1.6;
  // The art takes about 30% of the content area within these bounds. On a
  // tight screen it shrinks to the floor, and below the floor it is hidden so
  // the title and description are never cut off.
  static const _artShare = 0.3;
  static const _artPreferredMinHeight = 96.0;
  static const _artMaxHeight = 176.0;
  static const _artMinHeight = 64.0;
  static const _contentTopMin = AppTheme.spaceLg;
  static const _contentBottom = AppTheme.spaceLg;

  final _pages = PageController();
  int _step = 0;

  /// Whether each step's content can still scroll further down.
  final _canScrollFurther = List<bool>.filled(_steps.length, false);

  /// Whether a swipe or a page animation is moving the pages.
  final _paging = ValueNotifier<bool>(false);

  /// Each page's vertical scroll offset, so the art drawn above the pages
  /// moves with its page.
  final _drift = _PageDrift(_steps.length);

  late final Listenable _artMotion =
      Listenable.merge([_pages, _paging, _drift]);

  /// The art plays its first appearance only the first time it is shown.
  bool _artIntroClaimed = false;

  bool get _isLastStep => _step == _steps.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    _paging.dispose();
    _drift.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(step);
    } else {
      _pages.animateToPage(step,
          duration: _pageDuration, curve: Curves.easeOut);
    }
  }

  void _next() {
    if (_isLastStep) {
      widget.onFinished();
      return;
    }
    _goToStep(_step + 1);
  }

  void _back() {
    if (_step > 0) _goToStep(_step - 1);
  }

  bool _trackScroll(int index, Notification notification) {
    final ScrollMetrics metrics;
    if (notification is ScrollNotification && notification.depth == 0) {
      metrics = notification.metrics;
    } else if (notification is ScrollMetricsNotification &&
        notification.depth == 0) {
      metrics = notification.metrics;
    } else {
      return false;
    }
    if (metrics.axis != Axis.vertical) return false;
    final pixels = metrics.pixels;
    _outsideLayout(() => _drift.record(index, pixels));
    final canScroll = metrics.extentAfter > 0;
    if (canScroll != _canScrollFurther[index]) {
      setState(() => _canScrollFurther[index] = canScroll);
    }
    return false;
  }

  /// Follows whether the pages are moving, so the art knows when a step has
  /// settled. Only the page view's own horizontal scrolling counts.
  bool _trackPaging(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.horizontal) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _outsideLayout(() => _paging.value = true);
    } else if (notification is ScrollEndNotification) {
      _outsideLayout(() => _paging.value = false);
    }
    return false;
  }

  /// Runs [change] now, or after this frame when a scroll notification
  /// arrives during layout (for example when the window is resized
  /// mid-swipe), where the art could not rebuild.
  void _outsideLayout(VoidCallback change) {
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      change();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) change();
    });
  }

  /// The pages' continuous position for the art, or the current step before
  /// the page view is laid out.
  double get _artPage {
    if (_pages.hasClients) {
      final page = _pages.page;
      if (page != null) {
        return page.clamp(0.0, _steps.length - 1.0).toDouble();
      }
    }
    return _step.toDouble();
  }

  /// The single onboarding art, drawn once above the pages in the place
  /// each page keeps empty for it. It follows the page position and the
  /// visible page's vertical offset, and lets every touch through.
  Widget _buildArt(double height, bool intro) => IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _artMotion,
              builder: (context, _) {
                final page = _artPage;
                return Transform.translate(
                  offset: Offset(0, -_drift.at(page)),
                  child: OnboardingStoryArt(
                    page: page,
                    settled: !_paging.value,
                    height: height,
                    intro: intro,
                  ),
                );
              },
            ),
          ),
        ),
      );

  static Color get _activeDotColor => AppTheme.accentCyanInk;
  static Color get _inactiveDotColor =>
      AppTheme.textMuted.withValues(alpha: 0.8);

  // A quiet hairline that is still visible at a glance on both themes
  // (about 1.7:1 on the page), unlike the card border, which nearly vanishes
  // on the light page.
  static Color get _scrollCueColor => AppTheme.textMuted.withValues(alpha: 0.4);

  TextStyle get _titleStyle =>
      AppTheme.screenTitle.copyWith(height: _titleLineHeight);

  TextStyle get _descriptionStyle => AppTheme.bodyText.copyWith(
        height: _descriptionLineHeight,
        color: AppTheme.textSecondary,
      );

  /// Height of the tallest title + description block across all steps, as
  /// laid out for the current locale, text scale and [width]. Using the
  /// tallest step keeps the art and title at one height on every step.
  double _tallestTextBlock(BuildContext context, double width) {
    var base = DefaultTextStyle.of(context).style;
    if (MediaQuery.boldTextOf(context)) {
      base = base.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    double measure(String message, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(
          text: localizeOnboardingMessage(context, message),
          style: base.merge(style),
        ),
        textAlign: TextAlign.center,
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var tallest = 0.0;
    for (final step in _steps) {
      tallest = math.max(
          tallest,
          measure(step.title, _titleStyle) +
              _titleGap +
              measure(step.shownDescription, _descriptionStyle));
    }
    return tallest.ceilToDouble();
  }

  Widget _buildPage(int index, double topGap, double? artHeight) {
    final step = _steps[index];
    return NotificationListener<Notification>(
      onNotification: (notification) => _trackScroll(index, notification),
      // The page view builds only the visible page at rest, so exactly one
      // page carries this key once a swipe or page animation has settled.
      child: SingleChildScrollView(
        key: const ValueKey('onboarding-content'),
        padding: EdgeInsets.fromLTRB(
            AppTheme.spaceXl, topGap, AppTheme.spaceXl, _contentBottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (artHeight != null) ...[
                  // The art is drawn once above the pages (_buildArt); the
                  // page keeps its room so the text never moves.
                  SizedBox(height: artHeight, width: double.infinity),
                  const SizedBox(height: _artGap),
                ],
                OnboardingText(
                  step.title,
                  textAlign: TextAlign.center,
                  style: _titleStyle,
                ),
                const SizedBox(height: _titleGap),
                OnboardingText(
                  step.shownDescription,
                  textAlign: TextAlign.center,
                  style: _descriptionStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, BoxConstraints constraints) {
    final areaHeight = constraints.maxHeight;
    final textWidth = math.max(
        0.0,
        math.min(
            constraints.maxWidth - 2 * AppTheme.spaceXl, _contentMaxWidth));
    // Text comes before decoration: measure the tallest real text block, give
    // the art what is left (shrinking it to its floor), and drop the art when
    // even the floor does not fit. Every step shares these numbers, so the art
    // and title sit at one height on all steps.
    final text = _tallestTextBlock(context, textWidth);
    final room = areaHeight - _contentTopMin - _contentBottom - text - _artGap;
    final preferred =
        (areaHeight * _artShare).clamp(_artPreferredMinHeight, _artMaxHeight);
    final fitted = math.min(preferred, room);
    final double? artHeight = fitted >= _artMinHeight ? fitted : null;
    final block =
        (artHeight == null ? 0 : artHeight + _artGap) + text + _contentBottom;
    final topGap = math.max(_contentTopMin, (areaHeight - block) / 2);
    final intro = artHeight != null && !_artIntroClaimed;
    if (artHeight != null) _artIntroClaimed = true;
    // The page view stays the first child whether or not the art shows, so
    // the pages keep their state when the art appears or steps aside.
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _trackPaging,
          child: PageView.builder(
            controller: _pages,
            itemCount: _steps.length,
            onPageChanged: (page) => setState(() => _step = page),
            itemBuilder: (context, index) =>
                _buildPage(index, topGap, artHeight),
          ),
        ),
        if (artHeight != null)
          Positioned(
            left: (constraints.maxWidth - textWidth) / 2,
            top: topGap,
            width: textWidth,
            height: artHeight,
            child: _buildArt(artHeight, intro),
          ),
      ],
    );
  }

  Widget _buildLanguageMenu(BuildContext context) {
    final labelStyle = AppTheme.uiFont(
      fontSize: AppTheme.fontLabel,
      fontWeight: FontWeight.w600,
      color: AppTheme.textMuted,
    );
    return PostDeePressFeedback(child: PopupMenuButton<Locale>(
      key: const ValueKey('onboarding-language'),
      tooltip: onboardingText(context, 'เปลี่ยนภาษา', 'Change language'),
      initialValue: normalizePostDeeUiLocale(Locale(postDeeLanguageCode(context))),
      onSelected: widget.onLocaleChanged,
      itemBuilder: (_) => [
        for (final locale in postDeeUiLocales)
          PopupMenuItem(value: locale, child: Text(postDeeLanguageName(locale))),
      ],
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(minHeight: AppTheme.buttonMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceMd),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.language, size: 20, color: AppTheme.textMuted),
            const SizedBox(width: AppTheme.spaceSm),
            Flexible(child: PostDeeBalancedWrap(child: Text(
                postDeeLanguageName(Locale(postDeeLanguageCode(context))),
                style: labelStyle))),
            const SizedBox(width: AppTheme.spaceXs),
            Icon(Icons.expand_more, size: 18, color: AppTheme.textMuted),
          ]),
        ),
      ),
    ));
  }

  Widget _buildProgress(BuildContext context, bool reduceMotion) => Semantics(
        key: const ValueKey('onboarding-progress'),
        label: onboardingStepLabel(context, _step + 1, _steps.length),
        child: ExcludeSemantics(
            child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _steps.length; i += 1) ...[
              if (i > 0) const SizedBox(width: 7),
              AnimatedContainer(
                duration: reduceMotion ? Duration.zero : _dotDuration,
                width: i == _step ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  // The current step is the strongest mark in both themes:
                  // wider and in the deep ink green. Inactive dots are muted
                  // text at 80%, which stays at 3:1 or more on both stops of
                  // the page background in both themes but reads quieter.
                  color: i == _step ? _activeDotColor : _inactiveDotColor,
                  borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                ),
              ),
            ],
          ],
        )),
      );

  Widget _buildActions(BuildContext context) => Row(
        children: [
          if (_step > 0) ...[
            MergeSemantics(
              key: const ValueKey('onboarding-back'),
              child: Semantics(
                button: true,
                label: onboardingText(context, 'ย้อนกลับ', 'Back'),
                child: PostDeePressFeedback(child: OutlinedButton(
                  onPressed: _back,
                  style: OutlinedButton.styleFrom(
                    minimumSize:
                        const Size.square(AppTheme.buttonMinHeight),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Icon(Icons.arrow_back, size: 24),
                )),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
          ],
          Expanded(
            child: PostDeePressFeedback(child: FilledButton(
              key: const ValueKey('onboarding-next'),
              onPressed: _next,
              child: OnboardingText(_isLastStep ? 'เริ่มใช้งาน' : 'ถัดไป',
                  textAlign: TextAlign.center),
            )),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return PostDeeSystemBars(child: PopScope<Object?>(
      // On steps 2 and 3 the system back gesture returns to the previous
      // step; on step 1 it behaves as before.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppTheme.spaceXl, 14, AppTheme.spaceXl, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: widget.onLocaleChanged == null
                          ? WrapAlignment.end
                          : WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: AppTheme.spaceXs,
                      children: [
                        if (widget.onLocaleChanged != null)
                          _buildLanguageMenu(context),
                        TextButton(
                          key: const ValueKey('onboarding-skip'),
                          onPressed: widget.onFinished,
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.textMuted,
                            textStyle: AppTheme.uiFont(
                              fontSize: AppTheme.fontLabel,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const OnboardingText('ข้าม'),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: LayoutBuilder(builder: _buildContent)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppTheme.spaceXl, 0, AppTheme.spaceXl, 28),
                  child: Column(
                    children: [
                      AnimatedOpacity(
                        key: const ValueKey('onboarding-scroll-cue'),
                        opacity: _canScrollFurther[_step] ? 1 : 0,
                        duration: reduceMotion ? Duration.zero : _fadeDuration,
                        child: SizedBox(
                          height: 1,
                          width: double.infinity,
                          child: ColoredBox(color: _scrollCueColor),
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceMd),
                      _buildProgress(context, reduceMotion),
                      const SizedBox(height: AppTheme.spaceXl),
                      _buildActions(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }
}

/// The vertical scroll offset of each onboarding page. The art drawn above
/// the pages follows the offset of the page it is on (blended while two
/// pages share the screen), so it stays glued to its title, for example
/// through an overscroll bounce.
class _PageDrift extends ChangeNotifier {
  _PageDrift(int pages) : _pixels = List<double>.filled(pages, 0);

  final List<double> _pixels;

  void record(int page, double pixels) {
    if (_pixels[page] == pixels) return;
    _pixels[page] = pixels;
    notifyListeners();
  }

  double at(double page) {
    final last = _pixels.length - 1;
    final low = math.min(math.max(page.floor(), 0), last);
    final high = math.min(math.max(page.ceil(), 0), last);
    return lerpDouble(_pixels[low], _pixels[high], page - low)!;
  }
}
