import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';

PhoneVerificationCountry _country(String iso) =>
    phoneVerificationCountries.singleWhere((c) => c.isoCode == iso);

void main() {
  test(
      'launch countries are Thailand, ASEAN without Brunei and Timor-Leste, '
      'Australia, New Zealand, the UAE, Qatar, Kuwait, Sri Lanka, Japan, '
      'the seven countries opened on 2026-12-03 and the thirteen Latin '
      'American countries opened on 2026-12-09', () {
    expect(phoneVerificationCountries.map((c) => c.isoCode).toList(), [
      'TH', 'KH', 'ID', 'LA', 'MY', 'MM', 'PH', 'SG', 'VN', //
      'AU', 'NZ', 'AE', 'QA', 'KW', 'LK', 'JP', //
      'HK', 'BS', 'SB', 'VU', 'FM', 'PG', 'BZ', //
      'MX', 'CO', 'CL', 'DO', 'PA', 'GT', 'HN', //
      'SV', 'BO', 'PY', 'EC', 'NI', 'BR', //
    ]);
    expect(phoneVerificationCountries, hasLength(36));
    expect(phoneVerificationCountries.first, same(thailandPhoneCountry));
  });

  test('no dial code is a prefix of another, so a + number has one country',
      () {
    for (final a in phoneVerificationCountries) {
      for (final b in phoneVerificationCountries) {
        for (final prefixA in a.internationalPrefixes) {
          for (final prefixB in b.internationalPrefixes) {
            if (identical(a, b) && prefixA == prefixB) continue;
            expect(prefixB.startsWith(prefixA), isFalse,
                reason: '${a.isoCode} +$prefixA vs ${b.isoCode} +$prefixB');
          }
        }
      }
    }
  });

  test('every country names itself in every selectable interface language',
      () {
    for (final country in phoneVerificationCountries) {
      for (final language in ['th', 'en', 'vi', 'tl', 'fil']) {
        expect(country.nameFor(language).trim(), isNotEmpty,
            reason: '${country.isoCode} $language');
      }
      // No English fallback for these: each needs its own entry.
      for (final language in ['ja', 'es', 'pt']) {
        expect(country.names[language]?.trim(), isNotEmpty,
            reason: '${country.isoCode} $language');
      }
    }
    expect(_country('MX').nameFor('th'), 'เม็กซิโก');
    expect(_country('MX').nameFor('es'), 'México');
    expect(_country('DO').nameFor('vi'), 'Cộng hòa Dominica');
    expect(_country('DO').nameFor('ja'), 'ドミニカ共和国');
    expect(_country('DO').nameFor('pt'), 'República Dominicana');
    expect(_country('EC').nameFor('pt'), 'Equador');
    expect(_country('PY').nameFor('pt'), 'Paraguai');
    expect(_country('BR').nameFor('pt'), 'Brasil');
    expect(_country('BR').nameFor('en'), 'Brazil');
    expect(_country('SV').nameFor('tl'), 'El Salvador');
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
    expect(_country('BS').internationalPrefixes, ['1242']);
    // The Dominican Republic has three area codes in the +1 zone; locals
    // always type one of them, so the button shows the zone code alone.
    expect(_country('DO').dialCode, '1');
    expect(_country('DO').dialCodeText, '+1');
    expect(_country('DO').internationalPrefixes, ['1809', '1829', '1849']);
    expect(_country('MX').dialCodeText, '+52');
    expect(_country('BR').dialCodeText, '+55');
  });

  test('every hint example is a valid number of its own country', () {
    for (final country in phoneVerificationCountries) {
      final read = readPhoneVerificationInput(country.example, country);
      expect(read.e164, isNotNull, reason: country.isoCode);
      expect(phoneNumberFits(country.example, country), isTrue,
          reason: country.isoCode);
      final longest = read.e164!.padRight(
          1 + country.dialCode.length + country.maxNationalDigits, '0');
      expect(readPhoneVerificationInput(longest, country).e164, longest);
      expect(phoneNumberFits(longest, thailandPhoneCountry), isTrue);
      expect(phoneNumberFits('${longest}0', thailandPhoneCountry), isFalse);
      expect(readPhoneVerificationInput('${longest}0', country).e164, isNull);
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
    ('55 1234 5678', 'MX', '+525512345678', 'MX'),
    ('+52 33 1234 5678', 'TH', '+523312345678', 'MX'),
    ('321 123 4567', 'CO', '+573211234567', 'CO'),
    ('+57 300 123 4567', 'TH', '+573001234567', 'CO'),
    ('9 1234 5678', 'CL', '+56912345678', 'CL'),
    ('+56 9 8765 4321', 'TH', '+56987654321', 'CL'),
    // The Dominican Republic: every area code, with or without the leading
    // long-distance 1, and as a + number.
    ('809-234-5678', 'DO', '+18092345678', 'DO'),
    ('1 829 234 5678', 'DO', '+18292345678', 'DO'),
    ('(849) 234-5678', 'DO', '+18492345678', 'DO'),
    ('+1 809 234 5678', 'TH', '+18092345678', 'DO'),
    ('+1 (849) 765-4321', 'BS', '+18497654321', 'DO'),
    // The Bahamas still win their own area code with the Republic selected.
    ('+1 242 359 1234', 'DO', '+12423591234', 'BS'),
    ('6123-4567', 'PA', '+50761234567', 'PA'),
    ('+507 6987 6543', 'TH', '+50769876543', 'PA'),
    ('5123 4567', 'GT', '+50251234567', 'GT'),
    ('+502 3012 3456', 'TH', '+50230123456', 'GT'),
    ('9123-4567', 'HN', '+50491234567', 'HN'),
    ('+504 3312 3456', 'TH', '+50433123456', 'HN'),
    ('7012 3456', 'SV', '+50370123456', 'SV'),
    ('+503 6123 4567', 'TH', '+50361234567', 'SV'),
    ('7123 4567', 'BO', '+59171234567', 'BO'),
    ('+591 6123 4567', 'TH', '+59161234567', 'BO'),
    ('0981 123 456', 'PY', '+595981123456', 'PY'),
    ('981 123 456', 'PY', '+595981123456', 'PY'),
    ('+595 991 234 567', 'TH', '+595991234567', 'PY'),
    ('099 123 4567', 'EC', '+593991234567', 'EC'),
    ('+593 98 765 4321', 'TH', '+593987654321', 'EC'),
    ('8123 4567', 'NI', '+50581234567', 'NI'),
    ('+505 5712 3456', 'TH', '+50557123456', 'NI'),
    ('(11) 91234-5678', 'BR', '+5511912345678', 'BR'),
    ('011 91234-5678', 'BR', '+5511912345678', 'BR'),
    ('+55 21 98765-4321', 'TH', '+5521987654321', 'BR'),
  ];
  for (final (input, selected, e164, detected) in accepted) {
    test('reads "$input" with $selected selected as $e164', () {
      final read = readPhoneVerificationInput(input, _country(selected));
      expect(phoneNumberFits(input, _country(selected)), isTrue);
      expect(read.e164, e164);
      expect(read.country, same(_country(detected)));
      expect(read.unsupportedCountry, isFalse);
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
    // Mexico: a short number, the retired 01 long-distance prefix and the
    // retired 1 after +52.
    ('1234 5678', 'MX'),
    ('01 55 1234 5678', 'MX'),
    ('+52 1 55 1234 5678', 'MX'),
    // Colombia fixed line (60 1) and a short mobile.
    ('601 234 5678', 'CO'),
    ('321 123 456', 'CO'),
    // Chile fixed line (2) and an old eight-digit mobile.
    ('2 2123 4567', 'CL'),
    ('9123 4567', 'CL'),
    // Dominican Republic: no area code, a US area code, an exchange starting
    // with 1, and the same mistake as a + number.
    ('234-5678', 'DO'),
    ('212 555 0123', 'DO'),
    ('809 123 4567', 'DO'),
    ('+1 809 123 4567', 'DO'),
    // Fixed lines in Panama (seven digits), Guatemala, Honduras, El Salvador,
    // Bolivia and Nicaragua (eight digits starting with 2).
    ('212-3456', 'PA'),
    ('2212 3456', 'GT'),
    ('2234 5678', 'HN'),
    ('2212 3456', 'SV'),
    ('2212 3456', 'BO'),
    ('2222 3456', 'NI'),
    // Paraguay fixed line (021) and a short mobile.
    ('021 123 456', 'PY'),
    ('0981 12345', 'PY'),
    // Ecuador fixed line (02) and a short mobile.
    ('02 212 3456', 'EC'),
    ('099 123 456', 'EC'),
    // Brazil fixed line, a mobile without its area code and an area code
    // with 0 in it.
    ('(11) 3123-4567', 'BR'),
    ('91234-5678', 'BR'),
    ('(10) 91234-5678', 'BR'),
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
    // The +1 zone outside the Bahamas and the Dominican Republic.
    '+1 416 555 0123',
    '+1 212 555 0123',
    '+12125550123',
    '+1 787 234 5678',
    // Latin American countries that are not open.
    '+54 9 11 1234 5678',
    '+51 912 345 678',
  ]) {
    test('reports "$input" as a country that is not open yet', () {
      final read = readPhoneVerificationInput(input, thailandPhoneCountry);
      expect(read.e164, isNull);
      expect(read.unsupportedCountry, isTrue);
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
    expect(pick(const [Locale('es', 'MX')], 'en').isoCode, 'MX');
    expect(pick(const [Locale('es', 'DO')], 'es').isoCode, 'DO');
    expect(pick(const [Locale('es', 'CO')], 'es').isoCode, 'CO');
    expect(pick(const [Locale('pt', 'BR')], 'th').isoCode, 'BR');
    expect(pick(const [Locale('en', 'US')], 'pt').isoCode, 'BR');
    expect(pick(const [Locale('pt', 'PT')], 'pt').isoCode, 'BR');
    expect(pick(const [Locale('en', 'US')], 'es').isoCode, 'MX');
    expect(pick(const [Locale('es', 'ES')], 'es').isoCode, 'MX');
    expect(pick(const [Locale('es')], 'es').isoCode, 'MX');
    expect(pick(const [Locale('es', 'AR')], 'en').isoCode, 'TH');
    expect(pick(const [Locale('en', 'US')], 'en').isoCode, 'TH');
    expect(pick(const [Locale('en')], 'th').isoCode, 'TH');
    expect(pick(const [], 'en').isoCode, 'TH');
  });

  // Sale-only countries (owner decision 2026-12-10): Google Play sells plans
  // there, but no verification SMS is sent.
  for (final entry in {
    '+679 912 3456': 'FJ',
    '+676 771 2345': 'TO',
    '+685 72 12345': 'WS',
    '+960 771 2345': 'MV',
    '+1 868 291 1234': 'TT',
    '+1 441 370 1234': 'BM',
    '+1 345 323 1234': 'KY',
    '+1 869 765 1234': 'KN',
    '+1 767 225 1234': 'DM',
    '+1 649 231 1234': 'TC',
    '+1 268 464 1234': 'AG',
    '+1 758 284 1234': 'LC',
    '+1 284 300 1234': 'VG',
    '+1 473 403 1234': 'GD',
  }.entries) {
    test('reads "${entry.key}" as sale-only ${entry.value}', () {
      final read = readPhoneVerificationInput(entry.key, thailandPhoneCountry);
      expect(read.e164, isNull);
      expect(read.unsupportedCountry, isTrue);
      expect(read.saleOnlyIsoCode, entry.value);
    });
  }

  test('sale-only countries are exactly the 14 islands and none is open', () {
    expect(phoneSaleOnlyCountryPrefixes.keys.toSet(), {
      'FJ', 'TO', 'WS', 'MV', 'TT', 'BM', 'KY', 'KN', 'DM', 'TC', 'AG', //
      'LC', 'VG', 'GD',
    });
    for (final iso in phoneSaleOnlyCountryPrefixes.keys) {
      expect(phoneVerificationCountryByIso(iso), isNull, reason: iso);
    }
    for (final prefix in phoneSaleOnlyCountryPrefixes.values) {
      for (final open in phoneVerificationCountries) {
        expect(
            open.internationalPrefixes
                .any((p) => p.startsWith(prefix) || prefix.startsWith(p)),
            isFalse,
            reason: '$prefix overlaps ${open.isoCode}');
      }
    }
  });

  test('closed countries and the open +1 zone are not sale-only', () {
    for (final input in ['+1 212 555 0123', '+44 7700 900123', '+673 712 3456']) {
      expect(readPhoneVerificationInput(input, thailandPhoneCountry)
          .saleOnlyIsoCode, isNull, reason: input);
    }
    final bahamas =
        readPhoneVerificationInput('+1 242 359 1234', thailandPhoneCountry);
    expect(bahamas.country?.isoCode, 'BS');
    expect(bahamas.saleOnlyIsoCode, isNull);
  });

  test('the device region names a sale-only country unless an open one comes first',
      () {
    expect(phoneSaleOnlyDeviceRegion(const [Locale('en', 'FJ')]), 'FJ');
    expect(phoneSaleOnlyDeviceRegion(const [Locale('en', 'tt')]), 'TT');
    expect(
        phoneSaleOnlyDeviceRegion(const [Locale('en', 'US'), Locale('en', 'MV')]),
        'MV');
    expect(
        phoneSaleOnlyDeviceRegion(const [Locale('en', 'AU'), Locale('en', 'FJ')]),
        isNull);
    expect(phoneSaleOnlyDeviceRegion(const [Locale('th', 'TH')]), isNull);
    expect(phoneSaleOnlyDeviceRegion(const [Locale('en')]), isNull);
    expect(phoneSaleOnlyDeviceRegion(const []), isNull);
    expect(isPhoneSaleOnlyCountry('gd'), isTrue);
    expect(isPhoneSaleOnlyCountry('TH'), isFalse);
    expect(isPhoneSaleOnlyCountry(null), isFalse);
  });

  group('sale-only countries in the picker (release review 2026-12-10)', () {
    test('are exactly the sale-only prefixes, in order, and none is open', () {
      expect(phoneSaleOnlyCountries.map((c) => c.isoCode).toList(),
          phoneSaleOnlyCountryPrefixes.keys.toList());
      for (final country in phoneSaleOnlyCountries) {
        expect(country.saleOnly, isTrue, reason: country.isoCode);
        expect(country.dialCode, phoneSaleOnlyCountryPrefixes[country.isoCode]);
        expect(phoneVerificationCountries, isNot(contains(country)));
        expect(phoneVerificationCountryByIso(country.isoCode), isNull);
        expect(isPhoneSaleOnlyCountry(country.isoCode), isTrue);
      }
      for (final open in phoneVerificationCountries) {
        expect(open.saleOnly, isFalse, reason: open.isoCode);
      }
    });

    test('name themselves in every selectable interface language', () {
      for (final country in phoneSaleOnlyCountries) {
        for (final language in ['th', 'en', 'vi', 'tl', 'fil']) {
          expect(country.nameFor(language).trim(), isNotEmpty,
              reason: '${country.isoCode} $language');
        }
        for (final language in ['ja', 'es', 'pt']) {
          expect(country.names[language]?.trim(), isNotEmpty,
              reason: '${country.isoCode} $language');
        }
        expect(RegExp(r'[\u3040-\u30ff\u4e00-\u9fff]')
                .hasMatch(country.nameFor('ja')),
            isTrue,
            reason: country.isoCode);
        expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(country.nameFor('th')),
            isTrue,
            reason: country.isoCode);
      }
      PhoneVerificationCountry saleOnly(String iso) =>
          phoneSaleOnlyCountries.singleWhere((c) => c.isoCode == iso);
      expect(saleOnly('FJ').nameFor('th'), 'ฟิจิ');
      expect(saleOnly('FJ').nameFor('es'), 'Fiyi');
      expect(saleOnly('TT').nameFor('vi'), 'Trinidad và Tobago');
      expect(saleOnly('KN').nameFor('pt'), 'São Cristóvão e Névis');
      expect(saleOnly('GD').nameFor('ja'), 'グレナダ');
      expect(saleOnly('VG').nameFor('en'), 'British Virgin Islands');
      expect(saleOnly('FJ').dialCodeText, '+679');
      expect(saleOnly('TT').dialCodeText, '+1 868');
    });

    test('a local number for a picked sale-only country never becomes an SMS',
        () {
      final fiji = phoneSaleOnlyCountries.first;
      for (final input in ['912 3456', '9123456', '', '0']) {
        final read = readPhoneVerificationInput(input, fiji);
        expect(read.e164, isNull, reason: input);
        expect(read.unsupportedCountry, isTrue, reason: input);
        expect(read.saleOnlyIsoCode, 'FJ', reason: input);
      }
      // A full number from an open country still wins over the picker.
      final thai = readPhoneVerificationInput('+66812345678', fiji);
      expect(thai.e164, '+66812345678');
      expect(thai.country, same(thailandPhoneCountry));
      expect(readPhoneVerificationInput('+1 868 291 1234', fiji).saleOnlyIsoCode,
          'TT');
    });
  });
}
