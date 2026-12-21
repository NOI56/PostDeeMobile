part of 'web_calendar_page.dart';

/// The empty-day slot is a full touch target tall.
const _weekSlotHeight = 48.0;

/// Whether the week view gives [day] an "add post" slot: a day from today on
/// whose column shows no post once the week's posts have arrived (while they
/// load, an empty column does not mean an empty day).
bool _weekDayOffersSlot(CalendarLayoutView view, DateTime day,
        {required bool showPosts, required bool hasPosts}) =>
    showPosts && !hasPosts && _dayTakesNewPost(view, day);

/// The week view's dashed "+ เพิ่มโพสต์" in an empty day from today on
/// (competitor study 2026-12-22, after Buffer's "Add a Post" slots). It
/// opens the create-post page for that day, as the hover "+" does; such a
/// day shows no "+" as well, so it has one create control. A day that has
/// passed has none, and the month view keeps only its "+".
///
/// The slot names no time: the create page opens on "post now" with the day
/// kept, and picks a time only once the member chooses to schedule (18:30,
/// or a few minutes ahead after that on the day itself, and only on a plan
/// that schedules), so a time here would promise what the page does not do.
///
/// The keyboard reaches it with Tab and Enter; screen readers have the same
/// action on the day itself, so the slot stays out of the semantics tree.
class _WeekDaySlot extends StatelessWidget {
  const _WeekDaySlot({required this.view, required this.day});

  final CalendarLayoutView view;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTheme.radiusSm);
    final ink = AppTheme.accentCyanInk;
    return ExcludeSemantics(
      child: PostDeePressFeedback(
        child: CustomPaint(
          key: ValueKey('web-calendar-add-slot-${_dayKey(day)}'),
          foregroundPainter: _DashedSlotPainter(color: AppTheme.border),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTap: () => _createPostOnDay(context, view, day),
              borderRadius: radius,
              hoverColor: AppTheme.glassDeep,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(minHeight: _weekSlotHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceXs, vertical: AppTheme.spaceXs),
                  child: Center(child: _WeekSlotLabel(day: day, ink: ink)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "+ เพิ่มโพสต์" on one line when it fits the column, else the words move
/// under the "+" and wrap to a second line, so a long translation ("Agregar
/// publicación") stays readable instead of shrinking to a few pixels. A
/// [Wrap] decides, because the week grid measures its columns' intrinsic
/// height, which a layout builder cannot answer.
class _WeekSlotLabel extends StatelessWidget {
  const _WeekSlotLabel({required this.day, required this.ink});

  final DateTime day;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      runAlignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      children: [
        Icon(Icons.add_rounded, size: 18, color: ink),
        PostDeeBalancedWrap(
          child: Text(
            postDeeText(context, 'เพิ่มโพสต์', 'Add post'),
            key: ValueKey('web-calendar-add-slot-label-${_dayKey(day)}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTheme.uiFont(
              fontSize: AppTheme.fontLabel,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// A hairline dashed outline at the slot's corners.
class _DashedSlotPainter extends CustomPainter {
  const _DashedSlotPainter({required this.color});

  final Color color;

  static const _dash = 5.0;
  static const _gap = 4.0;
  static const _stroke = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size,
              const Radius.circular(AppTheme.radiusSm))
          .deflate(_stroke / 2));
    for (final metric in outline.computeMetrics()) {
      for (var distance = 0.0;
          distance < metric.length;
          distance += _dash + _gap) {
        final end = distance + _dash;
        canvas.drawPath(
            metric.extractPath(
                distance, end < metric.length ? end : metric.length),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedSlotPainter oldDelegate) =>
      oldDelegate.color != color;
}
