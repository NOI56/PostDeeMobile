import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../home/home_draft_thumbnail.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/calendar_days.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_time_picker.dart';
import 'publish_review_screen.dart';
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

/// One part's data for [ClipGroupReviewPartRows]. Every text is already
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
    this.caption,
    this.platformCaptions = const {},
    this.youtubeTitle,
    this.range,
    this.videoPath = '',
    this.aspectLabel,
    this.showPlatforms = true,
  });

  /// The part's draft id, used in keys.
  final String id;
  final String label;
  final List<SocialPlatform> platforms;

  /// "โพสต์เลย", the date and time, or that none is chosen yet.
  final String time;
  final String? coverPath;

  /// Why the time cannot be used; paints the time as an error.
  final String? timeProblem;
  final String? note;
  final ClipGroupPartNoteTone noteTone;

  /// The caption the part posts with; null hides the caption, such as for a
  /// part PostDee already received. Ignored while [platformCaptions] is set.
  final String? caption;

  /// Each channel's own caption when the part uses separate captions.
  final Map<SocialPlatform, String> platformCaptions;

  /// The "ชื่อวิดีโอ: …" line when the part goes to YouTube.
  final String? youtubeTitle;

  /// Where the part sits in the source clip, such as 0:00–1:00.
  final String? range;

  /// The part's file on the phone; empty when it is no longer there.
  final String videoPath;

  /// The clip's shape, such as 9:16.
  final String? aspectLabel;

  /// False when every part goes to the same channels, which the channel list
  /// under the parts already names.
  final bool showPlatforms;
}

/// The clip set's parts, each drawn like the clip of a single post's review:
/// its picture with "พรีวิว" on the left, and on the right its name and time
/// (tap for its details), its caption and where it sits in the clip. Parts
/// are separated by hairline dividers and carry no card of their own.
class ClipGroupReviewPartRows extends StatelessWidget {
  const ClipGroupReviewPartRows({
    super.key,
    required this.rows,
    required this.onOpen,
    this.onPreview,
  });

  final List<ClipGroupPartRowData> rows;

  /// Null disables every part's details.
  final ValueChanged<String>? onOpen;

  /// Null disables every preview.
  final ValueChanged<String>? onPreview;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('clip-group-part-rows'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) ...[
            const SizedBox(height: AppTheme.spaceMd),
            Divider(height: 1, color: AppTheme.borderSoft),
            const SizedBox(height: AppTheme.spaceMd),
          ],
          _PartBlock(row: rows[index], onOpen: onOpen, onPreview: onPreview),
        ],
      ],
    );
  }
}

class _PartBlock extends StatelessWidget {
  const _PartBlock({
    required this.row,
    required this.onOpen,
    required this.onPreview,
  });

  final ClipGroupPartRowData row;
  final ValueChanged<String>? onOpen;
  final ValueChanged<String>? onPreview;

  @override
  Widget build(BuildContext context) {
    final preview = onPreview == null || row.videoPath.isEmpty
        ? null
        : () => onPreview!(row.id);
    final coverPath = row.coverPath?.trim() ?? '';
    // Without a cover, the clip's still kept on the phone stands in. When
    // stills are off (tests, or before the app enables them) the play mark
    // shows instead of a video player for every part.
    final still = coverPath.isEmpty &&
            row.videoPath.isNotEmpty &&
            PostThumbnailStore.instance.isEnabled
        ? HomeDraftThumbnail(
            key: ValueKey('clip-group-part-still-${row.id}/${row.videoPath}'),
            videoPath: row.videoPath,
          )
        : null;
    final caption = row.caption;
    final muted = TextStyle(
      fontSize: AppTheme.fontMicro,
      color: AppTheme.textMuted,
    );
    return Row(
      key: ValueKey('clip-group-part-${row.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PublishReviewThumbnail(
                coverResult: null,
                previewImagePath: coverPath.isEmpty ? null : coverPath,
                videoAspectLabel: row.aspectLabel,
                onPreview: preview,
                fallback: still,
                tapKey: ValueKey('clip-group-part-thumbnail-${row.id}'),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: ValueKey('clip-group-part-preview-${row.id}'),
                onPressed: preview,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.accentCyanInk,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  textStyle: AppTheme.uiFont(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w700),
                ),
                child: const ReviewText('พรีวิว', textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _PartHeader(row: row, onOpen: onOpen),
              if (caption != null) ...[
                const SizedBox(height: AppTheme.spaceSm),
                ReviewText(
                  'แคปชั่น',
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 5),
                if (row.platformCaptions.isEmpty)
                  _PartCaption(
                      key: ValueKey('clip-group-part-caption-${row.id}'),
                      caption: caption,
                      maxLines: 4)
                else
                  for (final entry in row.platformCaptions.entries)
                    Padding(
                      key: ValueKey(
                          'clip-group-part-caption-${row.id}-${entry.key.apiValue}'),
                      padding: const EdgeInsets.only(bottom: AppTheme.spaceXs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: SocialPlatformLogo(
                                platform: entry.key, size: 18),
                          ),
                          const SizedBox(width: AppTheme.spaceSm),
                          Expanded(
                              child: _PartCaption(
                                  caption: entry.value, maxLines: 2)),
                        ],
                      ),
                    ),
              ],
              if (row.youtubeTitle case final title?) ...[
                const SizedBox(height: AppTheme.spaceXs),
                PostDeeBalancedWrap(child: Text(
                  title,
                  key: ValueKey('clip-group-part-youtube-title-${row.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.4,
                    color: AppTheme.textSecondary,
                  ),
                )),
              ],
              if (row.range case final range?) ...[
                const SizedBox(height: AppTheme.spaceSm),
                PostDeeBalancedWrap(child: Text(range,
                    key: ValueKey('clip-group-part-range-${row.id}'),
                    style: muted)),
              ],
              if (row.showPlatforms && row.platforms.isNotEmpty) ...[
                const SizedBox(height: AppTheme.spaceSm),
                Semantics(
                  label: row.platforms
                      .map((platform) => platform.localizedLabel(postDeeLanguageCode(context)))
                      .join(', '),
                  child: ExcludeSemantics(
                    child: Wrap(
                      key: ValueKey('clip-group-part-platforms-${row.id}'),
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
            ],
          ),
        ),
      ],
    );
  }
}

class _PartCaption extends StatelessWidget {
  const _PartCaption({super.key, required this.caption, required this.maxLines});

  final String caption;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final trimmed = caption.trim();
    return PostDeeBalancedWrap(child: Text(
      trimmed.isEmpty
          ? localizeReviewMessage(context, '(ไม่มีแคปชั่น)')
          : trimmed,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: AppTheme.fontLabel,
        height: 1.5,
        color: trimmed.isEmpty ? AppTheme.textMuted : AppTheme.textPrimary,
      ),
    ));
  }
}

/// The part's name, time and note; tapping opens its details.
class _PartHeader extends StatelessWidget {
  const _PartHeader({required this.row, required this.onOpen});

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
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                PostDeeBalancedWrap(child: Text(
                  row.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.labelText.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                )),
                const SizedBox(height: 2),
                PostDeeBalancedWrap(child: Text(
                  row.time,
                  key: ValueKey('clip-group-part-row-${row.id}-time'),
                  style: AppTheme.captionText.copyWith(
                    color: problem != null ? error : AppTheme.textSecondary,
                    fontWeight:
                        problem != null ? FontWeight.w600 : FontWeight.w400,
                  ),
                )),
                if (problem != null) ...[
                  const SizedBox(height: 2),
                  PostDeeBalancedWrap(child: Text(
                    problem,
                    key: ValueKey('clip-group-part-row-${row.id}-problem'),
                    style: AppTheme.captionText
                        .copyWith(color: error, fontWeight: FontWeight.w600),
                  )),
                ],
                if (note != null) ...[
                  const SizedBox(height: 2),
                  PostDeeBalancedWrap(child: Text(
                    note,
                    key: ValueKey('clip-group-part-row-${row.id}-note'),
                    style: AppTheme.captionText.copyWith(
                      color: noteColor,
                      fontWeight: row.noteTone == ClipGroupPartNoteTone.quiet
                          ? FontWeight.w400
                          : FontWeight.w600,
                    ),
                  )),
                ],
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
                              PostDeeBalancedWrap(child: Text(
                                postDeeText(context, 'ตั้งเวลาทั้งชุด',
                                    'Schedule the whole set'),
                                style: AppTheme.labelText.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              )),
                              PostDeeBalancedWrap(child: Text(
                                postDeeText(
                                    context,
                                    'เลือกเวลาเริ่มและระยะห่าง แล้วเติมให้ทุกตอนตามลำดับ',
                                    'Pick a start time and spacing to fill every part in order.'),
                                style: AppTheme.captionText,
                              )),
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
  int? scheduleMaxAheadDays,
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
      scheduleMaxAheadDays: scheduleMaxAheadDays,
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
    required this.scheduleMaxAheadDays,
    required this.scheduleAvailable,
    required this.pickDate,
    required this.pickTime,
  });

  final List<String> partLabels;
  final DateTime Function() now;
  final DateTime? firstScheduledAt;
  final String? schedulePlan;
  final int? scheduleMaxAheadDays;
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
    return addCalendarDays(current, days);
  }

  List<DateTime> get _times => clipGroupSpacedScheduleTimes(
        first: DateTime(
                _date.year, _date.month, _date.day, _time.hour, _time.minute)
            .toUtc(),
        spacing: _spacing,
        count: widget.partLabels.length,
      );

  bool _withinLimit(DateTime at) => isPostScheduleWithinLimit(
      scheduledAt: at,
      now: widget.now(),
      plan: widget.schedulePlan,
      maxAheadDays: widget.scheduleMaxAheadDays);

  int? get _limitDays => postScheduleLimitForPlan(widget.schedulePlan,
          maxAheadDays: widget.scheduleMaxAheadDays)
      ?.inDays;

  String? _error(BuildContext context, List<DateTime> times) {
    final languageCode = postDeeLanguageCode(context);
    if (!times.first.isAfter(widget.now())) {
      return localizeReviewMessage(context, 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต');
    }
    final days = _limitDays;
    if (days == null || !_withinLimit(times.first)) {
      return postScheduleLimitMessage(widget.schedulePlan,
          maxAheadDays: widget.scheduleMaxAheadDays,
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

  void _quickDay(int days) => _pickDay(_dayFromToday(days));

  /// The plan's last day allows only part of the day, so a first time past
  /// the limit there becomes the latest allowed time.
  void _pickDay(DateTime day) => setState(() {
        _date = DateTime(day.year, day.month, day.day);
        _time = TimeOfDay.fromDateTime(postScheduleTimeForPickedDay(
            day: _date,
            hour: _time.hour,
            minute: _time.minute,
            now: widget.now(),
            limit: postScheduleLimitForPlan(widget.schedulePlan,
                maxAheadDays: widget.scheduleMaxAheadDays)));
      });

  void _quickTime(TimeOfDay time) => setState(() => _time = time);

  Future<void> _customDate() async {
    final today = _dayFromToday(0);
    // Without a known plan the error still refuses; the picker only needs a
    // finite range here.
    final lastDate = addCalendarDays(today, _limitDays ?? 30);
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
    _pickDay(picked);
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

  Widget _heading(String text) => PostDeeBalancedWrap(child: Text(
        text,
        style: AppTheme.labelText.copyWith(
          fontWeight: FontWeight.w600,
          color: AppTheme.textPrimary,
        ),
      ));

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
                  'เติมเวลาให้ $count ตอน แก้ทีละตอนได้ภายหลัง',
                  'Fills $count parts. You can change any part later.'),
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
                      scheduleMaxAheadDays: widget.scheduleMaxAheadDays,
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
                              child: PostDeeBalancedWrap(child: Text(
                                widget.partLabels[index],
                                style: AppTheme.labelText
                                    .copyWith(color: AppTheme.textPrimary),
                              )),
                            ),
                            const SizedBox(width: AppTheme.spaceSm),
                            Flexible(
                              child: PostDeeBalancedWrap(child: Text(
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
                              )),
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
                          child: PostDeeBalancedWrap(child: Text(
                            error,
                            key: const ValueKey('$_keyPrefix-error'),
                            style: AppTheme.labelText.copyWith(
                              color: errorColor,
                              fontWeight: FontWeight.w600,
                            ),
                          )),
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
                      child: PostDeeBalancedWrap(child: Text(
                        postDeeText(context, 'ใช้กับ $count ตอน',
                            'Apply to $count parts'),
                        textAlign: TextAlign.center,
                      )),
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
