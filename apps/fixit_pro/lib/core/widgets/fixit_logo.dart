import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The FixIt Pro logo: a house with a chimney and window, a map pin holding a
/// spanner (a trusted fixer, at your address) and a blue swoosh around them.
///
/// Drawn in code, so it needs no image files and stays sharp at any size.
/// - [tile] true: navy gradient tile with a white house (same as the app icon).
/// - [tile] false: only the mark, in navy, for light pages and app bars.
/// - [dark] true: the version for dark backgrounds (glowing ring, white name).
/// - [withName] adds "FixIt Pro" under the mark; [horizontal] puts it beside it.
class FixItLogo extends StatelessWidget {
  const FixItLogo({
    super.key,
    this.size = 96,
    this.tile = true,
    this.dark = false,
    this.withName = false,
    this.horizontal = false,
  });

  final double size;
  final bool tile;
  final bool dark;
  final bool withName;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final mark = Semantics(
      label: 'FixIt Pro logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _LogoPainter(tile: tile, dark: dark)),
      ),
    );
    if (!withName && !horizontal) return mark;

    if (horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          mark,
          SizedBox(width: size * 0.22),
          Container(
            width: size * 0.012 < 1.5 ? 1.5 : size * 0.012,
            height: size * 0.6,
            color: dark ? const Color(0xFF2D6BE0) : const Color(0xFFBFD3F5),
          ),
          SizedBox(width: size * 0.22),
          _wordmark(size * 0.52),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(height: size * 0.14),
        _wordmark(size * 0.28),
      ],
    );
  }

  Widget _wordmark(double fontSize) {
    final base = dark ? Colors.white : const Color(0xFF0B1F5C);
    final proColors = dark
        ? const [Color(0xFF12C8FF), Color(0xFF1E7BFF)]
        : const [Color(0xFF0A63E0), Color(0xFF12B5FF)];
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'FixIt ', style: TextStyle(color: base)),
          TextSpan(
            text: 'Pro',
            style: TextStyle(
              foreground: Paint()
                ..shader = ui.Gradient.linear(
                  Offset.zero,
                  Offset(fontSize * 1.6, 0),
                  proColors,
                ),
            ),
          ),
        ],
      ),
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: -fontSize * 0.02,
        height: 1.1,
      ),
    );
  }
}

/// Paints on a 1024 x 1024 canvas, scaled to the widget size.
/// The numbers are the same ones used for assets/logo/*.svg.
class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.tile, required this.dark});

  final bool tile;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1024, size.height / 1024);

    if (tile) {
      const rect = Rect.fromLTWH(0, 0, 1024, 1024);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(230)),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 0),
            const Offset(1024, 1024),
            const [Color(0xFF0A4AB8), Color(0xFF051A4E)],
          ),
      );
      if (dark) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(14, 14, 996, 996),
            const Radius.circular(216),
          ),
          Paint()
            ..color = const Color(0xFF1FA9FF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 22,
        );
      }
    }

    final houseColors = tile
        ? const [Color(0xFFFFFFFF), Color(0xFFD6E6FF)]
        : const [Color(0xFF0B2C78), Color(0xFF1D4ED8)];
    final housePaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(150, 150),
        const Offset(870, 750),
        houseColors,
      );
    final stroke = Paint()
      ..shader = housePaint.shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 48
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // House: roof, left wall and chimney.
    canvas.drawPath(
      Path()
        ..moveTo(150, 470)
        ..lineTo(500, 160)
        ..lineTo(870, 470),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(235, 430)
        ..lineTo(235, 745),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(705, 300)
        ..lineTo(705, 215)
        ..lineTo(785, 215)
        ..lineTo(785, 365),
      stroke,
    );
    // Window: four small panes.
    for (final p in const [
      Offset(462, 300),
      Offset(512, 300),
      Offset(462, 350),
      Offset(512, 350),
    ]) {
      canvas.drawRRect(
        RRect.fromLTRBR(p.dx, p.dy, p.dx + 38, p.dy + 38, const Radius.circular(7)),
        housePaint,
      );
    }

    // Swoosh.
    canvas.drawPath(
      Path()
        ..moveTo(125, 790)
        ..cubicTo(290, 965, 700, 905, 865, 650)
        ..cubicTo(930, 550, 945, 480, 905, 405)
        ..cubicTo(915, 565, 780, 745, 565, 795)
        ..cubicTo(400, 832, 235, 820, 125, 790)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(140, 900),
          const Offset(920, 430),
          const [Color(0xFF2EE6FF), Color(0xFF2563EB)],
        ),
    );

    // Pin.
    final pinColor = tile ? Colors.white : const Color(0xFF0B2C78);
    canvas.drawPath(
      Path()
        ..moveTo(450, 935)
        ..lineTo(362.85, 650.72)
        ..arcToPoint(
          const Offset(634.38, 701.74),
          radius: const Radius.circular(156),
          largeArc: true,
          clockwise: true,
        )
        ..close(),
      Paint()..color = pinColor,
    );

    // Spanner inside the pin; its jaw and hole are cut out.
    canvas.save();
    canvas.translate(507, 612);
    canvas.rotate(math.pi / 4);
    canvas.scale(0.70);
    canvas.saveLayer(const Rect.fromLTWH(-300, -300, 600, 600), Paint());
    final fill = Paint()..color = tile ? const Color(0xFF0B2C78) : Colors.white;
    canvas.drawRRect(
      RRect.fromLTRBR(-38, -130, 38, 170, const Radius.circular(38)),
      fill,
    );
    canvas.drawCircle(const Offset(0, -130), 95, fill);
    canvas.drawRect(
      const Rect.fromLTRB(-42, -260, 42, -130),
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore(); // layer
    canvas.restore(); // spanner transform

    canvas.restore(); // scale
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.tile != tile || old.dark != dark;
}
