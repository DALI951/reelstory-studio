import 'package:flutter/material.dart';

/// Deep midnight-indigo & cyan-emerald visual design system for ReelStory Studio.
class StudioTheme {
  static const Color bgCanvas = Color(0xFF080B14);
  static const Color bgSurface = Color(0xFF111627);
  static const Color bgSurfaceElevated = Color(0xFF171E35);
  static const Color borderSubtle = Color(0xFF253052);
  static const Color primaryViolet = Color(0xFF7B5CFF);
  static const Color accentCyan = Color(0xFF00D9D5);
  static const Color accentEmerald = Color(0xFF14E39C);
  static const Color dangerCoral = Color(0xFFFF5C7A);
  static const Color textPrimary = Color(0xFFF5F7FF);
  static const Color textSecondary = Color(0xFF94A3C4);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [primaryViolet, accentCyan],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF1E1A4D), Color(0xFF12263F), Color(0xFF0F162A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: accentCyan,
      onPrimary: Color(0xFF04131A),
      primaryContainer: Color(0xFF231D56),
      onPrimaryContainer: textPrimary,
      secondary: primaryViolet,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFF162440),
      onSecondaryContainer: textPrimary,
      tertiary: accentEmerald,
      onTertiary: Color(0xFF031A12),
      error: dangerCoral,
      onError: Colors.white,
      errorContainer: Color(0xFF3E1523),
      onErrorContainer: Color(0xFFFFD6DE),
      surface: bgSurface,
      onSurface: textPrimary,
      surfaceContainerHighest: bgSurfaceElevated,
      onSurfaceVariant: textSecondary,
      outline: borderSubtle,
      outlineVariant: Color(0xFF1B233D),
      shadow: Colors.black,
      scrim: Colors.black87,
      inverseSurface: textPrimary,
      onInverseSurface: bgCanvas,
      inversePrimary: primaryViolet,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgCanvas,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0C101E),
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardTheme(
        color: bgSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderSubtle, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0C1120),
        labelStyle: const TextStyle(color: textSecondary),
        hintStyle: const TextStyle(color: Color(0xFF5D6B8E)),
        prefixIconColor: accentCyan,
        suffixIconColor: textSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: accentCyan, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: bgSurfaceElevated,
        selectedColor: const Color(0xFF282266),
        side: const BorderSide(color: borderSubtle),
        labelStyle: const TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const Color(0xFF282266);
            }
            return bgSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return accentCyan;
            }
            return textSecondary;
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: borderSubtle),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentCyan;
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF194A54);
          }
          return const Color(0xFF1B233B);
        }),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: accentCyan,
        thumbColor: accentEmerald,
        inactiveTrackColor: borderSubtle,
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0C101E),
        indicatorColor: const Color(0xFF241E58),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: accentCyan,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            );
          }
          return const TextStyle(color: textSecondary, fontSize: 12);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: accentCyan);
          }
          return const IconThemeData(color: textSecondary);
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Color(0xFF0C101E),
        indicatorColor: Color(0xFF241E58),
        selectedIconTheme: IconThemeData(color: accentCyan),
        unselectedIconTheme: IconThemeData(color: textSecondary),
        selectedLabelTextStyle: TextStyle(
          color: accentCyan,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: textSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: bgSurfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderSubtle),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class StudioHeroBanner extends StatelessWidget {
  const StudioHeroBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.badgeText,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: StudioTheme.heroGradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF2F3B66)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: StudioTheme.brandGradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4400D9D5),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badgeText != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF173546),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFF1C6B75)),
                    ),
                    child: Text(
                      badgeText!,
                      style: const TextStyle(
                        color: StudioTheme.accentCyan,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  title,
                  style: const TextStyle(
                    color: StudioTheme.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: StudioTheme.textSecondary,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StudioGradientButton extends StatelessWidget {
  const StudioGradientButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.loading = false,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    return Opacity(
      opacity: disabled ? 0.65 : 1.0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: StudioTheme.brandGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: disabled
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x457B5CFF),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: disabled ? null : onPressed,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 54,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  else
                    Icon(icon, color: Colors.white, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
