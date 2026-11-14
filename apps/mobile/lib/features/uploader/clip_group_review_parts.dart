import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_time_picker.dart';
import 'publish_schedule_panel.dart';
import 'review_localizations.dart';

/// How far apart the whole-set helper places consecutive parts.
enum ClipGroupScheduleSpacing {
  everyHour,
  everyThreeHours,
  everyDay,
  everyTwoDays
}

/// [count] post times starting at [first], one per part in order, as UTC
/// instants. Hour spacing adds real hours; day spacing keeps the same local
/// wall-clock time on each following calendar day.
List<DateTime> clipGroupSpacedScheduleTimes({
  required DateTime first,
  required ClipGroupScheduleSpacing spacing,
  required int count,
}) {
  final local = first.toLocal();
  DateTime days(int step) => DateTime(
          local.year, local.month, local.day + step, local.hour, local.minute)
      .toUtc();
  return [
    for (var step = 0; step < count; step++)
      switch (spacing) {
        ClipGroupScheduleSpacing.everyHour =>
          first.add(Duration(hours: step)).toUtc(),
        ClipGroupScheduleSpacing.everyThreeHours =>
          first.add(Duration(hours: 3 * step)).toUtc(),
        ClipGroupScheduleSpacing.everyDay => days(step),
        ClipGroupScheduleSpacing.everyTwoDays => days(2 * step),
      },
  ];
}

String _spacingLabel(BuildContext context, ClipGroupScheduleSpacing spacing) =>
    switch (spacing) {
      ClipGroupScheduleSpacing.everyHour =>
        postDeeText(context, 'ทุก 1 ชม.', 'Every hour'),
      ClipGroupScheduleSpacing.everyThreeHours =>
        postDeeText(context, 'ทุก 3 ชม.', 'Every 3 hours'),
      ClipGroupScheduleSpacing.everyDay =>
        postDeeText(context, 'ทุกวัน', 'Every day'),
      ClipGroupScheduleSpacing.everyTwoDays =>
        postDeeText(context, 'ทุก 2 วัน', 'Every 2 days'),
    };

/// How a part row's extra line reads.
enum ClipGroupPartNoteTone { quiet, accepted, problem }

/// One part's row data for [ClipGroupReviewPartRows]. Every text is already
/// localized by the caller.
@immutable
class ClipGroupPartRowData {
  const ClipGroupPartRowData({
    required this.id,
    required this.label,
    required this.platforms,
    required this.time,
    this.coverPath,
    this.timeProblem,
    this.note,
    this.noteTone = ClipGroupPartNoteTone.quiet,
  });

  /// The part's draft id, used in keys.
  final String id;
  final String label;
  final List<SocialPlatform> platforms;

  /// "โพสต์เลย", the date and time, or that none is chosen yet.
  final String time;
  final String? coverPath;

  /// Screen-reader reason a time cannot be used; paints the time as an error.
  final String? timeProblem;
  final String? note;
  final ClipGroupPartNoteTone noteTone;
}

/// The clip set's parts, one short row each, grouped with hairline dividers
/// inside the caller's card (no card of its own).
class ClipGroupReviewPartRows extends StatelessWidget {
  const ClipGroupReviewPartRows({
    super.key,
    required this.rows,
    required this.onOpen,
  });

  final List<ClipGroupPartRowData> rows;

  /// Null disables every row.
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('clip-group-part-rows'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
          _PartRow(row: rows[index], onOpen: onOpen),
        ],
      ],
    );
  }
}

class _PartRow extends StatelessWidget {
  const _PartRow({required this.row, required this.onOpen});

  final ClipGroupPartRowData row;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    final problem = row.timeProblem;
    final note = row.note;
    final noteColor = switch (row.noteTone) {
      ClipGroupPartNoteTone.accepted => AppTheme.accentCyanInk,
      ClipGroupPartNoteTone.problem => error,
      ClipGroupPartNoteTone.quiet => AppTheme.textSecondary,
    };
    final onTap = onOpen == null ? null : () => onOpen!(row.id);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
        child: Row(
          children: [
            ExcludeSemantics(child: _PartCover(path: row.coverPath)),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    row.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.labelText.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (problem != null) ...[
                        Icon(Icons.error_outline,
                            size: 14, color: error, semanticLabel: problem),
                        const SizedBox(width: AppTheme.spaceXs),
                      ],
                      Flexible(
                        child: Text(
                          row.time,
                          key: ValueKey('clip-group-part-row-${row.id}-time'),
                          style: AppTheme.captionText.copyWith(
                            color: problem != null
                                ? error
                                : AppTheme.textSecondary,
                            fontWeight: problem != null
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (row.noteTone == ClipGroupPartNoteTone.accepted) ...[
                          Icon(Icons.check_circle, size: 14, color: noteColor),
                          const SizedBox(width: AppTheme.spaceXs),
                        ],
                        Flexible(
                          child: Text(
                            note,
                            key: ValueKey('clip-group-part-row-${row.id}-note'),
                            style: AppTheme.captionText.copyWith(
                              color: noteColor,
                              fontWeight:
                                  row.noteTone == ClipGroupPartNoteTone.quiet
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppTheme.spaceXs),
                  Semantics(
                    label: row.platforms
                        .map((platform) => platform.label)
                        .join(', '),
                    child: ExcludeSemantics(
                      child: Wrap(
                        spacing: AppTheme.spaceXs,
                        runSpacing: AppTheme.spaceXs,
                        children: [
                          for (final platform in row.platforms)
                            SocialPlatformLogo(platform: platform, size: 18),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: onTap == null ? AppTheme.borderSoft : AppTheme.textMuted,
            ),
          ],
        ),
      ),
    );
    return MergeSemantics(
      key: ValueKey('clip-group-part-row-${row.id}'),
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: PostDeePressFeedback(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// The part's saved cover, or a flat placeholder. Never decodes the video,
/// so a long set does not hold several players open.
class _PartCover extends StatelessWidget {
  const _PartCover({required this.path});

  final String? path;

  static const _width = 36.0;
  static const _height = 64.0;

  @override
  Widget build(BuildContext context) {
    final trimmed = path?.trim();
    final file = trimmed == null || trimmed.isEmpty ? null : File(trimmed);
    final placeholder = ColoredBox(
      color: AppTheme.glassDeep,
      child: Center(
        child:
            Icon(Icons.play_arrow_rounded, size: 18, color: AppTheme.textMuted),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: SizedBox(
        width: _width,
        height: _height,
        child: file != null && file.existsSync()
            ? Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 108,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => placeholder,
              )
            : placeholder,
      ),
    );
  }
}

/// The "ตั้งเวลาทั้งชุด" row shown in the set's timing card in the scheduled
/// mode. Tapping opens [showClipGroupScheduleFillSheet].
class ClipGroupSetTimeRow extends StatelessWidget {
  const ClipGroupSetTimeRow({super.key, required this.onTap});

  /// Null disables the row.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppTheme.spaceSm),
        Divider(height: 1, color: AppTheme.borderSoft),
        MergeSemantics(
          key: const ValueKey('clip-group-set-time'),
          child: Semantics(
            button: true,
            enabled: onTap != null,
            child: PostDeePressFeedback(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
                    child: Row(
                      children: [
                        Icon(Icons.event_repeat_outlined,
                            size: 20, color: AppTheme.accentCyanInk),
                        const SizedBox(width: AppTheme.spaceMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                postDeeText(context, 'ตั้งเวลาทั้งชุด',
                                    'Schedule the whole set'),
                                style: AppTheme.labelText.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                postDeeText(
                                    context,
                                    'เลือกเวลาเริ่มและระยะห่าง แล้วเติมให้ทุกตอนตามลำดับ',
                                    'Pick a start time and spacing to fill every part in order.'),
                                style: AppTheme.captionText,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppTheme.spaceSm),
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: onTap == null
                              ? AppTheme.borderSoft
                              : AppTheme.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Divider(height: 1, color: AppTheme.borderSoft),
      ],
    );
  }
}

typedef ClipGroupFillDatePicker = Future<DateTime?> Function(
    BuildContext context, DateTime initial, DateTime first, DateTime last);
typedef ClipGroupFillTimePicker = Future<TimeOfDay?> Function(
    BuildContext context, TimeOfDay initial, DateTime? date);

const _defaultFillTime = TimeOfDay(hour: 9, minute: 0);

/// Picks a first post time and a spacing, then returns one UTC time per entry
/// of [partLabels], in order. Nothing changes until the seller taps the
/// apply button; dismissing returns null.
///
/// [schedulePlan] is the member's plan; every returned time lies inside its
/// schedule window and in the future when the sheet closes. Callers should
/// check again before applying, because time keeps moving.
Future<List<DateTime>?> showClipGroupScheduleFillSheet({
  required BuildContext context,
  required List<String> partLabels,
  required DateTime Function() now,
  DateTime? firstScheduledAt,
  String? schedulePlan,
  bool? scheduleAvailable,
  ClipGroupFillDatePicker? pickDate,
  ClipGroupFillTimePicker? pickTime,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showPostDeeSheet<List<DateTime>>(
    context: context,
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => _ScheduleFillSheet(
      partLabels: partLabels,
      now: now,
      firstScheduledAt: firstScheduledAt,
      schedulePlan: schedulePlan,
      scheduleAvailable: scheduleAvailable,
      pickDate: pickDate,
      pickTime: pickTime,
    ),
  );
}

class _ScheduleFillSheet extends StatefulWidget {
  const _ScheduleFillSheet({
    required this.partLabels,
    required this.now,
    required this.firstScheduledAt,
    required this.schedulePlan,
    required this.scheduleAvailable,
    required this.pickDate,
    required this.pickTime,
  });

  final List<String> partLabels;
  final DateTime Function() now;
  final DateTime? firstScheduledAt;
  final String? schedulePlan;
  final bool? scheduleAvailable;
  final ClipGroupFillDatePicker? pickDate;
  final ClipGroupFillTimePicker? pickTime;

  @override
  State<_ScheduleFillSheet> createState() => _ScheduleFillSheetState();
}

class _ScheduleFillSheetState extends State<_ScheduleFillSheet> {
  static const _keyPrefix = 'clip-group-set-time';

  late DateTime _date;
  late TimeOfDay _time;
  var _spacing = ClipGroupScheduleSpacing.everyDay;

  @override
  void initState() {
    super.initState();
    final current = widget.firstScheduledAt;
    if (current != null && current.isAfter(widget.now())) {
      final local = current.toLocal();
      _date = DateTime(local.year, local.month, local.day);
      _time = TimeOfDay(hour: local.hour, minute: local.minute);
    } else {
      _date = _dayFromToday(1);
      _time = _defaultFillTime;
    }
  }

  DateTime _dayFromToday(int days) {
    final current = widget.now().toLocal();
    return DateTime(current.year, current.month, current.day)
        .add(Duration(days: days));
  }

  List<DateTime> get _times => clipGroupSpacedScheduleTimes(
        first: DateTime(
                _date.year, _date.month, _date.day, _time.hour, _time.minute)
            .toUtc(),
        spacing: _spacing,
        count: widget.partLabels.length,
      );

  bool _withinLimit(DateTime at) => isPostScheduleWithinLimit(
      scheduledAt: at, now: widget.now(), plan: widget.schedulePlan);

  String? _error(BuildContext context, List<DateTime> times) {
    final languageCode = postDeeLanguageCode(context);
    if (!times.first.isAfter(widget.now())) {
      return localizeReviewMessage(context, 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต');
    }
    final days = postScheduleLimitForPlan(widget.schedulePlan)?.inDays;
    if (days == null || !_withinLimit(times.first)) {
      return postScheduleLimitMessage(widget.schedulePlan,
          languageCode: languageCode);
    }
    if (!_withinLimit(times.last)) {
      return postDeeText(
          context,
          'ตอนสุดท้ายเกินช่วงตั้งเวลาล่วงหน้า $days วัน ลองเริ่มเร็วขึ้นหรือลดระยะห่าง',
          'The last part goes past the $days-day scheduling limit. Start earlier or choose shorter spacing.');
    }
    return null;
  }

  void _quickDay(int days) => setState(() => _date = _dayFromToday(days));

  void _quickTime(TimeOfDay time) => setState(() => _time = time);

  Future<void> _customDate() async {
    final today = _dayFromToday(0);
    // Without a known plan the error still refuses; the picker only needs a
    // finite range here.
    final lastDate = today.add(postScheduleLimitForPlan(widget.schedulePlan) ??
        const Duration(days: 30));
    final initial = _date.isBefore(today)
        ? today
        : _date.isAfter(lastDate)
            ? lastDate
            : _date;
    final picker = widget.pickDate;
    final picked = picker == null
        ? await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: today,
            lastDate: lastDate)
        : await picker(context, initial, today, lastDate);
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _customTime() async {
    final picker = widget.pickTime;
    final picked = picker == null
        ? await showPostDeeTimePicker(
            context: context,
            languageCode: postDeeLanguageCode(context),
            initialTime: _time,
            date: _date,
          )
        : await picker(context, _time, _date);
    if (picked == null || !mounted) return;
    _quickTime(picked);
  }

  Widget _heading(String text) => Text(
        text,
        style: AppTheme.labelText.copyWith(
          fontWeight: FontWeight.w600,
          color: AppTheme.textPrimary,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    final count = widget.partLabels.length;
    final times = _times;
    final error = _error(context, times);
    final current = widget.now();
    final errorColor = Theme.of(context).colorScheme.error;
    return ConstrainedBox(
      key: const ValueKey('$_keyPrefix-sheet'),
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: postDeeText(
                  context, 'ตั้งเวลาทั้งชุด', 'Schedule the whole set'),
              subtitle: postDeeText(
                  context,
                  'เติมเวลาให้ $count ตอนตามลำดับ · แก้ทีละตอนได้ภายหลัง',
                  'Fills $count parts in order. You can still change any part afterwards.'),
              titleMaxLines: null,
              subtitleMaxLines: null,
              closeKey: const ValueKey('$_keyPrefix-close'),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, AppTheme.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _heading(postDeeText(context, 'เวลาตอนแรก', 'First part')),
                    const SizedBox(height: AppTheme.spaceSm),
                    PublishSchedulePanel(
                      now: widget.now,
                      selectedDate: _date,
                      selectedTime: _time,
                      scheduled: true,
                      showModeControls: false,
                      showTitle: false,
                      schedulePlan: widget.schedulePlan,
                      scheduleAvailable: widget.scheduleAvailable,
                      keyPrefix: _keyPrefix,
                      onPostNow: () {},
                      onSchedule: () {},
                      onQuickDaySelected: _quickDay,
                      onTimeSelected: _quickTime,
                      onPickCustomDate: _customDate,
                      onPickCustomTime: _customTime,
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    _heading(postDeeText(
                        context, 'ระยะห่างระหว่างตอน', 'Time between parts')),
                    const SizedBox(height: AppTheme.spaceSm),
                    Wrap(
                      spacing: AppTheme.spaceSm,
                      runSpacing: AppTheme.spaceSm,
                      children: [
                        for (final spacing in ClipGroupScheduleSpacing.values)
                          PublishSchedulePickerChip(
                            key:
                                ValueKey('$_keyPrefix-spacing-${spacing.name}'),
                            label: _spacingLabel(context, spacing),
                            icon: Icons.repeat,
                            isSelected: spacing == _spacing,
                            onPressed: () => setState(() => _spacing = spacing),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    for (var index = 0; index < count; index++) ...[
                      Divider(height: 1, color: AppTheme.borderSoft),
                      Padding(
                        key: ValueKey('$_keyPrefix-preview-$index'),
                        padding: const EdgeInsets.symmetric(
                            vertical: AppTheme.spaceSm),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.partLabels[index],
                                style: AppTheme.labelText
                                    .copyWith(color: AppTheme.textPrimary),
                              ),
                            ),
                            const SizedBox(width: AppTheme.spaceSm),
                            Flexible(
                              child: Text(
                                postDeeDateTime(times[index],
                                    languageCode: languageCode, now: current),
                                textAlign: TextAlign.end,
                                style: AppTheme.captionText.copyWith(
                                  color: _withinLimit(times[index])
                                      ? AppTheme.textSecondary
                                      : errorColor,
                                  fontWeight: _withinLimit(times[index])
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error != null) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline, size: 18, color: errorColor),
                        const SizedBox(width: AppTheme.spaceSm),
                        Expanded(
                          child: Text(
                            error,
                            key: const ValueKey('$_keyPrefix-error'),
                            style: AppTheme.labelText.copyWith(
                              color: errorColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.spaceSm),
                  ],
                  PostDeePressFeedback(
                    child: FilledButton(
                      key: const ValueKey('$_keyPrefix-confirm'),
                      onPressed: error != null
                          ? null
                          : () => Navigator.of(context).pop(times),
                      child: Text(
                        postDeeText(context, 'ใช้กับ $count ตอน',
                            'Apply to $count parts'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
