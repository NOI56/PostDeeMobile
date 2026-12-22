import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../auth/account_deletion_reauthenticator.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_toast.dart';

/// Runs after the member confirmed "ลบบัญชีถาวร" and before `DELETE /account`
/// is sent. The server deletes an account only within five minutes of a
/// sign-in, so a member who signed in earlier confirms it is them here: the
/// Google account again, or the password (launch audit B5, 2026-12-08).
/// Apple accounts on Apple devices keep their own step (the account access
/// revoker signs in with Apple and revokes the token).
///
/// True means the deletion may go ahead. Nothing is deleted when the member
/// cancels or the check fails; a failure stays on screen until dismissed.
Future<bool> confirmIdentityBeforeAccountDeletion(
  BuildContext context,
  AccountDeletionReauthenticator reauthenticator,
) async {
  final AccountDeletionReauthPlan plan;
  try {
    plan = await reauthenticator.plan();
  } catch (error) {
    if (context.mounted) {
      await _showAccountNotDeleted(
        context,
        error is AccountReauthenticationException
            ? error.failure
            : AccountReauthenticationFailure.unavailable,
      );
    }
    return false;
  }
  if (plan.method == AccountDeletionReauthMethod.none) return true;
  if (!context.mounted) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    routeSettings: const RouteSettings(name: '/account-deletion-reauth'),
    builder: (_) => AccountDeletionReauthDialog(
      plan: plan,
      reauthenticator: reauthenticator,
    ),
  );
  if (confirmed == true) return true;
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
      Text(_accountNotDeleted(context)),
      icon: Icons.person_rounded,
      tone: PostDeeToastTone.info,
    ));
  }
  return false;
}

String _accountNotDeleted(BuildContext context) => postDeeText(
    context, 'ยังไม่ได้ลบบัญชี', 'Your account was not deleted');

Future<void> _showAccountNotDeleted(
  BuildContext context,
  AccountReauthenticationFailure failure,
) =>
    showPostDeeStatusSheet(
      context,
      data: PostDeeStatusSheetData(
        icon: Icons.error_outline_rounded,
        iconColor: AppTheme.danger,
        iconTint: AppTheme.statusProblemBackground,
        title: _accountNotDeleted(context),
        body: accountReauthenticationFailureText(context, failure),
        primaryLabel: postDeeText(context, 'ตกลง', 'OK'),
        secondaryLabel: null,
      ),
    );

/// The member-facing reason a re-sign-in did not go through.
String accountReauthenticationFailureText(
  BuildContext context,
  AccountReauthenticationFailure failure,
) =>
    switch (failure) {
      AccountReauthenticationFailure.canceled => postDeeText(
          context,
          'ยังไม่ได้ยืนยัน บัญชียังไม่ถูกลบ',
          'Not confirmed yet. Your account has not been deleted.'),
      AccountReauthenticationFailure.wrongAccount => postDeeText(
          context,
          'บัญชี Google ที่เลือกไม่ตรงกับบัญชีนี้ ลองเลือกใหม่อีกครั้ง',
          'That Google account does not match this account. Please choose again.'),
      AccountReauthenticationFailure.wrongPassword => postDeeText(context,
          'รหัสผ่านไม่ถูกต้อง ลองใหม่อีกครั้ง', 'Wrong password. Please try again.'),
      AccountReauthenticationFailure.tooManyAttempts => postDeeText(
          context,
          'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่',
          'Too many attempts. Wait a moment and try again.'),
      AccountReauthenticationFailure.network => postDeeText(
          context,
          'ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
          'Could not complete the request. Check your internet connection and try again.'),
      AccountReauthenticationFailure.unavailable => postDeeText(
          context,
          'ยืนยันตัวตนไม่สำเร็จ บัญชียังไม่ถูกลบ กรุณาลองใหม่',
          'Could not confirm your identity. Your account has not been deleted. Please try again.'),
    };

/// Asks for the Google account or the password again. Pops true once the
/// member signed in again; false or null when they cancel. A failure stays
/// inside the dialog so they can try again or cancel.
class AccountDeletionReauthDialog extends StatefulWidget {
  const AccountDeletionReauthDialog({
    super.key,
    required this.plan,
    required this.reauthenticator,
  });

  final AccountDeletionReauthPlan plan;
  final AccountDeletionReauthenticator reauthenticator;

  @override
  State<AccountDeletionReauthDialog> createState() =>
      _AccountDeletionReauthDialogState();
}

class _AccountDeletionReauthDialogState
    extends State<AccountDeletionReauthDialog> {
  final _passwordController = TextEditingController();
  var _isSubmitting = false;
  var _passwordVisible = false;
  var _passwordMissing = false;
  AccountReauthenticationFailure? _failure;

  bool get _usesGoogle =>
      widget.plan.method == AccountDeletionReauthMethod.google;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_isSubmitting) return;
    final password = _passwordController.text;
    if (!_usesGoogle && password.isEmpty) {
      setState(() {
        _passwordMissing = true;
        _failure = null;
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _passwordMissing = false;
      _failure = null;
    });
    // Starts inside this tap: a browser blocks a Google pop-up opened later.
    final reauthentication = _usesGoogle
        ? widget.reauthenticator.reauthenticateWithGoogle()
        : widget.reauthenticator.reauthenticateWithPassword(password);
    unawaited(_finish(reauthentication));
  }

  Future<void> _finish(Future<void> reauthentication) async {
    AccountReauthenticationFailure? failure;
    try {
      await reauthentication;
    } on AccountReauthenticationException catch (error) {
      failure = error.failure;
    } catch (_) {
      failure = AccountReauthenticationFailure.unavailable;
    }
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final email = widget.plan.email;
    final failure = _failure;
    final message = _passwordMissing
        ? text('กรอกรหัสผ่านก่อน', 'Enter your password first.')
        : failure == null
            ? null
            : accountReauthenticationFailureText(context, failure);
    // Closing the Google sheet is the member's own choice, not an error.
    final calm = !_passwordMissing &&
        failure == AccountReauthenticationFailure.canceled;

    return PopScope(
      canPop: !_isSubmitting,
      child: AlertDialog(
        key: const ValueKey('account-deletion-reauth-dialog'),
        scrollable: true,
        backgroundColor: AppTheme.glass,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        title: PostDeeBalancedWrap(
          child: Text(
            text('ยืนยันตัวตน', 'Confirm your identity'),
            style: TextStyle(
              fontSize: AppTheme.fontHeading,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        content: SizedBox(
          width: PostDeeWebMetrics.signInFormMaxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeBalancedWrap(
                child: Text(
                  _usesGoogle
                      ? text(
                          'เพื่อความปลอดภัย เลือกบัญชี Google ที่ใช้เข้าสู่ระบบอีกครั้ง จากนั้นระบบจะลบบัญชีทันที',
                          'For your safety, choose the Google account you sign in with again. Your account is deleted right after.')
                      : text(
                          'เพื่อความปลอดภัย กรอกรหัสผ่านของบัญชีนี้อีกครั้ง จากนั้นระบบจะลบบัญชีทันที',
                          'For your safety, enter the password for this account again. Your account is deleted right after.'),
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    height: 1.55,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              if (email != null) ...[
                const SizedBox(height: 10),
                // The member's own email, not app copy.
                Text(
                  email,
                  key: const ValueKey('account-deletion-reauth-email'),
                  style: AppTheme.bodyStrong,
                ),
              ],
              if (!_usesGoogle) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('account-deletion-reauth-password'),
                  controller: _passwordController,
                  enabled: !_isSubmitting,
                  autofocus: true,
                  obscureText: !_passwordVisible,
                  // A shown password must not be learned by the keyboard.
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    label: Text(text('รหัสผ่าน', 'Password')),
                    suffixIcon: IconButton(
                      tooltip: _passwordVisible
                          ? text('ซ่อนรหัสผ่าน', 'Hide password')
                          : text('แสดงรหัสผ่าน', 'Show password'),
                      icon: Icon(_passwordVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: _isSubmitting
                          ? null
                          : () => setState(
                              () => _passwordVisible = !_passwordVisible),
                    ),
                  ),
                ),
              ],
              if (message != null) ...[
                const SizedBox(height: 12),
                PostDeeBalancedWrap(
                  child: Text(
                    message,
                    key: const ValueKey('account-deletion-reauth-message'),
                    style: TextStyle(
                      color: calm ? AppTheme.textSecondary : AppTheme.danger,
                      fontSize: AppTheme.fontLabel,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('account-deletion-reauth-cancel'),
            onPressed:
                _isSubmitting ? null : () => Navigator.of(context).pop(false),
            child: PostDeeBalancedWrap(child: Text(text('ยกเลิก', 'Cancel'))),
          ),
          PostDeePressFeedback(
            child: FilledButton(
              key: const ValueKey('account-deletion-reauth-confirm'),
              onPressed: _isSubmitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.dangerFill,
                foregroundColor: Colors.white,
              ),
              child: PostDeeBalancedWrap(
                child: Text(_isSubmitting
                    ? text('กำลังดำเนินการ...', 'Please wait...')
                    : _usesGoogle
                        ? text('ยืนยันกับ Google', 'Confirm with Google')
                        : text('ยืนยันและลบบัญชี', 'Confirm and delete')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
