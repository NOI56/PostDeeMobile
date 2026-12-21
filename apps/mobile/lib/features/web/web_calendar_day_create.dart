part of 'web_calendar_page.dart';

/// The hover "+" of a day cell: visual and click size.
const _dayCreateButtonSize = 28.0;

/// Whether [day] can take a new post: today or later.
bool _dayTakesNewPost(CalendarLayoutView view, DateTime day) =>
    !DateTime(day.year, day.month, day.day).isBefore(view.today);

/// "สร้างโพสต์สำหรับ 20 พ.ย." for the "+" and the cell's screen-reader
/// action, worded as the phone Calendar's create button.
String _createForDayLabel(
    BuildContext context, CalendarLayoutView view, DateTime day) {
  final date = postDeeDate(day,
      languageCode: postDeeLanguageCode(context), now: view.today);
  return postDeeText(
      context, 'สร้างโพสต์สำหรับ $date', 'Create post for $date');
}

/// Selects [day] and opens the create-post page for it, in the account set
/// the calendar shows.
void _createPostOnDay(
    BuildContext context, CalendarLayoutView view, DateTime day) {
  final scope = WebShellScope.of(context);
  view.selectDay(day);
  unawaited(scope.openComposer(
    date: DateTime(day.year, day.month, day.day),
    accountSet: view.shownAccountSet,
  ));
}

/// Whether the pointer is over the day cell around it.
class _DayHover extends InheritedWidget {
  const _DayHover({required this.hovered, required super.child});

  final bool hovered;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DayHover>()?.hovered ?? false;

  @override
  bool updateShouldNotify(_DayHover oldWidget) => oldWidget.hovered != hovered;
}

/// A small "+" in the corner of a day from today on. It shows while the
/// pointer is over the cell or while it has keyboard focus, so a keyboard
/// reaches it with Tab; screen readers get the same action on the cell
/// itself, so the button stays out of the semantics tree. Hidden, it
/// ignores the pointer, so a touch screen without hover never opens the
/// create page by surprise. A day that has passed has none.
class _DayCreateButton extends StatefulWidget {
  const _DayCreateButton({required this.view, required this.day});

  final CalendarLayoutView view;
  final DateTime day;

  @override
  State<_DayCreateButton> createState() => _DayCreateButtonState();
}

class _DayCreateButtonState extends State<_DayCreateButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final day = widget.day;
    if (!_dayTakesNewPost(view, day)) return const SizedBox.shrink();
    final shown = _focused || _DayHover.of(context);
    final label = _createForDayLabel(context, view, day);
    return ExcludeSemantics(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: IgnorePointer(
          ignoring: !shown,
          child: Opacity(
            key: ValueKey('web-calendar-create-${_dayKey(day)}'),
            opacity: shown ? 1 : 0,
            child: PostDeePressFeedback(
              child: IconButton.outlined(
                tooltip: label,
                onPressed: () => _createPostOnDay(context, view, day),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(_dayCreateButtonSize),
                  minimumSize: const Size.square(_dayCreateButtonSize),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: AppTheme.glass,
                  foregroundColor: AppTheme.accentCyanInk,
                  side: BorderSide(color: AppTheme.border),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
