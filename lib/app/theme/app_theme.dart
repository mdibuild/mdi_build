import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_palette.dart';
import 'app_palette_colors.dart';
import 'app_spacing.dart';

/// Thème de l'application : une seule police (Inter, très lisible à
/// l'écran), bandeaux bleu nuit soulignés d'un trait or, cartes bien
/// détourées, champs contrastés et actions colorées.
class AppTheme {
  static const fontFamily = 'Inter';

  /// [localFontFamily] remplace Inter par une police déjà chargée
  /// (captures d'écran hors ligne) ; l'application ne le renseigne pas.
  static ThemeData build(AppPalette palette, {String? localFontFamily}) {
    final colors = resolvePaletteColors(palette);
    final isDark = palette.brightness == Brightness.dark;
    final onAccent = colors.onAccent;
    const onHeader = Colors.white;

    TextStyle f(TextStyle style) => localFontFamily != null
        ? style.copyWith(fontFamily: localFontFamily)
        : GoogleFonts.getFont(fontFamily, textStyle: style);

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    const controlMinSize = Size(0, 48);
    const controlPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
    final buttonText = f(
      const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );

    final baseColorScheme = isDark
        ? ColorScheme.dark(
            primary: colors.petrol,
            onPrimary: onAccent,
            secondary: colors.yellow,
            onSecondary: const Color(0xFF14110A),
            tertiary: colors.info,
            surface: colors.surface,
            onSurface: colors.text,
            onSurfaceVariant: colors.textSoft,
            outline: colors.border,
            outlineVariant: colors.border,
            error: colors.danger,
            onError: Colors.white,
          )
        : ColorScheme.light(
            primary: colors.petrol,
            onPrimary: onAccent,
            secondary: colors.yellow,
            onSecondary: const Color(0xFF14110A),
            tertiary: colors.info,
            surface: colors.surface,
            onSurface: colors.text,
            onSurfaceVariant: colors.textSoft,
            outline: colors.border,
            outlineVariant: colors.border,
            error: colors.danger,
            onError: Colors.white,
          );

    final base = ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      scaffoldBackgroundColor: colors.background,
      colorScheme: baseColorScheme.copyWith(
        primaryContainer: colors.petrolSoft,
        onPrimaryContainer: colors.petrol,
        secondaryContainer: colors.yellowSoft,
        onSecondaryContainer: colors.text,
        surfaceContainerLowest: colors.surface,
        surfaceContainerLow: colors.surface,
        surfaceContainer: colors.surfaceAlt,
        surfaceContainerHigh: colors.surfaceAlt,
        surfaceContainerHighest: colors.surfaceAlt,
      ),
    );

    // Échelle typographique : titres nets et foncés, texte courant contrasté,
    // informations secondaires plus discrètes mais toujours lisibles.
    final styledTextTheme = base.textTheme.copyWith(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: colors.title,
        letterSpacing: -0.5,
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: colors.title,
        letterSpacing: -0.3,
      ),
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: colors.title,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: colors.title,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: colors.title,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: colors.title,
      ),
      bodyLarge: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w500,
        color: colors.text,
        height: 1.4,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: colors.text,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: colors.textSoft,
        height: 1.35,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: colors.text,
      ),
      labelMedium: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: colors.text,
      ),
      labelSmall: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: colors.textSoft,
      ),
    );

    // Action principale : fond plein, bien visible.
    final primaryButtonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.border;
        }
        return colors.petrol;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return onAccent;
      }),
      iconColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return onAccent;
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return onAccent.withValues(alpha: 0.16);
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return onAccent.withValues(alpha: 0.08);
        }
        return null;
      }),
      elevation: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled) ||
            states.contains(WidgetState.pressed)) {
          return 0;
        }
        if (states.contains(WidgetState.hovered)) {
          return 4;
        }
        return 2;
      }),
      shadowColor: WidgetStatePropertyAll(
        (isDark ? Colors.black : colors.petrol).withValues(alpha: 0.35),
      ),
      minimumSize: const WidgetStatePropertyAll(controlMinSize),
      padding: const WidgetStatePropertyAll(controlPadding),
      shape: WidgetStatePropertyAll(controlShape),
      textStyle: WidgetStatePropertyAll(buttonText),
      iconSize: const WidgetStatePropertyAll(20),
    );

    // Action secondaire : contour épais sur fond de carte.
    final secondaryButtonStyle = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(colors.surface),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return colors.petrol;
      }),
      iconColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return colors.petrol;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: colors.border, width: 1.6);
        }
        return BorderSide(color: colors.petrol, width: 1.6);
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return colors.petrol.withValues(alpha: 0.14);
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return colors.petrol.withValues(alpha: 0.07);
        }
        return null;
      }),
      minimumSize: const WidgetStatePropertyAll(controlMinSize),
      padding: const WidgetStatePropertyAll(controlPadding),
      shape: WidgetStatePropertyAll(controlShape),
      textStyle: WidgetStatePropertyAll(buttonText),
      iconSize: const WidgetStatePropertyAll(20),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
      borderSide: BorderSide(color: colors.border, width: 1.3),
    );

    return base.copyWith(
      extensions: [colors],
      textTheme: localFontFamily != null
          ? styledTextTheme.apply(fontFamily: localFontFamily)
          : GoogleFonts.getTextTheme(fontFamily, styledTextTheme),
      // Barre de titre bleu nuit soulignée d'un trait or : repère fixe en
      // haut de chaque écran, dans les deux modes.
      appBarTheme: AppBarTheme(
        backgroundColor: colors.header,
        foregroundColor: onHeader,
        iconTheme: const IconThemeData(color: onHeader),
        actionsIconTheme: const IconThemeData(color: onHeader),
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: colors.yellow, width: 3)),
        titleTextStyle: f(
          const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: onHeader,
            letterSpacing: -0.1,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: isDark ? 0 : 1.5,
        shadowColor: Colors.black.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: colors.border, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: primaryButtonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButtonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: secondaryButtonStyle,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.petrol,
          disabledForegroundColor: colors.textSoft,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: controlShape,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.text,
          disabledForegroundColor: colors.textSoft.withValues(alpha: 0.6),
        ),
      ),
      // Bouton flottant « Nouveau… » : or de la marque, texte bleu nuit.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.yellow,
        foregroundColor: const Color(0xFF0B2436),
        elevation: 4,
        highlightElevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        extendedTextStyle: f(
          const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? colors.surfaceAlt : colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: f(
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: colors.textSoft,
          ),
        ),
        floatingLabelStyle: f(
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: colors.petrol,
          ),
        ),
        hintStyle: f(
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: colors.textSoft,
          ),
        ),
        prefixIconColor: colors.textSoft,
        suffixIconColor: colors.textSoft,
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(
            color: colors.border.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.petrol, width: 2.2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.danger, width: 1.6),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.danger, width: 2.2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.petrol,
        disabledColor: colors.surfaceAlt,
        checkmarkColor: onAccent,
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? colors.petrol
                : colors.border,
            width: 1.3,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        // Puce cochée : fond plein couleur d'action, texte inversé.
        labelStyle: f(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? onAccent
                  : colors.text,
            ),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.petrol
                : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? onAccent
                : colors.text,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? onAccent
                : colors.text,
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.border, width: 1.3),
          ),
          textStyle: WidgetStatePropertyAll(
            f(const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colors.petrol : null,
        ),
        checkColor: WidgetStatePropertyAll(onAccent),
        side: BorderSide(color: colors.textSoft, width: 1.8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.petrol
              : colors.textSoft,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? onAccent
              : colors.textSoft,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.petrol
              : colors.surfaceAlt,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.petrol
              : colors.border,
        ),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(colors.header),
        headingTextStyle: f(
          const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: onHeader,
          ),
        ),
        dataTextStyle: f(
          TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: colors.text,
          ),
        ),
        dividerThickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border, width: 1.2),
        ),
        titleTextStyle: f(
          TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: colors.title,
          ),
        ),
        contentTextStyle: f(
          TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: colors.text,
            height: 1.4,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: colors.textSoft,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(color: colors.border, width: 1.2),
        ),
        textStyle: f(
          TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colors.text,
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.border, width: 1.2),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.petrol,
        textColor: colors.text,
        titleTextStyle: f(
          TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.text,
          ),
        ),
        subtitleTextStyle: f(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: colors.textSoft,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: colors.petrol,
        collapsedIconColor: colors.textSoft,
        textColor: colors.title,
        collapsedTextColor: colors.text,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.petrol,
        linearTrackColor: colors.surfaceAlt,
        linearMinHeight: 6,
      ),
      // Onglets posés sur la barre de titre bleu nuit : actif en or, souligné
      // d'un trait épais.
      tabBarTheme: TabBarThemeData(
        labelColor: colors.yellow,
        unselectedLabelColor: onHeader.withValues(alpha: 0.78),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: colors.yellow, width: 3.5),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelStyle: f(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        unselectedLabelStyle: f(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      dividerColor: colors.border,
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          colors.textSoft.withValues(alpha: 0.55),
        ),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(6),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.header,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: f(
          const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: onHeader,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.petrolSoft,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.all(
          f(TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: colors.text)),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.petrol : colors.textSoft,
            size: 24,
          );
        }),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surface,
        selectedItemColor: colors.petrol,
        unselectedItemColor: colors.textSoft,
        selectedLabelStyle: f(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        unselectedLabelStyle: f(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: colors.header,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.header,
        actionTextColor: colors.yellow,
        contentTextStyle: f(
          const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: onHeader,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(color: colors.yellow, width: 1.2),
        ),
      ),
    );
  }
}
