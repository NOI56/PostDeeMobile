import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';
import 'package:postdee_mobile/features/auth/phone_verification_service.dart';

PhoneVerificationCountry _country(String iso) =>
    phoneVerificationCountries.singleWhere((c) => c.isoCode == iso);

void main() {
  test(
      'launch countries are Thailand, ASEAN without Brunei and Timor-Leste, '
      'Australia, New Zealand, the UAE, Qatar, Kuwait, Sri Lanka, Japan and '
      'the seven countries opened on 2026-12-03', () {
    expect(phoneVerificationCountries.map((c) => c.isoCode).toList(), [
      'TH', 'KH', 'ID', 'LA', 'MY', 'MM', 'PH', 'SG', 'VN', //
      'AU', 'NZ', 'AE', 'QA', 'KW', 'LK', 'JP', //
      'HK', 'BS', 'SB', 'VU', 'FM', 'PG', 'BZ', //
    ]);
    expect(phoneVerificationCountries.first, same(thailandPhoneCountry));
  });

  test('no dial code is a prefix of another, so a + number has one country',
      () {
    for (final a in phoneVerificationCountries) {
      for (final b in phoneVerificationCountries) {
        if (identical(a, b)) continue;
        expect(b.dialCode.startsWith(a.dialCode), isFalse,
            reason: '${a.isoCode} +${a.dialCode} vs ${b.isoCode} +${b.dialCode}');
      }
    }
  });

  test('every country names itself in all four interface languages', () {
    for (final country in phoneVerificationCountries) {
      for (final language in ['th', 'en', 'vi', 'tl', 'fil']) {
        expect(country.nameFor(language).trim(), isNotEmpty,
            reason: '${country.isoCode} $language');
      }
    }
    expect(_country('TH').nameFor('th'), 'ไทย');
    expect(_country('TH').nameFor('en'), 'Thailand');
    expect(_country('VN').nameFor('vi'), 'Việt Nam');
    expect(_country('PH').nameFor('fil'), 'Pilipinas');
    expect(_country('MY').nameFor('ja'), 'マレーシア');
    expect(_country('JP').nameFor('ja'), '日本');
    expect(_country('JP').nameFor('th'), 'ญี่ปุ่น');
    expect(_country('MY').nameFor('id'), 'Malaysia');
    expect(_country('HK').nameFor('th'), 'ฮ่องกง');
    expect(_country('PG').nameFor('vi'), 'Papua New Guinea');
    expect(_country('BZ').nameFor('es'), 'Belice');
  });

  test('the calling code reads as people write it', () {
    expect(_country('TH').dialCodeText, '+66');
    expect(_country('HK').dialCodeText, '+852');
    // The Bahamas keep area code 242 inside the +1 zone.
    expect(_country('BS').dialCode, '1242');
    expect(_country('BS').dialCodeText, '+1 242');
  });

  test('every hint example is a valid number of its own country', () {
    for (final country in phoneVerificationCountries) {
      final read = readPhoneVerificationInput(country.example, country);
      expect(read.e164, isNotNull, reason: country.isoCode);
      expect(read.e164, startsWith('+${country.dialCode}'));
      expect(read.country, same(country));
      expect(read.unsupportedCountry, isFalse);
    }
  });

  final accepted = <(String, String, String, String)>[
    // input, selected country, E.164, detected country
    ('081-234 5678', 'TH', '+66812345678', 'TH'),
    ('  +66 81-234-5678  ', 'TH', '+66812345678', 'TH'),
    ('012-345 6789', 'MY', '+60123456789', 'MY'),
    ('11-2345 6789', 'MY', '+601123456789', 'MY'),
    ('+60 12-345 6789', 'TH', '+60123456789', 'MY'),
    ('8123 4567', 'SG', '+6581234567', 'SG'),
    ('+65 9123 4567', 'VN', '+6591234567', 'SG'),
    ('0812-3456-7890', 'ID', '+6281234567890', 'ID'),
    ('0917 123 4567', 'PH', '+639171234567', 'PH'),
    ('(0917) 123.4567', 'PH', '+639171234567', 'PH'),
    ('091 234 5678', 'VN', '+84912345678', 'VN'),
    ('012 345 678', 'KH', '+85512345678', 'KH'),
    ('+856 20 5512 3456', 'TH', '+8562055123456', 'LA'),
    ('09 1234 5678', 'MM', '+95912345678', 'MM'),
    ('0412 345 678', 'AU', '+61412345678', 'AU'),
    ('412 345 678', 'AU', '+61412345678', 'AU'),
    ('+61 412 345 678', 'TH', '+61412345678', 'AU'),
    ('021 123 4567', 'NZ', '+64211234567', 'NZ'),
    ('022 123 4567', 'NZ', '+64221234567', 'NZ'),
    ('027 1234 567', 'NZ', '+64271234567', 'NZ'),
    ('+64 21 123 456', 'SG', '+6421123456', 'NZ'),
    ('050 123 4567', 'AE', '+971501234567', 'AE'),
    ('058 123 4567', 'AE', '+971581234567', 'AE'),
    ('+971 55 123 4567', 'TH', '+971551234567', 'AE'),
    ('3312 3456', 'QA', '+97433123456', 'QA'),
    ('+974 5512 3456', 'PH', '+97455123456', 'QA'),
    ('5001 2345', 'KW', '+96550012345', 'KW'),
    ('9912 3456', 'KW', '+96599123456', 'KW'),
    ('+965 6612 3456', 'PH', '+96566123456', 'KW'),
    ('071 234 5678', 'LK', '+94712345678', 'LK'),
    ('+94 77 123 4567', 'TH', '+94771234567', 'LK'),
    ('090-1234-5678', 'JP', '+819012345678', 'JP'),
    ('080 1234 5678', 'JP', '+818012345678', 'JP'),
    ('07012345678', 'JP', '+817012345678', 'JP'),
    ('+81 90-1234-5678', 'TH', '+819012345678', 'JP'),
    ('5123 4567', 'HK', '+85251234567', 'HK'),
    ('+852 9123 4567', 'TH', '+85291234567', 'HK'),
    ('359-1234', 'BS', '+12423591234', 'BS'),
    ('242-359-1234', 'BS', '+12423591234', 'BS'),
    ('+1 (242) 359-1234', 'TH', '+12423591234', 'BS'),
    ('741 2345', 'SB', '+6777412345', 'SB'),
    ('+677 874 1234', 'TH', '+6778741234', 'SB'),
    ('591 2345', 'VU', '+6785912345', 'VU'),
    ('+678 771 2345', 'TH', '+6787712345', 'VU'),
    ('920 1234', 'FM', '+6919201234', 'FM'),
    ('+691 970 1234', 'TH', '+6919701234', 'FM'),
    ('7012 3456', 'PG', '+67570123456', 'PG'),
    ('+675 7123 4567', 'TH', '+67571234567', 'PG'),
    ('622-1234', 'BZ', '+5016221234', 'BZ'),
    ('+501 610 1234', 'TH', '+5016101234', 'BZ'),
  ];
  for (final (input, selected, e164, detected) in accepted) {
    test('reads "$input" with $selected selected as $e164', () {
      final read = readPhoneVerificationInput(input, _country(selected));
      expect(read.e164, e164);
      expect(read.country, same(_country(detected)));
      expect(read.unsupportedCountry, isFalse);
      expect(normalizePhoneVerificationNumber(input, country: _country(selected)),
          e164);
    });
  }

  final malformed = <(String, String)>[
    ('081234567', 'TH'),
    ('08123456789', 'TH'),
    ('+660812345678', 'TH'),
    ('081+2345678', 'TH'),
    ('081abc2345678', 'TH'),
    ('', 'TH'),
    ('0212345678', 'TH'),
    ('08123456', 'SG'),
    ('0812345678', 'PH'),
    // Australian landline (02) and a short mobile.
    ('0212345678', 'AU'),
    ('041234567', 'AU'),
    // New Zealand landline (09) and a short mobile.
    ('091234567', 'NZ'),
    ('021123', 'NZ'),
    // UAE landline (04) and an unused 05 prefix.
    ('041234567', 'AE'),
    ('0511234567', 'AE'),
    // Qatar landline (4) and a short mobile.
    ('44123456', 'QA'),
    ('3312345', 'QA'),
    // Kuwait landline (2) and a long mobile.
    ('22123456', 'KW'),
    ('500123456', 'KW'),
    // Sri Lanka landline (011) and a short mobile.
    ('0112345678', 'LK'),
    ('07123456', 'LK'),
    // Tokyo landline (03), a short mobile and the unused 060 prefix.
    ('0312345678', 'JP'),
    ('090123456', 'JP'),
    ('06012345678', 'JP'),
    // Hong Kong landline (2) and a short mobile.
    ('21234567', 'HK'),
    ('5123456', 'HK'),
    // Bahamas numbers starting with 1, and the area code with a short number.
    ('1591234', 'BS'),
    ('24235912', 'BS'),
    // Solomon Islands landline (2), Vanuatu landline (2), Micronesia
    // landline (3), Papua New Guinea old seven-digit mobile, Belize
    // landline (2).
    ('2123456', 'SB'),
    ('2212345', 'VU'),
    ('3201234', 'FM'),
    ('7123456', 'PG'),
    ('2221234', 'BZ'),
  ];
  for (final (input, selected) in malformed) {
    test('rejects malformed "$input" for $selected', () {
      final read = readPhoneVerificationInput(input, _country(selected));
      expect(read.e164, isNull);
      expect(read.unsupportedCountry, isFalse);
    });
  }

  for (final input in [
    '+1 415-555-2671',
    '+44 7700-900123',
    '+000123456789',
    '+1234567890123456',
    '+86 138 0013 8000',
    // Closed on 2026-12-04: Google Play cannot sell plans there.
    '+673 712 3456',
    '+670 7723 4567',
    // The +1 zone outside the Bahamas.
    '+1 416 555 0123',
  ]) {
    test('reports "$input" as a country that is not open yet', () {
      final read = readPhoneVerificationInput(input, thailandPhoneCountry);
      expect(read.e164, isNull);
      expect(read.unsupportedCountry, isTrue);
      expect(normalizePhoneVerificationNumber(input), isNull);
    });
  }

  test('default country follows the device region, then the app language', () {
    PhoneVerificationCountry pick(List<Locale> device, String language) =>
        defaultPhoneVerificationCountry(
            deviceLocales: device, languageCode: language);

    expect(pick(const [Locale('ms', 'MY')], 'en').isoCode, 'MY');
    expect(pick(const [Locale('en', 'AU')], 'en').isoCode, 'AU');
    expect(pick(const [Locale('en', 'NZ')], 'th').isoCode, 'NZ');
    expect(pick(const [Locale('ar', 'AE')], 'en').isoCode, 'AE');
    expect(pick(const [Locale('ar', 'QA')], 'tl').isoCode, 'QA');
    expect(pick(const [Locale('ar', 'KW')], 'en').isoCode, 'KW');
    expect(pick(const [Locale('si', 'LK')], 'en').isoCode, 'LK');
    expect(pick(const [Locale('ja', 'JP')], 'en').isoCode, 'JP');
    expect(pick(const [Locale('en', 'US')], 'ja').isoCode, 'JP');
    expect(pick(const [Locale('zh', 'HK')], 'en').isoCode, 'HK');
    expect(pick(const [Locale('en', 'BS')], 'en').isoCode, 'BS');
    expect(pick(const [Locale('ms', 'BN')], 'en').isoCode, 'TH');
    expect(pick(const [Locale('en', 'US'), Locale('vi', 'VN')], 'en').isoCode,
        'VN');
    expect(pick(const [Locale('th', 'TH')], 'vi').isoCode, 'TH');
    expect(pick(const [Locale('en', 'US')], 'vi').isoCode, 'VN');
    expect(pick(const [Locale('en', 'US')], 'tl').isoCode, 'PH');
    expect(pick(const [Locale('en', 'US')], 'fil').isoCode, 'PH');
    expect(pick(const [Locale('en', 'US')], 'en').isoCode, 'TH');
    expect(pick(const [Locale('en')], 'th').isoCode, 'TH');
    expect(pick(const [], 'en').isoCode, 'TH');
  });
}
