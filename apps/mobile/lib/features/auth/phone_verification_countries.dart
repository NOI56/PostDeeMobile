import 'dart:ui';

import '../../core/localization/postdee_ui_languages.dart';

/// A country whose mobile numbers can verify a Basic account, or a
/// sale-only country ([saleOnly]) that the picker lists without an SMS.
class PhoneVerificationCountry {
  PhoneVerificationCountry({
    required this.isoCode,
    required this.dialCode,
    required this.thaiName,
    required this.englishName,
    required this.vietnameseName,
    required this.filipinoName,
    required this.example,
    required String mobilePattern,
    required this.maxNationalDigits,
    this.trunkPrefix,
    this.areaCodes = const [],
    this.moreNames = const {},
    String? dialCodeLabel,
  })  : saleOnly = false,
        _dialCodeLabel = dialCodeLabel,
        _mobile = RegExp('^(?:$mobilePattern)\$');

  /// A country where Google Play sells plans but no verification SMS is
  /// sent ([phoneSaleOnlyCountryPrefixes]). It has no example number and no
  /// local number of it is ever accepted for an SMS.
  PhoneVerificationCountry.saleOnly({
    required this.isoCode,
    required this.dialCode,
    required this.thaiName,
    required this.englishName,
    required this.vietnameseName,
    required this.filipinoName,
    required this.moreNames,
  })  : saleOnly = true,
        maxNationalDigits = 15,
        example = '',
        trunkPrefix = null,
        areaCodes = const [],
        // A +1 area code reads as `1 868`, like the Bahamas' `1 242`.
        _dialCodeLabel = dialCode.length == 4 && dialCode.startsWith('1')
            ? '1 ${dialCode.substring(1)}'
            : null,
        _mobile = RegExp(r'(?!)');

  /// True for a sale-only country: choosing it shows the plans instead of
  /// sending a code.
  final bool saleOnly;

  /// ISO 3166-1 alpha-2 code, for example `TH`.
  final String isoCode;

  /// Country calling code without `+`, for example `66`. For a country that
  /// shares a calling code with others through a single area code (the
  /// Bahamas in the `+1` zone) this also holds that area code (`1242`), so a
  /// `+` number finds one country. A country with several area codes in a
  /// shared zone keeps the plain calling code here and lists them in
  /// [areaCodes] instead.
  final String dialCode;

  /// The area codes that make up this country inside a calling code it
  /// shares with other countries, when it has more than one (the Dominican
  /// Republic: `809`, `829` and `849` in the `+1` zone). Its national number
  /// then starts with one of them, and a `+` number from any other area code
  /// of the zone (the US or Canada) is not this country. Empty when
  /// [dialCode] alone identifies the country.
  final List<String> areaCodes;

  /// The digits after `+` that mark a number as this country's: [dialCode],
  /// or [dialCode] followed by each of [areaCodes].
  List<String> get internationalPrefixes => areaCodes.isEmpty
      ? [dialCode]
      : [for (final area in areaCodes) '$dialCode$area'];

  /// How the calling code is written for people, when the digits alone read
  /// badly (`1 242` for the Bahamas).
  final String? _dialCodeLabel;

  /// The calling code as shown on screen, for example `+66` or `+1 242`.
  String get dialCodeText => '+${_dialCodeLabel ?? dialCode}';

  final String thaiName;
  final String englishName;
  final String vietnameseName;
  final String filipinoName;

  /// The country's name in further interface languages, keyed by canonical
  /// language code (for example `ja`). A language with no entry shows the
  /// English name; see `docs/ADDING_A_UI_LANGUAGE.md`.
  final Map<String, String> moreNames;

  /// The name per interface language (canonical codes).
  Map<String, String> get names => {
        'th': thaiName,
        'en': englishName,
        'vi': vietnameseName,
        'tl': filipinoName,
        ...moreNames,
      };

  /// A mobile number as it is dialled inside the country; the field hint.
  final String example;

  /// The digits dropped from a locally typed number before the country code
  /// goes in front (`0` in most of the region; the area code `242` in the
  /// Bahamas, whose [dialCode] already holds it; the long-distance `1` in the
  /// Dominican Republic). Null where local numbers have none.
  final String? trunkPrefix;

  /// Upper bound of the mobile pattern, excluding any dial or trunk prefix.
  final int maxNationalDigits;

  /// Matches the national significant number of a mobile line, that is the
  /// digits after the country code. Kept loose on purpose: the SMS provider
  /// does the final check, this only catches typing mistakes early.
  final RegExp _mobile;

  bool acceptsNationalNumber(String digits) => _mobile.hasMatch(digits);

  String nameFor(String languageCode) =>
      names[postDeeCanonicalLanguageCode(languageCode)] ?? englishName;
}

/// Countries whose phone numbers may receive the verification SMS.
///
/// Launch scope: Thailand and the other ASEAN member states (owner decision
/// 2026-11-13), Australia and New Zealand (owner decision 2026-11-28), and
/// the United Arab Emirates, Qatar, Kuwait and Sri Lanka (owner decision
/// 2026-11-29), Japan (owner decision 2026-12-03), and Hong Kong, the
/// Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New Guinea and
/// Belize (owner decision 2026-12-03), and Mexico, Colombia, Chile, the
/// Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia,
/// Paraguay, Ecuador, Nicaragua and Brazil (owner decision 2026-12-09).
/// Brunei and Timor-Leste were closed on 2026-12-04 because Google Play
/// cannot sell subscriptions there (owner rule: no verification SMS where
/// plans cannot be bought). Thailand is first because it is the starting
/// market; the later countries follow the ASEAN group in the order they were
/// opened.
/// Firebase Authentication's SMS region policy must allow the same list
/// (see FIREBASE_SETUP.md); open or close a country in both places together.
final thailandPhoneCountry = PhoneVerificationCountry(
  isoCode: 'TH',
  dialCode: '66',
  thaiName: 'ไทย',
  englishName: 'Thailand',
  vietnameseName: 'Thái Lan',
  filipinoName: 'Thailand',
  moreNames: const {'ja': 'タイ', 'es': 'Tailandia', 'pt': 'Tailândia'},
  example: '0812345678',
  mobilePattern: r'[689]\d{8}',
  maxNationalDigits: 9,
  trunkPrefix: '0',
);

final List<PhoneVerificationCountry> phoneVerificationCountries =
    List.unmodifiable([
  thailandPhoneCountry,
  PhoneVerificationCountry(
    isoCode: 'KH',
    dialCode: '855',
    thaiName: 'กัมพูชา',
    englishName: 'Cambodia',
    vietnameseName: 'Campuchia',
    filipinoName: 'Cambodia',
    moreNames: const {
      'ja': 'カンボジア',
      'es': 'Camboya',
      'pt': 'Camboja',
    },
    example: '012345678',
    mobilePattern: r'[1-9]\d{7,8}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'ID',
    dialCode: '62',
    thaiName: 'อินโดนีเซีย',
    englishName: 'Indonesia',
    vietnameseName: 'Indonesia',
    filipinoName: 'Indonesia',
    moreNames: const {
      'ja': 'インドネシア',
      'es': 'Indonesia',
      'pt': 'Indonésia',
    },
    example: '081234567890',
    mobilePattern: r'8\d{8,11}',
    maxNationalDigits: 12,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'LA',
    dialCode: '856',
    thaiName: 'ลาว',
    englishName: 'Laos',
    vietnameseName: 'Lào',
    filipinoName: 'Laos',
    moreNames: const {
      'ja': 'ラオス',
      'es': 'Laos',
      'pt': 'Laos',
    },
    example: '02012345678',
    mobilePattern: r'[23]0\d{7,8}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'MY',
    dialCode: '60',
    thaiName: 'มาเลเซีย',
    englishName: 'Malaysia',
    vietnameseName: 'Malaysia',
    filipinoName: 'Malaysia',
    moreNames: const {
      'ja': 'マレーシア',
      'es': 'Malasia',
      'pt': 'Malásia',
    },
    example: '0123456789',
    mobilePattern: r'1\d{8,9}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'MM',
    dialCode: '95',
    thaiName: 'เมียนมา',
    englishName: 'Myanmar',
    vietnameseName: 'Myanmar',
    filipinoName: 'Myanmar',
    moreNames: const {
      'ja': 'ミャンマー',
      'es': 'Myanmar',
      'pt': 'Mianmar',
    },
    example: '0912345678',
    mobilePattern: r'9\d{7,9}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'PH',
    dialCode: '63',
    thaiName: 'ฟิลิปปินส์',
    englishName: 'Philippines',
    vietnameseName: 'Philippines',
    filipinoName: 'Pilipinas',
    moreNames: const {
      'ja': 'フィリピン',
      'es': 'Filipinas',
      'pt': 'Filipinas',
    },
    example: '09171234567',
    mobilePattern: r'9\d{9}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'SG',
    dialCode: '65',
    thaiName: 'สิงคโปร์',
    englishName: 'Singapore',
    vietnameseName: 'Singapore',
    filipinoName: 'Singapore',
    moreNames: const {
      'ja': 'シンガポール',
      'es': 'Singapur',
      'pt': 'Singapura',
    },
    example: '81234567',
    mobilePattern: r'[89]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'VN',
    dialCode: '84',
    thaiName: 'เวียดนาม',
    englishName: 'Vietnam',
    vietnameseName: 'Việt Nam',
    filipinoName: 'Vietnam',
    moreNames: const {
      'ja': 'ベトナム',
      'es': 'Vietnam',
      'pt': 'Vietnã',
    },
    example: '0912345678',
    mobilePattern: r'[35789]\d{8}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'AU',
    dialCode: '61',
    thaiName: 'ออสเตรเลีย',
    englishName: 'Australia',
    vietnameseName: 'Úc',
    filipinoName: 'Australia',
    moreNames: const {
      'ja': 'オーストラリア',
      'es': 'Australia',
      'pt': 'Austrália',
    },
    example: '0412345678',
    mobilePattern: r'4\d{8}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'NZ',
    dialCode: '64',
    thaiName: 'นิวซีแลนด์',
    englishName: 'New Zealand',
    vietnameseName: 'New Zealand',
    filipinoName: 'New Zealand',
    moreNames: const {
      'ja': 'ニュージーランド',
      'es': 'Nueva Zelanda',
      'pt': 'Nova Zelândia',
    },
    example: '0211234567',
    mobilePattern: r'2\d{7,9}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'AE',
    dialCode: '971',
    thaiName: 'สหรัฐอาหรับเอมิเรตส์',
    englishName: 'United Arab Emirates',
    vietnameseName: 'Các Tiểu vương quốc Ả Rập Thống nhất',
    filipinoName: 'United Arab Emirates',
    moreNames: const {
      'ja': 'アラブ首長国連邦',
      'es': 'Emiratos Árabes Unidos',
      'pt': 'Emirados Árabes Unidos',
    },
    example: '0501234567',
    mobilePattern: r'5[024568]\d{7}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'QA',
    dialCode: '974',
    thaiName: 'กาตาร์',
    englishName: 'Qatar',
    vietnameseName: 'Qatar',
    filipinoName: 'Qatar',
    moreNames: const {
      'ja': 'カタール',
      'es': 'Catar',
      'pt': 'Catar',
    },
    example: '33123456',
    mobilePattern: r'[3567]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'KW',
    dialCode: '965',
    thaiName: 'คูเวต',
    englishName: 'Kuwait',
    vietnameseName: 'Kuwait',
    filipinoName: 'Kuwait',
    moreNames: const {
      'ja': 'クウェート',
      'es': 'Kuwait',
      'pt': 'Kuwait',
    },
    example: '50012345',
    mobilePattern: r'(?:41|[569]\d)\d{6}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'LK',
    dialCode: '94',
    thaiName: 'ศรีลังกา',
    englishName: 'Sri Lanka',
    vietnameseName: 'Sri Lanka',
    filipinoName: 'Sri Lanka',
    moreNames: const {
      'ja': 'スリランカ',
      'es': 'Sri Lanka',
      'pt': 'Sri Lanka',
    },
    example: '0712345678',
    mobilePattern: r'7[0-8]\d{7}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'JP',
    dialCode: '81',
    thaiName: 'ญี่ปุ่น',
    englishName: 'Japan',
    vietnameseName: 'Nhật Bản',
    filipinoName: 'Japan',
    moreNames: const {
      'ja': '日本',
      'es': 'Japón',
      'pt': 'Japão',
    },
    example: '09012345678',
    // Mobile lines are 070, 080 and 090 followed by eight digits.
    mobilePattern: r'[789]0\d{8}',
    maxNationalDigits: 10,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'HK',
    dialCode: '852',
    thaiName: 'ฮ่องกง',
    englishName: 'Hong Kong',
    vietnameseName: 'Hồng Kông',
    filipinoName: 'Hong Kong',
    moreNames: const {
      'ja': '香港',
      'es': 'Hong Kong',
      'pt': 'Hong Kong',
    },
    example: '51234567',
    // Eight digits; mobile lines start with 4 to 9 (landlines with 2 or 3).
    mobilePattern: r'[4-9]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'BS',
    // The Bahamas share +1 with North America, so the area code 242 is part
    // of the code here: a + number from the US or Canada stays closed.
    dialCode: '1242',
    dialCodeLabel: '1 242',
    thaiName: 'บาฮามาส',
    englishName: 'Bahamas',
    vietnameseName: 'Bahamas',
    filipinoName: 'Bahamas',
    moreNames: const {
      'ja': 'バハマ',
      'es': 'Bahamas',
      'pt': 'Bahamas',
    },
    example: '3591234',
    // Seven-digit local number after 242; the first digit is never 0 or 1.
    mobilePattern: r'[2-9]\d{6}',
    maxNationalDigits: 7,
    // Numbers are often written with the area code (242-359-1234); no
    // exchange starts with 242, so dropping it is safe.
    trunkPrefix: '242',
  ),
  PhoneVerificationCountry(
    isoCode: 'SB',
    dialCode: '677',
    thaiName: 'หมู่เกาะโซโลมอน',
    englishName: 'Solomon Islands',
    vietnameseName: 'Quần đảo Solomon',
    filipinoName: 'Solomon Islands',
    moreNames: const {
      'ja': 'ソロモン諸島',
      'es': 'Islas Salomón',
      'pt': 'Ilhas Salomão',
    },
    example: '7412345',
    mobilePattern: r'[78]\d{6}',
    maxNationalDigits: 7,
  ),
  PhoneVerificationCountry(
    isoCode: 'VU',
    dialCode: '678',
    thaiName: 'วานูอาตู',
    englishName: 'Vanuatu',
    vietnameseName: 'Vanuatu',
    filipinoName: 'Vanuatu',
    moreNames: const {
      'ja': 'バヌアツ',
      'es': 'Vanuatu',
      'pt': 'Vanuatu',
    },
    example: '5912345',
    mobilePattern: r'[57]\d{6}',
    maxNationalDigits: 7,
  ),
  PhoneVerificationCountry(
    isoCode: 'FM',
    dialCode: '691',
    thaiName: 'ไมโครนีเซีย',
    englishName: 'Micronesia',
    vietnameseName: 'Micronesia',
    filipinoName: 'Micronesia',
    moreNames: const {
      'ja': 'ミクロネシア連邦',
      'es': 'Micronesia',
      'pt': 'Micronésia',
    },
    example: '9201234',
    mobilePattern: r'9\d{6}',
    maxNationalDigits: 7,
  ),
  PhoneVerificationCountry(
    isoCode: 'PG',
    dialCode: '675',
    thaiName: 'ปาปัวนิวกินี',
    englishName: 'Papua New Guinea',
    vietnameseName: 'Papua New Guinea',
    filipinoName: 'Papua New Guinea',
    moreNames: const {
      'ja': 'パプアニューギニア',
      'es': 'Papúa Nueva Guinea',
      'pt': 'Papua-Nova Guiné',
    },
    example: '70123456',
    // Mobile lines moved to eight digits starting with 7 in 2014.
    mobilePattern: r'7\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'BZ',
    dialCode: '501',
    thaiName: 'เบลีซ',
    englishName: 'Belize',
    vietnameseName: 'Belize',
    filipinoName: 'Belize',
    moreNames: const {
      'ja': 'ベリーズ',
      'es': 'Belice',
      'pt': 'Belize',
    },
    example: '6221234',
    mobilePattern: r'6\d{6}',
    maxNationalDigits: 7,
  ),
  PhoneVerificationCountry(
    isoCode: 'MX',
    dialCode: '52',
    thaiName: 'เม็กซิโก',
    englishName: 'Mexico',
    vietnameseName: 'Mexico',
    filipinoName: 'Mexico',
    moreNames: const {
      'ja': 'メキシコ',
      'es': 'México',
      'pt': 'México',
    },
    example: '5512345678',
    // Ten digits for every line since 2019 (area code first, never 0 or 1);
    // the old 01/044/045 prefixes and the 1 after +52 are gone. Mobile and
    // fixed lines are not told apart by their digits.
    mobilePattern: r'[2-9]\d{9}',
    maxNationalDigits: 10,
  ),
  PhoneVerificationCountry(
    isoCode: 'CO',
    dialCode: '57',
    thaiName: 'โคลอมเบีย',
    englishName: 'Colombia',
    vietnameseName: 'Colombia',
    filipinoName: 'Colombia',
    moreNames: const {
      'ja': 'コロンビア',
      'es': 'Colombia',
      'pt': 'Colômbia',
    },
    example: '3211234567',
    // Mobile lines are ten digits starting with 3 (fixed lines with 60).
    mobilePattern: r'3\d{9}',
    maxNationalDigits: 10,
  ),
  PhoneVerificationCountry(
    isoCode: 'CL',
    dialCode: '56',
    thaiName: 'ชิลี',
    englishName: 'Chile',
    vietnameseName: 'Chile',
    filipinoName: 'Chile',
    moreNames: const {
      'ja': 'チリ',
      'es': 'Chile',
      'pt': 'Chile',
    },
    example: '912345678',
    // Every number has nine digits since 2016; mobile lines start with 9.
    mobilePattern: r'9\d{8}',
    maxNationalDigits: 9,
  ),
  PhoneVerificationCountry(
    isoCode: 'DO',
    // The Dominican Republic shares +1 with North America through three
    // area codes, so a + number counts only with one of them: a number from
    // the US or Canada stays closed.
    dialCode: '1',
    areaCodes: const ['809', '829', '849'],
    thaiName: 'สาธารณรัฐโดมินิกัน',
    englishName: 'Dominican Republic',
    vietnameseName: 'Cộng hòa Dominica',
    filipinoName: 'Dominican Republic',
    moreNames: const {
      'ja': 'ドミニカ共和国',
      'es': 'República Dominicana',
      'pt': 'República Dominicana',
    },
    example: '8092345678',
    // Ten digits, always dialled with the area code: 809, 829 or 849, then a
    // seven-digit number whose first digit is never 0 or 1. Mobile and fixed
    // lines share the area codes.
    mobilePattern: r'8[024]9[2-9]\d{6}',
    maxNationalDigits: 10,
    // Some people put the long-distance 1 in front (1 809 234 5678).
    trunkPrefix: '1',
  ),
  PhoneVerificationCountry(
    isoCode: 'PA',
    dialCode: '507',
    thaiName: 'ปานามา',
    englishName: 'Panama',
    vietnameseName: 'Panama',
    filipinoName: 'Panama',
    moreNames: const {
      'ja': 'パナマ',
      'es': 'Panamá',
      'pt': 'Panamá',
    },
    example: '61234567',
    // Mobile lines are eight digits starting with 6 (fixed lines seven).
    mobilePattern: r'6\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'GT',
    dialCode: '502',
    thaiName: 'กัวเตมาลา',
    englishName: 'Guatemala',
    vietnameseName: 'Guatemala',
    filipinoName: 'Guatemala',
    moreNames: const {
      'ja': 'グアテマラ',
      'es': 'Guatemala',
      'pt': 'Guatemala',
    },
    example: '51234567',
    // Eight digits; mobile lines start with 3, 4 or 5 (fixed lines 2, 6, 7).
    mobilePattern: r'[345]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'HN',
    dialCode: '504',
    thaiName: 'ฮอนดูรัส',
    englishName: 'Honduras',
    vietnameseName: 'Honduras',
    filipinoName: 'Honduras',
    moreNames: const {
      'ja': 'ホンジュラス',
      'es': 'Honduras',
      'pt': 'Honduras',
    },
    example: '91234567',
    // Eight digits; mobile lines start with 3, 7, 8 or 9 (fixed lines 2).
    mobilePattern: r'[3789]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'SV',
    dialCode: '503',
    thaiName: 'เอลซัลวาดอร์',
    englishName: 'El Salvador',
    vietnameseName: 'El Salvador',
    filipinoName: 'El Salvador',
    moreNames: const {
      'ja': 'エルサルバドル',
      'es': 'El Salvador',
      'pt': 'El Salvador',
    },
    example: '70123456',
    // Eight digits; mobile lines start with 6 or 7 (fixed lines 2).
    mobilePattern: r'[67]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'BO',
    dialCode: '591',
    thaiName: 'โบลิเวีย',
    englishName: 'Bolivia',
    vietnameseName: 'Bolivia',
    filipinoName: 'Bolivia',
    moreNames: const {
      'ja': 'ボリビア',
      'es': 'Bolivia',
      'pt': 'Bolívia',
    },
    example: '71234567',
    // Eight digits; mobile lines start with 6 or 7 (fixed lines 2, 3, 4).
    mobilePattern: r'[67]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'PY',
    dialCode: '595',
    thaiName: 'ปารากวัย',
    englishName: 'Paraguay',
    vietnameseName: 'Paraguay',
    filipinoName: 'Paraguay',
    moreNames: const {
      'ja': 'パラグアイ',
      'es': 'Paraguay',
      'pt': 'Paraguai',
    },
    example: '0981123456',
    // Mobile lines are nine digits starting with 9, written locally as 09...
    mobilePattern: r'9\d{8}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'EC',
    dialCode: '593',
    thaiName: 'เอกวาดอร์',
    englishName: 'Ecuador',
    vietnameseName: 'Ecuador',
    filipinoName: 'Ecuador',
    moreNames: const {
      'ja': 'エクアドル',
      'es': 'Ecuador',
      'pt': 'Equador',
    },
    example: '0991234567',
    // Mobile lines are nine digits starting with 9, written locally as 09...
    mobilePattern: r'9\d{8}',
    maxNationalDigits: 9,
    trunkPrefix: '0',
  ),
  PhoneVerificationCountry(
    isoCode: 'NI',
    dialCode: '505',
    thaiName: 'นิการากัว',
    englishName: 'Nicaragua',
    vietnameseName: 'Nicaragua',
    filipinoName: 'Nicaragua',
    moreNames: const {
      'ja': 'ニカラグア',
      'es': 'Nicaragua',
      'pt': 'Nicarágua',
    },
    example: '81234567',
    // Eight digits; mobile lines start with 5, 7 or 8 (fixed lines 2).
    mobilePattern: r'[578]\d{7}',
    maxNationalDigits: 8,
  ),
  PhoneVerificationCountry(
    isoCode: 'BR',
    dialCode: '55',
    thaiName: 'บราซิล',
    englishName: 'Brazil',
    vietnameseName: 'Brazil',
    filipinoName: 'Brazil',
    moreNames: const {
      'ja': 'ブラジル',
      'es': 'Brasil',
      'pt': 'Brasil',
    },
    example: '11912345678',
    // Eleven digits: a two-digit area code (no 0 in it), then 9 and eight
    // digits. Fixed lines have eight digits after the area code.
    mobilePattern: r'[1-9]{2}9\d{8}',
    maxNationalDigits: 11,
    // Some people write the long-distance 0 in front of the area code.
    trunkPrefix: '0',
  ),
]);

PhoneVerificationCountry? phoneVerificationCountryByIso(String? isoCode) {
  if (isoCode == null) return null;
  final code = isoCode.toUpperCase();
  for (final country in phoneVerificationCountries) {
    if (country.isoCode == code) return country;
  }
  return null;
}

/// Countries where Google Play sells PostDee plans but PostDee sends no
/// verification SMS (owner decision 2026-12-10): fake-SMS fraud risk is high
/// there, so the free plan's welcome credits, which need a verified number,
/// are not offered. Plans need no phone number and work as usual. Keys are
/// ISO codes; values are the international prefixes (the country code, plus
/// the area code for numbers that share +1). Keep this in step with the Play
/// availability recorded in `docs/PRODUCTION.md`; a country that opens for
/// SMS moves to [phoneVerificationCountries] and the Firebase SMS policy.
const phoneSaleOnlyCountryPrefixes = <String, String>{
  'FJ': '679', // Fiji
  'TO': '676', // Tonga
  'WS': '685', // Samoa
  'MV': '960', // Maldives
  'TT': '1868', // Trinidad and Tobago
  'BM': '1441', // Bermuda
  'KY': '1345', // Cayman Islands
  'KN': '1869', // Saint Kitts and Nevis
  'DM': '1767', // Dominica
  'TC': '1649', // Turks and Caicos Islands
  'AG': '1268', // Antigua and Barbuda
  'LC': '1758', // Saint Lucia
  'VG': '1284', // British Virgin Islands
  'GD': '1473', // Grenada
};

/// The sale-only countries as the country picker lists them, after the open
/// ones and under their own label, in the order of
/// [phoneSaleOnlyCountryPrefixes] (release review 2026-12-10: a seller whose
/// phone is set to another region could not find their country).
final List<PhoneVerificationCountry> phoneSaleOnlyCountries =
    List.unmodifiable([
  _saleOnlyCountry('FJ', 'ฟิจิ', 'Fiji', 'Fiji', 'Fiji',
      ja: 'フィジー', es: 'Fiyi', pt: 'Fiji'),
  _saleOnlyCountry('TO', 'ตองกา', 'Tonga', 'Tonga', 'Tonga',
      ja: 'トンガ', es: 'Tonga', pt: 'Tonga'),
  _saleOnlyCountry('WS', 'ซามัว', 'Samoa', 'Samoa', 'Samoa',
      ja: 'サモア', es: 'Samoa', pt: 'Samoa'),
  _saleOnlyCountry('MV', 'มัลดีฟส์', 'Maldives', 'Maldives', 'Maldives',
      ja: 'モルディブ', es: 'Maldivas', pt: 'Maldivas'),
  _saleOnlyCountry('TT', 'ตรินิแดดและโตเบโก', 'Trinidad and Tobago',
      'Trinidad và Tobago', 'Trinidad and Tobago',
      ja: 'トリニダード・トバゴ', es: 'Trinidad y Tobago', pt: 'Trinidad e Tobago'),
  _saleOnlyCountry('BM', 'เบอร์มิวดา', 'Bermuda', 'Bermuda', 'Bermuda',
      ja: 'バミューダ', es: 'Bermudas', pt: 'Bermudas'),
  _saleOnlyCountry('KY', 'หมู่เกาะเคย์แมน', 'Cayman Islands',
      'Quần đảo Cayman', 'Cayman Islands',
      ja: 'ケイマン諸島', es: 'Islas Caimán', pt: 'Ilhas Cayman'),
  _saleOnlyCountry('KN', 'เซนต์คิตส์และเนวิส', 'Saint Kitts and Nevis',
      'Saint Kitts và Nevis', 'Saint Kitts and Nevis',
      ja: 'セントクリストファー・ネービス',
      es: 'San Cristóbal y Nieves',
      pt: 'São Cristóvão e Névis'),
  _saleOnlyCountry('DM', 'โดมินิกา', 'Dominica', 'Dominica', 'Dominica',
      ja: 'ドミニカ国', es: 'Dominica', pt: 'Dominica'),
  _saleOnlyCountry('TC', 'หมู่เกาะเติกส์และหมู่เกาะเคคอส',
      'Turks and Caicos Islands', 'Quần đảo Turks và Caicos',
      'Turks and Caicos Islands',
      ja: 'タークス・カイコス諸島',
      es: 'Islas Turcas y Caicos',
      pt: 'Ilhas Turcas e Caicos'),
  _saleOnlyCountry('AG', 'แอนติกาและบาร์บูดา', 'Antigua and Barbuda',
      'Antigua và Barbuda', 'Antigua and Barbuda',
      ja: 'アンティグア・バーブーダ', es: 'Antigua y Barbuda', pt: 'Antígua e Barbuda'),
  _saleOnlyCountry('LC', 'เซนต์ลูเซีย', 'Saint Lucia', 'Saint Lucia',
      'Saint Lucia',
      ja: 'セントルシア', es: 'Santa Lucía', pt: 'Santa Lúcia'),
  _saleOnlyCountry('VG', 'หมู่เกาะบริติชเวอร์จิน', 'British Virgin Islands',
      'Quần đảo Virgin thuộc Anh', 'British Virgin Islands',
      ja: '英領ヴァージン諸島',
      es: 'Islas Vírgenes Británicas',
      pt: 'Ilhas Virgens Britânicas'),
  _saleOnlyCountry('GD', 'เกรเนดา', 'Grenada', 'Grenada', 'Grenada',
      ja: 'グレナダ', es: 'Granada', pt: 'Granada'),
]);

/// The names are the ones the legal summaries use for these countries.
PhoneVerificationCountry _saleOnlyCountry(
  String isoCode,
  String thai,
  String english,
  String vietnamese,
  String filipino, {
  required String ja,
  required String es,
  required String pt,
}) =>
    PhoneVerificationCountry.saleOnly(
      isoCode: isoCode,
      dialCode: phoneSaleOnlyCountryPrefixes[isoCode]!,
      thaiName: thai,
      englishName: english,
      vietnameseName: vietnamese,
      filipinoName: filipino,
      moreNames: {'ja': ja, 'es': es, 'pt': pt},
    );

/// Whether [isoCode] is a sale-only country ([phoneSaleOnlyCountryPrefixes]).
bool isPhoneSaleOnlyCountry(String? isoCode) =>
    isoCode != null &&
    phoneSaleOnlyCountryPrefixes.containsKey(isoCode.toUpperCase());

/// The sale-only country the device region points to, or null. As for the
/// picker's default, the first device region that is open or sale-only
/// decides: an open region first means the seller can verify there.
String? phoneSaleOnlyDeviceRegion(Iterable<Locale> deviceLocales) {
  for (final locale in deviceLocales) {
    final code = locale.countryCode?.toUpperCase();
    if (code == null || code.isEmpty) continue;
    if (phoneVerificationCountryByIso(code) != null) return null;
    if (isPhoneSaleOnlyCountry(code)) return code;
  }
  return null;
}

/// The country the picker starts on before the seller chooses one: the first
/// device region that is open, then the interface language (Vietnamese ->
/// Vietnam, Filipino -> Philippines, Japanese -> Japan, Portuguese -> Brazil,
/// Spanish -> Mexico), then Thailand as the starting market.
PhoneVerificationCountry defaultPhoneVerificationCountry({
  required Iterable<Locale> deviceLocales,
  required String languageCode,
}) {
  for (final locale in deviceLocales) {
    final country = phoneVerificationCountryByIso(locale.countryCode);
    if (country != null) return country;
  }
  return switch (languageCode) {
        'vi' => phoneVerificationCountryByIso('VN'),
        'tl' || 'fil' => phoneVerificationCountryByIso('PH'),
        'ja' => phoneVerificationCountryByIso('JP'),
        'pt' => phoneVerificationCountryByIso('BR'),
        'es' => phoneVerificationCountryByIso('MX'),
        _ => null,
      } ??
      thailandPhoneCountry;
}

/// The result of reading what the seller typed in the phone field.
class PhoneVerificationInput {
  const PhoneVerificationInput._({
    this.e164,
    this.country,
    this.unsupportedCountry = false,
    this.saleOnlyIsoCode,
  });

  /// The number in E.164 form (`+66812345678`), or null when it cannot be sent.
  final String? e164;

  /// The country the number belongs to. A typed `+` code wins over the
  /// selected country.
  final PhoneVerificationCountry? country;

  /// True when the number starts with `+` and a country code that is not
  /// open for SMS, sale-only countries included, or when a sale-only country
  /// is picked.
  final bool unsupportedCountry;

  /// The sale-only country ([phoneSaleOnlyCountryPrefixes]) a `+` number
  /// belongs to, or the picked sale-only country for any other input: plans
  /// are sold there, but no verification SMS is sent.
  final String? saleOnlyIsoCode;
}

final _separators = RegExp(r'[\s\-().]');
final _digits = RegExp(r'^\d+$');

PhoneVerificationCountry? _internationalCountry(String digits) {
  for (final country in phoneVerificationCountries) {
    if (country.internationalPrefixes.any(digits.startsWith)) return country;
  }
  return null;
}

/// Length check while typing. Keep partial prefixes and separators editable.
/// Complete numbers still have to pass [readPhoneVerificationInput].
bool phoneNumberFits(String input, PhoneVerificationCountry selected) {
  final compact = input.replaceAll(_separators, '');
  if (compact.startsWith('+')) {
    final digits = compact.substring(1);
    final country = _internationalCountry(digits);
    if (country == null) return digits.length <= 15;
    return digits.length <= country.dialCode.length + country.maxNationalDigits;
  }
  final trunk = selected.trunkPrefix;
  final prefixLength =
      trunk != null && compact.startsWith(trunk) ? trunk.length : 0;
  return compact.length <= prefixLength + selected.maxNationalDigits;
}

/// Reads a local number for [selected], or any `+` number from an open
/// country. Only the format is checked; the SMS provider verifies the line.
/// A sale-only [selected] country never yields a number to text.
PhoneVerificationInput readPhoneVerificationInput(
  String input,
  PhoneVerificationCountry selected,
) {
  final compact = input.trim().replaceAll(_separators, '');
  if (compact.startsWith('+')) {
    final digits = compact.substring(1);
    if (!_digits.hasMatch(digits)) return const PhoneVerificationInput._();
    final country = _internationalCountry(digits);
    if (country == null) {
      String? saleOnly;
      for (final entry in phoneSaleOnlyCountryPrefixes.entries) {
        if (digits.startsWith(entry.value)) {
          saleOnly = entry.key;
          break;
        }
      }
      return PhoneVerificationInput._(
          unsupportedCountry: true, saleOnlyIsoCode: saleOnly);
    }
    final national = digits.substring(country.dialCode.length);
    return country.acceptsNationalNumber(national)
        ? PhoneVerificationInput._(e164: '+$digits', country: country)
        : PhoneVerificationInput._(country: country);
  }
  if (selected.saleOnly) {
    return PhoneVerificationInput._(
        unsupportedCountry: true, saleOnlyIsoCode: selected.isoCode);
  }
  if (!_digits.hasMatch(compact)) return const PhoneVerificationInput._();
  final trunk = selected.trunkPrefix;
  final national = trunk != null && compact.startsWith(trunk)
      ? compact.substring(trunk.length)
      : compact;
  return selected.acceptsNationalNumber(national)
      ? PhoneVerificationInput._(
          e164: '+${selected.dialCode}$national', country: selected)
      : PhoneVerificationInput._(country: selected);
}
