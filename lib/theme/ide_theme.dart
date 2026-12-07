import 'package:flutter/material.dart';

enum IdeThemePreset {
  obsidian101,
  carbonSlate,
  stealthIvory,
  crimsonAudit,
  executiveCobalt,
}

class IdePalette {
  final IdeThemePreset preset;
  final String nameAr;
  final String nameEn;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color card;
  final Color border;
  final Color accent;
  final Color onAccent;
  final Color secondaryAccent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  const IdePalette({
    required this.preset,
    required this.nameAr,
    required this.nameEn,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.card,
    required this.border,
    required this.accent,
    required this.onAccent,
    required this.secondaryAccent,
    this.success = const Color(0xFFE4E4E7),
    this.warning = const Color(0xFFD4D4D8),
    this.danger = const Color(0xFFE55353),
    this.info = const Color(0xFFA1A1AA),
  });

  static IdePalette fromPreset(IdeThemePreset preset) {
    switch (preset) {
      case IdeThemePreset.obsidian101:
        return const IdePalette(
          preset: IdeThemePreset.obsidian101,
          nameAr: '101 HUB — الأسود المؤسسي الأحادي',
          nameEn: '101 HUB — Corporate Obsidian Monochrome',
          bg: Color(0xFF000000),
          surface: Color(0xFF060608),
          surfaceAlt: Color(0xFF0E0E12),
          card: Color(0xFF09090C),
          border: Color(0xFF1F1F26),
          accent: Color(0xFFFFFFFF),
          onAccent: Color(0xFF000000),
          secondaryAccent: Color(0xFFB4B4BE),
          success: Color(0xFFE4E4E7),
          warning: Color(0xFFA1A1AA),
          danger: Color(0xFFEF5350),
          info: Color(0xFFD4D4D8),
        );
      case IdeThemePreset.carbonSlate:
        return const IdePalette(
          preset: IdeThemePreset.carbonSlate,
          nameAr: 'كربون وبلاتينيوم',
          nameEn: 'Carbon & Platinum',
          bg: Color(0xFF030304),
          surface: Color(0xFF0A0A0D),
          surfaceAlt: Color(0xFF131318),
          card: Color(0xFF0D0D11),
          border: Color(0xFF262630),
          accent: Color(0xFFF4F4F5),
          onAccent: Color(0xFF09090B),
          secondaryAccent: Color(0xFFA1A1AA),
        );
      case IdeThemePreset.stealthIvory:
        return const IdePalette(
          preset: IdeThemePreset.stealthIvory,
          nameAr: 'ليلي خافت',
          nameEn: 'Stealth Dimmed Ivory',
          bg: Color(0xFF000000),
          surface: Color(0xFF050506),
          surfaceAlt: Color(0xFF0C0C0F),
          card: Color(0xFF08080A),
          border: Color(0xFF1A1A20),
          accent: Color(0xFFE5E5EA),
          onAccent: Color(0xFF000000),
          secondaryAccent: Color(0xFF8E8E93),
        );
      case IdeThemePreset.crimsonAudit:
        return const IdePalette(
          preset: IdeThemePreset.crimsonAudit,
          nameAr: 'تدقيق أمني أحمر قاتم',
          nameEn: 'Crimson Security Audit',
          bg: Color(0xFF040203),
          surface: Color(0xFF0B0608),
          surfaceAlt: Color(0xFF150B0F),
          card: Color(0xFF0E080A),
          border: Color(0xFF2E1820),
          accent: Color(0xFFF4F4F5),
          onAccent: Color(0xFF09090B),
          secondaryAccent: Color(0xFFEF5350),
          danger: Color(0xFFFF5252),
        );
      case IdeThemePreset.executiveCobalt:
        return const IdePalette(
          preset: IdeThemePreset.executiveCobalt,
          nameAr: 'كوبالت هندسي داكن',
          nameEn: 'Executive Dark Cobalt',
          bg: Color(0xFF020408),
          surface: Color(0xFF070A12),
          surfaceAlt: Color(0xFF101624),
          card: Color(0xFF0A0E18),
          border: Color(0xFF1E293B),
          accent: Color(0xFFFFFFFF),
          onAccent: Color(0xFF020408),
          secondaryAccent: Color(0xFF94A3B8),
        );
    }
  }

  ThemeData toThemeData() {
    final scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: onAccent,
      secondary: secondaryAccent,
      onSecondary: Colors.black,
      surface: surface,
      onSurface: Colors.white,
      primaryContainer: accent,
      onPrimaryContainer: onAccent,
      error: danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.white.withAlpha(24),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accent, size: 21);
          }
          return const IconThemeData(color: Color(0xFF71717A), size: 20);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent);
          }
          return const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Color(0xFF71717A));
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        selectedColor: Colors.white.withAlpha(32),
        side: BorderSide(color: border),
        labelStyle: const TextStyle(fontSize: 11.5, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: const TextStyle(color: Color(0xFF71717A), fontSize: 12.5),
        labelStyle: const TextStyle(color: Color(0xFFA1A1AA), fontSize: 12.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: accent, width: 1.2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceAlt,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class HubCard extends StatelessWidget {
  final Widget child;
  final IdePalette palette;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final VoidCallback? onTap;

  const HubCard({
    super.key,
    required this.child,
    required this.palette,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor ?? palette.border),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: box,
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
              fontFamily: 'monospace',
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final IdePalette palette;
  final List<Widget> trailing;

  const SectionBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.palette,
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Icon(icon, color: palette.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.2),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF9E9EA8)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}
