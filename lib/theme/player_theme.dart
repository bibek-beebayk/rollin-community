import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_theme.dart';

/// The website's colors, used by the player side of the app.
class PlayerColors {
  static const background = Color(0xFF0B0814);
  static const card = Color(0xFF150D2A);
  static const raised = Color(0xFF1C1333);
  static const border = Color(0x2EA86EFF);
  static const track = Color(0xFF2A1D4D);
  static const gold = Color(0xFFF5C542);
  static const onGold = Color(0xFF1A1205);
  static const muted = Color(0xFFB3B0C4);
  static const link = Color(0xFFB98CFF);
  static const purple = Color(0xFF8B3DFF);

  static const gradient = LinearGradient(
    colors: [Color(0xFF7A2DF0), Color(0xFFB13FD6)],
  );
}

/// How [Panel] cards look. Themes without it keep the plain dark card.
class PanelStyle extends ThemeExtension<PanelStyle> {
  final Color color;
  final Color border;
  final double radius;

  const PanelStyle(
      {required this.color, required this.border, required this.radius});

  @override
  PanelStyle copyWith({Color? color, Color? border, double? radius}) =>
      PanelStyle(
        color: color ?? this.color,
        border: border ?? this.border,
        radius: radius ?? this.radius,
      );

  @override
  PanelStyle lerp(PanelStyle? other, double t) =>
      t < 0.5 ? this : other ?? this;
}

/// The headline font of the current theme at the given size.
TextStyle displayStyle(BuildContext context, double size, {Color? color}) =>
    (Theme.of(context).textTheme.titleLarge ?? const TextStyle()).copyWith(
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1.15,
      color: color ?? Colors.white,
    );

ThemeData playerTheme() {
  final base = AppTheme.theme;
  final headline = GoogleFonts.spaceGrotesk(
      fontWeight: FontWeight.w700, color: Colors.white);
  const pill = StadiumBorder();
  return base.copyWith(
    scaffoldBackgroundColor: PlayerColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: PlayerColors.purple,
      surface: PlayerColors.raised,
    ),
    textTheme: base.textTheme.copyWith(
      titleLarge: base.textTheme.titleLarge
          ?.copyWith(fontFamily: headline.fontFamily),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: PlayerColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: headline.copyWith(fontSize: 20),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PlayerColors.purple,
        foregroundColor: Colors.white,
        shape: pill,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: PlayerColors.purple,
        foregroundColor: Colors.white,
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PlayerColors.link,
        side: const BorderSide(color: PlayerColors.border),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: PlayerColors.link),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: PlayerColors.raised),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: PlayerColors.card,
      selectedColor: PlayerColors.purple,
      side: const BorderSide(color: PlayerColors.border),
      shape: pill,
      showCheckmark: false,
      labelStyle: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? PlayerColors.purple
                : PlayerColors.card),
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
        side: const WidgetStatePropertyAll(
            BorderSide(color: PlayerColors.border)),
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: PlayerColors.card,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: PlayerColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: PlayerColors.purple),
      ),
    ),
    extensions: const [
      PanelStyle(
          color: PlayerColors.card, border: PlayerColors.border, radius: 22),
    ],
  );
}
