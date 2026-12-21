import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../calendar/calendar_screen.dart';
import '../platforms/account_set_picker.dart';
import '../platforms/connections_screen.dart' show connectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/post_send_group_sheet.dart';
import '../shared/post_status.dart';
import '../shared/post_status_pill.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_time_zone_note.dart';
import 'web_calendar_view_memory.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

part 'web_calendar_day_create.dart';
part 'web_calendar_post_chip.dart';
part 'web_calendar_week_slot.dart';

/// The website's Calendar destination.
///
/// On a wide window it is a browser page: a month (or week) grid with each
/// day's posts, and a panel for the selected day. The phone's
/// [CalendarScreen] still owns the data (loading, refresh rules, account
/// sets, channel filter, covers) and draws this layout through its
/// `layoutBuilder`, so both layouts read and refresh posts the same way and
/// a window resized across the sidebar width keeps the same state. A narrow
/// window shows the phone layout.
class WebCalendarPage extends StatelessWidget {
  const WebCalendarPage({super.key});

  /// Fixes "now" for widget tests; null uses the clock.
  @visibleForTesting
  static DateTime Function()? debugNow;

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final screen = CalendarScreen(
      key: scope.phoneScreenKey(WebDestination.calendar),
      ownerUserId: scope.ownerUserId,
      refreshToken: scope.calendarRefreshToken,
      isActive: scope.isActive(WebDestination.calendar),
      loadScheduledPosts: scope.loadScheduledPosts,
      loadCalendarPosts: scope.loadCalendarPosts,
      now: debugNow,
      onAddPost: () => unawaited(scope.openComposer()),
      onAddPostForDate: (date) => unawaited(scope.openComposer(date: date)),
      onAddPostForDateInAccountSet: (date, accountSet) =>
          unawaited(scope.openComposer(date: date, accountSet: accountSet)),
      loadSocialConnections: scope.loadSocialConnections,
      onOpenCalendarPostDetail: (post) => unawaited(scope.openPostDetail(post)),
      // A desktop window has room for the whole month, so the website opens
      // on it unless the member last chose the week; the phone keeps its
      // week.
      initialWeekView:
          scope.wide ? WebCalendarViewMemory.cachedWeekView ?? false : true,
      layoutBuilder:
          scope.wide ? (context, view) => _WebCalendarLayout(view: view) : null,
    );
    if (!scope.wide) {
      return PostDeeWebPhoneScreenPage(
          destination: WebDestination.calendar, screen: screen);
    }
    return screen;
  }
}

/// Content-area width from which the day panel takes its full width.
const _widePanelMinWidth = 1100.0;

/// Content-area width from which the day panel sits beside the grid: a
/// 1280 px laptop window (1032 px beside the sidebar) keeps it there with
/// the narrower panel, a 1024 px window puts it under the grid.
const _panelBesideMinWidth = 960.0;
const _panelWidth = 320.0;
const _narrowPanelWidth = 280.0;
const _panelGap = 20.0;
const _narrowPanelGap = AppTheme.spaceLg;
const _monthCellHeight = 112.0;
const _chipHeight = 22.0;
const _chipGap = 3.0;
const _weekColumnMinHeight = 360.0;
const _logoSize = 18.0;
const _thumbnailWidth = 34.0;
const _summaryBesideMinWidth = 960.0;

/// A cell shows this many chips; with more posts it shows one less and
/// "+N".
const _maxMonthChips = 3;

class _WebCalendarLayout extends StatefulWidget {
  const _WebCalendarLayout({required this.view});

  final CalendarLayoutView view;

  @override
  State<_WebCalendarLayout> createState() => _WebCalendarLayoutState();
}

class _WebCalendarLayoutState extends State<_WebCalendarLayout> {
  /// The member switched views on this page, so a remembered view that
  /// arrives later must not override that choice.
  bool _chose = false;

  @override
  void initState() {
    super.initState();
    if (!WebCalendarViewMemory.isLoaded) unawaited(_restoreView());
  }

  /// The page opened on the month before the remembered view was read;
  /// switch once it arrives.
  Future<void> _restoreView() async {
    final week = await WebCalendarViewMemory.load();
    if (!mounted || _chose || week == null) return;
    if (week != widget.view.isWeekView) widget.view.showWeek(week);
  }

  void _chooseView(bool week) {
    _chose = true;
    widget.view.showWeek(week);
    unawaited(WebCalendarViewMemory.save(week));
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    return LayoutBuilder(builder: (context, constraints) {
      final widePanel = constraints.maxWidth >= _widePanelMinWidth;
      final beside = constraints.maxWidth >= _panelBesideMinWidth;
      final title = keepWordsTogether(
          webDestinationTitle(context, WebDestination.calendar));
      return Column(
        key: const ValueKey('web-calendar-page'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeWebPageHeader(
            title: title,
            actions: [
              _ViewSwitch(view: view, onChoose: _chooseView),
              _RefreshButton(view: view),
              _CreateButton(view: view),
            ],
            // The period controls and the time zone line have their own row
            // under the title at every width, so a long month or week range
            // in any language never squeezes the title or the actions.
            bottom: Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.spaceMd),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: AppTheme.spaceLg,
                  runSpacing: AppTheme.spaceSm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _PeriodControls(view: view),
                    // Said once for the page: every time on it is the
                    // member's clock.
                    Text(
                      postDeeLocalTimeZoneNote(context,
                          now: WebCalendarPage.debugNow?.call()),
                      key: const ValueKey('web-calendar-time-zone'),
                      style: AppTheme.labelText,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: PostDeeWebPageBody(
              child: _CalendarBody(
                view: view,
                beside: beside,
                panelWidth: widePanel ? _panelWidth : _narrowPanelWidth,
                gap: widePanel ? _panelGap : _narrowPanelGap,
              ),
            ),
          ),
        ],
      );
    });
  }
}

// ------------------------------------------------------------------ header

class _PeriodControls extends StatelessWidget {
  const _PeriodControls({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final language = postDeeLanguageCode(context);
    final day = view.selectedDay;
    final month = '${postDeeFullMonths(language)[day.month - 1]} ${day.year}';
    final shortMonths = postDeeShortMonths(language);
    final start = view.periodStart;
    final end = view.periodEnd;
    final week = view.isWeekView;
    // A Wrap, so very large text moves "Today" to a second line instead of
    // overflowing the header.
    return Wrap(
      key: const ValueKey('web-calendar-period-controls'),
      spacing: AppTheme.spaceMd,
      runSpacing: AppTheme.spaceSm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          _OutlinedIconButton(
            key: const ValueKey('web-calendar-previous'),
            icon: Icons.chevron_left_rounded,
            tooltip: week
                ? postDeeText(context, 'สัปดาห์ก่อนหน้า', 'Previous week')
                : postDeeText(context, 'เดือนก่อนหน้า', 'Previous month'),
            onPressed: () => view.changePeriod(-1),
          ),
          const SizedBox(width: AppTheme.spaceXs),
          _OutlinedIconButton(
            key: const ValueKey('web-calendar-next'),
            icon: Icons.chevron_right_rounded,
            tooltip: week
                ? postDeeText(context, 'สัปดาห์ถัดไป', 'Next week')
                : postDeeText(context, 'เดือนถัดไป', 'Next month'),
            onPressed: () => view.changePeriod(1),
          ),
        ]),
        Semantics(
          liveRegion: true,
          child: Text(
            month,
            key: const ValueKey('web-calendar-month-title'),
            maxLines: 1,
            style: AppTheme.uiFont(
              fontSize: AppTheme.fontHeading,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        if (week)
          Text(
            '${start.day} ${shortMonths[start.month - 1]} – '
            '${end.day} ${shortMonths[end.month - 1]}',
            key: const ValueKey('web-calendar-week-range'),
            maxLines: 1,
            style: AppTheme.labelText,
          ),
        PostDeePressFeedback(
          child: OutlinedButton(
            key: const ValueKey('web-calendar-today'),
            onPressed: view.showToday,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
            ),
            child: PostDeeBalancedWrap(
                child: Text(postDeeText(context, 'วันนี้', 'Today'))),
          ),
        ),
      ],
    );
  }
}

/// "เดือน / สัปดาห์": two segments, the selected one mint with the
/// selected-choice outline.
class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.view, required this.onChoose});

  final CalendarLayoutView view;

  /// Shows the week for true and the month for false, and remembers it.
  final ValueChanged<bool> onChoose;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Segment(
          key: const ValueKey('web-calendar-view-month'),
          label: postDeeText(context, 'เดือน', 'Month'),
          selected: !view.isWeekView,
          onTap: () => onChoose(false),
        ),
        const SizedBox(width: AppTheme.spaceXs),
        _Segment(
          key: const ValueKey('web-calendar-view-week'),
          label: postDeeText(context, 'สัปดาห์', 'Week'),
          selected: view.isWeekView,
          onTap: () => onChoose(true),
        ),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      side: BorderSide(
          color: selected ? AppTheme.selectedOutline : AppTheme.border),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: PostDeePressFeedback(
        child: ExcludeSemantics(
          child: Material(
            color: selected ? AppTheme.mint : AppTheme.glass,
            shape: shape,
            child: InkWell(
              onTap: onTap,
              customBorder: shape,
              child: Container(
                height: PostDeeWebMetrics.headerActionSize,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
                alignment: Alignment.center,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTheme.uiFont(
                    fontSize: AppTheme.fontLabel,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? AppTheme.accentCyanInk
                        : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one non-gesture refresh, as on the phone; its live region tells
/// screen readers when a refresh runs.
class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('web-calendar-update-status'),
      container: true,
      liveRegion: true,
      label: view.updateStatus,
      child: _OutlinedIconButton(
        key: const ValueKey('web-calendar-refresh'),
        icon: Icons.refresh_rounded,
        tooltip: postDeeText(context, 'รีเฟรช', 'Refresh'),
        onPressed: view.refresh,
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    // Outlined: the sidebar's create button is the one filled primary action
    // on every web page.
    return PostDeePressFeedback(
      child: OutlinedButton.icon(
        key: const ValueKey('web-calendar-create'),
        onPressed: () => _openComposerForSelectedDay(context, view),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        ),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: PostDeeBalancedWrap(
            child: Text(postDeeText(context, 'สร้างโพสต์', 'Create post'))),
      ),
    );
  }
}

/// The selected day and account set, as the phone's create action passes
/// them. A day that has passed opens the composer without a date, because a
/// post cannot be scheduled into the past.
void _openComposerForSelectedDay(
    BuildContext context, CalendarLayoutView view) {
  final scope = WebShellScope.of(context);
  unawaited(scope.openComposer(
    date: view.selectedDayIsPast ? null : view.selectedDay,
    accountSet: view.shownAccountSet,
  ));
}

/// A row of posts sent together asks which channel to open first.
void _openPost(
    BuildContext context, CalendarLayoutView view, CalendarPostResult post) {
  final scope = WebShellScope.of(context);
  unawaited(() async {
    final chosen = await pickPostFromSendGroup(context, view.rowFor(post));
    if (chosen != null && context.mounted) {
      await scope.openPostDetail(chosen);
    }
  }());
}

class _OutlinedIconButton extends StatelessWidget {
  const _OutlinedIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PostDeePressFeedback(
      child: IconButton.outlined(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(PostDeeWebMetrics.headerActionSize),
          minimumSize: const Size.square(PostDeeWebMetrics.headerActionSize),
          foregroundColor: AppTheme.textPrimary,
          side: BorderSide(color: AppTheme.border),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

// -------------------------------------------------------------------- body

class _CalendarBody extends StatelessWidget {
  const _CalendarBody({
    required this.view,
    required this.beside,
    required this.panelWidth,
    required this.gap,
  });

  final CalendarLayoutView view;

  /// The day panel sits beside the grid, [panelWidth] wide after [gap];
  /// otherwise it moves under the grid.
  final bool beside;
  final double panelWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final grid =
        view.isWeekView ? _WeekGrid(view: view) : _MonthGrid(view: view);
    final panel = _DayPanel(view: view);
    final errorNotice = view.errorNotice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (view.accountSets.isNotEmpty) ...[
          _AccountSetSelector(view: view),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        _FilterRow(view: view),
        const SizedBox(height: AppTheme.spaceLg),
        if (errorNotice != null) ...[
          errorNotice,
          const SizedBox(height: AppTheme.spaceMd),
        ],
        if (beside)
          Row(
            key: const ValueKey('web-calendar-split'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: grid),
              SizedBox(width: gap),
              SizedBox(width: panelWidth, child: panel),
            ],
          )
        else ...[
          grid,
          SizedBox(height: gap),
          panel,
        ],
      ],
    );
  }
}

class _AccountSetSelector extends StatelessWidget {
  const _AccountSetSelector({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final set = view.shownAccountSetEntry!;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: DecoratedBox(
          key: const ValueKey('web-calendar-account-set-card'),
          decoration: _cardDecoration,
          child: AccountSetSelectorTile(
            key: ValueKey('web-calendar-account-set-selector-${set.setNumber}'),
            set: set,
            lockKey: const ValueKey('web-calendar-account-set-selected-locked'),
            showChannelIcons: true,
            channelKeyPrefix: 'web-calendar-account-set-selector-channel',
            onTap: view.chooseAccountSet,
          ),
        ),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final summary = view.periodSummary;
    final chips = Wrap(
      key: const ValueKey('web-calendar-filters'),
      spacing: AppTheme.spaceSm,
      runSpacing: AppTheme.spaceSm,
      children: [
        _FilterChip(
          key: const ValueKey('web-calendar-filter-all'),
          label: postDeeText(context, 'ทุกช่องทาง', 'All channels'),
          selected: view.platformFilter == 'all',
          onTap: () => view.filterByPlatform('all'),
        ),
        for (final platform in connectablePlatforms)
          _FilterChip(
            key: ValueKey('web-calendar-filter-${platform.apiValue}'),
            label: platform.label,
            platform: platform,
            selected: view.platformFilter == platform.apiValue,
            onTap: () => view.filterByPlatform(platform.apiValue),
          ),
      ],
    );
    if (summary == null) return chips;
    return LayoutBuilder(builder: (context, constraints) {
      // Beside the chips on a wide page (right-aligned), under them when
      // the chips need the whole row.
      final beside = constraints.maxWidth >= _summaryBesideMinWidth;
      final text = Text(
        keepWordsTogether(summary),
        key: const ValueKey('web-calendar-summary'),
        textAlign: beside ? TextAlign.end : TextAlign.start,
        style: AppTheme.labelText,
      );
      if (!beside) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [chips, const SizedBox(height: AppTheme.spaceSm), text],
        );
      }
      return Row(
        children: [
          Expanded(child: chips),
          const SizedBox(width: AppTheme.spaceLg),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: text,
          ),
        ],
      );
    });
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.platform,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final SocialPlatform? platform;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(
      side: BorderSide(
          color: selected ? AppTheme.selectedOutline : AppTheme.border),
    );
    final platform = this.platform;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: PostDeePressFeedback(
        child: ExcludeSemantics(
          child: Material(
            color: selected ? AppTheme.mint : AppTheme.glass,
            shape: shape,
            child: InkWell(
              onTap: onTap,
              customBorder: shape,
              child: Container(
                height: PostDeeWebMetrics.headerActionSize,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (platform != null) ...[
                      SocialPlatformLogo(
                          platform: platform, size: _logoSize, flat: true),
                      const SizedBox(width: AppTheme.spaceSm),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiFont(
                          fontSize: AppTheme.fontLabel,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? AppTheme.accentCyanInk
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------- grid

BoxDecoration get _cardDecoration => BoxDecoration(
      color: AppTheme.glass,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      border: Border.all(color: AppTheme.border),
    );

/// The grid's card: hairline border, 12 px corners, nothing behind it.
class _GridCard extends StatelessWidget {
  const _GridCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Only the hairline is painted over the clipped cells; the card's fill
    // in the foreground would hide every day.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      position: DecorationPosition.foreground,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: ColoredBox(color: AppTheme.glass, child: child),
      ),
    );
  }
}

/// The faint header row of the grid.
class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glassDeep,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          for (final label in labels)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTheme.uiFont(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _dayKey(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

bool _sameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final language = postDeeLanguageCode(context);
    final selected = view.selectedDay;
    final first = DateTime(selected.year, selected.month);
    final daysInMonth = DateTime(selected.year, selected.month + 1, 0).day;
    // Monday-first weeks, as the phone grid and its weekday labels.
    final leading = first.weekday - 1;
    final weeks = ((leading + daysInMonth) / 7).ceil();
    final showPosts = view.hasLoaded && view.periodCovered;
    return _GridCard(
      key: const ValueKey('web-calendar-month-grid'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WeekdayHeader(labels: postDeeWeekdayLabels(language)),
          // Cells of a week share the tallest one's height, so a larger
          // text size grows the row instead of overflowing it.
          for (var week = 0; week < weeks; week++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _MonthDayCell(
                        view: view,
                        day: DateTime(first.year, first.month,
                            1 - leading + week * 7 + column),
                        month: first,
                        showPosts: showPosts,
                        lastColumn: column == 6,
                        lastRow: week == weeks - 1,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthDayCell extends StatelessWidget {
  const _MonthDayCell({
    required this.view,
    required this.day,
    required this.month,
    required this.showPosts,
    required this.lastColumn,
    required this.lastRow,
  });

  final CalendarLayoutView view;
  final DateTime day;

  /// The month on screen; a [day] outside it is muted.
  final DateTime month;
  final bool showPosts;
  final bool lastColumn;
  final bool lastRow;

  @override
  Widget build(BuildContext context) {
    final inMonth = day.month == month.month && day.year == month.year;
    final selected = _sameDay(day, view.selectedDay);
    final today = _sameDay(day, view.today);
    // Days of the next or previous month stay quiet; their posts show once
    // that month is open.
    final posts =
        inMonth && showPosts ? view.postsOn(day) : const <CalendarPostResult>[];
    final shown = posts.length > _maxMonthChips
        ? posts.take(_maxMonthChips - 1).toList()
        : posts;
    final more = posts.length - shown.length;
    final background = selected
        ? AppTheme.mint
        : inMonth
            ? AppTheme.glass
            : AppTheme.glassDeep;
    return _SelectableDay(
      view: view,
      day: day,
      selected: selected,
      background: background,
      border: Border(
        right: lastColumn
            ? BorderSide.none
            : BorderSide(color: AppTheme.borderSoft),
        bottom:
            lastRow ? BorderSide.none : BorderSide(color: AppTheme.borderSoft),
      ),
      // The hover "+" floats in the corner above the day's first chip, so
      // the chips sit where they always did.
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _monthCellHeight),
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceSm - 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _DayNumber(
                      day: day,
                      today: today,
                      selected: selected,
                      muted: !inMonth,
                    ),
                  ),
                  for (final post in shown) ...[
                    const SizedBox(height: _chipGap),
                    _PostChip(view: view, post: post),
                  ],
                  if (more > 0) ...[
                    const SizedBox(height: _chipGap),
                    ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppTheme.spaceXs),
                        child: Text(
                          '+$more',
                          key: ValueKey('web-calendar-more-${_dayKey(day)}'),
                          maxLines: 1,
                          style: AppTheme.uiFont(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          PositionedDirectional(
            top: 2,
            end: 2,
            child: _DayCreateButton(view: view, day: day),
          ),
        ],
      ),
    );
  }
}

/// A day the seller can pick: the whole cell (or week column) is the
/// button, and the post chips and the hover "+" inside it stay their own
/// buttons. The selected day is mint with a 2 px outline. A day from today
/// on also offers "create a post for this day" to screen readers as an
/// action of the cell.
class _SelectableDay extends StatefulWidget {
  const _SelectableDay({
    required this.view,
    required this.day,
    required this.selected,
    required this.background,
    required this.border,
    required this.child,
  });

  final CalendarLayoutView view;
  final DateTime day;
  final bool selected;
  final Color background;
  final Border border;
  final Widget child;

  @override
  State<_SelectableDay> createState() => _SelectableDayState();
}

class _SelectableDayState extends State<_SelectableDay> {
  bool _hovered = false;

  void _setHovered(bool hovered) {
    if (_hovered != hovered) setState(() => _hovered = hovered);
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final day = widget.day;
    void select() => view.selectDay(day);
    final canCreate = _dayTakesNewPost(view, day);
    return Semantics(
      key: ValueKey('web-calendar-day-${_dayKey(day)}'),
      container: true,
      button: true,
      selected: widget.selected,
      label: view.dayLabel(day),
      onTap: select,
      customSemanticsActions: canCreate
          ? {
              CustomSemanticsAction(
                      label: _createForDayLabel(context, view, day)):
                  () => _createPostOnDay(context, view, day),
            }
          : null,
      child: MouseRegion(
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        child: _DayHover(
          hovered: _hovered,
          child: PostDeePressFeedback(
            child: Material(
              color: widget.background,
              child: InkWell(
                onTap: select,
                excludeFromSemantics: true,
                child: Container(
                  decoration: BoxDecoration(border: widget.border),
                  foregroundDecoration: widget.selected
                      ? BoxDecoration(
                          border: Border.all(
                              color: AppTheme.selectedOutline, width: 2),
                        )
                      : null,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayNumber extends StatelessWidget {
  const _DayNumber({
    required this.day,
    required this.today,
    required this.selected,
    required this.muted,
  });

  final DateTime day;
  final bool today;
  final bool selected;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.uiFont(
      fontSize: AppTheme.fontCaption,
      fontWeight: today ? FontWeight.w700 : FontWeight.w600,
      color: today
          ? Colors.white
          : muted
              ? AppTheme.textMuted
              : selected
                  ? AppTheme.accentCyanInk
                  : AppTheme.textPrimary,
    );
    final number = Text('${day.day}', maxLines: 1, style: style);
    if (!today) {
      return Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceXs, vertical: 2),
        child: number,
      );
    }
    // Today is a filled action-green circle with a white number.
    return Container(
      key: ValueKey('web-calendar-today-${_dayKey(day)}'),
      constraints: BoxConstraints.tightFor(
        width: MediaQuery.textScalerOf(context).scale(_chipHeight),
        height: MediaQuery.textScalerOf(context).scale(_chipHeight),
      ),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppTheme.actionBackground,
        shape: BoxShape.circle,
      ),
      child: number,
    );
  }
}

String _oneLineCaption(CalendarPostResult post) =>
    post.captionPreview.replaceAll(RegExp(r'\s+'), ' ').trim();

String _timeOf(CalendarLayoutView view, CalendarPostResult post) {
  final at = view.displayTimeOf(post);
  // Calendar times are already in the display time zone; format the wall
  // clock as it is.
  return postDeeTime(DateTime(at.year, at.month, at.day, at.hour, at.minute));
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final language = postDeeLanguageCode(context);
    final labels = postDeeWeekdayLabels(language);
    final start = view.periodStart;
    final days = [
      for (var offset = 0; offset < 7; offset++)
        DateTime(start.year, start.month, start.day + offset),
    ];
    final showPosts = view.hasLoaded && view.periodCovered;
    return _GridCard(
      key: const ValueKey('web-calendar-week-grid'),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, day) in days.indexed)
              Expanded(
                child: _WeekDayColumn(
                  view: view,
                  day: day,
                  weekdayLabel: labels[index],
                  showPosts: showPosts,
                  lastColumn: index == 6,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeekDayColumn extends StatelessWidget {
  const _WeekDayColumn({
    required this.view,
    required this.day,
    required this.weekdayLabel,
    required this.showPosts,
    required this.lastColumn,
  });

  final CalendarLayoutView view;
  final DateTime day;
  final String weekdayLabel;
  final bool showPosts;
  final bool lastColumn;

  @override
  Widget build(BuildContext context) {
    final selected = _sameDay(day, view.selectedDay);
    final today = _sameDay(day, view.today);
    final posts = showPosts ? view.postsOn(day) : const <CalendarPostResult>[];
    final offersSlot = _weekDayOffersSlot(view, day,
        showPosts: showPosts, hasPosts: posts.isNotEmpty);
    return _SelectableDay(
      view: view,
      day: day,
      selected: selected,
      background: selected ? AppTheme.mint : AppTheme.glass,
      border: Border(
        right: lastColumn
            ? BorderSide.none
            : BorderSide(color: AppTheme.borderSoft),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _weekColumnMinHeight),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: PostDeeWebMetrics.headerActionSize,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.border)),
              ),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      weekdayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontCaption,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceXs),
                  _DayNumber(
                      day: day, today: today, selected: selected, muted: false),
                  const Spacer(),
                  // An empty day's slot below is its create control.
                  if (!offersSlot) _DayCreateButton(view: view, day: day),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppTheme.spaceSm - 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offersSlot) _WeekDaySlot(view: view, day: day),
                  for (final (index, post) in posts.indexed) ...[
                    if (index > 0) const SizedBox(height: AppTheme.spaceXs),
                    _PostChip(view: view, post: post, twoLines: true),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- panel

const _thaiWeekdays = [
  'จันทร์', 'อังคาร', 'พุธ', 'พฤหัสบดี', 'ศุกร์', 'เสาร์', 'อาทิตย์', //
];
const _englishWeekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];

/// "เสาร์ 28 พ.ย." (the year only when it is not this year).
String _panelTitle(BuildContext context, CalendarLayoutView view) {
  final day = view.selectedDay;
  final weekday = postDeeText(context, _thaiWeekdays[day.weekday - 1],
      _englishWeekdays[day.weekday - 1]);
  final date = postDeeDate(day,
      languageCode: postDeeLanguageCode(context), now: view.today);
  return '$weekday $date';
}

class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('web-calendar-day-panel'),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceSm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.borderSoft)),
            ),
            // The action moves under the day's name when both do not fit,
            // instead of cutting either.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTheme.spaceSm,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _panelTitle(context, view),
                    key: const ValueKey('web-calendar-panel-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiFont(
                      fontSize: AppTheme.fontHeading,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                // A day that has passed cannot take a new post.
                if (!view.selectedDayIsPast)
                  TextButton.icon(
                    key: const ValueKey('web-calendar-panel-create'),
                    onPressed: () => _openComposerForSelectedDay(context, view),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.accentCyanInk,
                      minimumSize:
                          const Size(0, PostDeeWebMetrics.headerActionSize),
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceSm),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: PostDeeBalancedWrap(
                        child: Text(postDeeText(
                            context,
                            'สร้างโพสต์ในวันที่เลือก',
                            'Create post for this day'))),
                  ),
              ],
            ),
          ),
          _DayPanelBody(view: view),
        ],
      ),
    );
  }
}

class _DayPanelBody extends StatelessWidget {
  const _DayPanelBody({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    if (view.isLoading) {
      return PostDeeSkeletonRegion(
        key: const ValueKey('web-calendar-loading'),
        label: postDeeText(
            context, 'กำลังโหลดปฏิทินโพสต์...', 'Loading post calendar...'),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLg),
          child: Column(
            children: [
              for (var index = 0; index < 3; index++) ...[
                if (index > 0) const SizedBox(height: AppTheme.spaceMd),
                const Row(
                  children: [
                    PostDeeSkeleton(
                        width: _thumbnailWidth,
                        height: _thumbnailWidth * 16 / 9,
                        radius: AppTheme.radiusSm),
                    SizedBox(width: AppTheme.spaceMd),
                    Expanded(child: PostDeeSkeleton(height: 44)),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }
    final periodStatus = view.periodStatus;
    if (periodStatus != null) {
      return Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        child: periodStatus,
      );
    }
    // A first read that failed shows its notice above the grid.
    if (!view.hasLoaded) return const SizedBox.shrink();
    final posts = view.postsOn(view.selectedDay);
    if (posts.isEmpty) return _EmptyDay(view: view);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, post) in posts.indexed) ...[
          if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
          _DayPostRow(view: view, post: post),
        ],
      ],
    );
  }
}

/// An empty day points somewhere real: back to today for a past day, and
/// the next day with a post when there is one.
class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.view});

  final CalendarLayoutView view;

  @override
  Widget build(BuildContext context) {
    final next = view.nextPostDay;
    final language = postDeeLanguageCode(context);
    final linkStyle = TextButton.styleFrom(
      foregroundColor: AppTheme.accentCyanInk,
      minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
    );
    return Padding(
      key: const ValueKey('web-calendar-empty'),
      padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceLg,
          AppTheme.spaceLg, AppTheme.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeBalancedWrap(
              child: Text(
            keepWordsTogether(view.platformFilter == 'all'
                ? postDeeText(
                    context, 'วันที่เลือกยังไม่มีโพสต์', 'No posts on this day')
                : postDeeText(context, 'ไม่มีโพสต์สำหรับช่องทางนี้',
                    'No posts for this channel')),
            style: AppTheme.labelText,
          )),
          const SizedBox(height: AppTheme.spaceXs),
          if (view.selectedDayIsPast)
            TextButton(
              key: const ValueKey('web-calendar-back-to-today'),
              onPressed: view.showToday,
              style: linkStyle,
              child: PostDeeBalancedWrap(
                  child: Text(
                      postDeeText(context, 'กลับไปวันนี้', 'Back to today'))),
            ),
          if (next != null)
            TextButton.icon(
              key: const ValueKey('web-calendar-next-post'),
              onPressed: () => view.selectDay(next),
              style: linkStyle,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              label: PostDeeBalancedWrap(
                  child: Text(postDeeText(
                      context,
                      'โพสต์ถัดไป · ${postDeeDate(next, languageCode: language)}',
                      'Next post · ${postDeeDate(next, languageCode: language)}'))),
            ),
        ],
      ),
    );
  }
}

SocialPlatform? _platformFor(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) return platform;
  }
  return null;
}

class _DayPostRow extends StatelessWidget {
  const _DayPostRow({required this.view, required this.post});

  final CalendarLayoutView view;
  final CalendarPostResult post;

  @override
  Widget build(BuildContext context) {
    final info = postStatusInfo(post,
        languageCode: postDeeLanguageCode(context), compact: true);
    final time = _timeOf(view, post);
    final caption = _oneLineCaption(post);
    final platforms = post.platforms
        .toSet()
        .map(_platformFor)
        .whereType<SocialPlatform>()
        .toList();
    final sending = post.status.toUpperCase() == 'PUBLISHING' &&
        !hasUnconfirmedDeliveryOutcome(post.platformResults);
    final shownCaption = caption.isEmpty
        ? postDeeText(context, '(ไม่มีแคปชั่น)', 'No caption')
        : caption;
    void open() => _openPost(context, view, post);
    return Semantics(
      key: ValueKey('web-calendar-row-${post.id}'),
      button: true,
      label: '$time $shownCaption ${info.label} '
          '${platforms.map((platform) => platform.localizedLabel(postDeeLanguageCode(context))).join(', ')}',
      onTap: open,
      child: PostDeePressFeedback(
        child: ExcludeSemantics(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    view.cover(post, _thumbnailWidth),
                    const SizedBox(width: AppTheme.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PostDeeBalancedWrap(
                              child: Text(
                            shownCaption,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.bodyStrong.copyWith(
                                color: caption.isEmpty
                                    ? AppTheme.textMuted
                                    : AppTheme.textPrimary),
                          )),
                          const SizedBox(height: AppTheme.spaceXs),
                          Wrap(
                            spacing: AppTheme.spaceXs,
                            runSpacing: AppTheme.spaceXs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PostDeeBalancedWrap(
                                  child: Text('$time ·',
                                      style: AppTheme.labelText)),
                              for (final platform in platforms)
                                SocialPlatformLogo(
                                  key: ValueKey(
                                      'web-calendar-row-${post.id}-${platform.apiValue}'),
                                  platform: platform,
                                  size: _logoSize,
                                  flat: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spaceSm - 2),
                          PostStatusPill(
                            info: info,
                            compact: true,
                            sending: sending,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
