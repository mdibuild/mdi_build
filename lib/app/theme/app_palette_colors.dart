import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Couleurs de l'apparence active, lues avec `context.palette`.
///
/// Les noms historiques sont conservés : `petrol` = couleur des actions,
/// `yellow` = or de la marque (repères actifs), `header` = bandeaux bleu nuit.
class AppPaletteColors extends ThemeExtension<AppPaletteColors> {
  const AppPaletteColors({
    required this.petrol,
    required this.petrolAlt,
    required this.petrolSoft,
    required this.yellow,
    required this.yellowSoft,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.text,
    required this.textSoft,
    required this.border,
    required this.success,
    required this.info,
    required this.warning,
    required this.danger,
    required this.purple,
    required this.title,
    required this.bodyText,
    required this.header,
    required this.headerAlt,
    required this.onHeader,
    required this.onAccent,
  });

  final Color petrol;
  final Color petrolAlt;
  final Color petrolSoft;
  final Color yellow;
  final Color yellowSoft;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color text;
  final Color textSoft;
  final Color border;
  final Color success;
  final Color info;
  final Color warning;
  final Color danger;
  final Color purple;
  final Color title;
  final Color bodyText;
  final Color header;
  final Color headerAlt;
  final Color onHeader;
  final Color onAccent;

  bool get isDark =>
      ThemeData.estimateBrightnessForColor(background) == Brightness.dark;

  /// Fond teinté léger d'une couleur (pastilles, badges, lignes signalées).
  Color tint(Color color, [double strength = 0.14]) =>
      Color.alphaBlend(color.withValues(alpha: strength), surface);

  /// Liseré plus marqué (champs, boutons secondaires).
  Color get borderStrong => Color.alphaBlend(
      (isDark ? Colors.white : const Color(0xFF0C1A26))
          .withValues(alpha: isDark ? 0.07 : 0.08),
      border);

  /// Couleur lisible d'un pictogramme ou d'un texte teinté [color] posé sur
  /// une carte : assombrie en mode clair, éclaircie en mode sombre.
  Color readable(Color color) {
    final hsl = HSLColor.fromColor(color);
    if (isDark) {
      return hsl.lightness < 0.62
          ? hsl.withLightness(0.68).toColor()
          : color;
    }
    return hsl.lightness > 0.42 ? hsl.withLightness(0.38).toColor() : color;
  }

  @override
  AppPaletteColors copyWith({
    Color? petrol,
    Color? petrolAlt,
    Color? petrolSoft,
    Color? yellow,
    Color? yellowSoft,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? text,
    Color? textSoft,
    Color? border,
    Color? success,
    Color? info,
    Color? warning,
    Color? danger,
    Color? purple,
    Color? title,
    Color? bodyText,
    Color? header,
    Color? headerAlt,
    Color? onHeader,
    Color? onAccent,
  }) {
    return AppPaletteColors(
      petrol: petrol ?? this.petrol,
      petrolAlt: petrolAlt ?? this.petrolAlt,
      petrolSoft: petrolSoft ?? this.petrolSoft,
      yellow: yellow ?? this.yellow,
      yellowSoft: yellowSoft ?? this.yellowSoft,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      text: text ?? this.text,
      textSoft: textSoft ?? this.textSoft,
      border: border ?? this.border,
      success: success ?? this.success,
      info: info ?? this.info,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      purple: purple ?? this.purple,
      title: title ?? this.title,
      bodyText: bodyText ?? this.bodyText,
      header: header ?? this.header,
      headerAlt: headerAlt ?? this.headerAlt,
      onHeader: onHeader ?? this.onHeader,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  AppPaletteColors lerp(ThemeExtension<AppPaletteColors>? other, double t) {
    if (other is! AppPaletteColors) {
      return this;
    }
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPaletteColors(
      petrol: l(petrol, other.petrol),
      petrolAlt: l(petrolAlt, other.petrolAlt),
      petrolSoft: l(petrolSoft, other.petrolSoft),
      yellow: l(yellow, other.yellow),
      yellowSoft: l(yellowSoft, other.yellowSoft),
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceAlt: l(surfaceAlt, other.surfaceAlt),
      text: l(text, other.text),
      textSoft: l(textSoft, other.textSoft),
      border: l(border, other.border),
      success: l(success, other.success),
      info: l(info, other.info),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      purple: l(purple, other.purple),
      title: l(title, other.title),
      bodyText: l(bodyText, other.bodyText),
      header: l(header, other.header),
      headerAlt: l(headerAlt, other.headerAlt),
      onHeader: l(onHeader, other.onHeader),
      onAccent: l(onAccent, other.onAccent),
    );
  }
}

AppPaletteColors resolvePaletteColors(AppPalette palette) {
  final accent = palette.accent;
  final hsl = HSLColor.fromColor(accent);
  final isDark = palette.brightness == Brightness.dark;
  // Teinte de survol des boutons pleins : un peu plus soutenue.
  final alt = hsl
      .withLightness((hsl.lightness + (isDark ? -0.08 : -0.06)).clamp(0.0, 1.0))
      .toColor();
  return AppPaletteColors(
    petrol: accent,
    petrolAlt: alt,
    petrolSoft: Color.alphaBlend(
        accent.withValues(alpha: isDark ? 0.14 : 0.08), palette.surface),
    yellow: palette.highlight,
    yellowSoft: Color.alphaBlend(
        palette.highlight.withValues(alpha: isDark ? 0.16 : 0.18),
        palette.surface),
    background: palette.background,
    surface: palette.surface,
    surfaceAlt: palette.surfaceAlt,
    text: palette.text,
    textSoft: palette.textSoft,
    border: palette.border,
    success: palette.success,
    info: palette.info,
    warning: palette.warning,
    danger: palette.danger,
    purple: palette.purple,
    title: palette.title,
    bodyText: palette.text,
    header: palette.header,
    headerAlt: palette.headerAlt,
    onHeader: Colors.white,
    onAccent: isDark ? const Color(0xFF14110A) : Colors.white,
  );
}

extension AppPaletteAccess on BuildContext {
  AppPaletteColors get palette => Theme.of(this).extension<AppPaletteColors>()!;
}
