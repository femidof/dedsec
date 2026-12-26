import 'package:material_ui/material_ui.dart';

const ink = Color(0xff101b20);
const mint = Color(0xffc1fb74);
const addressStyle = TextStyle(
  fontFamily: 'Fira Code',
  fontSize: 14,
  height: 1.5,
);

ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff177465),
        brightness: brightness,
      ).copyWith(
        primary: dark ? mint : const Color(0xff115f54),
        onPrimary: dark ? ink : Colors.white,
        surface: dark ? const Color(0xff080f12) : const Color(0xfff6f8f4),
      );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Fira Sans',
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Fira Sans',
        color: scheme.onSurface,
        fontSize: 23,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        textStyle: const TextStyle(
          fontFamily: 'Fira Sans',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'Fira Sans',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
  );
}

class RadarPanel extends StatelessWidget {
  const RadarPanel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: ColoredBox(
      color: ink,
      child: CustomPaint(painter: const _Radar(), child: child),
    ),
  );
}

class _Radar extends CustomPainter {
  const _Radar();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width - 30, 36);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x3358d9b4)
      ..strokeWidth = 1;
    for (final radius in [24.0, 48.0, 72.0, 96.0, 120.0]) {
      canvas.drawCircle(center, radius, line);
    }
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 120),
      2.35,
      .65,
      true,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x4050c294), Color(0x0050c294)],
        ).createShader(Rect.fromCircle(center: center, radius: 120)),
    );
    canvas.drawLine(center, center + const Offset(-84, 85), line);
    canvas.drawCircle(center, 4, Paint()..color = mint);
    canvas.drawCircle(
      center + const Offset(-44, 19),
      3,
      Paint()..color = const Color(0xff60bea8),
    );
  }

  @override
  bool shouldRepaint(_Radar oldDelegate) => false;
}
