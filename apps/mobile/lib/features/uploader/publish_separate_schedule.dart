import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/calendar_days.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_time_picker.dart';
import 'publish_schedule_panel.dart';
import 'review_localizations.dart';

/// Quiet hint for a draft whose per-channel or combined request may already
/// have reached the server. Pass it as [PublishSeparateScheduleSwitch.lockedHint];
/// the switch localizes it.
const publishSeparateScheduleLockedMessage =
    'ร่างนี้เริ่มส่งแล้ว จึงเปลี่ยนรูปแบบการตั้งเวลาไม่ได้';

const _defaultScheduleTime = TimeOfDay(hour: 18, minute: 30);

/// The "schedule each channel separately" switch shown inside the schedule
/// card. Only tints when pressed, like every other switch tile.
class PublishSeparateScheduleSwitch extends StatelessWidget {
  const PublishSeparateScheduleSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.lockedHint,
  });

  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  /// App-owned Thai copy (for example [publishSeparateScheduleLockedMessage]),
  /// shown as a quiet line under the switch when given.
  final String? lockedHint;

  @override
  Widget build(BuildContext context) {
    final hint = lockedHint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          key: const ValueKey('uploader-separate-schedule-switch'),
          contentPadding: EdgeInsets.zero,
          title: ReviewText(
            'ตั้งเวลาแยกตามช่องทาง',
            style: AppTheme.labelText.copyWith(
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          value: value,
          onChanged: onChanged,
        ),
        if (hint != null && hint.trim().isNotEmpty)
          PostDeeNotice(
            key: const ValueKey('uploader-separate-schedule-locked-hint'),
            subtle: true,
            icon: Icons.lock_outline,
            message: localizeReviewMessage(context, hint),
          ),
      ],
    );
  }
}

/// One channel's row data for [PublishSeparateScheduleRows].
@immutable
class PublishSeparateScheduleRow {
  const PublishSeparateScheduleRow({
    required this.platform,
    this.scheduledAt,
    this.accepted = false,
  });

  final SocialPlatform platform;

  /// UTC instant; null = post as soon as confirmed.
  final DateTime? scheduledAt;

  /// The server already accepted this channel's post; it cannot be edited.
  final bool accepted;
}

/// Compact per-channel times, one short row each, grouped with hairline
/// dividers inside the caller's card (no card of its own).
class PublishSeparateScheduleRows extends StatelessWidget {
  const PublishSeparateScheduleRows({
    super.key,
    required this.rows,
    required this.now,
    required this.onEdit,
  });

  final List<PublishSeparateScheduleRow> rows;
  final DateTime Function() now;

  /// Null disables every row.
  final ValueChanged<SocialPlatform>? onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('uploader-separate-schedule-rows'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
          _SeparateScheduleRow(row: rows[index], now: now, onEdit: onEdit),
        ],
      ],
    );
  }
}

class _SeparateScheduleRow extends StatelessWidget {
  const _SeparateScheduleRow({
    required this.row,
    required this.now,
    required this.onEdit,
  });

  final PublishSeparateScheduleRow row;
  final DateTime Function() now;
  final ValueChanged<SocialPlatform>? onEdit;

  @override
  Widget build(BuildContext context) {
    final platform = row.platform;
    final scheduledAt = row.scheduledAt;
    final current = now();
    final isPast =
        !row.accepted && scheduledAt != null && !scheduledAt.isAfter(current);
    final error = Theme.of(context).colorScheme.error;
    final value = row.accepted
        ? reviewText(context, 'PostDee รับแล้ว', 'Received by PostDee')
        : scheduledAt == null
            ? localizeReviewMessage(context, 'โพสต์เลย')
            : postDeeDateTime(scheduledAt,
                languageCode: postDeeLanguageCode(context), now: current);
    final valueColor = isPast
        ? error
        : row.accepted
            ? AppTheme.accentCyanInk
            : AppTheme.textSecondary;
    final onTap =
        row.accepted || onEdit == null ? null : () => onEdit!(platform);

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
        child: Row(
          children: [
            ExcludeSemantics(
              child: SocialPlatformLogo(platform: platform, size: 28),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    platform.localizedLabel(postDeeLanguageCode(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.labelText.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Row(
                    children: [
                      if (isPast) ...[
                        Icon(
                          Icons.error_outline,
                          size: 14,
                          color: error,
                          semanticLabel: reviewText(
                              context, 'เวลาผ่านไปแล้ว', 'Time has passed'),
                        ),
                        const SizedBox(width: AppTheme.spaceXs),
                      ],
                      Flexible(
                        child: PostDeeBalancedWrap(child: Text(
                          value,
                          key: ValueKey(
                              'uploader-separate-schedule-row-${platform.apiValue}-value'),
                          style: AppTheme.captionText.copyWith(
                            color: valueColor,
                            fontWeight: isPast || row.accepted
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        )),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            if (row.accepted)
              Icon(Icons.check_circle, size: 20, color: AppTheme.accentCyanInk)
            else
              Icon(
                Icons.chevron_right,
                size: 20,
                color: onTap == null ? AppTheme.borderSoft : AppTheme.textMuted,
              ),
          ],
        ),
      ),
    );

    final key = ValueKey('uploader-separate-schedule-row-${platform.apiValue}');
    if (row.accepted) {
      return KeyedSubtree(key: key, child: MergeSemantics(child: content));
    }
    return Semantics(
      key: key,
      button: true,
      enabled: onTap != null,
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: content,
        ),
      ),
    );
  }
}

/// What [showPlatformScheduleSheet] returns when the seller confirms.
@immutable
class PlatformScheduleSheetResult {
  const PlatformScheduleSheetResult(this.scheduledAt);

  /// UTC instant; null = post as soon as confirmed.
  final DateTime? scheduledAt;
}

/// Picks one channel's time. Holds its own state; nothing changes until the
/// seller taps "ใช้เวลานี้". Dismissing returns null, meaning "no change".
///
/// [schedulePlan] is the member's plan (`SubscriptionStatusResult.plan`); it
/// limits the custom date and the confirm rule. A plan without scheduling
/// shows the paid-plan message and keeps "ใช้เวลานี้" disabled while a time is
/// chosen, so callers should load the schedule policy before opening this.
Future<PlatformScheduleSheetResult?> showPlatformScheduleSheet({
  required BuildContext context,
  required SocialPlatform platform,
  required DateTime? scheduledAt,
  required DateTime Function() now,
  String? schedulePlan,
  int? scheduleMaxAheadDays,
  bool? scheduleAvailable,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showPostDeeSheet<PlatformScheduleSheetResult>(
    context: context,
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => _PlatformScheduleSheet(
      platform: platform,
      scheduledAt: scheduledAt,
      now: now,
      schedulePlan: schedulePlan,
      scheduleMaxAheadDays: scheduleMaxAheadDays,
      scheduleAvailable: scheduleAvailable,
    ),
  );
}

class _PlatformScheduleSheet extends StatefulWidget {
  const _PlatformScheduleSheet({
    required this.platform,
    required this.scheduledAt,
    required this.now,
    required this.schedulePlan,
    required this.scheduleMaxAheadDays,
    required this.scheduleAvailable,
  });

  final SocialPlatform platform;
  final DateTime? scheduledAt;
  final DateTime Function() now;
  final String? schedulePlan;
  final int? scheduleMaxAheadDays;
  final bool? scheduleAvailable;

  @override
  State<_PlatformScheduleSheet> createState() => _PlatformScheduleSheetState();
}

class _PlatformScheduleSheetState extends State<_PlatformScheduleSheet> {
  static const _keyPrefix = 'platform-schedule-sheet';

  DateTime? _date;
  TimeOfDay? _time;

  @override
  void initState() {
    super.initState();
    final initial = widget.scheduledAt?.toLocal();
    if (initial != null) {
      _date = DateTime(initial.year, initial.month, initial.day);
      _time = TimeOfDay(hour: initial.hour, minute: initial.minute);
    }
  }

  DateTime _dayFromToday(int days) {
    final current = widget.now().toLocal();
    return addCalendarDays(current, days);
  }

  /// The chosen local wall-clock time as a UTC instant.
  DateTime? get _chosen {
    final date = _date;
    final time = _time;
    if (date == null || time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute)
        .toUtc();
  }

  String? _error(BuildContext context) {
    final chosen = _chosen;
    if (chosen == null) return null;
    final current = widget.now();
    if (!chosen.isAfter(current)) {
      return localizeReviewMessage(context, 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต');
    }
    if (!isPostScheduleWithinLimit(
        scheduledAt: chosen,
        now: current,
        plan: widget.schedulePlan,
        maxAheadDays: widget.scheduleMaxAheadDays)) {
      return postScheduleLimitMessage(widget.schedulePlan,
          maxAheadDays: widget.scheduleMaxAheadDays,
          languageCode: postDeeLanguageCode(context));
    }
    return null;
  }

  void _postNow() => setState(() {
        _date = null;
        _time = null;
      });

  void _schedule() {
    if (_date != null && _time != null) return;
    setState(() {
      _date ??= _dayFromToday(1);
      _time ??= _defaultScheduleTime;
    });
  }

  void _quickDay(int days) => setState(() {
        final date = _dayFromToday(days);
        final time = _time ?? _defaultScheduleTime;
        _date = date;
        // The plan's last day allows only part of the day.
        _time = TimeOfDay.fromDateTime(postScheduleTimeForPickedDay(
            day: date,
            hour: time.hour,
            minute: time.minute,
            now: widget.now(),
            limit: postScheduleLimitForPlan(widget.schedulePlan,
                maxAheadDays: widget.scheduleMaxAheadDays)));
      });

  void _quickTime(TimeOfDay time) => setState(() {
        _date ??= _dayFromToday(1);
        _time = time;
      });

  Future<void> _customTime() async {
    final picked = await showPostDeeTimePicker(
      context: context,
      languageCode: postDeeLanguageCode(context),
      initialTime: _time ?? _defaultScheduleTime,
      date: _date ?? _dayFromToday(1),
    );
    if (picked == null || !mounted) return;
    _quickTime(picked);
  }

  Future<void> _customDate() async {
    final today = _dayFromToday(0);
    // Without a known plan the confirm rule still refuses; the picker only
    // needs a finite range here.
    final lastDate = addCalendarDays(
        today,
        postScheduleLimitForPlan(widget.schedulePlan,
                    maxAheadDays: widget.scheduleMaxAheadDays)
                ?.inDays ??
            30);
    final selected = _date ?? _dayFromToday(1);
    final picked = await showDatePicker(
      context: context,
      // A restored time may sit outside a newly downgraded plan. Clamp only
      // the picker's initial focus; the confirm rule reports the problem.
      initialDate: selected.isBefore(today)
          ? today
          : selected.isAfter(lastDate)
              ? lastDate
              : selected,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    _quickDay(calendarDaysBetween(today, picked));
  }

  @override
  Widget build(BuildContext context) {
    final error = _error(context);
    final scheduled = _date != null && _time != null;
    return ConstrainedBox(
      key: const ValueKey(_keyPrefix),
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: reviewText(
                  context,
                  'เวลาโพสต์ · ${thaiChannelLabel(widget.platform)}',
                  'Post time · ${widget.platform.localizedLabel(postDeeLanguageCode(context))}'),
              leading: ExcludeSemantics(
                child: SocialPlatformLogo(platform: widget.platform, size: 28),
              ),
              closeKey: const ValueKey('$_keyPrefix-close'),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, AppTheme.spaceMd),
                child: PublishSchedulePanel(
                  now: widget.now,
                  selectedDate: _date,
                  selectedTime: _time,
                  scheduled: scheduled,
                  schedulePlan: widget.schedulePlan,
                  scheduleMaxAheadDays: widget.scheduleMaxAheadDays,
                  scheduleAvailable: widget.scheduleAvailable,
                  showTitle: false,
                  keyPrefix: _keyPrefix,
                  onPostNow: _postNow,
                  onSchedule: _schedule,
                  onQuickDaySelected: _quickDay,
                  onTimeSelected: _quickTime,
                  onPickCustomTime: _customTime,
                  onPickCustomDate: _customDate,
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
                        Icon(Icons.error_outline,
                            size: 18,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: AppTheme.spaceSm),
                        Expanded(
                          child: PostDeeBalancedWrap(child: Text(
                            error,
                            key: const ValueKey('$_keyPrefix-error'),
                            style: AppTheme.labelText.copyWith(
                              color: Theme.of(context).colorScheme.error,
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
                          : () => Navigator.of(context)
                              .pop(PlatformScheduleSheetResult(_chosen)),
                      child: ReviewText('ใช้เวลานี้',
                          textAlign: TextAlign.center),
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
