import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'reminder_status.dart';

/// Saves a reminder channel's name. Throws to keep the sheet open with the
/// error under the field.
typedef ReminderChannelNameSaver = Future<void> Function(String name);

/// Asks for a reminder channel's name (1-60 characters, reminder channels
/// 2026-12-16) and saves it with [save]. True once saved; false when the
/// seller closed the sheet.
///
/// A new channel starts with its kind as the name ("Instagram ส่วนตัว"), so
/// one tap saves it; [initialName] renames an existing one.
Future<bool> showReminderChannelNameSheet({
  required BuildContext context,
  required ReminderAccountKind kind,
  required ReminderChannelNameSaver save,
  String? initialName,
}) async =>
    await showPostDeeSheet<bool>(
      context: context,
      builder: (_) => ReminderChannelNameSheet(
          kind: kind, save: save, initialName: initialName),
    ) ==
    true;

/// The sheet body of [showReminderChannelNameSheet]; public for its tests.
class ReminderChannelNameSheet extends StatefulWidget {
  const ReminderChannelNameSheet({
    super.key,
    required this.kind,
    required this.save,
    this.initialName,
  });

  final ReminderAccountKind kind;
  final ReminderChannelNameSaver save;

  /// The current name when renaming; null for a new channel.
  final String? initialName;

  @override
  State<ReminderChannelNameSheet> createState() =>
      _ReminderChannelNameSheetState();
}

class _ReminderChannelNameSheetState extends State<ReminderChannelNameSheet> {
  late final TextEditingController _name = TextEditingController(
      text: widget.initialName ?? '');
  bool _saving = false;
  String? _error;
  bool _seeded = false;

  bool get _renaming => widget.initialName != null;

  /// The kind's own platform (2026-12-17); its logo is its brand's.
  SocialPlatform get _platform =>
      socialPlatformFromApiValue(widget.kind.platform)!;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A new channel starts with its kind as its name, in the member's
    // language (known only once the sheet has a context).
    if (_seeded || _renaming) return;
    _seeded = true;
    _name.text = reminderKindLabel(postDeeLanguageCode(context), widget.kind,
        platform: widget.kind.platform);
    _name.selection =
        TextSelection(baseOffset: 0, extentOffset: _name.text.length);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? _problem(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return _text('ใส่ชื่อก่อนบันทึก', 'Enter a name first.');
    if (readReminderChannelName(value) == null) {
      return _text('ตั้งชื่อยาว 1 ถึง 60 ตัวอักษร',
          'Use a name of 1 to 60 characters.');
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final problem = _problem(_name.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(readReminderChannelName(_name.text)!);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _saveErrorText(error);
      });
    }
  }

  String _saveErrorText(Object error) {
    final language = postDeeLanguageCode(context);
    // The account set already has this kind (one of each kind per set
    // since 2026-12-18), for example added on another device meanwhile.
    if (error is ApiException && error.code == socialSlotOccupiedCode) {
      return _text(
          'บัญชีนี้มี ${reminderKindLabel('th', widget.kind, platform: widget.kind.platform)} แล้ว แต่ละบัญชีเพิ่มได้อย่างละ 1 ถ้าต้องการเพิ่มอีก ใช้บัญชีอื่น',
          '${reminderKindLabel(language, widget.kind, platform: widget.kind.platform)} is already in this account. Each account can have one of each. To add another, use another account.');
    }
    if (error is ApiException && error.code == 'SOCIAL_ACCOUNT_SET_LOCKED') {
      return _text('บัญชีนี้เกินแพ็กเกจ จึงเพิ่มช่องทางไม่ได้ เลือกบัญชีอื่นหรืออัปเกรดแพ็กเกจ',
          'This account is over your plan, so no channel can be added. Choose another account or upgrade.');
    }
    return apiErrorMessage(error,
        languageCode: language,
        fallbackMessage: _text('บันทึกไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
            'Could not save. Please try again.'));
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('reminder-channel-name-sheet'),
        padding: EdgeInsets.only(
            bottom: AppTheme.spaceLg + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _renaming
                  ? _text('เปลี่ยนชื่อช่องทางแจ้งเตือน',
                      'Rename reminder channel')
                  : _text('ตั้งชื่อช่องทางแจ้งเตือน',
                      'Name your reminder channel'),
              subtitle: _text('ชื่อนี้แสดงเฉพาะใน PostDee ไม่ต้องเข้าสู่ระบบ',
                  'Only PostDee shows this name. No sign-in needed.'),
              leading: ExcludeSemantics(
                  child: SocialPlatformLogo(platform: _platform)),
              titleMaxLines: null,
              closeKey: const ValueKey('reminder-channel-name-close'),
              onClose: () => Navigator.of(context).pop(false),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: TextField(
                key: const ValueKey('reminder-channel-name-field'),
                controller: _name,
                autofocus: true,
                enabled: !_saving,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: _text('ชื่อช่องทาง', 'Channel name'),
                  hintText: reminderKindLabel(
                      postDeeLanguageCode(context), widget.kind,
                      platform: widget.kind.platform),
                  errorText: error,
                  errorMaxLines: 4,
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spaceLg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: PostDeePressFeedback(
                child: FilledButton(
                  key: const ValueKey('reminder-channel-name-save'),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : PostDeeBalancedWrap(
                          child: Text(_text('บันทึก', 'Save'))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
