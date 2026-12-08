import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_ui_languages.dart';

/// Short day counts, by canonical language code, for languages whose full
/// words ("2件の投稿", "2 bài đăng") are wider than a day column of the
/// Calendar's week strip and month grid (about 44 to 51 dp on phones wider
/// than 360 dp). `{count}` is the number. A language without an entry shows
/// the number alone when its words do not fit.
const calendarShortDayCountByLanguage = <String, String>{
  'ja': '{count}件',
  'vi': '{count} bài',
};

/// Width kept free beside a day's count so neighbouring counts never touch.
const calendarDayCountSideRoom = 2.0;

/// The post count under a date in the Calendar's day grid.
///
/// Shows [fullLabel] ("2 posts") when it fits its column at full size with
/// [calendarDayCountSideRoom] to spare, else the language's short form
/// ("2件"), else the number alone. The words never shrink to fill the column,
/// so neighbouring counts stay readable and apart. [numberOnly] skips the
/// words, as narrow phones and large text sizes do.
class CalendarDayCount extends StatelessWidget {
  const CalendarDayCount({
    super.key,
    required this.count,
    required this.fullLabel,
    required this.languageCode,
    required this.style,
    this.numberOnly = false,
  });

  final int count;
  final String fullLabel;
  final String languageCode;
  final TextStyle style;
  final bool numberOnly;

  @override
  Widget build(BuildContext context) {
    final number = '$count';
    final short = calendarShortDayCountByLanguage[
            postDeeCanonicalLanguageCode(languageCode)]
        ?.replaceAll('{count}', number);
    final candidates = [
      if (!numberOnly) fullLabel,
      if (!numberOnly && short != null) short,
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final room = constraints.maxWidth - calendarDayCountSideRoom;
      var label = number;
      for (final candidate in candidates) {
        if (_widthOf(context, candidate) <= room) {
          label = candidate;
          break;
        }
      }
      // The number alone can still be too wide at very large text sizes.
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1, style: style),
      );
    });
  }

  /// [text]'s width as [Text] would draw it here.
  double _widthOf(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
