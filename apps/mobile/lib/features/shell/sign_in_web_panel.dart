import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import 'sign_in_web_bar.dart';

/// The channels the website's sign-in shows as logos, on the wide panel and
/// above the narrow page's card.
const signInWebChannels = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
];

/// The website sign-in's sentence naming [signInWebChannels], for the wide
/// panel's paragraph and the narrow page's subtitle. The phone app keeps its
/// own two-line subtitle.
String signInWebChannelsSentence(BuildContext context) =>
    keepWordsTogether(postDeeText(
        context,
        'โพสต์วิดีโอเดียวไป TikTok, Shorts, Reels, Facebook และ Threads พร้อมกัน',
        'Post one video to TikTok, Shorts, Reels, Facebook and Threads at once.'));

/// One row of [signInWebChannels] logos, hidden from screen readers (the
/// text around it names the channels).
class SignInWebChannelLogos extends StatelessWidget {
  const SignInWebChannelLogos(
      {super.key, required this.size, this.centred = false});

  final double size;
  final bool centred;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Wrap(
        alignment: centred ? WrapAlignment.center : WrapAlignment.start,
        spacing: AppTheme.spaceMd,
        runSpacing: AppTheme.spaceMd,
        children: [
          for (final platform in signInWebChannels)
            SocialPlatformLogo(platform: platform, size: size, flat: true),
        ],
      ),
    );
  }
}

/// The left half of the wide website's sign-in page: what PostDee does, on
/// the mint brand surface, beside the sign-in form.
///
/// The wordmark sits at the top and the rest is centred in the space under
/// it. A window too short for everything first drops the channel logos,
/// then the paragraph, measured with the page's own text, language and text
/// size; whatever still does not fit scrolls together with the wordmark.
class SignInWebPanel extends StatelessWidget {
  const SignInWebPanel({super.key});

  static const _checkSize = 20.0;

  /// The wordmark link's 48 dp tap target ([SignInWebWordmark]).
  static const _wordmarkBox = AppTheme.buttonMinHeight;

  static TextStyle get _headlineStyle => AppTheme.uiFont(
        fontSize: PostDeeWebMetrics.signInHeadlineSize,
        fontWeight: FontWeight.w700,
        color: AppTheme.textPrimary,
      ).copyWith(height: 1.25);

  static TextStyle get _paragraphStyle => AppTheme.uiFont(
        fontSize: AppTheme.fontHeading,
        color: AppTheme.textSecondary,
      ).copyWith(height: 1.5);

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    // The wordmark's lettering is dark ink in one file and white in the
    // other, as in the sidebar.
    final logo = AppTheme.isLightMode
        ? 'assets/images/brand/postdee_logo.png'
        : 'assets/images/brand/postdee_logo_dark.png';
    final headline = keepWordsTogether(
        text('ลงครั้งเดียว ขายได้ทุกที่', 'Post once. Sell everywhere.'));
    final paragraph = signInWebChannelsSentence(context);
    final benefits = [
      for (final benefit in [
        text('ใช้บัญชีเดียวกับแอปมือถือ',
            'Use the same account as the mobile app'),
        text('ช่องทางและโพสต์ที่เคยทำตามมาครบ',
            'Your channels and posts are all here'),
        text('อัปโหลดคลิปจากคอมได้เลย',
            'Upload clips straight from your computer'),
      ])
        keepWordsTogether(benefit),
    ];
    const padding = SignInWebBar.panelPadding;
    return ColoredBox(
      key: const ValueKey('web-sign-in-panel'),
      color: AppTheme.mint,
      child: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth - padding.horizontal;
          final height = constraints.maxHeight - padding.vertical;
          final fit = _PanelFit.measure(
            context,
            width: width,
            room: height - _wordmarkBox,
            headline: headline,
            paragraph: paragraph,
            benefits: benefits,
          );
          final content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (fit.showLogos) ...[
                const SignInWebChannelLogos(
                    size: PostDeeWebMetrics.signInLogoSize),
                const SizedBox(height: AppTheme.spaceXl),
              ],
              Semantics(
                header: true,
                child: PostDeeBalancedWrap(child: Text(
                  headline,
                  key: const ValueKey('web-sign-in-headline'),
                  style: _headlineStyle,
                )),
              ),
              if (fit.showParagraph) ...[
                const SizedBox(height: AppTheme.spaceLg),
                PostDeeBalancedWrap(child: Text(
                  paragraph,
                  key: const ValueKey('web-sign-in-paragraph'),
                  style: _paragraphStyle,
                )),
              ],
              const SizedBox(height: AppTheme.spaceXl),
              for (final (index, benefit) in benefits.indexed)
                Padding(
                  key: ValueKey('web-sign-in-benefit-$index'),
                  padding: const EdgeInsets.only(bottom: AppTheme.spaceMd),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: _checkSize, color: AppTheme.accentCyanInk),
                      const SizedBox(width: AppTheme.spaceMd),
                      Expanded(child: PostDeeBalancedWrap(child: Text(benefit, style: AppTheme.bodyText))),
                    ],
                  ),
                ),
            ],
          );
          // One scroll view for the wordmark and the content, so a short
          // window never clips or overlaps them. When everything fits, the
          // two equal gaps of spaceBetween centre the content in the space
          // under the wordmark (the empty last child marks the bottom).
          return SingleChildScrollView(
            padding: padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height < 0 ? 0 : height),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SignInWebWordmark(
                    image: Image.asset(
                      logo,
                      key: const ValueKey('web-sign-in-wordmark'),
                      height: PostDeeWebMetrics.sidebarWordmarkHeight,
                      semanticLabel: 'PostDee',
                    ),
                  ),
                  content,
                  const SizedBox.shrink(),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Which optional parts of [SignInWebPanel] fit in its height, from the
/// measured height of every part at the current width, language and text
/// size.
class _PanelFit {
  const _PanelFit({required this.showLogos, required this.showParagraph});

  final bool showLogos;
  final bool showParagraph;

  static _PanelFit measure(
    BuildContext context, {
    required double width,
    required double room,
    required String headline,
    required String paragraph,
    required List<String> benefits,
  }) {
    if (width <= 0) {
      return const _PanelFit(showLogos: false, showParagraph: false);
    }
    double textHeight(String text, TextStyle style, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(
            text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: maxWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    const logo = PostDeeWebMetrics.signInLogoSize;
    final perRow = ((width + AppTheme.spaceMd) / (logo + AppTheme.spaceMd))
        .floor()
        .clamp(1, signInWebChannels.length);
    final rows = (signInWebChannels.length / perRow).ceil();
    final logos = rows * logo + (rows - 1) * AppTheme.spaceMd;
    final benefitWidth = width - SignInWebPanel._checkSize - AppTheme.spaceMd;
    var benefitsHeight = 0.0;
    for (final benefit in benefits) {
      final line = textHeight(
          benefit, AppTheme.bodyText, benefitWidth > 0 ? benefitWidth : width);
      benefitsHeight += (line > SignInWebPanel._checkSize
              ? line
              : SignInWebPanel._checkSize) +
          AppTheme.spaceMd;
    }
    final base = textHeight(headline, SignInWebPanel._headlineStyle, width) +
        AppTheme.spaceXl +
        benefitsHeight;
    final withParagraph = base +
        AppTheme.spaceLg +
        textHeight(paragraph, SignInWebPanel._paragraphStyle, width);
    final withLogos = withParagraph + logos + AppTheme.spaceXl;
    return _PanelFit(
      showLogos: withLogos <= room,
      showParagraph: withParagraph <= room,
    );
  }
}
