import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Fond « deep water » de la plateforme, repris du Web :
/// linear-gradient 135° à 3 arrêts + deux halos radiaux (bleu lagune, violet)
/// + deux orbes floutés + grille fine 72px (version statique et peu coûteuse
/// de l'AnimatedGridBackground Web — la performance mobile est prioritaire).
class AppBackground extends StatelessWidget {
  final Widget child;

  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.48, 1.0],
          colors: isDark
              ? const [Color(0xFF080C17), Color(0xFF10172A), Color(0xFF0B1121)]
              : const [Color(0xFFD2E4F8), Color(0xFFE4EEFB), Color(0xFFCDDFF5)],
        ),
      ),
      child: CustomPaint(
        painter: _KaribuBackgroundPainter(isDark: isDark, gridLine: context.karibu.gridLine),
        size: Size.infinite,
        child: child,
      ),
    );
  }
}

class _KaribuBackgroundPainter extends CustomPainter {
  final bool isDark;
  final Color gridLine;

  _KaribuBackgroundPainter({required this.isDark, required this.gridLine});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final radius = size.shortestSide;

    // Halos radiaux du body (12 % / 8 % et 88 % / 18 %).
    void radial(Offset center, double r, Color color) {
      final rect = Rect.fromCircle(center: center, radius: r);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(rect),
      );
    }

    if (isDark) {
      radial(Offset(w * 0.12, h * 0.08), radius * 0.55, const Color(0x473068AA)); // rgba(48,104,170,0.28)
      radial(Offset(w * 0.88, h * 0.18), radius * 0.5, const Color(0x337943AE)); // rgba(121,67,174,0.2)
    } else {
      radial(Offset(w * 0.12, h * 0.08), radius * 0.55, const Color(0x4D346AB6)); // rgba(52,106,182,0.3)
      radial(Offset(w * 0.88, h * 0.18), radius * 0.5, const Color(0x2B9368D4)); // rgba(147,104,212,0.17)
    }

    // Grille fine 72px (équivalent statique de la grille animée Web).
    final gridPaint = Paint()
      ..color = gridLine
      ..strokeWidth = 0.7;
    const step = 72.0;
    for (double x = 0; x <= w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }
    for (double y = 0; y <= h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(_KaribuBackgroundPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.gridLine != gridLine;
}
