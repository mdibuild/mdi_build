import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_palette.dart';
import 'app_palette_colors.dart';
import 'app_spacing.dart';

/// Thème de l'application, version 3 : interface sobre de logiciel
/// professionnel.
///
/// - une seule police (Inter), hiérarchie par la taille et la graisse ;
/// - barres de titre blanches soulignées d'un filet, menu bleu pétrole ;
/// - cartes plates à fin liseré, ombres très légères ;
/// - une couleur d'action (bleu pétrole du logo, or en mode sombre),
///   l'or réservé aux repères (élément actif, bouton « Nouveau… »).
class AppTheme {
  static const fontFamily = 'Inter';

  /// [localFontFamily] remplace Inter par une police déjà chargée
  /// (captures d'écran hors ligne) ; l'application ne le renseigne pas.
  static ThemeData build(AppPalette palette, {String? localFontFamily}) {
    final colors = resolvePaletteColors(palette);
    final isDark = palette.brightness == Brightness.dark;
    final onAccent = colors.onAccent;

    TextStyle f(TextStyle style) => localFontFamily != null
        ? style.copyWith(fontFamily: localFontFamily)
        : GoogleFonts.getFont(fontFamily, textStyle: style);

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    const controlMinSize = Size(0, 44);
    const controlPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 11);
    final buttonText = f(
      const TextStyle(
          fontSize: 14.5, fontWeight: FontWeight.w600, letterSpacing: 0),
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
            outline: colors.borderStrong,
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
            outline: colors.borderStrong,
            outlineVariant: colors.border,
            error: colors.danger,
            onError: Colors.white,
          );

    final base = ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      scaffoldBackgroundColor: colors.background,
      visualDensity: VisualDensity.standard,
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
        surfaceTint: Colors.transparent,
        shadow: Colors.black,
      ),
    );

    // Échelle typographique : titres nets (graisse 700), texte courant 400-500,
    // libellés secondaires plus discrets mais toujours contrastés.
    final styledTextTheme = base.textTheme.copyWith(
      displaySmall: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        color: colors.title,
        letterSpacing: -0.8,
        height: 1.15,
      ),
      headlineLarge: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: colors.title,
        letterSpacing: -0.6,
        height: 1.2,
      ),
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: colors.title,
        letterSpacing: -0.4,
        height: 1.25,
      ),
      headlineSmall: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: colors.title,
        letterSpacing: -0.3,
        height: 1.3,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: colors.title,
        letterSpacing: -0.2,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: colors.title,
        letterSpacing: -0.1,
        height: 1.35,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: colors.title,
        height: 1.35,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: colors.text,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: colors.text,
        height: 1.45,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        color: colors.textSoft,
        height: 1.4,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: colors.text,
      ),
      labelMedium: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: colors.text,
      ),
      labelSmall: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: colors.textSoft,
        letterSpacing: 0.2,
      ),
    );

    final hoverOverlay = (isDark ? Colors.white : Colors.black);

    // Action principale : fond plein couleur d'action, sans relief.
    final primaryButtonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.surfaceAlt;
        }
        if (states.contains(WidgetState.hovered)) {
          return colors.petrolAlt;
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
          return onAccent.withValues(alpha: 0.14);
        }
        if (states.contains(WidgetState.focused)) {
          return onAccent.withValues(alpha: 0.10);
        }
        return null;
      }),
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.disabled)
              ? BorderSide(color: colors.border)
              : BorderSide.none),
      elevation: const WidgetStatePropertyAll(0),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      minimumSize: const WidgetStatePropertyAll(controlMinSize),
      padding: const WidgetStatePropertyAll(controlPadding),
      shape: WidgetStatePropertyAll(controlShape),
      textStyle: WidgetStatePropertyAll(buttonText),
      iconSize: const WidgetStatePropertyAll(19),
    );

    // Action secondaire : contour fin sur fond de carte.
    final secondaryButtonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return colors.surfaceAlt;
        }
        return colors.surface;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return colors.title;
      }),
      iconColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textSoft;
        }
        return colors.petrol;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: colors.border);
        }
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: colors.petrol, width: 1.4);
        }
        return BorderSide(color: colors.borderStrong);
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return hoverOverlay.withValues(alpha: 0.06);
        }
        return null;
      }),
      elevation: const WidgetStatePropertyAll(0),
      minimumSize: const WidgetStatePropertyAll(controlMinSize),
      padding: const WidgetStatePropertyAll(controlPadding),
      shape: WidgetStatePropertyAll(controlShape),
      textStyle: WidgetStatePropertyAll(buttonText),
      iconSize: const WidgetStatePropertyAll(19),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
      borderSide: BorderSide(color: colors.borderStrong),
    );

    final headingTextStyle = f(
      TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: colors.textSoft,
        letterSpacing: 0.3,
      ),
    );

    return base.copyWith(
      extensions: [colors],
      textTheme: localFontFamily != null
          ? styledTextTheme.apply(fontFamily: localFontFamily)
          : GoogleFonts.getTextTheme(fontFamily, styledTextTheme),
      // Barre de titre blanche soulignée d'un filet : le contenu respire,
      // le menu bleu pétrole porte la marque.
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.title,
        iconTheme: IconThemeData(color: colors.text, size: 22),
        actionsIconTheme: IconThemeData(color: colors.text, size: 22),
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        toolbarHeight: 60,
        shape: Border(bottom: BorderSide(color: colors.border)),
        titleTextStyle: f(
          TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: colors.title,
            letterSpacing: -0.3,
          ),
        ),
        actionsPadding: const EdgeInsets.only(right: 8),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: colors.border),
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
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          shape: controlShape,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.text,
          disabledForegroundColor: colors.textSoft.withValues(alpha: 0.5),
          shape: controlShape,
        ),
      ),
      // Bouton flottant « Nouveau… » : or de la marque, texte bleu nuit.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.yellow,
        foregroundColor: const Color(0xFF0A1F2C),
        elevation: 3,
        focusElevation: 3,
        hoverElevation: 5,
        highlightElevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
        extendedTextStyle: f(
          const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? colors.surfaceAlt : colors.surface,
        hoverColor: isDark
            ? Colors.white.withValues(alpha: 0.02)
            : Colors.black.withValues(alpha: 0.012),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: f(
          TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: colors.textSoft,
          ),
        ),
        floatingLabelStyle: f(
          TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colors.petrol,
          ),
        ),
        hintStyle: f(
          TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: colors.textSoft.withValues(alpha: 0.85),
          ),
        ),
        helperStyle: f(TextStyle(fontSize: 12, color: colors.textSoft)),
        prefixIconColor: colors.textSoft,
        suffixIconColor: colors.textSoft,
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.petrol, width: 1.8),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.danger, width: 1.2),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.danger, width: 1.8),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
          shape: WidgetStatePropertyAll(controlShape),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.petrolSoft,
        disabledColor: colors.surfaceAlt,
        checkmarkColor: colors.petrol,
        deleteIconColor: colors.textSoft,
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? colors.petrol.withValues(alpha: 0.55)
                : colors.borderStrong,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        labelStyle: f(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? colors.petrol
                  : colors.text,
            ),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.petrolSoft
                : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.petrol
                : colors.text,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.petrol
                : colors.textSoft,
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.borderStrong),
          ),
          shape: WidgetStatePropertyAll(controlShape),
          textStyle: WidgetStatePropertyAll(
            f(const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colors.petrol : null,
        ),
        checkColor: WidgetStatePropertyAll(onAccent),
        side: BorderSide(color: colors.textSoft, width: 1.5),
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
              : colors.surface,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.petrol
              : colors.borderStrong,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // Tableaux : en-tête gris clair, libellés discrets, lignes aérées.
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(colors.surfaceAlt),
        headingTextStyle: headingTextStyle,
        headingRowHeight: 44,
        dataRowMinHeight: 46,
        dataTextStyle: f(
          TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: colors.text,
          ),
        ),
        dividerThickness: 1,
        horizontalMargin: 16,
        columnSpacing: 28,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: isDark ? BorderSide(color: colors.border) : BorderSide.none,
        ),
        titleTextStyle: f(
          TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.title,
            letterSpacing: -0.2,
          ),
        ),
        contentTextStyle: f(
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w400,
            color: colors.text,
            height: 1.45,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.surface,
        showDragHandle: true,
        dragHandleColor: colors.borderStrong,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.tile),
          side: BorderSide(color: colors.border),
        ),
        textStyle: f(
          TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: colors.text,
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.tile),
            ),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.textSoft,
        textColor: colors.text,
        titleTextStyle: f(
          TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: colors.title,
          ),
        ),
        subtitleTextStyle: f(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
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
        shape: const Border(),
        collapsedShape: const Border(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.petrol,
        linearTrackColor: colors.surfaceAlt,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 6,
      ),
      // Onglets des modules : sur la barre blanche, l'onglet actif en
      // couleur d'action, souligné d'un trait arrondi.
      tabBarTheme: TabBarThemeData(
        labelColor: colors.petrol,
        unselectedLabelColor: colors.textSoft,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: colors.petrol, width: 2.5),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered)
                ? hoverOverlay.withValues(alpha: 0.03)
                : null),
        labelPadding: const EdgeInsets.symmetric(horizontal: 14),
        labelStyle: f(
          const TextStyle(
              fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
        ),
        unselectedLabelStyle: f(
          const TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0),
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
          colors.textSoft.withValues(alpha: 0.45),
        ),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(6),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          color: const Color(0xFF0C1A26),
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: f(
          const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: colors.danger,
        textColor: Colors.white,
        textStyle: f(
          const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
        ),
      ),
      // Barre de navigation du téléphone.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.petrolSoft,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return f(TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.title : colors.textSoft,
          ));
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.petrol : colors.textSoft,
            size: 23,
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
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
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
        backgroundColor: const Color(0xFF0C1A26),
        actionTextColor: colors.yellow,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        contentTextStyle: f(
          const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
    );
  }
}
