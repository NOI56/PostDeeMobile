import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/postdee_layout.dart';
import '../motion/postdee_press_feedback.dart';

class AppTheme {
  const AppTheme._();

  static const accent = Color(0xFF0E9F6E);
  // White action labels need a deeper green than decorative brand marks.
  static const actionBackground = Color(0xFF087F5B);
  static const accentCyan = Color(0xFF36D6A0);
  static const accentPink = Color(0xFFF59E0B);
  static const success = Color(0xFF0E9F6E);

  // Fixed light-on-dark foreground colors for surfaces that stay dark in both
  // themes (e.g. the video preview placeholder). Content there must not inherit
  // the theme text colors, which flip to dark-on-light and vanish in light mode.
  static const onDarkPrimary = Color(0xFFF5F5F5);
  static const onDarkSecondary = Color(0xFFA7AABD);

  // Deeper "ink" shades of the brand colors used for light mode. The vivid
  // brand hues are tuned for dark surfaces and wash out as text/icons on white,
  // so [accentCyanInk] etc. fade to these in light mode (see the getters below).
  static const _accentCyanInkLight = Color(0xFF076749);
  static const _accentPinkInkLight = Color(0xFFC2410C);
  static const _successInkLight = Color(0xFF076749);

  // Corner radius scale. Screens pick one of these three instead of inventing
  // a new value, so cards, buttons and chips read as one family.
  static const radiusSm = 8.0; // thumbnails, small tags, inline chips
  static const radiusMd = 12.0; // buttons, inputs, tiles, list rows
  static const radiusLg = 16.0; // cards, sheets, grouped lists
  static const cardRadius = radiusLg;
  static const tileRadius = radiusMd;
  static const pillRadius = 999.0;

  // Type scale. Six sizes and three weights (400/600/700) cover every
  // screen; prefer these getters over ad-hoc TextStyle(fontSize: ...).
  static const fontTitle = 24.0; // screen titles on tab screens
  static const fontHeading = 17.0; // section headings, pushed-screen titles
  static const fontBody = 15.0; // primary row text, buttons
  static const fontLabel = 13.0; // secondary row text, helper lines
  static const fontCaption = 12.0; // metadata, timestamps, badges
  static const fontMicro = 11.0; // tight badges and counters only
  // Button labels keep Material's label size so all buttons match.
  static const fontButton = 14.0;

  // App font stack. Every theme text style starts from it.
  static const fontFamily = 'Anuphan';
  static const fontFamilyFallback = <String>[
    'Prompt',
    'Noto Sans Thai',
    'NotoSansThai',
    'Segoe UI',
    'Roboto',
    'sans-serif',
  ];

  /// A text style that carries the app font.
  ///
  /// Use it where a style replaces the theme text instead of merging with it,
  /// such as `ButtonStyle.textStyle` or `DefaultTextStyle(style: ...)`. A bare
  /// `TextStyle` there has no font family, so the label falls back to the
  /// system font and stops matching the rest of the app.
  static TextStyle uiFont({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );

  static TextStyle get screenTitle => TextStyle(
        fontSize: fontTitle,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: textPrimary,
      );
  static TextStyle get sectionTitle => TextStyle(
        fontSize: fontHeading,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: textPrimary,
      );
  static TextStyle get bodyText => TextStyle(
        fontSize: fontBody,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: textPrimary,
      );
  static TextStyle get bodyStrong => TextStyle(
        fontSize: fontBody,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: textPrimary,
      );
  static TextStyle get labelText => TextStyle(
        fontSize: fontLabel,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: textSecondary,
      );
  static TextStyle get captionText => TextStyle(
        fontSize: fontCaption,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: textMuted,
      );

  // Every primary/secondary button shares this height and shape.
  static const buttonMinHeight = 48.0;
  static const _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusMd)),
  );

  // Shared spacing scale — use these instead of ad-hoc numbers so every
  // screen keeps the same vertical/horizontal rhythm.
  static const spaceXs = 4.0;
  static const spaceSm = 8.0;
  static const spaceMd = 12.0;
  static const spaceLg = 16.0;
  static const spaceXl = 24.0;

  // Standard outer padding for scrollable screen bodies. Keeps a consistent
  // gutter; screens with a floating action area can add extra bottom inset.
  static const screenPadding =
      EdgeInsets.fromLTRB(spaceLg, spaceMd, spaceLg, spaceXl);

  // The capsule nav floats over tab content (extendBody), so tab screens must
  // reserve bottom space for their scroll views to clear it. The nav row is
  // navBarHeight tall and sits on top of the system navigation inset.
  static const navBarHeight = 84.0;
  static const navClearanceGap = 8.0;
  // The clearance with gesture navigation (inset up to 24); also the minimum.
  static const navOverlap = 116.0;
  static const tabScreenPadding =
      EdgeInsets.fromLTRB(spaceLg, spaceMd, spaceLg, navOverlap);

  /// Bottom space a tab screen reserves so its last row and bottom actions
  /// stay above the floating nav. Inside the shell's extendBody Scaffold the
  /// body's bottom padding is the nav's real height (navBarHeight plus the
  /// system navigation inset), which is taller with 3-button navigation
  /// (about 48) than with gestures; a fixed [navOverlap] left the end of each
  /// tab under the nav on those phones.
  ///
  /// The wide web shell has a sidebar instead of the floating nav and says so
  /// through [PostDeeNavClearanceScope]; there the clearance is only the
  /// normal bottom gutter. Android and iOS never place that scope.
  static double navClearance(BuildContext context) {
    if (!PostDeeNavClearanceScope.hasFloatingNavOf(context)) {
      return MediaQuery.paddingOf(context).bottom + spaceXl;
    }
    return math.max(
      navOverlap,
      MediaQuery.paddingOf(context).bottom + navClearanceGap,
    );
  }

  static const brandGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [accent, accentCyan],
  );

  static var _isLightMode = false;

  // Dark mode is a soft near-black with plain greys (owner 2026-12-22): the
  // earlier surfaces and greys were all tinted green, which looked odd and hid
  // the brand green. Green stays on buttons, links and selected choices only.
  // The page is not pure black so a clip with black bars keeps a visible edge.
  static const _darkPalette = _AppThemePalette(
    pitchBlack: Color(0xFF0A0A0A),
    ink: Color(0xFF0E0E0E),
    midnight: Color(0xFF121212),
    charcoal: Color(0xFF181818),
    glass: Color(0xFF181818),
    glassDeep: Color(0xFF212121),
    border: Color(0xFF2A2A2A),
    borderSoft: Color(0xFF262626),
    textPrimary: Color(0xFFF2F2F2),
    textSecondary: Color(0xFFADADAD),
    textMuted: Color(0xFF8E8E8E),
    navSurface: Color(0xFF121212),
    navBorder: Color(0xFF262626),
    navActive: Color(0xFF36D6A0),
    navInactive: Color(0xFFADADAD),
    panelGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF181818), Color(0xFF212121)],
    ),
    screenGradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF0A0A0A),
        Color(0xFF0A0A0A),
        Color(0xFF0A0A0A),
      ],
    ),
  );
  static const _lightPalette = _AppThemePalette(
    pitchBlack: Color(0xFFF2F5F2),
    ink: Color(0xFFFFFFFF),
    midnight: Color(0xFFF2F7F3),
    charcoal: Color(0xFFFFFFFF),
    glass: Color(0xFFFFFFFF),
    glassDeep: Color(0xFFF2F7F3),
    border: Color(0xFFE3EAE4),
    borderSoft: Color(0xFFEEF2EF),
    textPrimary: Color(0xFF15211A),
    textSecondary: Color(0xFF566A5E),
    textMuted: Color(0xFF566A5E),
    navSurface: Color(0xFFFFFFFF),
    navBorder: Color(0xFFE8EDE9),
    // Ink green: the brand green read 3.39:1 as a label on white.
    navActive: Color(0xFF076749),
    navInactive: Color(0xFF93A099),
    panelGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFF2F7F3)],
    ),
    screenGradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFFF2F5F2),
        Color(0xFFF2F5F2),
        Color(0xFFE7ECE7),
      ],
    ),
  );
  // Position between dark (0) and light (1). Shared colors are interpolated
  // by this value; [applyThemeMode] snaps it to the chosen mode.
  static double _t = 0;

  static void applyThemeMode(ThemeMode mode) {
    _isLightMode = mode == ThemeMode.light;
    _t = _isLightMode ? 1 : 0;
  }

  static bool get isLightMode => _isLightMode;

  static Color _lerp(Color dark, Color light) => Color.lerp(dark, light, _t)!;

  static LinearGradient _lerpGradient(
          LinearGradient dark, LinearGradient light) =>
      LinearGradient.lerp(dark, light, _t)!;

  static Color get pitchBlack =>
      _lerp(_darkPalette.pitchBlack, _lightPalette.pitchBlack);
  static Color get ink => _lerp(_darkPalette.ink, _lightPalette.ink);
  static Color get midnight =>
      _lerp(_darkPalette.midnight, _lightPalette.midnight);
  static Color get charcoal =>
      _lerp(_darkPalette.charcoal, _lightPalette.charcoal);
  static Color get glass => _lerp(_darkPalette.glass, _lightPalette.glass);
  static Color get glassDeep =>
      _lerp(_darkPalette.glassDeep, _lightPalette.glassDeep);
  static Color get border => _lerp(_darkPalette.border, _lightPalette.border);
  static Color get borderSoft =>
      _lerp(_darkPalette.borderSoft, _lightPalette.borderSoft);
  static Color get textPrimary =>
      _lerp(_darkPalette.textPrimary, _lightPalette.textPrimary);
  static Color get textSecondary =>
      _lerp(_darkPalette.textSecondary, _lightPalette.textSecondary);
  static Color get textMuted =>
      _lerp(_darkPalette.textMuted, _lightPalette.textMuted);
  static Color get navSurface =>
      _lerp(_darkPalette.navSurface, _lightPalette.navSurface);
  static Color get navBorder =>
      _lerp(_darkPalette.navBorder, _lightPalette.navBorder);
  static Color get navActive =>
      _lerp(_darkPalette.navActive, _lightPalette.navActive);
  static Color get navInactive =>
      _lerp(_darkPalette.navInactive, _lightPalette.navInactive);
  static LinearGradient get panelGradient =>
      _lerpGradient(_darkPalette.panelGradient, _lightPalette.panelGradient);
  static LinearGradient get screenGradient =>
      _lerpGradient(_darkPalette.screenGradient, _lightPalette.screenGradient);

  // Soft brand-tinted surfaces from the design handoff. `mint` backs accent
  // cards (plan card, avatar, icon boxes); `sel` backs selected rows/choices.
  static const _mintDark = Color(0x330E9F6E); // rgba(14,159,110,.20)
  static const _mintLight = Color(0xFFE2F3EA);
  static const _selDark = Color(0x240E9F6E); // rgba(14,159,110,.14)
  static const _selLight = Color(0xFFF1FAF5);

  static Color get mint => _lerp(_mintDark, _mintLight);
  static Color get sel => _lerp(_selDark, _selLight);

  /// Outline of a selected choice. Chips, segmented pills and option tiles
  /// pair [mint] with this border so "selected" reads the same everywhere.
  static const selectedOutline = accent;

  // Off-state toggle track color (--track in the design handoff).
  static const _trackDark = Color(0xFF3D3D3D);
  static const _trackLight = Color(0xFFCFD8D1);

  static Color get track => _lerp(_trackDark, _trackLight);

  /// Dims the screen behind a floating card or a guide.
  static Color get sheetScrim =>
      _lerp(const Color(0x80000000), const Color(0x800A120E));

  /// Behind a clip's picture where it does not fill its frame.
  static Color get videoStage =>
      _lerp(const Color(0xFF0A0A0A), const Color(0xFF07120D));

  /// Top of the gradient over [videoStage] while that picture loads.
  static Color get videoStageLoading =>
      _lerp(const Color(0xFF333333), const Color(0xFF27483A));

  // Post status pills (post_status.dart). Light values follow the design
  // handoff; dark values are deep tints so pills do not glare on dark cards.
  static Color get statusDoneBackground =>
      _lerp(const Color(0x330E9F6E), const Color(0xFFE2F3EA));
  static Color get statusDoneInk =>
      _lerp(const Color(0xFF36D6A0), const Color(0xFF076749));
  static Color get statusWaitingBackground =>
      _lerp(const Color(0x33F59E0B), const Color(0xFFFBEFD7));
  static Color get statusWaitingInk => warning;
  static Color get statusProblemBackground =>
      _lerp(const Color(0x33EF4444), const Color(0xFFFDE4E4));
  static Color get statusProblemInk => danger;

  // One red and one amber for the app chrome. [danger] and [warning] read as
  // text and icons on app surfaces in both themes; pair them with
  // [statusProblemBackground] / [statusWaitingBackground] for tinted surfaces.
  static const _dangerDark = Color(0xFFF87171);
  static const _dangerLight = Color(0xFFB91C1C);
  static const _warningDark = Color(0xFFF5B544);
  static const _warningLight = Color(0xFF8F5A06);
  static Color get danger => _lerp(_dangerDark, _dangerLight);
  static Color get warning => _lerp(_warningDark, _warningLight);

  /// Fill of a destructive button with a white label.
  static const dangerFill = _dangerLight;
  static Color get statusNeutralBackground =>
      _lerp(const Color(0xFF2A2A2A), const Color(0xFFEEF2EF));
  static Color get statusNeutralInk =>
      _lerp(const Color(0xFFADADAD), const Color(0xFF5F6B61));

  // Bottom toasts (features/shared/postdee_toast.dart): a card tinted by
  // what the message is about, with the matching status ink for its icon.
  // Opaque, unlike the status pill tints, because a toast floats over cards.
  static const _toastInfoBackgroundDark = Color(0xFF2A2A2A);
  static const _toastInfoBackgroundLight = Color(0xFFEEF2EF);
  static const _toastInfoBorderDark = Color(0xFF3D3D3D);
  static const _toastInfoBorderLight = Color(0xFFD7DFD9);
  static Color get toastInfoBackground =>
      _lerp(_toastInfoBackgroundDark, _toastInfoBackgroundLight);
  static Color get toastInfoBorder =>
      _lerp(_toastInfoBorderDark, _toastInfoBorderLight);
  static Color get toastSuccessBackground =>
      _lerp(const Color(0xFF1D3328), const Color(0xFFE2F3EA));
  static Color get toastSuccessBorder =>
      _lerp(const Color(0xFF2E5140), const Color(0xFFBEE2CD));
  static Color get toastErrorBackground =>
      _lerp(const Color(0xFF3A2526), const Color(0xFFFDECEC));
  static Color get toastErrorBorder =>
      _lerp(const Color(0xFF5C3537), const Color(0xFFF4C7C7));
  // Amber, for a post that reached only some channels (the top banner in
  // features/notifications/post_result_banner.dart), with [warning] ink.
  static Color get toastWarningBackground =>
      _lerp(const Color(0xFF362E1E), const Color(0xFFFCF1DC));
  static Color get toastWarningBorder =>
      _lerp(const Color(0xFF5B4A28), const Color(0xFFF0D7A4));

  /// Space between a bottom toast and the screen edges (or the tab bar).
  static const toastMargin = EdgeInsets.fromLTRB(spaceLg, 0, spaceLg, spaceMd);

  /// Text of a bottom toast: Material's 14 px snackbar size in the app font.
  static TextStyle toastText(Color color) => uiFont(
        fontSize: fontButton,
        fontWeight: FontWeight.w500,
        color: color,
      ).copyWith(height: 1.35);

  // Readable foreground variants of the brand colors. Dark mode keeps the vivid
  // hue (interpolation factor 0); light mode shifts to the deeper ink shade so
  // the same hue stays legible as text/icons on light surfaces.
  static Color get accentCyanInk => _lerp(accentCyan, _accentCyanInkLight);
  static Color get accentPinkInk => _lerp(accentPink, _accentPinkInkLight);
  static Color get successInk => _lerp(success, _successInkLight);

  static BoxDecoration get screenBackground => BoxDecoration(
        gradient: screenGradient,
      );

  static ThemeData get dark => _theme(Brightness.dark, _darkPalette);

  static ThemeData get light => _theme(Brightness.light, _lightPalette);

  static ThemeData _theme(Brightness brightness, _AppThemePalette palette) {
    final seeded = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: palette.charcoal,
    );
    // Material tints every surface and grey it derives from a green seed.
    // Dialogs, menus, switches and pickers read these, so dark mode replaces
    // them with greys of the same lightness.
    final colorScheme = brightness == Brightness.dark
        ? seeded.copyWith(
            onSurfaceVariant: const Color(0xFFC4C4C4),
            outline: const Color(0xFF909090),
            outlineVariant: const Color(0xFF444444),
            surfaceDim: palette.pitchBlack,
            surfaceBright: const Color(0xFF383838),
            surfaceContainerLowest: palette.pitchBlack,
            surfaceContainerLow: palette.charcoal,
            surfaceContainer: const Color(0xFF1E1E1E),
            surfaceContainerHigh: const Color(0xFF282828),
            surfaceContainerHighest: const Color(0xFF333333),
            inverseSurface: const Color(0xFFE2E2E2),
            onInverseSurface: const Color(0xFF2F2F2F),
          )
        : seeded;
    final textTheme = (brightness == Brightness.dark
            ? Typography.whiteMountainView
            : Typography.blackMountainView)
        .apply(
      bodyColor: palette.textPrimary,
      displayColor: palette.textPrimary,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );

    // Green drawn as text or a focus ring on this theme's surfaces.
    final focusInk =
        brightness == Brightness.dark ? accentCyan : _accentCyanInkLight;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // Match the top of the screen gradient so the status bar / app bar area
      // blends into the body instead of reading as a hard black strip.
      scaffoldBackgroundColor: palette.screenGradient.colors.first,
      colorScheme: colorScheme.copyWith(
        primary: accent,
        secondary: accentCyan,
        tertiary: accentPink,
        surface: palette.charcoal,
        onSurface: palette.textPrimary,
        // Same red as [danger], so `colorScheme.error` text reads on app
        // surfaces in both themes.
        error: brightness == Brightness.dark ? _dangerDark : _dangerLight,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        // Transparent so the screen gradient painted behind the Scaffold shows
        // through the app bar and status bar with no hard seam.
        backgroundColor: Colors.transparent,
        foregroundColor: palette.textPrimary,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: uiFont(
          fontSize: fontHeading,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: brightness == Brightness.dark
              ? Brightness.dark
              : Brightness.light,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.glass,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: palette.border),
        ),
      ),
      // Every modal sheet sits on the app surface without Material's tint.
      // No drag handle or shape here: sheets that draw their own handle, and
      // the transparent status sheet, would otherwise get a second one.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.glass,
        modalBackgroundColor: palette.glass,
        surfaceTintColor: Colors.transparent,
      ),
      // A bare SnackBar still floats as the neutral toast card. Screens use
      // postDeeToast, which adds the tone icon and the success/error tint.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: toastMargin,
        elevation: 3,
        backgroundColor: brightness == Brightness.dark
            ? _toastInfoBackgroundDark
            : _toastInfoBackgroundLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(
            color: brightness == Brightness.dark
                ? _toastInfoBorderDark
                : _toastInfoBorderLight,
          ),
        ),
        contentTextStyle: toastText(palette.textPrimary),
        actionTextColor: focusInk,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: palette.navSurface,
        selectedItemColor: palette.navActive,
        unselectedItemColor: palette.navInactive,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.glassDeep,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: palette.border),
        ),
        // The light-mode focus ring uses the ink green: the vivid green was
        // 1.86:1 against white, below the 3:1 a focus indicator needs.
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: focusInk),
        ),
        // Only the focused, error-free label takes the green; resting and
        // error labels keep Material's defaults.
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => states.contains(WidgetState.focused) &&
                  !states.contains(WidgetState.error)
              ? TextStyle(color: focusInk)
              : const TextStyle(),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.textPrimary,
          foregroundColor: palette.pitchBlack,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          // Press sink: see PostDeePressTheme. Buttons that paint a fill or
          // border sink through a call-site PostDeePressFeedback; their theme
          // only reports a disabled button to it. Borderless ones sink here.
          backgroundBuilder: PostDeePressTheme.reportDisabled,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: actionBackground,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, buttonMinHeight),
          shape: _buttonShape,
          backgroundBuilder: PostDeePressTheme.reportDisabled,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          // A card-surface fill keeps a secondary button visible on the
          // page background, where the light border alone all but vanishes.
          // Buttons on a fixed dark surface set a transparent background.
          backgroundColor: palette.glass,
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.border),
          minimumSize: const Size(64, buttonMinHeight),
          shape: _buttonShape,
          backgroundBuilder: PostDeePressTheme.reportDisabled,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: brightness == Brightness.dark
              ? accentCyan
              : _accentCyanInkLight,
          shape: _buttonShape,
          backgroundBuilder: PostDeePressTheme.sinkContent,
        ),
      ),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(backgroundBuilder: PostDeePressTheme.sinkContent),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        backgroundColor: palette.glass,
        selectedColor: brightness == Brightness.dark ? _mintDark : _mintLight,
        side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? selectedOutline
                  : palette.border,
            )),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: palette.charcoal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.border),
        ),
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tileRadius),
        ),
        hourMinuteColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? actionBackground
              : palette.glassDeep,
        ),
        hourMinuteTextColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : palette.textSecondary,
        ),
        dayPeriodShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tileRadius),
        ),
        dayPeriodBorderSide: BorderSide(color: palette.border),
        dayPeriodColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? actionBackground
              : palette.glassDeep,
        ),
        dayPeriodTextColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : palette.textSecondary,
        ),
        dialBackgroundColor: palette.glassDeep,
        dialHandColor: actionBackground,
        dialTextColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : palette.textPrimary,
        ),
        entryModeIconColor: palette.textSecondary,
        helpTextStyle: TextStyle(
          color: palette.textSecondary,
          fontWeight: FontWeight.w700,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: palette.charcoal,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.border),
        ),
        headerBackgroundColor: palette.glassDeep,
        headerForegroundColor: palette.textPrimary,
        dividerColor: palette.borderSoft,
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
        dayForegroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : states.contains(WidgetState.disabled)
                  ? palette.textMuted
                  : palette.textPrimary,
        ),
        dayBackgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? actionBackground
              : Colors.transparent,
        ),
        todayForegroundColor: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : focusInk,
        ),
        todayBackgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? actionBackground
              : Colors.transparent,
        ),
        todayBorder: const BorderSide(color: accent),
        yearForegroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : palette.textPrimary,
        ),
        yearBackgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? actionBackground
              : Colors.transparent,
        ),
        weekdayStyle: TextStyle(
          color: palette.textSecondary,
          fontWeight: FontWeight.w700,
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: palette.textSecondary,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: focusInk,
        ),
      ),
    );
  }
}

class _AppThemePalette {
  const _AppThemePalette({
    required this.pitchBlack,
    required this.ink,
    required this.midnight,
    required this.charcoal,
    required this.glass,
    required this.glassDeep,
    required this.border,
    required this.borderSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.navSurface,
    required this.navBorder,
    required this.navActive,
    required this.navInactive,
    required this.panelGradient,
    required this.screenGradient,
  });

  final Color pitchBlack;
  final Color ink;
  final Color midnight;
  final Color charcoal;
  final Color glass;
  final Color glassDeep;
  final Color border;
  final Color borderSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color navSurface;
  final Color navBorder;
  final Color navActive;
  final Color navInactive;
  final LinearGradient panelGradient;
  final LinearGradient screenGradient;
}
