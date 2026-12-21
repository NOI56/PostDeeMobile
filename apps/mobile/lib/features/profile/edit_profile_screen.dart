import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../link_in_bio/link_in_bio_localizations.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_toast.dart';
import 'profile_avatar.dart';
import 'profile_draft_store.dart';
import 'profile_photo_picker.dart';
import 'profile_photo_store.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.initialDraft,
    required this.email,
    required this.emailVerified,
    this.showStoreName = false,
    this.photoStore,
    this.pickPhoto,
  });

  final ProfileDraft initialDraft;

  /// The profile picture kept on this device; null uses
  /// [ProfilePhotoStore.instance].
  final ProfilePhotoStore? photoStore;

  /// Picks and crops a new picture; null uses [pickProfilePhoto].
  final ProfilePhotoPicker? pickPhoto;
  final String email;
  final bool emailVerified;

  /// The store name is shown only by the website's Account page, so only
  /// the website edits it. Phones keep the saved value without a field.
  final bool showStoreName;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _displayNameController =
      TextEditingController(text: widget.initialDraft.displayName);
  late final TextEditingController _storeNameController =
      TextEditingController(text: widget.initialDraft.storeName);
  bool _isDisplayNameMissing = false;

  bool _isChangingPhoto = false;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  ProfilePhotoStore get _photos =>
      widget.photoStore ?? ProfilePhotoStore.instance;

  /// "เปลี่ยนรูปโปรไฟล์" (owner request 2026-12-12): with a picture set, a
  /// sheet offers a new one or removing it; without one, the picker opens.
  /// The picture is kept on this device at once, apart from "บันทึก".
  Future<void> _changePhoto() async {
    if (_isChangingPhoto) return;
    var remove = false;
    if (_photos.photo != null) {
      final choice = await showPostDeeSheet<String>(
        context: context,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PostDeePressFeedback(child: ListTile(
                key: const ValueKey('edit-profile-photo-choose'),
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(_text('เลือกรูปจากเครื่อง', 'Choose from your photos')),
                onTap: () => Navigator.of(sheetContext).pop('choose'),
              )),
              PostDeePressFeedback(child: ListTile(
                key: const ValueKey('edit-profile-photo-remove'),
                leading: Icon(Icons.delete_outline, color: AppTheme.danger),
                title: Text(
                  _text('ลบรูปโปรไฟล์', 'Remove profile picture'),
                  style: TextStyle(color: AppTheme.danger),
                ),
                onTap: () => Navigator.of(sheetContext).pop('remove'),
              )),
            ],
          ),
        ),
      );
      if (!mounted || choice == null) return;
      remove = choice == 'remove';
    }
    setState(() => _isChangingPhoto = true);
    try {
      if (remove) {
        await _photos.remove();
        return;
      }
      final bytes = await (widget.pickPhoto ?? pickProfilePhoto)(context);
      if (!mounted || bytes == null) return;
      await _photos.save(bytes);
    } on FormatException catch (error) {
      if (!mounted) return;
      _showPhotoError(localizeLinkInBioMessage(context, error.message));
    } catch (_) {
      if (!mounted) return;
      _showPhotoError(_text('ใส่รูปโปรไฟล์ไม่สำเร็จ กรุณาลองใหม่',
          'Could not set the profile picture. Try again.'));
    } finally {
      if (mounted) setState(() => _isChangingPhoto = false);
    }
  }

  void _showPhotoError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      Text(message),
      icon: Icons.image_rounded,
      tone: PostDeeToastTone.error,
    ));
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _storeNameController.dispose();
    super.dispose();
  }

  void _save() {
    final displayName = _displayNameController.text.trim();
    final storeName = _storeNameController.text.trim();

    if (displayName.isEmpty) {
      setState(() => _isDisplayNameMissing = true);
      return;
    }

    Navigator.of(context).pop(
      ProfileDraft(
        displayName: displayName,
        storeName: storeName,
        accountEmail: widget.initialDraft.accountEmail,
        accountUserId: widget.initialDraft.accountUserId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = _displayNameController.text.trim().isEmpty
        ? 'P'
        : _displayNameController.text.trim().characters.first.toUpperCase();
    final emailLabel = switch (widget.email) {
      '' ||
      'ยังไม่ได้เชื่อมอีเมล' ||
      'Email not connected' =>
        _text('ยังไม่ได้เชื่อมอีเมล', 'Email not connected'),
      _ => widget.email,
    };
    final titleScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stackEmailStatus = MediaQuery.textScalerOf(context).scale(14) > 18 ||
        MediaQuery.sizeOf(context).width < 360;
    final emailStatus = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: widget.emailVerified ? AppTheme.mint : AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: PostDeeBalancedWrap(child: Text(
              widget.emailVerified
                  ? _text('ยืนยันแล้ว', 'Verified')
                  : _text('อีเมลยังไม่ยืนยัน', 'Email not verified'),
              style: TextStyle(
                fontSize: AppTheme.fontMicro,
                fontWeight: FontWeight.w700,
                color: widget.emailVerified
                    ? AppTheme.accentCyanInk
                    : AppTheme.textMuted,
              ),
            )),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: kToolbarHeight * (titleScale < 1 ? 1 : titleScale),
        title: Text(
          _text('แก้ไขโปรไฟล์', 'Edit profile'),
          maxLines: 2,
          style: const TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            children: [
              // The member's own picture (kept on this device, owner request
              // 2026-12-12), or the same flat mint initial circle as the
              // Account screen avatar. Tapping it changes the picture.
              Center(
                child: Semantics(
                  button: true,
                  label: _text('เปลี่ยนรูปโปรไฟล์', 'Change profile picture'),
                  child: PostDeePressFeedback(
                    child: GestureDetector(
                      key: const ValueKey('edit-profile-avatar'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _isChangingPhoto ? null : _changePhoto,
                      child: ExcludeSemantics(
                        child: SizedBox(
                          width: 92,
                          height: 92,
                          child: Stack(
                            children: [
                              ProfileAvatar(
                                size: 88,
                                store: _photos,
                                fallback: Container(
                                  key: const ValueKey(
                                      'edit-profile-avatar-initial'),
                                  width: 88,
                                  height: 88,
                                  decoration: BoxDecoration(
                                    color: AppTheme.mint,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: PostDeeBalancedWrap(child: Text(
                                      initial,
                                      style: TextStyle(
                                        fontSize: 38,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.accentCyanInk,
                                      ),
                                    )),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  key: const ValueKey(
                                      'edit-profile-avatar-camera'),
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: AppTheme.glass, width: 2),
                                  ),
                                  child: _isChangingPhoto
                                      ? Padding(
                                          padding: const EdgeInsets.all(7),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Icon(Icons.photo_camera_outlined,
                                          size: 16, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: TextButton(
                  key: const ValueKey('edit-profile-photo-button'),
                  onPressed: _isChangingPhoto ? null : _changePhoto,
                  child: PostDeeBalancedWrap(child: Text(
                      _text('เปลี่ยนรูปโปรไฟล์', 'Change profile picture'))),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: AppTheme.glass,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(_text('ชื่อที่แสดง', 'Display name')),
                    const SizedBox(height: 6),
                    _ProfileTextField(
                      key: const ValueKey('edit-profile-display-name'),
                      controller: _displayNameController,
                      hintText: _text('เช่น มีนา', 'e.g. Mina'),
                      onChanged: (_) =>
                          setState(() => _isDisplayNameMissing = false),
                    ),
                    if (widget.showStoreName) ...[
                      const SizedBox(height: 14),
                      _FieldLabel(_text('ชื่อร้าน', 'Store name')),
                      const SizedBox(height: 6),
                      _ProfileTextField(
                        key: const ValueKey('edit-profile-store-name'),
                        controller: _storeNameController,
                        hintText:
                            _text('เช่น ร้านมีนาขายดี', 'e.g. Mina Shop'),
                      ),
                    ],
                    const SizedBox(height: 14),
                    _FieldLabel(_text('อีเมล', 'Email')),
                    const SizedBox(height: 6),
                    Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.glassDeep,
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Row(
                        // Text only (owner decision 2026-12-01): the field
                        // label already says this is the email.
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PostDeeBalancedWrap(child: Text(
                                  emailLabel,
                                  style: TextStyle(
                                    fontSize: AppTheme.fontBody,
                                    color: AppTheme.textSecondary,
                                  ),
                                )),
                                if (stackEmailStatus) ...[
                                  const SizedBox(height: 6),
                                  emailStatus,
                                ],
                              ],
                            ),
                          ),
                          if (!stackEmailStatus) ...[
                            const SizedBox(width: 8),
                            emailStatus,
                          ],
                        ],
                      ),
                    ),
                    if (_isDisplayNameMissing) ...[
                      const SizedBox(height: 10),
                      PostDeeBalancedWrap(child: Text(
                        _text('กรอกชื่อที่ต้องการให้แสดง',
                            'Enter a display name'),
                        style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      _text('บันทึกเฉพาะในอุปกรณ์นี้',
                          'Saved on this device only'),
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    )),
                    const SizedBox(height: 3),
                    PostDeeBalancedWrap(child: Text(
                      _text(
                          'เครื่องอื่นจะยังเห็นชื่อเดิม',
                          'Other devices still show the old name.'),
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        height: 1.5,
                        color: AppTheme.textMuted,
                      ),
                    )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border(top: BorderSide(color: AppTheme.borderSoft)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: SizedBox(
              height: 52,
              child: PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('edit-profile-save'),
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.actionBackground,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  textStyle: AppTheme.uiFont(
                    fontSize: AppTheme.fontBody,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: PostDeeBalancedWrap(child: Text(_text('บันทึก', 'Save'))),
              )),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return PostDeeBalancedWrap(child: Text(
      label,
      style: TextStyle(
        fontSize: AppTheme.fontCaption,
        fontWeight: FontWeight.w600,
        color: AppTheme.textSecondary,
      ),
    ));
  }
}

class _ProfileTextField extends StatelessWidget {
  const _ProfileTextField({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontSize: AppTheme.fontBody, color: AppTheme.textPrimary),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: AppTheme.textMuted),
          filled: true,
          fillColor: AppTheme.pitchBlack,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            borderSide: BorderSide(color: AppTheme.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            borderSide: BorderSide(color: AppTheme.accentCyanInk, width: 1.5),
          ),
        ),
      ),
    );
  }
}
