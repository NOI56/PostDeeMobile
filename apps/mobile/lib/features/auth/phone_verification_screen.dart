import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/localization/postdee_text.dart';

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart'
    show FreeWelcome, FreeWelcomeStatus, SubscriptionStatusResult;
import '../../core/theme/app_theme.dart';
import '../billing/free_welcome_copy.dart';
import '../billing/paywall_screen.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_success_mark.dart';
import 'auth_controller.dart';
import 'phone_code_boxes.dart';
import 'phone_sale_only_notice.dart';
import 'phone_verification_countries.dart';
import 'phone_verification_service.dart';

/// Development gateway so the phone verification flow is usable on the emulator
/// without a real Firebase Phone Auth project. The demo OTP is 123456. Replace
/// with [FirebasePhoneVerificationGateway] once real credentials are wired.
class DevMockPhoneVerification {
  const DevMockPhoneVerification._();

  static const demoCode = '123456';

  static Future<PhoneVerificationStartResult> sendCode(
    String phoneNumber,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return const PhoneVerificationStartResult.codeSent(
      verificationId: 'dev-mock-verification-id',
    );
  }

  static Future<AuthSession> confirmCode({
    required String verificationId,
    required String smsCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    if (smsCode.trim() != demoCode) {
      throw const AuthUnavailableException(
        'รหัส OTP ไม่ถูกต้อง (โหมดทดสอบใช้ 123456)',
      );
    }

    return AuthSession.authenticated(
      userId: localMockAuthUserId,
      idToken: 'local-mock-id-token',
      email: 'demo@postdee.local',
      displayName: 'PostDee Demo',
    );
  }
}

enum _PhoneStep { enterPhone, enterCode, done }

class PhoneVerificationScreen extends StatefulWidget {
  const PhoneVerificationScreen({
    super.key,
    this.sendCode,
    this.confirmCode,
    this.enableFirebaseAuth = AppConfig.enableFirebaseAuth,
    this.allowLocalMockVerification = AppConfig.allowLocalMockAuth,
    this.firebasePhoneVerificationGateway,
    this.sessionStore,
    this.runNativeAuthOperation,
    this.onVerified,
    this.loadSubscription,
    this.openPlans,
  });

  final PhoneVerificationCodeSender? sendCode;
  final PhoneVerificationCodeConfirmer? confirmCode;
  final bool enableFirebaseAuth;
  final bool allowLocalMockVerification;
  final FirebasePhoneVerificationGateway? firebasePhoneVerificationGateway;
  final PostDeeAuthSessionStore? sessionStore;
  final BoundPhoneAuthOperation? runNativeAuthOperation;
  final ValueChanged<AuthSession>? onVerified;

  /// Reads the plan once the number is verified. That read starts the free
  /// plan's welcome credits on the server, and the done step then says
  /// until when they last, or why there are none. Without it the done step
  /// only confirms the number.
  final Future<SubscriptionStatusResult> Function()? loadSubscription;

  /// Opens the plans page from the sale-only notice. Without it the screen
  /// opens the plans page itself.
  final Future<void> Function(BuildContext context)? openPlans;

  @override
  State<PhoneVerificationScreen> createState() =>
      _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<PhoneVerificationScreen> {
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();

  _PhoneStep _step = _PhoneStep.enterPhone;
  String _verificationId = '';
  String? _sentPhone;
  Timer? _resendTimer;
  int _resendSecondsRemaining = 0;
  bool _isLoading = false;
  String? _errorMessage;

  /// Refused confirm attempts; each new one shakes the code boxes once.
  int _codeRefusals = 0;
  FirebasePhoneVerificationGateway? _firebasePhoneVerificationGateway;
  AuthSession? _verifiedSession;

  /// The welcome credits read after verifying; null until then, on a
  /// failed read, for paid plans and from older servers.
  FreeWelcome? _welcome;
  late final PostDeeAuthSessionStore _sessionStore;
  late final AuthSessionBinding _screenSession;
  var _operationGeneration = 0;

  /// Null until the seller picks a country or sends a number; until then the
  /// picker follows the device region and interface language.
  PhoneVerificationCountry? _chosenCountry;
  bool _countrySheetOpen = false;

  /// The last number sent was from a sale-only country.
  bool _saleOnlyTyped = false;

  /// Plans are sold in the seller's country but no verification SMS is sent
  /// there: the number typed says so, the seller picked a sale-only country,
  /// or the device region says so while no country has been picked.
  bool get _showsSaleOnlyNotice =>
      _saleOnlyTyped ||
      _chosenCountry?.saleOnly == true ||
      (_chosenCountry == null &&
          phoneSaleOnlyDeviceRegion(
                  WidgetsBinding.instance.platformDispatcher.locales) !=
              null);

  String get _resendWaitInEnglish =>
      'wait $_resendSecondsRemaining ${_resendSecondsRemaining == 1 ? 'second' : 'seconds'}';

  PhoneVerificationCountry get _country =>
      _chosenCountry ??
      defaultPhoneVerificationCountry(
        deviceLocales: WidgetsBinding.instance.platformDispatcher.locales,
        languageCode: postDeeLanguageCode(context),
      );

  @override
  void initState() {
    super.initState();
    _sessionStore = widget.sessionStore ?? PostDeeAuthSessionStore.instance;
    _screenSession = _sessionStore.captureSession();
    _sessionStore.addListener(_handleSessionChanged);
  }

  @override
  void dispose() {
    _sessionStore.removeListener(_handleSessionChanged);
    _cancelVerification();
    _resendTimer?.cancel();
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  FirebasePhoneVerificationGateway get _activeFirebaseGateway =>
      widget.firebasePhoneVerificationGateway ??
      (_firebasePhoneVerificationGateway ??= FirebasePhoneVerificationGateway(
        sessionStore: _sessionStore,
        runNativeAuthOperation: widget.runNativeAuthOperation,
      ));

  void _cancelVerification({bool cancelGateway = true}) {
    _operationGeneration += 1;
    if (!cancelGateway) return;
    (widget.firebasePhoneVerificationGateway ??
            _firebasePhoneVerificationGateway)
        ?.cancelVerification();
  }

  void _handleSessionChanged() {
    if (_screenSession.isCurrent) return;
    _cancelVerification();
    _resendTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _verificationId = '';
      _sentPhone = null;
      _resendSecondsRemaining = 0;
      _phoneController.clear();
      _codeController.clear();
      _step = _PhoneStep.enterPhone;
      _isLoading = false;
      _errorMessage = 'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้ายืนยันเบอร์อีกครั้ง';
    });
  }

  bool _isCurrentOperation(int generation) =>
      mounted && _screenSession.isCurrent && _operationGeneration == generation;

  PhoneVerificationCodeSender get _sender {
    final sender = widget.sendCode;
    if (sender != null) {
      return sender;
    }

    if (!widget.enableFirebaseAuth) {
      return widget.allowLocalMockVerification
          ? DevMockPhoneVerification.sendCode
          : _sendUnavailableCode;
    }

    return _activeFirebaseGateway.sendCode;
  }

  PhoneVerificationCodeConfirmer get _confirmer {
    final confirmer = widget.confirmCode;
    if (confirmer != null) {
      return confirmer;
    }

    if (!widget.enableFirebaseAuth) {
      return widget.allowLocalMockVerification
          ? DevMockPhoneVerification.confirmCode
          : _confirmUnavailableCode;
    }

    return _activeFirebaseGateway.confirmCode;
  }

  Future<PhoneVerificationStartResult> _sendUnavailableCode(
    String phoneNumber,
  ) async {
    throw const AuthUnavailableException(
      'Firebase Auth is disabled. Enable Firebase Auth for phone verification.',
    );
  }

  Future<AuthSession> _confirmUnavailableCode({
    required String verificationId,
    required String smsCode,
  }) async {
    throw const AuthUnavailableException(
      'Firebase Auth is disabled. Enable Firebase Auth for phone verification.',
    );
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    _resendSecondsRemaining = 30;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_screenSession.isCurrent) {
        timer.cancel();
        return;
      }
      setState(() => _resendSecondsRemaining -= 1);
      if (_resendSecondsRemaining <= 0) timer.cancel();
    });
  }

  void _changePhone() {
    if (_isLoading) return;
    _cancelVerification();
    setState(() {
      _verificationId = '';
      _sentPhone = null;
      _codeController.clear();
      _errorMessage = null;
      _step = _PhoneStep.enterPhone;
    });
  }

  Future<void> _chooseCountry() async {
    if (_isLoading || _countrySheetOpen) return;
    final current = _country;
    _countrySheetOpen = true;
    final picked = await showPostDeeSheet<PhoneVerificationCountry>(
      context: context,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => _PhoneCountrySheet(selected: current),
    );
    _countrySheetOpen = false;
    if (!mounted || picked == null || _step != _PhoneStep.enterPhone) return;
    setState(() {
      _chosenCountry = picked;
      _errorMessage = null;
      _saleOnlyTyped = false;
      // A full number from another country would overrule the new choice.
      final typed = _phoneController.text.replaceAll(RegExp(r'[\s\-().]'), '');
      if (typed.startsWith('+') && !typed.startsWith('+${picked.dialCode}')) {
        _phoneController.clear();
      }
    });
  }

  /// Keeps the number within [country]'s length. Truncating a paste could
  /// send the SMS to another number, so a paste that is too long stays out
  /// and the seller is told why. Deleting always goes through.
  TextEditingValue _fitPhoneNumber(TextEditingValue before,
      TextEditingValue after, PhoneVerificationCountry country) {
    if (phoneNumberFits(after.text, country) ||
        after.text.length < before.text.length) {
      if (_errorMessage == phoneVerificationTooLongMessage) {
        setState(() => _errorMessage = null);
      }
      return after;
    }
    setState(() => _errorMessage = phoneVerificationTooLongMessage);
    return before;
  }

  Future<void> _sendCode({bool isResend = false}) async {
    if (_isLoading || _resendSecondsRemaining > 0) return;
    if (!_screenSession.isCurrent) {
      _handleSessionChanged();
      return;
    }
    final typed = isResend
        ? null
        : readPhoneVerificationInput(_phoneController.text, _country);
    final phone = isResend ? _sentPhone : typed!.e164;

    if (phone == null) {
      setState(() {
        _saleOnlyTyped = typed?.saleOnlyIsoCode != null;
        _errorMessage = _saleOnlyTyped
            ? null
            : typed?.unsupportedCountry == true
                ? phoneVerificationUnsupportedCountryMessage
                : phoneVerificationNumberMessage;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    // Let the gateway retain its same-session resend token until sendCode claims
    // a new request; a changed number or disposed screen cancels it completely.
    _cancelVerification(cancelGateway: !isResend);
    final generation = _operationGeneration;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _saleOnlyTyped = false;
      _verificationId = '';
      _codeController.clear();
      _sentPhone = phone;
      _phoneController.text = phone;
      // A typed + code wins, so the picker shows the country being texted.
      _chosenCountry = typed?.country ?? _chosenCountry;
    });

    try {
      final result = await _sender(phone);

      if (!_isCurrentOperation(generation)) {
        return;
      }
      if (!_screenSession.isCurrent) {
        _showError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้ายืนยันเบอร์อีกครั้ง');
        return;
      }

      if (result.isAutoVerified) {
        _finish(result.autoVerifiedSession!);
        return;
      }

      setState(() {
        _verificationId = result.verificationId;
        _step = _PhoneStep.enterCode;
        _startResendCooldown();
      });
    } on TimeoutException {
      if (_isCurrentOperation(generation)) _showError(apiTimeoutMessage);
    } on AuthSessionChangedException {
      if (_isCurrentOperation(generation)) {
        _showError('คำขอยืนยันหมดอายุ กรุณาส่งรหัสอีกครั้ง');
      }
    } on AuthUnavailableException catch (error) {
      if (_isCurrentOperation(generation)) _showError(error.message);
    } catch (_) {
      if (_isCurrentOperation(generation)) _showError('ส่งรหัส OTP ไม่สำเร็จ');
    } finally {
      if (_isCurrentOperation(generation)) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _confirmCode() async {
    if (_isLoading || _verificationId.isEmpty) return;
    if (!_screenSession.isCurrent) {
      _handleSessionChanged();
      return;
    }
    FocusScope.of(context).unfocus();
    final generation = _operationGeneration;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final session = await _confirmer(
        verificationId: _verificationId,
        smsCode: _codeController.text.trim(),
      );

      if (!_isCurrentOperation(generation)) {
        return;
      }

      _finish(session);
    } on AuthSessionChangedException {
      if (_isCurrentOperation(generation)) {
        _refuseCode('คำขอยืนยันหมดอายุ กรุณาส่งรหัสอีกครั้ง');
      }
    } on AuthUnavailableException catch (error) {
      if (_isCurrentOperation(generation)) _refuseCode(error.message);
    } catch (_) {
      if (_isCurrentOperation(generation)) _refuseCode('ยืนยันรหัสไม่สำเร็จ');
    } finally {
      if (_isCurrentOperation(generation)) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// A confirm attempt was refused: show [message] and shake the code once.
  void _refuseCode(String message) {
    if (mounted) {
      setState(() {
        _errorMessage = message;
        _codeRefusals += 1;
      });
    }
  }

  void _finish(AuthSession session) {
    _screenSession.ensureCurrent();
    final uid = _sessionStore.session.userId;
    if (uid != null && session.userId != null && uid != session.userId) {
      throw const AuthSessionChangedException();
    }
    _verifiedSession = session;
    _cancelVerification();
    _resendTimer?.cancel();
    if (mounted && _screenSession.isCurrent) {
      setState(() {
        _isLoading = false;
        _step = _PhoneStep.done;
      });
      widget.onVerified?.call(session);
      unawaited(_loadWelcome());
    }
  }

  Future<void> _loadWelcome() async {
    final load = widget.loadSubscription;
    if (load == null) return;
    try {
      final subscription = await load();
      if (!mounted || !_screenSession.isCurrent) return;
      setState(() => _welcome = subscription.basicFreeWelcome);
    } catch (_) {
      // The number is verified either way; Home and Account show the
      // credits once they load the plan.
    }
  }

  /// The done step's second line: until when the welcome credits last, or
  /// why this number gets none. Null while unknown.
  String? _welcomeResultText(BuildContext context) {
    final welcome = _welcome;
    if (welcome == null) return null;
    final languageCode = postDeeLanguageCode(context);
    final expiresAt = welcome.expiresAt;
    if (welcome.status == FreeWelcomeStatus.active && expiresAt != null) {
      return freeWelcomeClaimedText(languageCode, expiresAt);
    }
    return freeWelcomeIsBlocked(welcome)
        ? freeWelcomeSummaryText(languageCode, welcome)
        : null;
  }

  void _showError(String message) {
    if (mounted) {
      setState(() => _errorMessage = message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: kToolbarHeight * (titleScale < 1 ? 1 : titleScale),
        title: const _PhoneVerificationText(
          'ยืนยันเบอร์โทร',
          maxLines: 3,
          softWrap: true,
          style: TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: ListView(
            padding: AppTheme.screenPadding,
            children: [
              switch (_step) {
                _PhoneStep.enterPhone => _buildEnterPhone(context),
                _PhoneStep.enterCode => _buildEnterCode(context),
                _PhoneStep.done => _buildDone(context),
              },
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPlans() async {
    final open = widget.openPlans;
    if (open != null) return open(context);
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            PaywallScreen(loadSubscription: widget.loadSubscription)));
  }

  Widget _buildEnterPhone(BuildContext context) {
    final country = _country;
    final countryName = country.nameFor(postDeeLanguageCode(context));
    return PostDeeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Owner decision 2026-12-01: no decorative icon chip above the
        // heading.
        children: [
          PostDeeBalancedWrap(child: Text(
            freeWelcomeOfferText(postDeeLanguageCode(context), null),
            key: const ValueKey('phone-verification-offer'),
            style: TextStyle(
              fontSize: AppTheme.fontHeading,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          )),
          const SizedBox(height: AppTheme.spaceLg),
          TextField(
            key: const ValueKey('phone-verification-phone-field'),
            controller: _phoneController,
            enabled: !_isLoading,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              TextInputFormatter.withFunction(
                  (before, after) => _fitPhoneNumber(before, after, country)),
            ],
            decoration: InputDecoration(
              label: const _PhoneVerificationText('เบอร์โทร', softWrap: true),
              hintText: country.example.isEmpty ? null : country.example,
              helper: Text(
                // Thai joins the two parts with a space, never a middle dot.
                _isLoading
                    ? countryName
                    : '$countryName${_phoneVerificationUsesThai(context) ? ' ' : ' · '}${_phoneVerificationText(context, 'แตะรหัสประเทศเพื่อเปลี่ยน', 'Tap the country code to change it')}',
                style: Theme.of(context).inputDecorationTheme.helperStyle ??
                    Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
              ),
              prefixIcon: Padding(
                padding: const EdgeInsetsDirectional.only(
                    start: AppTheme.spaceXs),
                child: TextButton(
                  key: const ValueKey('phone-verification-country'),
                  onPressed: _isLoading ? null : _chooseCountry,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceSm),
                    textStyle: AppTheme.uiFont(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Semantics(
                    label:
                        '${_phoneVerificationText(context, 'เปลี่ยนประเทศ', 'Change country')}: $countryName ${country.dialCodeText}',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PostDeeBalancedWrap(child: Text(country.dialCodeText)),
                        const Icon(Icons.expand_more, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: AppTheme.spaceSm),
            _PhoneVerificationText(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_showsSaleOnlyNotice) ...[
            const SizedBox(height: AppTheme.spaceMd),
            PhoneSaleOnlyNotice(
              message: _phoneVerificationMessage(
                  context, phoneVerificationSaleOnlyMessage),
              plansLabel: _phoneVerificationText(context, 'ดูแพ็กเกจ', 'See plans'),
              onOpenPlans: _isLoading ? null : () => unawaited(_openPlans()),
            ),
          ],
          const SizedBox(height: AppTheme.spaceLg),
          _GreenActionButton(
            key: const ValueKey('phone-verification-send-code'),
            label: _isLoading
                ? 'กำลังส่งรหัส...'
                : _resendSecondsRemaining > 0
                    ? _phoneVerificationText(
                        context,
                        'ส่งรหัส OTP (รอ $_resendSecondsRemaining วินาที)',
                        'Send OTP ($_resendWaitInEnglish)')
                    : 'ส่งรหัส OTP',
            onPressed: _isLoading || _resendSecondsRemaining > 0
                ? null
                : () => _sendCode(),
          ),
        ],
      ),
    );
  }

  Widget _buildEnterCode(BuildContext context) {
    final showsDemoHint =
        !widget.enableFirebaseAuth && widget.allowLocalMockVerification;
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);

    return PostDeeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PhoneVerificationText(
            'กรอกรหัส OTP',
            style: TextStyle(
              fontSize: AppTheme.fontHeading,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 7),
          PostDeeBalancedWrap(child: Text(
            _phoneVerificationText(
                context,
                'ส่งรหัส 6 หลักไปที่ $_sentPhone',
                'A 6-digit code was sent to $_sentPhone'),
            style: TextStyle(
              fontSize: AppTheme.fontLabel,
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          )),
          if (showsDemoHint) ...[
            const SizedBox(height: 13),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.mint,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        size: 18, color: AppTheme.accentCyanInk),
                    const SizedBox(width: 6),
                    Expanded(
                      child: PostDeeBalancedWrap(child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                                text: _phoneVerificationText(
                                    context,
                                    'โหมดทดสอบ: ใช้รหัส ',
                                    'Test mode: use code ')),
                            TextSpan(
                              text: DevMockPhoneVerification.demoCode,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: AppTheme.textSecondary,
                        ),
                      )),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTheme.spaceLg),
          PhoneCodeBoxes(
            fieldKey: const ValueKey('phone-verification-code-field'),
            enabled: !_isLoading,
            controller: _codeController,
            label: const _PhoneVerificationText('รหัส OTP', softWrap: true),
            hintText: '123456',
            refusals: _codeRefusals,
          ),
          const SizedBox(height: AppTheme.spaceSm),
          PhoneCodeErrorLine(
            message: _errorMessage,
            style: errorStyle,
            child: _errorMessage == null
                ? null
                : _PhoneVerificationText(_errorMessage!, style: errorStyle),
          ),
          const SizedBox(height: AppTheme.spaceLg),
          _GreenActionButton(
            key: const ValueKey('phone-verification-confirm-code'),
            label: _isLoading ? 'กำลังยืนยัน...' : 'ยืนยัน',
            onPressed:
                _isLoading || _verificationId.isEmpty ? null : _confirmCode,
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const ValueKey('phone-verification-resend-code'),
            onPressed: _isLoading || _resendSecondsRemaining > 0
                ? null
                : () => _sendCode(isResend: true),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accentCyanInk,
              textStyle: AppTheme.uiFont(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: _PhoneVerificationText(_resendSecondsRemaining > 0
                ? _phoneVerificationText(
                    context,
                    'ส่งรหัสอีกครั้ง (รอ $_resendSecondsRemaining วินาที)',
                    'Resend code ($_resendWaitInEnglish)')
                : 'ส่งรหัสอีกครั้ง'),
          ),
          TextButton(
            key: const ValueKey('phone-verification-change-phone'),
            onPressed: _isLoading ? null : _changePhone,
            child: const _PhoneVerificationText('เปลี่ยนเบอร์'),
          ),
          // Resend and change number were the only ways out when the SMS
          // never came (launch audit 2026-12-08, B23).
          TextButton(
            key: const ValueKey('phone-verification-sms-help'),
            onPressed: () => showPostDeeSheet<void>(
              context: context,
              builder: (_) => const _SmsHelpSheet(),
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.textSecondary,
              textStyle: AppTheme.uiFont(fontSize: AppTheme.fontLabel),
            ),
            child: PostDeeBalancedWrap(
                child: Text(_phoneVerificationText(
                    context, 'ไม่ได้รับ SMS?', "Didn't get the SMS?"))),
          ),
        ],
      ),
    );
  }

  Widget _buildDone(BuildContext context) {
    return PostDeeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The done step only appears after a real verification, so the
          // mark lands once as the step arrives.
          const Center(
            child: PostDeeSuccessMark(
              key: ValueKey('phone-verification-success-mark'),
              size: 84,
            ),
          ),
          const SizedBox(height: 16),
          _PhoneVerificationText(
            'ยืนยันเบอร์เรียบร้อย',
            textAlign: TextAlign.center,
            style: AppTheme.sectionTitle,
          ),
          if (_welcomeResultText(context) case final welcomeText?) ...[
            const SizedBox(height: 8),
            PostDeeBalancedWrap(child: Text(
              welcomeText,
              key: const ValueKey('phone-verification-welcome-result'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                height: 1.5,
                color: AppTheme.textSecondary,
              ),
            )),
          ],
          const SizedBox(height: 22),
          _GreenActionButton(
            label: 'เสร็จสิ้น',
            onPressed: () => Navigator.of(context).maybePop(_verifiedSession),
          ),
        ],
      ),
    );
  }
}

class _GreenActionButton extends StatelessWidget {
  const _GreenActionButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      // A plain text button (owner decision 2026-12-01: no icon).
      child: PostDeePressFeedback(child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.actionBackground,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.accent.withValues(alpha: 0.55),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
          textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontBody,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: _PhoneVerificationText(label),
      )),
    );
  }
}

class _PhoneCountrySheet extends StatelessWidget {
  const _PhoneCountrySheet({required this.selected});

  final PhoneVerificationCountry selected;

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    final textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      key: const ValueKey('phone-verification-country-sheet'),
      constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeSheetHeader(
            title: _phoneVerificationText(
                context, 'เลือกประเทศ', 'Choose a country'),
            titleMaxLines: null,
            closeKey: const ValueKey('phone-verification-country-close'),
            onClose: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
              children: [
                for (final country in phoneVerificationCountries)
                  _row(context, country, languageCode),
                // Sale-only countries (release review 2026-12-10): plans are
                // sold there, so the seller can find their country, but
                // choosing one shows the plans and never sends an SMS.
                Padding(
                  key: const ValueKey('phone-verification-sale-only-heading'),
                  padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                      AppTheme.spaceLg, AppTheme.spaceLg, AppTheme.spaceXs),
                  child: Semantics(
                    header: true,
                    child: PostDeeBalancedWrap(
                      child: Text(
                        _phoneVerificationText(
                            context,
                            'สมัครแพ็กเกจได้ ไม่มีเครดิตฟรี',
                            'Plans only, no free credits'),
                        style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary),
                      ),
                    ),
                  ),
                ),
                for (final country in phoneSaleOnlyCountries)
                  _row(context, country, languageCode),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, PhoneVerificationCountry country,
      String languageCode) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      selected: country == selected,
      button: true,
      child: PostDeePressFeedback(
        child: InkWell(
          key: ValueKey('phone-verification-country-${country.isoCode}'),
          onTap: () => Navigator.of(context).pop(country),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
            child: Row(
              children: [
                Expanded(
                  child: PostDeeBalancedWrap(child: Text(
                    country.nameFor(languageCode),
                    style: textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  )),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                PostDeeBalancedWrap(child: Text(
                  country.dialCodeText,
                  style: textTheme.bodyMedium
                      ?.copyWith(color: AppTheme.textSecondary),
                )),
                const SizedBox(width: AppTheme.spaceMd),
                country == selected
                    ? Icon(Icons.check_circle, color: AppTheme.accentCyanInk)
                    : const SizedBox(width: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What to check when the code never arrives, short enough to read at once.
class _SmsHelpSheet extends StatelessWidget {
  const _SmsHelpSheet();

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        _phoneVerificationText(context, thai, english);
    final steps = [
      text('ตรวจเบอร์โทรและรหัสประเทศให้ถูกต้อง',
          'Check the phone number and the country code'),
      text('รอ 1–2 นาที บางครั้ง SMS มาช้า',
          'Wait 1–2 minutes. An SMS can be late'),
      text('ดูว่าเครื่องไม่ได้บล็อก SMS หรือกรองไว้เป็นสแปม',
          'Make sure your phone does not block the SMS or filter it as spam'),
      text('ถ้ายังไม่ได้ ลองใหม่ภายหลัง', 'If it still does not come, try again later'),
      text('ติดต่อทีมงานที่ postdee.support@gmail.com',
          'Contact us at postdee.support@gmail.com'),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('phone-verification-sms-help-sheet'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: text('ไม่ได้รับ SMS?', "Didn't get the SMS?"),
              titleMaxLines: null,
              closeKey: const ValueKey('phone-verification-sms-help-close'),
            ),
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, AppTheme.spaceXs),
                child: PostDeeBalancedWrap(
                  child: Text(
                    keepWordsTogether('${index + 1}. $step'),
                    key: ValueKey('phone-verification-sms-help-step-${index + 1}'),
                    style: AppTheme.bodyText,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PhoneVerificationText extends StatelessWidget {
  const _PhoneVerificationText(this.message,
      {this.style, this.textAlign, this.maxLines, this.softWrap});

  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final bool? softWrap;

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        _phoneVerificationMessage(context, message),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        softWrap: softWrap,
      ));
}

bool _phoneVerificationUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String _phoneVerificationText(
        BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

String _phoneVerificationMessage(BuildContext context, String message) {
  message = localizeApiErrorMessage(message,
      _phoneVerificationUsesThai(context) ? 'th' : 'en');
  return _phoneVerificationUsesThai(context)
        ? message
        : translatePostDeeEnglish(postDeeLanguageCode(context),
            _englishPhoneVerificationMessages[message] ?? message);
}

// Keep raw errors in state so app-owned messages follow the current locale.
// Provider behavior and unrecognized messages remain unchanged.
const _englishPhoneVerificationMessages = <String, String>{
  'ยืนยันเบอร์โทร': 'Verify phone number',
  'เบอร์โทร': 'Phone number',
  'รหัส OTP': 'OTP code',
  'กำลังส่งรหัส...': 'Sending code...',
  'ส่งรหัส OTP': 'Send OTP',
  'กรอกรหัส OTP': 'Enter OTP',
  'กำลังยืนยัน...': 'Verifying...',
  'ยืนยัน': 'Verify',
  'ส่งรหัสอีกครั้ง': 'Resend code',
  'เปลี่ยนเบอร์': 'Change number',
  'ยืนยันเบอร์เรียบร้อย': 'Phone number verified',
  'เสร็จสิ้น': 'Done',
  phoneVerificationNumberMessage:
      'Check the mobile number and the selected country, then try again.',
  phoneVerificationTooLongMessage:
      'This number is too long. Check the number and the country.',
  phoneVerificationUnsupportedCountryMessage:
      'Numbers from this country are not supported yet. Choose a country from the list.',
  phoneVerificationSaleOnlyMessage:
      'Free credits are not offered in your country yet, but you can still post with a plan.',
  'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้ายืนยันเบอร์อีกครั้ง':
      'The signed-in account has changed. Please reopen phone verification.',
  'บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้ายืนยันเบอร์อีกครั้ง':
      'The signed-in account has changed. Please reopen phone verification.',
  'บัญชีเปลี่ยน กรุณาเปิดหน้ายืนยันเบอร์อีกครั้ง':
      'The signed-in account has changed. Please reopen phone verification.',
  'คำขอยืนยันหมดอายุ กรุณาส่งรหัสอีกครั้ง':
      'The verification request has expired. Please request a new code.',
  'ส่งรหัส OTP ไม่สำเร็จ': 'Could not send OTP.',
  'ยืนยันรหัสไม่สำเร็จ': 'Could not verify the code.',
  'รหัส OTP ไม่ถูกต้อง (โหมดทดสอบใช้ 123456)':
      'Invalid OTP (test mode uses 123456).',
  'รหัส OTP ไม่ถูกต้อง กรุณากรอกรหัสล่าสุดจาก SMS อีกครั้ง':
      'Invalid OTP. Enter the latest code from your SMS.',
  'รหัส OTP หมดอายุแล้ว กรุณากดส่งรหัสอีกครั้ง':
      'Your OTP has expired. Please request a new code.',
  'ส่งคำขอบ่อยเกินไป กรุณารอสักครู่แล้วลองใหม่':
      'Too many requests. Please wait a moment and try again.',
  'ระบบส่ง SMS ไม่พร้อมชั่วคราว กรุณาลองใหม่ภายหลัง':
      'SMS delivery is temporarily unavailable. Please try again later.',
  'เชื่อมต่อไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่':
      'Could not connect. Check your internet connection and try again.',
  'เบอร์นี้ใช้กับบัญชีอื่นแล้ว กรุณาใช้เบอร์อื่นหรือเข้าสู่บัญชีเดิม':
      'This number is linked to another account. Use another number or sign in to the original account.',
  'ยืนยันเบอร์โทรไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
      'Could not verify your phone number. Please try again.',
};
