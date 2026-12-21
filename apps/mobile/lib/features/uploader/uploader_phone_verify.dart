part of 'uploader_screen.dart';

/// The card's "Verify phone number" button, which also tells the sheets
/// that show it ([_UploaderPlanPrompts._showPlansSheet] and
/// [_UploaderScreenState._showPendingStatus]) to open the phone screen.
const _verifyPhoneSheetVerifyKey =
    ValueKey('uploader-verify-phone-sheet-verify');

/// A free member verifies the phone where it matters (Codex review
/// 2026-12-18, owner go-ahead 2026-12-21). Sending a post or tapping the AI
/// button while the phone is not verified opens one card that names the
/// free credits the server offers, with "Verify phone number" and "Not
/// now". Verifying opens the same phone screen as the first step's box and
/// reads both credit counts again; the post stays as it was and the seller
/// sends, or asks AI, again themself. Nothing is sent and no SMS goes out
/// until the seller taps through. Without a phone flow
/// ([UploaderScreen.verifyPhone] null) the send keeps its message.
extension _UploaderPhoneVerify on _UploaderScreenState {
  /// The free credits wait for a verified phone.
  bool _phoneBlocksFreeCredits(SubscriptionStatusResult subscription) =>
      subscription.requiresPhoneVerification ||
      subscription.basicFreeWelcome?.status == FreeWelcomeStatus.phoneRequired;

  /// [subscription] needs the phone verified and this screen can open the
  /// phone screen.
  bool _offersPhoneVerification(SubscriptionStatusResult subscription) =>
      widget.verifyPhone != null && _phoneBlocksFreeCredits(subscription);

  /// The AI button of a free member whose welcome credits wait for the
  /// phone: verifying, not a plan, is the way on.
  bool get _aiWaitsForPhone =>
      widget.verifyPhone != null &&
      _captionQuota?.freeWelcome?.status == FreeWelcomeStatus.phoneRequired;

  /// The card, already in the interface language.
  PostDeeStatusSheetData _phoneVerificationSheet() {
    final welcome = _postQuota?.basicFreeWelcome ?? _captionQuota?.freeWelcome;
    return PostDeeStatusSheetData(
      icon: Icons.phone_iphone_rounded,
      iconColor: AppTheme.accentCyanInk,
      iconTint: AppTheme.mint,
      title: uploaderText(context, 'รับเครดิตฟรี', 'Get your free credits'),
      body: '${freeWelcomeOfferText(postDeeLanguageCode(context), welcome)}\n'
          '${uploaderText(context, 'สิ่งที่เตรียมไว้ยังอยู่ครบ', 'Everything you prepared stays here.')}',
      primaryLabel:
          uploaderText(context, 'ยืนยันเบอร์', 'Verify phone number'),
      secondaryLabel: uploaderText(context, 'ไว้ทีหลัง', 'Not now'),
      sheetKey: const ValueKey('uploader-verify-phone-sheet'),
      primaryKey: _verifyPhoneSheetVerifyKey,
      secondaryKey: const ValueKey('uploader-verify-phone-sheet-later'),
    );
  }

  /// The status sheets' localizer. The phone card is already in the
  /// interface language, and the send's error localizer would put a generic
  /// error in place of text it does not know, so it is shown as it is.
  PostDeeStatusSheetData _localizeStatusSheet(
          BuildContext context, PostDeeStatusSheetData data) =>
      data.primaryKey == _verifyPhoneSheetVerifyKey
          ? data
          : _localizeSubmissionStatus(context, data);

  /// Shows the card and, on "Verify phone number", the phone screen.
  Future<void> _offerPhoneVerification() async {
    if (!mounted || widget.verifyPhone == null) return;
    final verify =
        await showPostDeeStatusSheet(context, data: _phoneVerificationSheet());
    if (verify == true && mounted) await _verifyPhoneAndReload();
  }

  /// The send's own plan check found the phone unverified: the card shows
  /// once the send screen closes. Without a phone flow the form keeps the
  /// message it always had.
  void _stopSendForPhone() {
    if (widget.verifyPhone == null) {
      setState(() => _errorMessage = freeWelcomePhoneRequiredMessage);
      return;
    }
    _pendingStatusSheet = _phoneVerificationSheet();
    _pendingInlineError = null;
    _pickVideoAfterStatus = false;
  }

  /// The first step's "ยืนยัน", only while nothing else runs.
  Future<void> _verifyPhoneFromChecklist() async {
    if (_formBusy) return;
    await _verifyPhoneAndReload();
  }

  /// The same phone screen the Account tab opens. Verifying starts the free
  /// post and AI credits, so both counts are read again.
  Future<void> _verifyPhoneAndReload() async {
    final verifyPhone = widget.verifyPhone;
    if (verifyPhone == null || !mounted) return;
    await verifyPhone(context);
    if (!mounted) return;
    unawaited(_loadCaptionQuota());
    await _loadPostQuota();
  }
}
