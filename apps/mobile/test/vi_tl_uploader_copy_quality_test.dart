import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

void main() {
  test('sponsored-content warnings name the disallowed audience option', () {
    for (final source in [
      'Sponsored content cannot use Only me.',
      'Sponsored content cannot use Only me. Choose another audience first.',
    ]) {
      expect(translatePostDeeEnglish('vi', source),
          contains('chọn “Chỉ mình tôi”'));
      expect(translatePostDeeEnglish('tl', source),
          contains('piliin ang “Ako lang”'));
    }
  });

  test('children need to be an intended audience, not the primary audience',
      () {
    const source =
        'Consider whether children are the intended audience, not just whether they can watch it.';
    final vietnamese = translatePostDeeEnglish('vi', source);
    expect(vietnamese, contains('hướng đến trẻ em'));
    expect(vietnamese, isNot(contains('đối tượng chính')));
    expect(translatePostDeeEnglish('tl', source),
        contains('ginawa ang video para sa mga bata'));
  });

  test('caption editing means time remaining and no additional credit charge',
      () {
    // The earlier one-minute line, and the line naming a post's own minutes.
    for (final (source, vietnameseTime, filipinoTime) in [
      (
        'Edit captions more than a minute before posting, without using AI credits or extra post quota.',
        'còn hơn một phút trước giờ đăng',
        'mahigit isang minuto pa bago ang nakatakdang oras'
      ),
      (
        'Edit captions more than 6 minutes before posting, without using AI credits or extra post quota.',
        'còn hơn 6 phút trước giờ đăng',
        'mahigit 6 na minuto pa bago ang nakatakdang oras'
      ),
    ]) {
      final vietnamese = translatePostDeeEnglish('vi', source);
      expect(vietnamese, contains(vietnameseTime));
      expect(vietnamese, contains('không tốn tín dụng AI'));
      final filipino = translatePostDeeEnglish('tl', source);
      expect(filipino, contains(filipinoTime));
      expect(filipino, contains('Walang mababawas na AI credit'));
    }
  });

  test('scheduling errors define a future window and preserve its limit', () {
    for (final days in [14, 30]) {
      for (final suffix in [
        '',
        ' If you already confirmed, check Calendar before starting a new post.',
      ]) {
        final source =
            'You can schedule posts up to $days days ahead. Choose another time.$suffix';
        expect(translatePostDeeEnglish('vi', source),
            contains('trong vòng $days ngày tới'));
        expect(translatePostDeeEnglish('tl', source),
            contains('$days araw mula ngayon'));
      }
    }
  });

  test('draft preparation does not spend post credits', () {
    for (final source in [
      'Verify your phone before sending. You can prepare and save drafts without using post units.',
      'There are not enough units for new submissions yet. You can prepare and save drafts without using post units.',
    ]) {
      expect(translatePostDeeEnglish('tl', source),
          contains('nang hindi gumagamit ng post credit'));
      expect(translatePostDeeEnglish('vi', source),
          contains('không dùng tín dụng đăng'));
    }
  });

  test('upload progress distinguishes uploading from downloading', () {
    for (final source in [
      'Uploading video',
      'Uploading cover',
      'Uploading cover...'
    ]) {
      expect(translatePostDeeEnglish('vi', source), contains('lên'));
    }
  });
}
