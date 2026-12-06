import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'auth_controller.dart';
import 'auth_message_localization.dart';

/// Email sign-in and account creation, opened from the login screen's email
/// button. Moved out of `postdee_shell.dart` on 2026-11-30 when the password
/// got its show/hide eye (tester feedback), so the shell stops growing.
class EmailSignInDialog extends StatefulWidget {
  const EmailSignInDialog({super.key, required this.controller});

  final PostDeeAuthController controller;

  @override
  State<EmailSignInDialog> createState() => _EmailSignInDialogState();
}

class _EmailSignInDialogState extends State<EmailSignInDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  var _createAccount = false;
  var _isSubmitting = false;
  // The password starts hidden; the eye shows it so a seller can check it.
  var _passwordVisible = false;
  String? _validationMessage;
  String? _recoveryMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (!email.contains('@')) {
      setState(() => _validationMessage = 'กรอกอีเมลให้ถูกต้อง');
      return;
    }

    if (password.length < 6) {
      setState(() => _validationMessage = 'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _validationMessage = null;
    });

    await widget.controller.signInWithEmail(
      email: email,
      password: password,
      createAccount: _createAccount,
    );

    if (!mounted) {
      return;
    }

    if (widget.controller.session.isSignedIn) {
      // A new account owner makes the shell close every route above the
      // first one, and that already closes this dialog. Popping again here
      // would remove the root route and leave an empty black screen.
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() {
      _isSubmitting = false;
      _validationMessage = widget.controller.errorMessage;
    });
  }

  Future<void> _resetPassword() async {
    setState(() {
      _isSubmitting = true;
      _validationMessage = null;
      _recoveryMessage = null;
    });
    final success =
        await widget.controller.resetEmailPassword(_emailController.text);
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (success) {
        _recoveryMessage =
            'หากอีเมลนี้มีบัญชี คุณจะได้รับลิงก์ตั้งรหัสผ่าน กรุณาตรวจสอบกล่องอีเมลและจดหมายขยะ';
      } else {
        _validationMessage = widget.controller.errorMessage;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) => postDeeText(context, thai, english);
    final title = _createAccount
        ? text('สร้างบัญชีด้วยอีเมล', 'Create an account with email')
        : text('เข้าสู่ระบบด้วยอีเมล', 'Sign in with email');
    final submitLabel = _createAccount
        ? text('สร้างบัญชี', 'Create account')
        : text('เข้าสู่ระบบ', 'Sign in');

    return AlertDialog(
      key: const ValueKey('email-sign-in-form'),
      scrollable: true,
      // The same surface as the app's other dialogs.
      backgroundColor: AppTheme.glass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      title: PostDeeBalancedWrap(child: Text(
        title,
        style: TextStyle(
          fontSize: AppTheme.fontHeading,
          fontWeight: FontWeight.w700,
          color: AppTheme.textPrimary,
        ),
      )),
      // As wide as the website's sign-in form; the dialog's own limits
      // shrink it on a phone.
      content: SizedBox(
        width: PostDeeWebMetrics.signInFormMaxWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _emailController,
              enabled: !_isSubmitting,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                label: Text(text('อีเมล', 'Email')),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              enabled: !_isSubmitting,
              obscureText: !_passwordVisible,
              // A shown password must not be learned by the keyboard.
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                label: Text(text('รหัสผ่าน', 'Password')),
                helperText: _createAccount
                    ? text('อย่างน้อย 6 ตัวอักษร', 'At least 6 characters')
                    : null,
                helperMaxLines: 2,
                helperStyle: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  color: AppTheme.textSecondary,
                ),
                suffixIcon: IconButton(
                  key: const ValueKey('email-password-visibility'),
                  tooltip: _passwordVisible
                      ? text('ซ่อนรหัสผ่าน', 'Hide password')
                      : text('แสดงรหัสผ่าน', 'Show password'),
                  icon: Icon(_passwordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: _isSubmitting
                      ? null
                      : () =>
                          setState(() => _passwordVisible = !_passwordVisible),
                ),
              ),
            ),
            if (_validationMessage != null) ...[
              const SizedBox(height: 12),
              PostDeeBalancedWrap(child: Text(
                localizeAuthMessage(context, _validationMessage!),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: AppTheme.fontLabel,
                ),
              )),
            ],
            if (_recoveryMessage != null) ...[
              const SizedBox(height: 12),
              PostDeeBalancedWrap(child: Text(localizeAuthMessage(context, _recoveryMessage!),
                  style: const TextStyle(fontSize: AppTheme.fontLabel))),
            ],
            if (!_createAccount && widget.controller.supportsEmailRecovery)
              TextButton(
                key: const ValueKey('email-forgot-password'),
                onPressed: _isSubmitting ? null : _resetPassword,
                child: PostDeeBalancedWrap(child: Text(text('ลืมรหัสผ่าน?', 'Forgot password?'))),
              ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _isSubmitting
                  ? null
                  : () => setState(() => _createAccount = !_createAccount),
              child: PostDeeBalancedWrap(child: Text(
                _createAccount
                    ? text('มีบัญชีอยู่แล้ว? เข้าสู่ระบบ',
                        'Already have an account? Sign in')
                    : text('ยังไม่มีบัญชี? สร้างบัญชีใหม่',
                        'New to PostDee? Create an account'),
              )),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: PostDeeBalancedWrap(child: Text(text('ยกเลิก', 'Cancel'))),
        ),
        PostDeePressFeedback(child: FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: PostDeeBalancedWrap(child: Text(_isSubmitting
              ? text('กำลังดำเนินการ...', 'Please wait...')
              : submitLabel)),
        )),
      ],
    );
  }
}
