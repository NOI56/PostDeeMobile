import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/reminder_post_texts_card.dart';

// First comment and note to self for reminder channels (2026-12-17): one
// pair per post in PlatformPublishSettings, saved with drafts and sent,
// trimmed, to every reminder channel of the post; automatic channels never
// carry them.

const _reminders = {
  SocialPlatform.instagramPersonal,
  SocialPlatform.facebookProfile,
  SocialPlatform.facebookGroup,
};

const _automatic = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
};

/// Settings every automatic channel can be sent with.
const _ready = PlatformPublishSettings(
  youtubeTitle: 'Title',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
  facebookPublishMode: FacebookPublishMode.publish,
  firstComment: '  Price 199, LINE @shop  ',
  reminderNote: '\nUse the trending song\n',
);

TextEditingValue _typed(String text) => TextEditingValue(
    text: text, selection: TextSelection.collapsed(offset: text.length));

void main() {
  test('the limits are the API limits', () {
    expect(firstCommentMaxLength, 2196);
    expect(reminderNoteMaxLength, 1000);
  });

  group('API settings', () {
    test('every chosen reminder channel gets the trimmed texts', () {
      final json = _ready.toApiJson(selectedPlatforms: _reminders);
      for (final platform in _reminders) {
        expect(
            json[platform.apiValue],
            {
              'firstComment': 'Price 199, LINE @shop',
              'note': 'Use the trending song',
            },
            reason: platform.apiValue);
      }
    });

    test('automatic channels never carry them, sent alone or with reminders',
        () {
      for (final selected in [
        _automatic,
        {..._automatic, ..._reminders},
      ]) {
        final json = _ready.toApiJson(selectedPlatforms: selected);
        for (final platform in _automatic) {
          final settings = json[platform.apiValue] as Map<String, Object?>;
          expect(settings.containsKey('firstComment'), isFalse,
              reason: platform.apiValue);
          expect(settings.containsKey('note'), isFalse,
              reason: platform.apiValue);
        }
      }
      final recovery = _ready.toRecoveryApiJson(
          selectedPlatforms: {..._automatic, ..._reminders}, caption: 'c');
      for (final platform in _automatic) {
        final settings = recovery[platform.apiValue] as Map<String, Object?>;
        expect(settings.keys, isNot(contains('firstComment')));
        expect(settings.keys, isNot(contains('note')));
      }
    });

    test('empty or blank texts are left out, so installed shapes stay', () {
      for (final blank in ['', '   ', '\n\t ']) {
        final settings = const PlatformPublishSettings()
            .copyWith(firstComment: blank, reminderNote: blank);
        final json = settings.toApiJson(selectedPlatforms: _reminders);
        for (final platform in _reminders) {
          expect(json[platform.apiValue], <String, Object?>{});
        }
      }
      // One text alone goes alone.
      final onlyNote = const PlatformPublishSettings(reminderNote: ' song ')
          .toApiJson(selectedPlatforms: {SocialPlatform.facebookGroup});
      expect(onlyNote, {
        'FACEBOOK_GROUP': {'note': 'song'},
      });
    });

    test('the texts sit beside a reminder channel caption of its own', () {
      final settings = _ready.copyWith(
          usePlatformCaptions: true,
          platformCaptions: {SocialPlatform.instagramPersonal: 'IG caption'});
      expect(
          settings
              .toApiJson(selectedPlatforms: {SocialPlatform.instagramPersonal}),
          {
            'INSTAGRAM_PERSONAL': {
              'caption': 'IG caption',
              'firstComment': 'Price 199, LINE @shop',
              'note': 'Use the trending song',
            },
          });
    });

    test('submission recovery repeats the texts the send carried', () {
      final recovery = _ready.toRecoveryApiJson(
          selectedPlatforms: {SocialPlatform.facebookProfile});
      expect(recovery, {
        'FACEBOOK_PROFILE': {
          'firstComment': 'Price 199, LINE @shop',
          'note': 'Use the trending song',
        },
      });
      expect(
          recovery,
          _ready
              .toApiJson(selectedPlatforms: {SocialPlatform.facebookProfile}));
    });

    test('a text never goes into the caption', () {
      final json = _ready.toApiJson(selectedPlatforms: _reminders);
      for (final platform in _reminders) {
        expect(
            (json[platform.apiValue] as Map).containsKey('caption'), isFalse);
      }
    });
  });

  group('drafts', () {
    test('round-trip exactly as typed', () {
      final json = _ready.toDraftJson();
      expect(json['reminderFirstComment'], '  Price 199, LINE @shop  ');
      expect(json['reminderNote'], '\nUse the trending song\n');
      final read =
          PlatformPublishSettings.fromDraftJson(jsonDecode(jsonEncode(json)));
      expect(read.firstComment, '  Price 199, LINE @shop  ');
      expect(read.reminderNote, '\nUse the trending song\n');
      expect(read, _ready);
      expect(read.hashCode, _ready.hashCode);
    });

    test('older drafts without the keys load with no texts', () {
      const older = PlatformPublishSettings(youtubeTitle: 'Title');
      final json = older.toDraftJson();
      expect(json.containsKey('reminderFirstComment'), isFalse);
      expect(json.containsKey('reminderNote'), isFalse);
      final read = PlatformPublishSettings.fromDraftJson(json, strict: true);
      expect(read.firstComment, isEmpty);
      expect(read.reminderNote, isEmpty);
      expect(read, older);
    });

    test('a damaged value loses only the text, never the draft', () {
      final json = _ready.toDraftJson()
        ..['reminderFirstComment'] = 42
        ..['reminderNote'] = const ['x'];
      final read = PlatformPublishSettings.fromDraftJson(json);
      expect(read.firstComment, isEmpty);
      expect(read.reminderNote, isEmpty);
      expect(read.youtubeTitle, 'Title');
    });

    test('a typed text reads as a change; none keeps the earlier shape', () {
      const plain = PlatformPublishSettings();
      expect(
          plain.toChangeCheckJson(), isNot(contains('reminderFirstComment')));
      expect(
          jsonEncode(
              plain.copyWith(firstComment: 'x').toChangeCheckJson()),
          isNot(jsonEncode(plain.toChangeCheckJson())));
    });
  });

  group('copy and compare', () {
    test('copyWith keeps, replaces and clears each text', () {
      expect(
          _ready.copyWith().firstComment, _ready.firstComment);
      expect(_ready.copyWith(youtubeTitle: 'Other').reminderNote,
          _ready.reminderNote);
      final changed = _ready.copyWith(firstComment: 'New');
      expect(changed.firstComment, 'New');
      expect(changed.reminderNote, _ready.reminderNote);
      expect(changed, isNot(_ready));
      expect(_ready.copyWith(reminderNote: ''), isNot(_ready));
      expect(_ready.copyWith(reminderNote: '').reminderNote, isEmpty);
    });

    test('resolving for review and public posting keep the texts', () {
      final resolved = _ready.resolvedForCaption('Caption');
      expect(resolved.firstComment, _ready.firstComment);
      expect(resolved.reminderNote, _ready.reminderNote);
      final public = const PlatformPublishSettings(
              youtubeVisibility: YouTubeVisibility.private,
              firstComment: 'c',
              reminderNote: 'n')
          .withPublicPosting(tikTokDirectPost: true);
      expect(public.firstComment, 'c');
      expect(public.reminderNote, 'n');
    });
  });

  group('length limit by String.length', () {
    const formatter = ReminderTextLengthFormatter(10);

    test('text within the limit passes unchanged', () {
      final value = _typed('1234567890');
      expect(formatter.formatEditUpdate(_typed('123456789'), value), value);
    });

    test('typing into a full field keeps the old text', () {
      final result = formatter.formatEditUpdate(
          _typed('1234567890'), _typed('1234567890x'));
      expect(result.text, '1234567890');
    });

    test('a paste keeps only what fits and the text after the cursor stays',
        () {
      const old = TextEditingValue(
          text: 'abcdef', selection: TextSelection.collapsed(offset: 3));
      const pasted = TextEditingValue(
          text: 'abcXXXXXXXdef',
          selection: TextSelection.collapsed(offset: 10));
      final result = formatter.formatEditUpdate(old, pasted);
      expect(result.text, 'abcXXXXdef');
      expect(result.text.length, 10);
      expect(result.selection, const TextSelection.collapsed(offset: 7));
    });

    test('Thai text is counted in code units, not as the eye sees it', () {
      const limit = ReminderTextLengthFormatter(reminderNoteMaxLength);
      // Each "กิ" is one character on screen but two code units.
      final long = 'กิ' * 600;
      expect(long.characters.length, 600);
      final result = limit.formatEditUpdate(_typed(''), _typed(long));
      expect(result.text.length, reminderNoteMaxLength);
      expect(result.text, 'กิ' * 500);
    });

    test('an emoji is never cut in half', () {
      final result = formatter.formatEditUpdate(
          _typed('123456789'), _typed('123456789😀'));
      expect(result.text, '123456789');
      final pasted = formatter.formatEditUpdate(
          _typed('12345678'), _typed('12345678😀😀'));
      expect(pasted.text, '12345678😀');
      expect(pasted.text.length, 10);
    });

    // Round 3 (2026-12-17): the first comment's limit falls when TikTok or
    // Threads starts taking it, so a text written before stays, says it is
    // too long, and may only get shorter.
    test('a text already too long is kept and never grows', () {
      final typed = formatter.formatEditUpdate(
          _typed('123456789012'), _typed('123456789012x'));
      expect(typed.text, '123456789012');
      final deleted = formatter.formatEditUpdate(
          _typed('123456789012'), _typed('12345678901'));
      expect(deleted.text, '12345678901');
      // Replacing part of it keeps what fits in the old length.
      const old = TextEditingValue(
          text: '123456789012',
          selection: TextSelection(baseOffset: 0, extentOffset: 2));
      const replaced = TextEditingValue(
          text: 'abcd3456789012', selection: TextSelection.collapsed(offset: 4));
      final result = formatter.formatEditUpdate(old, replaced);
      expect(result.text, 'ab3456789012');
      expect(result.selection, const TextSelection.collapsed(offset: 2));
    });
  });
}
