import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_text.dart';

/// Central ThemeData — the Flutter version of app.css.
/// Every widget picks its look up from here; nothing should hard-code a colour.
abstract final class AppTheme {
  static OutlineInputBorder _inputBorder(Color color, [double width = 1.5]) =>
      OutlineInputBorder(
        borderRadius: AppRadius.inputAll,
        borderSide: BorderSide(color: color, width: width),
      );

  static ThemeData light() {
    final textTheme = AppText.textTheme;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.accent,
      onPrimary: Colors.white,
      secondary: AppColors.accent2,
      onSecondary: Colors.white,
      tertiary: AppColors.gold,
      surface: AppColors.card,
      onSurface: AppColors.text,
      surfaceContainerHighest: AppColors.surface,
      error: AppColors.danger,
      onError: Colors.white,
      outline: AppColors.muted,
      outlineVariant: AppColors.line,
    );

    const stadium = StadiumBorder();
    const buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 11);
    final focusRing = WidgetStateProperty.resolveWith<BorderSide?>(
      (states) => states.contains(WidgetState.focused)
          ? const BorderSide(color: AppColors.accentDark, width: 2)
          : null,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      focusColor: AppColors.accentDark.withValues(alpha: 0.16),
      hoverColor: AppColors.accent.withValues(alpha: 0.06),
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.background,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      dividerColor: AppColors.line,

      // .topbar
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.topbar,
        foregroundColor: AppColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 3, // .topbar.scrolled shadow
        shadowColor: AppColors.accent.withValues(alpha: 0.25),
        toolbarHeight: 70,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        shape: const Border(bottom: BorderSide(color: AppColors.line)),
      ),

      // .card
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 1,
        shadowColor: AppColors.accent.withValues(alpha: 0.2),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(color: AppColors.line),
        ),
      ),

      // Buttons. The gradient pill (.btn-primary) is the GradientButton widget,
      // because ButtonStyle cannot paint gradients. These cover the rest.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.accent.withValues(alpha: 0.4),
          disabledForegroundColor: Colors.white70,
          elevation: 0,
          shape: stadium,
          padding: buttonPadding,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: focusRing),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          shape: stadium,
          padding: buttonPadding,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: focusRing),
      ),
      // .btn-outline
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accent,
          side: const BorderSide(color: AppColors.accent, width: 1.5),
          shape: stadium,
          padding: buttonPadding,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ).copyWith(
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.accentDark, width: 2)
                : const BorderSide(color: AppColors.accent, width: 1.5),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
          shape: stadium,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: focusRing),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ).copyWith(side: focusRing),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        extendedTextStyle: textTheme.labelLarge,
        shape: stadium,
      ),

      // input, select, textarea
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.inputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: _inputBorder(AppColors.line),
        enabledBorder: _inputBorder(AppColors.line),
        focusedBorder: _inputBorder(AppColors.accentDark, 2),
        errorBorder: _inputBorder(AppColors.danger),
        focusedErrorBorder: _inputBorder(AppColors.danger, 2),
        labelStyle: textTheme.labelMedium?.copyWith(color: AppColors.muted),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(
          color: AppColors.accentDark,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.muted.withValues(alpha: 0.65),
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: AppColors.danger),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.accent,
        selectionColor: AppColors.accent.withValues(alpha: 0.25),
        selectionHandleColor: AppColors.accent,
      ),

      // .cat-tab (category filter pills)
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.accent,
        side: const BorderSide(color: AppColors.line, width: 1.5),
        shape: stadium,
        showCheckmark: false,
        labelStyle: textTheme.labelMedium,
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),

      // .modal-box (dialogs) and bottom sheets (product detail / BYO on mobile)
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.modalAll),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: AppColors.backdrop,
        showDragHandle: true,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.modal)),
        ),
      ),

      // Mobile navigation (replaces .nav-links)
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.card,
        selectedItemColor: AppColors.accent,
        unselectedItemColor: AppColors.muted.withValues(alpha: 0.65),
        selectedLabelStyle: textTheme.labelSmall,
        unselectedLabelStyle: textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        showUnselectedLabels: true,
        elevation: 8,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
      ),
      // .user-dropdown
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.inputAll,
          side: BorderSide(color: AppColors.line),
        ),
        textStyle: textTheme.bodyMedium,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),

      // Flash messages become SnackBars
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.accentDark,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.inputAll),
      ),

      // Admin tables (th / td)
      dataTableTheme: DataTableThemeData(
        headingRowColor: const WidgetStatePropertyAll(AppColors.surface),
        headingTextStyle: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        dataTextStyle: textTheme.bodyMedium,
        dividerThickness: 1,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.accent,
        unselectedLabelColor: AppColors.muted,
        indicatorColor: AppColors.accent,
        dividerColor: AppColors.line,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge,
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.accent),
      // .cart-badge
      badgeTheme: BadgeThemeData(
        backgroundColor: AppColors.danger,
        textColor: Colors.white,
        textStyle: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.accent : null,
        ),
        side: const BorderSide(color: AppColors.muted, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : AppColors.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? AppColors.accent : AppColors.surface,
        ),
      ),
    );
  }
}
