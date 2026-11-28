import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';

import '../../core/theme/app_theme.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_spring_motion.dart' show postDeeMotionAllowed;
import 'review_localizations.dart';

class _ScheduleDayOption {
  const _ScheduleDayOption({
    required this.label,
    required this.daysFromToday,
    required this.keySuffix,
  });

  final String label;
  final int daysFromToday;
  final String keySuffix;
}

class _ScheduleTimeOption {
  const _ScheduleTimeOption({
    required this.label,
    required this.time,
    required this.keySuffix,
  });

  final String label;
  final TimeOfDay time;
  final String keySuffix;
}

class PublishSchedulePanel extends StatelessWidget {
  const PublishSchedulePanel({
    super.key,
    required this.now,
    this.scheduledAtController,
    required this.selectedDate,
    required this.selectedTime,
    required this.onPostNow,
    required this.onSchedule,
    required this.onQuickDaySelected,
    required this.onTimeSelected,
    required this.onPickCustomTime,
    required this.onPickCustomDate,
    this.schedulePlan,
    this.scheduleAvailable,
    this.scheduled,
    this.enabled = true,
    this.modeEnabled = true,
    this.showModeControls = true,
    this.keyPrefix = 'uploader',
    this.nowKey,
    this.laterKey,
    this.customDateKey,
    this.customTimeKey,
    this.separateSwitch,
    this.separateBody,
    this.scheduledBody,
    this.showTitle = true,
  });

  static const _dayOptions = [
    _ScheduleDayOption(
      label: 'วันนี้',
      daysFromToday: 0,
      keySuffix: 'today',
    ),
    _ScheduleDayOption(
      label: 'พรุ่งนี้',
      daysFromToday: 1,
      keySuffix: 'tomorrow',
    ),
  ];

  static const _timeOptions = [
    _ScheduleTimeOption(
      label: '09:00',
      time: TimeOfDay(hour: 9, minute: 0),
      keySuffix: '0900',
    ),
    _ScheduleTimeOption(
      label: '12:00',
      time: TimeOfDay(hour: 12, minute: 0),
      keySuffix: '1200',
    ),
    _ScheduleTimeOption(
      label: '18:30',
      time: TimeOfDay(hour: 18, minute: 30),
      keySuffix: '1830',
    ),
  ];

  final DateTime Function() now;
  final TextEditingController? scheduledAtController;
  final DateTime? selectedDate;
  final TimeOfDay? selectedTime;
  final VoidCallback onPostNow;
  final VoidCallback onSchedule;
  final ValueChanged<int> onQuickDaySelected;
  final ValueChanged<TimeOfDay> onTimeSelected;
  final VoidCallback onPickCustomTime;
  final VoidCallback onPickCustomDate;
  final String? schedulePlan;
  final bool? scheduleAvailable;
  final bool? scheduled;
  final bool enabled;
  final bool modeEnabled;
  final bool showModeControls;
  final String keyPrefix;
  final Key? nowKey;
  final Key? laterKey;
  final Key? customDateKey;
  final Key? customTimeKey;

  /// Shown right under the title row in both modes, so it never moves when
  /// toggled.
  final Widget? separateSwitch;

  /// When given, replaces the mode buttons, calendar-date hint, summary and
  /// day/time chips. The access hint and the plan-limit note stay.
  final Widget? separateBody;

  /// When given, replaces the calendar-date hint, schedule summary and
  /// day/time chips while the mode buttons stay, and is shown only in the
  /// scheduled mode. A clip set uses it for its whole-set helper, because
  /// each part picks its own time.
  final Widget? scheduledBody;

  /// False hides the icon-and-title row, for hosts that title the panel
  /// themselves (a bottom sheet header).
  final bool showTitle;

  DateTime _todayDate() {
    final currentTime = now().toLocal();
    return DateTime(currentTime.year, currentTime.month, currentTime.day);
  }

  bool _isSameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  bool _isSameTime(TimeOfDay left, TimeOfDay right) =>
      left.hour == right.hour && left.minute == right.minute;

  _ScheduleDayOption? _readQuickSelectedDay(DateTime date, DateTime today) {
    for (final option in _dayOptions) {
      final optionDate = today.add(Duration(days: option.daysFromToday));

      if (_isSameDate(date, optionDate)) {
        return option;
      }
    }

    return null;
  }

  bool _isQuickTime(TimeOfDay time) {
    for (final option in _timeOptions) {
      if (_isSameTime(time, option.time)) {
        return true;
      }
    }

    return false;
  }

  String _formatDate(BuildContext context, DateTime date) {
    final today = _todayDate();

    if (_isSameDate(date, today)) {
      return reviewText(context, 'วันนี้', 'Today');
    }

    if (_isSameDate(date, today.add(const Duration(days: 1)))) {
      return reviewText(context, 'พรุ่งนี้', 'Tomorrow');
    }

    return postDeeDate(date, languageCode: postDeeLanguageCode(context));
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final hasSchedule = scheduled ??
        (scheduledAtController?.text.trim().isNotEmpty == true &&
            selectedDate != null &&
            selectedTime != null);
    final today = _todayDate();
    final quickSelectedDay = selectedDate == null
        ? null
        : _readQuickSelectedDay(selectedDate!, today);
    final hasCustomTime = selectedTime != null && !_isQuickTime(selectedTime!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppTheme.tileRadius),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Icon(
                    Icons.calendar_month,
                    color: AppTheme.accentCyanInk,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                child: ReviewText(
                  'ตั้งเวลาโพสต์',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        if (separateSwitch != null) ...[
          if (showTitle) const SizedBox(height: AppTheme.spaceXs),
          separateSwitch!,
        ],
        if (showModeControls && separateBody == null) ...[
          if (showTitle || separateSwitch != null) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ScheduleModeButton(
                  label: 'โพสต์เลย',
                  testKey: nowKey ?? ValueKey('$keyPrefix-schedule-now'),
                  icon: Icons.flash_on_outlined,
                  isSelected: !hasSchedule,
                  onPressed: enabled && modeEnabled ? onPostNow : null,
                ),
              ),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                child: _ScheduleModeButton(
                  label: 'ตั้งเวลา',
                  testKey: laterKey ?? ValueKey('$keyPrefix-schedule-later'),
                  icon: Icons.schedule_outlined,
                  isSelected: hasSchedule,
                  onPressed: enabled && modeEnabled ? onSchedule : null,
                ),
              ),
            ],
          ),
        ],
        if (scheduleAvailable == false) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Text(
            reviewText(
                context,
                'การตั้งเวลาใช้ Starter หรือ Pro · เก็บร่างในเครื่องไว้ก่อนได้',
                'Scheduling needs Starter or Pro. You can save a local draft first.'),
            key: ValueKey('$keyPrefix-schedule-access-hint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (separateBody != null) ...[
          const SizedBox(height: AppTheme.spaceXs),
          separateBody!,
        ],
        // The mode-dependent parts open and close with the shared row
        // collapse, so the content below slides instead of jumping. The
        // first build (and a restored draft) shows them as they are.
        PostDeeAnimatedRows<_SchedulePart>(
          items: [
            if (separateBody == null && scheduledBody != null && hasSchedule)
              _SchedulePart.scheduledBody,
            if (separateBody == null &&
                scheduledBody == null &&
                !hasSchedule &&
                selectedDate != null)
              _SchedulePart.calendarHint,
            if (separateBody == null && scheduledBody == null && hasSchedule)
              _SchedulePart.pickers,
          ],
          idOf: (part) => part,
          builder: (context, slots) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final slot in slots)
                PostDeeRowPresence.of(
                  slot,
                  key: ValueKey(slot.id),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: switch (slot.item) {
                      _SchedulePart.scheduledBody => [
                          const SizedBox(height: AppTheme.spaceXs),
                          scheduledBody ?? const SizedBox.shrink(),
                        ],
                      _SchedulePart.calendarHint => [
                          if (selectedDate != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              reviewText(
                                  context,
                                  'วันที่จากปฏิทิน: ${_formatDate(context, selectedDate!)} · กดตั้งเวลาเพื่อเลือกเวลา',
                                  'Calendar date: ${_formatDate(context, selectedDate!)} · Tap Schedule to choose a time.'),
                              key: ValueKey('$keyPrefix-calendar-date-hint'),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                            ),
                          ],
                        ],
                      _SchedulePart.pickers => _buildPickers(
                          context, quickSelectedDay, hasCustomTime),
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spaceSm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.public,
              size: 16,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    switch (schedulePlan) {
                      'STARTER' => localizeReviewMessage(context,
                          'แพ็กเกจ Starter ตั้งเวลาล่วงหน้าได้สูงสุด 14 วัน'),
                      'PRO' => localizeReviewMessage(context,
                          'แพ็กเกจ Pro ตั้งเวลาล่วงหน้าได้สูงสุด 30 วัน'),
                      'BUSINESS' => localizeReviewMessage(context,
                          'แพ็กเกจ Business ตั้งเวลาล่วงหน้าได้สูงสุด 30 วัน'),
                      _ => getSchedulePlanSummary(
                          languageCode: postDeeLanguageCode(context)),
                    },
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildPickers(
    BuildContext context,
    _ScheduleDayOption? quickSelectedDay,
    bool hasCustomTime,
  ) {
    return [
        ...[
          const SizedBox(height: 10),
          if (selectedDate != null && selectedTime != null)
            DecoratedBox(
              key: ValueKey('$keyPrefix-schedule-summary'),
              decoration: BoxDecoration(
                color: AppTheme.accentCyan.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppTheme.tileRadius),
                border: Border.all(
                  color: AppTheme.accentCyan.withValues(alpha: 0.34),
                ),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_available_outlined,
                      color: AppTheme.accentCyanInk,
                      size: 17,
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    Expanded(
                      child: Text(
                        reviewText(
                            context,
                            'ลงโพสต์ ${_formatDate(context, selectedDate!)} เวลา ${_formatTime(selectedTime!)} น.',
                            'Post ${_formatDate(context, selectedDate!)} at ${_formatTime(selectedTime!)}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          ReviewText(
            'เลือกวัน',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _dayOptions)
                PublishSchedulePickerChip(
                  key: ValueKey('$keyPrefix-schedule-day-${option.keySuffix}'),
                  label: option.label,
                  icon: option.daysFromToday == 0
                      ? Icons.today_outlined
                      : Icons.event_outlined,
                  isSelected: quickSelectedDay?.keySuffix == option.keySuffix,
                  onPressed: enabled
                      ? () => onQuickDaySelected(option.daysFromToday)
                      : null,
                ),
              PublishSchedulePickerChip(
                key:
                    customDateKey ?? ValueKey('$keyPrefix-schedule-day-custom'),
                label: selectedDate == null || quickSelectedDay != null
                    ? 'เลือกวัน'
                    : _formatDate(context, selectedDate!),
                icon: Icons.edit_calendar_outlined,
                isSelected: selectedDate != null && quickSelectedDay == null,
                onPressed: enabled ? onPickCustomDate : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ReviewText(
            'เลือกเวลา',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _timeOptions)
                PublishSchedulePickerChip(
                  key: ValueKey('$keyPrefix-schedule-time-${option.keySuffix}'),
                  label: option.label,
                  icon: Icons.schedule_outlined,
                  isSelected: selectedTime != null &&
                      _isSameTime(selectedTime!, option.time),
                  onPressed: enabled && selectedDate != null
                      ? () => onTimeSelected(option.time)
                      : null,
                ),
              PublishSchedulePickerChip(
                key: customTimeKey ??
                    ValueKey('$keyPrefix-schedule-time-custom'),
                label: hasCustomTime ? _formatTime(selectedTime!) : 'กำหนดเอง',
                icon: Icons.edit_calendar_outlined,
                isSelected: hasCustomTime,
                onPressed:
                    enabled && selectedDate != null ? onPickCustomTime : null,
              ),
            ],
          ),
        ],
    ];
  }
}

/// The parts of [PublishSchedulePanel] that open and close with its mode.
enum _SchedulePart { scheduledBody, calendarHint, pickers }

/// One choice pill of the schedule picker (a day, a time or a spacing).
class PublishSchedulePickerChip extends StatelessWidget {
  const PublishSchedulePickerChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
        button: true,
        selected: isSelected,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: PostDeePressFeedback(child: InkWell(
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
              onTap: onPressed,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.mint : AppTheme.glassDeep,
                  borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.selectedOutline
                        : AppTheme.border,
                  ),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 14,
                        color: isSelected
                            ? AppTheme.accentCyan
                            : AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                          child: ReviewText(
                        label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: isSelected
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                      )),
                    ],
                  ),
                ),
              ),
            ))));
  }
}

class _ScheduleModeButton extends StatelessWidget {
  const _ScheduleModeButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onPressed,
    this.testKey,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback? onPressed;
  final Key? testKey;

  @override
  Widget build(BuildContext context) {
    // The fill and outline cross-fade between the two looks; the mode itself
    // has already changed, so a tap is never held back.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isSelected ? 1 : 0),
      duration: postDeeMotionAllowed(context)
          ? PostDeeMotion.stateChange
          : Duration.zero,
      curve: PostDeeMotion.enter,
      builder: (context, selected, _) => ConstrainedBox(
      key: testKey,
      constraints: const BoxConstraints(minHeight: 48),
      child: PostDeePressFeedback(child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 15),
        label: ReviewText(label),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontCaption,
            fontWeight: FontWeight.w700,
          ),
          backgroundColor: selected == 0
              ? null
              : AppTheme.mint.withValues(alpha: AppTheme.mint.a * selected),
          side: BorderSide(
            color: Color.lerp(
                AppTheme.border, AppTheme.selectedOutline, selected)!,
          ),
        ),
      )),
      ),
    );
  }
}
