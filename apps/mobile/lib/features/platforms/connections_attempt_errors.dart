part of 'connections_screen.dart';

/// Why the seller's connect attempt did not finish, in words for the
/// screen; moved out of connections_screen.dart unchanged (2026-12-13).
extension _ConnectionsAttemptErrors on _ConnectedPlatformsCardState {
  String? _connectAttemptErrorMessage(ApiException error) {
    switch (error.code) {
      case 'SOCIAL_ACCOUNT_ALREADY_LINKED':
        final place = error.alreadyLinkedPlace;
        final ownSet = place?.setNumber;
        if (ownSet != null) {
          final label = _setLabel(ownSet);
          return _text(
              'บัญชีโซเชียลนี้เชื่อมอยู่ใน $label ของคุณแล้ว และเชื่อมได้ทีละที่เท่านั้น ตัดการเชื่อมต่อจาก $label ก่อน หรือเลือกบัญชีโซเชียลอื่น',
              'This social account is already connected in your $label. It can be connected in only one place at a time. Disconnect it from $label first, or choose a different social account.');
        }
        if (place != null) {
          return _text(
              'บัญชีโซเชียลนี้เชื่อมอยู่ที่อื่นแล้ว (บัญชีอื่นของคุณ หรือบัญชี PostDee อื่น) ตัดการเชื่อมต่อที่นั่นก่อน หรือเลือกบัญชีโซเชียลอื่น หาไม่เจอให้ติดต่อทีมงาน',
              'This social account is already connected elsewhere (another of your accounts or another PostDee account). Disconnect it there first or choose another. If you cannot find it, contact support.');
        }
        return _text(
            'บัญชีโซเชียลนี้เชื่อมกับบัญชี PostDee อื่นแล้ว ตัดการเชื่อมต่อจากบัญชีนั้นก่อน หรือเลือกบัญชีโซเชียลอื่น',
            'This social account is linked to another PostDee account. Disconnect it there first, or choose a different social account.');
      case 'SOCIAL_CONNECTION_ATTEMPT_INVALID':
      case 'SOCIAL_CONNECTION_ATTEMPT_EXPIRED':
        return _text(
            'คำขอเชื่อมต่อหมดอายุหรือใช้ไปแล้ว กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
            'This connection request has expired or has already been used. Connect the channel again.');
      case 'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS':
        return _text(
            'พบหลายบัญชีที่เพิ่งเชื่อมต่อ กรุณากดเชื่อมต่อใหม่ทีละบัญชี',
            'More than one account was recently connected. Connect one account at a time.');
      case 'SOCIAL_CONNECTION_TRANSFER_CHANGED':
        return _text('ข้อมูลการเชื่อมต่อเปลี่ยนไป กรุณากดเชื่อมต่อใหม่',
            'The connection changed. Please connect again.');
      case 'SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE':
        return _text('ย้ายบัญชีนี้มาที่นี่ไม่ได้ กรุณาติดต่อทีมงาน',
            'This account cannot be moved here. Please contact support.');
      case 'SOCIAL_ACCOUNT_SET_LOCKED':
        return _text(
            'บัญชีนี้ล็อกอยู่ จึงเชื่อมช่องทางเพิ่มไม่ได้ เลือกใช้บัญชีนี้แทนบัญชีอื่นก่อน',
            'This account is locked, so you cannot connect channels to it. Use this account instead of another first.');
      case 'SOCIAL_ACCOUNT_SET_INVALID':
      case 'SOCIAL_ACCOUNT_SETS_INVALID':
        return _accountSetsChangedMessage;
      case 'SOCIAL_ACCOUNT_SET_NAME_INVALID':
        return _accountSetNameInvalidMessage;
      case planPlatformNotIncludedCode:
        return _text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ',
            'This channel needs a paid plan');
      case socialFacebookPageMissingCode:
        return _facebookPageMissingMessage;
      case socialConnectionPendingCode:
        return _stillFinishingMessage;
      case socialFacebookPageInvalidCode:
        return _facebookPageInvalidMessage;
      // The connection provider refused PostDee itself (for example its plan
      // is full): account linking is down, not the whole app.
      case 'SOCIAL_CONNECTION_UNAVAILABLE':
        return _text('ระบบเชื่อมบัญชีใช้งานไม่ได้ชั่วคราว กรุณาลองใหม่ภายหลัง',
            'Connecting accounts is temporarily unavailable. Please try again later.');
      // This server cannot post to Threads (API.md, "Threads").
      case platformNotAvailableCode:
        return _text(
            threadsNotAvailableMessage, threadsNotAvailableEnglishMessage);
      default:
        return error.statusCode == 409
            ? _text(
                'ตรวจสอบการเชื่อมต่อไม่สำเร็จ กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
                'Could not verify this connection. Connect the channel again.')
            : null;
    }
  }
}
