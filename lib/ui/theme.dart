import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// APPRO brand colours (from the logo) plus the few status colours the app needs.
class AppColors {
  AppColors._();

  static const rust = Color(0xFF973B10);
  static const rustDark = Color(0xFF6E2A0B);
  static const gold = Color(0xFFD0AE5A);
  static const goldSoft = Color(0xFFF3E6C4);
  static const cream = Color(0xFFFAF6EF);
  static const ink = Color(0xFF2A1A12);
  static const muted = Color(0xFF6B5A50);
  static const border = Color(0xFF9C8676);
  static const line = Color(0xFFE8DCCB);
  static const chip = Color(0xFFF3EDE3);
  static const note = Color(0xFFF0E6D8);
  static const green = Color(0xFF2E6B2F);
  static const greenSoft = Color(0xFFE2EFDC);
  static const amber = Color(0xFF8A5300);
  static const amberSoft = Color(0xFFFBEFD0);
  static const red = Color(0xFFA3261A);
  static const redSoft = Color(0xFFF8E1DC);
}

const String appFont = 'HindVadodara';

/// Phone status bar over the rust header: white icons, no grey shade.
const SystemUiOverlayStyle headerOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// The APPRO wordmark style: Saira italic, bold.
const TextStyle wordmarkStyle = TextStyle(
  fontFamily: 'Saira',
  fontStyle: FontStyle.italic,
  fontVariations: [FontVariation('wght', 700)],
  fontWeight: FontWeight.w700,
  color: Colors.white,
  fontSize: 30,
  letterSpacing: 1,
  height: 1.1,
);

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.rust,
    onPrimary: Colors.white,
    primaryContainer: AppColors.goldSoft,
    onPrimaryContainer: AppColors.ink,
    secondary: AppColors.gold,
    onSecondary: AppColors.ink,
    secondaryContainer: AppColors.goldSoft,
    onSecondaryContainer: AppColors.ink,
    tertiary: AppColors.green,
    onTertiary: Colors.white,
    error: AppColors.red,
    onError: Colors.white,
    errorContainer: AppColors.redSoft,
    onErrorContainer: AppColors.red,
    surface: Colors.white,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: AppColors.cream,
    surfaceContainer: AppColors.cream,
    surfaceContainerHigh: AppColors.chip,
    surfaceContainerHighest: AppColors.chip,
    outline: AppColors.border,
    outlineVariant: AppColors.line,
    shadow: Colors.black,
    inverseSurface: AppColors.ink,
    onInverseSurface: Colors.white,
    inversePrimary: AppColors.gold,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: appFont);
  final text = base.textTheme
      .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink, fontFamily: appFont)
      .copyWith(
        titleLarge: const TextStyle(fontFamily: appFont, fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.3),
        titleMedium: const TextStyle(fontFamily: appFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.3),
        titleSmall: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.3),
        bodyLarge: const TextStyle(fontFamily: appFont, fontSize: 17, color: AppColors.ink, height: 1.4),
        bodyMedium: const TextStyle(fontFamily: appFont, fontSize: 16, color: AppColors.ink, height: 1.4),
        bodySmall: const TextStyle(fontFamily: appFont, fontSize: 14, color: AppColors.muted, height: 1.4),
        labelLarge: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.2),
        labelMedium: const TextStyle(fontFamily: appFont, fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink, height: 1.3),
        labelSmall: const TextStyle(fontFamily: appFont, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.3),
      );

  const radius10 = BorderRadius.all(Radius.circular(10));
  const buttonShape = RoundedRectangleBorder(borderRadius: radius10);
  const buttonText = TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700);

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.cream,
    textTheme: text,
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: false,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: TextStyle(fontFamily: appFont, color: AppColors.muted, fontSize: 16),
      errorStyle: TextStyle(fontFamily: appFont, color: AppColors.red, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.rust, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.red, width: 2),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.rust,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.line,
        disabledForegroundColor: AppColors.muted,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.rust,
        backgroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: AppColors.rust, width: 2),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.rust,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.goldSoft,
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: appFont,
          fontSize: 13,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.rust : AppColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? AppColors.rust : AppColors.muted, size: 24);
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.rust : Colors.white),
      side: const BorderSide(color: AppColors.border, width: 2),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.rust : AppColors.border),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : AppColors.border),
      trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? AppColors.rust : AppColors.chip),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? AppColors.rust : AppColors.border,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: TextStyle(fontFamily: appFont, fontSize: 16, color: Colors.white),
      actionTextColor: AppColors.gold,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink),
      contentTextStyle: TextStyle(fontFamily: appFont, fontSize: 16, color: AppColors.ink, height: 1.4),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.cream,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(fontFamily: appFont, fontSize: 16, color: AppColors.ink),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.rust),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Color(0xFFF3E6C4),
      indicatorColor: AppColors.gold,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w500),
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: AppColors.rust,
      headerForegroundColor: Colors.white,
    ),
  );
}
