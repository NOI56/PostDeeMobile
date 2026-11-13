import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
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
  });

  final String title;
  final String description;
}

// Copy comes verbatim from the design handoff's OB_STEPS.
const _steps = [
  _OnboardingStep(
    title: 'เชื่อมช่องทางครั้งเดียว',
    description:
        'เชื่อม TikTok, YouTube Shorts, Instagram Reels และ Facebook Reels บนเพจ ไม่ต้องสลับหลายแอป',
  ),
  _OnboardingStep(
    title: 'คลิปเดียว โพสต์ได้ทุกที่',
    description:
        'เลือกวิดีโอ 9:16 หนึ่งคลิป แล้วส่งขึ้นทุกช่องทางพร้อมกัน พร้อม AI ช่วยเขียนแคปชั่น',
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

  final _pages = PageController();
  int _step = 0;

  /// Whether each step's content can still scroll further down.
  final _canScrollFurther = List<bool>.filled(_steps.length, false);

  bool get _isLastStep => _step == _steps.length - 1;

  @override
  void dispose() {
    _pages.dispose();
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
    final canScroll = metrics.extentAfter > 0;
    if (canScroll != _canScrollFurther[index]) {
      setState(() => _canScrollFurther[index] = canScroll);
    }
    return false;
  }

  TextStyle get _titleStyle =>
      AppTheme.screenTitle.copyWith(height: _titleLineHeight);

  TextStyle get _descriptionStyle => AppTheme.bodyText.copyWith(
        height: _descriptionLineHeight,
        color: AppTheme.textSecondary,
      );

  Widget _buildPage(int index, double topGap, double artHeight) {
    final step = _steps[index];
    return NotificationListener<Notification>(
      onNotification: (notification) => _trackScroll(index, notification),
      // The page view builds only the visible page at rest, so exactly one
      // page carries this key once a swipe or page animation has settled.
      child: SingleChildScrollView(
        key: const ValueKey('onboarding-content'),
        padding: EdgeInsets.fromLTRB(
            AppTheme.spaceXl, topGap, AppTheme.spaceXl, AppTheme.spaceLg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OnboardingStepArt(step: index, height: artHeight),
                const SizedBox(height: _artGap),
                OnboardingText(
                  step.title,
                  textAlign: TextAlign.center,
                  style: _titleStyle,
                ),
                const SizedBox(height: _titleGap),
                OnboardingText(
                  step.description,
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
    final artHeight = (areaHeight * 0.3).clamp(96.0, 176.0);
    // Anchor every step at the same top gap, computed from a nominal block
    // (two title lines, three description lines at the current text scale),
    // so the art and title never jump between steps. Longer text flows down.
    final scaler = MediaQuery.textScalerOf(context);
    final nominalHeight = artHeight +
        _artGap +
        2 * scaler.scale(AppTheme.fontTitle) * _titleLineHeight +
        _titleGap +
        3 * scaler.scale(AppTheme.fontBody) * _descriptionLineHeight +
        AppTheme.spaceLg;
    final topGap =
        math.max(AppTheme.spaceLg, (areaHeight - nominalHeight) / 2);
    return PageView.builder(
      controller: _pages,
      itemCount: _steps.length,
      onPageChanged: (page) => setState(() => _step = page),
      itemBuilder: (context, index) => _buildPage(index, topGap, artHeight),
    );
  }

  Widget _buildLanguageMenu(BuildContext context) {
    final labelStyle = AppTheme.uiFont(
      fontSize: AppTheme.fontLabel,
      fontWeight: FontWeight.w600,
      color: AppTheme.textMuted,
    );
    return PopupMenuButton<Locale>(
      key: const ValueKey('onboarding-language'),
      tooltip: onboardingText(context, 'เปลี่ยนภาษา', 'Change language'),
      initialValue: onboardingUsesThai(context)
          ? const Locale('th')
          : const Locale('en'),
      onSelected: widget.onLocaleChanged,
      itemBuilder: (_) => const [
        PopupMenuItem(value: Locale('th'), child: Text('ไทย')),
        PopupMenuItem(value: Locale('en'), child: Text('English')),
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
            Text(onboardingUsesThai(context) ? 'ไทย' : 'English',
                style: labelStyle),
            const SizedBox(width: AppTheme.spaceXs),
            Icon(Icons.expand_more, size: 18, color: AppTheme.textMuted),
          ]),
        ),
      ),
    );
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
                  // textMuted keeps inactive dots at 3:1 or more on the page
                  // background in both themes; the active dot is wider and
                  // carries the accent color.
                  color: i == _step ? AppTheme.accent : AppTheme.textMuted,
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
                child: OutlinedButton(
                  onPressed: _back,
                  style: OutlinedButton.styleFrom(
                    minimumSize:
                        const Size.square(AppTheme.buttonMinHeight),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Icon(Icons.arrow_back, size: 24),
                ),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
          ],
          Expanded(
            child: FilledButton(
              key: const ValueKey('onboarding-next'),
              onPressed: _next,
              child: OnboardingText(_isLastStep ? 'เริ่มใช้งาน' : 'ถัดไป',
                  textAlign: TextAlign.center),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return PopScope<Object?>(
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
                          child: ColoredBox(color: AppTheme.border),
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
    );
  }
}
