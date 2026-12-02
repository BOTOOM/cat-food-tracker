import 'package:flutter/material.dart';

class PetColors {
  static const cream = Color(0xFFFFF8EE);
  static const sand = Color(0xFFF6E7D2);
  static const coral = Color(0xFFE86A5B);
  static const coralDark = Color(0xFFC74F45);
  static const mint = Color(0xFF4EA98F);
  static const cocoa = Color(0xFF4A332A);
  static const honey = Color(0xFFF2B84B);
}

ThemeData buildPetTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: PetColors.coral,
        brightness: Brightness.light,
      ).copyWith(
        primary: PetColors.coral,
        onPrimary: Colors.white,
        secondary: PetColors.mint,
        onSecondary: Colors.white,
        tertiary: PetColors.honey,
        surface: PetColors.cream,
        surfaceContainerHighest: PetColors.sand,
        onSurface: PetColors.cocoa,
        error: const Color(0xFFB3261E),
      );

  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(22),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: PetColors.cream,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: PetColors.cream,
      foregroundColor: PetColors.cocoa,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFF0DCC7)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        side: const BorderSide(color: PetColors.coral),
        foregroundColor: PetColors.coralDark,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: PetColors.coral,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: PetColors.coralDark,
      unselectedLabelColor: PetColors.cocoa.withValues(alpha: 0.62),
      indicatorColor: PetColors.coral,
      dividerColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE8D2BE)),
      ),
    ),
    listTileTheme: const ListTileThemeData(iconColor: PetColors.coralDark),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: rounded,
    ),
  );
}

class PawPrintCluster extends StatelessWidget {
  final double size;
  final Color color;

  const PawPrintCluster({
    super.key,
    this.size = 110,
    this.color = const Color(0x22FFFFFF),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned(
            right: size * .08,
            top: size * .08,
            child: Icon(Icons.pets, size: size * .52, color: color),
          ),
          Positioned(
            left: 0,
            bottom: size * .12,
            child: Transform.rotate(
              angle: -.55,
              child: Icon(Icons.pets, size: size * .34, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class ScratchMarks extends StatelessWidget {
  final Color color;

  const ScratchMarks({super.key, this.color = const Color(0x22000000)});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _ScratchPainter(color),
        size: const Size(76, 96),
      ),
    );
  }
}

class _ScratchPainter extends CustomPainter {
  final Color color;
  const _ScratchPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final x = 12.0 + i * 18;
      final path = Path()
        ..moveTo(x, 4)
        ..quadraticBezierTo(x - 8, size.height * .46, x + 5, size.height - 8);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScratchPainter oldDelegate) =>
      oldDelegate.color != color;
}
