import 'dart:math' as math;

import '../network/model.dart';
import 'design.dart';
import 'formatting.dart';
import 'labels.dart';
import 'motion.dart';

class Dial extends StatelessWidget {
  const Dial({
    super.key,
    required this.compact,
    required this.motion,
    required this.reading,
    required this.action,
  });
  final bool compact;
  final AuroraMotion motion;
  final Reading reading;
  final VoidCallback action;

  @override
  Widget build(BuildContext context) {
    final active = reading.running;
    final caption = active
        ? context.t('停止测速', 'Stop test')
        : reading.phase == Phase.idle
        ? context.t('开始测速', 'Start test')
        : context.t('重新测速', 'Test again');
    final phase = reading.phase;
    final colors = context.colors;
    final background = Color.alphaBlend(
      Colors.black.withValues(alpha: context.dark ? .48 : .18),
      colors.onPrimaryFixed,
    );
    final primary = colors.primaryFixedDim;
    final secondary = colors.tertiaryFixedDim;
    final accent = phase == Phase.upload ? secondary : primary;
    final label = context.status(phase);
    final speed = reading.speed;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
            : const EdgeInsets.fromLTRB(18, 20, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: context.reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 340),
                  curve: Curves.easeOutCubic,
                  width: 32,
                  height: 32,
                  decoration: ShapeDecoration(
                    shape: emblem(active || phase == Phase.done),
                    color: accent,
                  ),
                  child: Icon(
                    phase == Phase.done
                        ? Icons.done_rounded
                        : Icons.graphic_eq_rounded,
                    color: background,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    phase == Phase.done
                        ? context.t('测速完成', 'Test complete')
                        : context.t('网络测速', 'Speed test'),
                    style: context.type.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  reading.bytes > 0 ? context.dataSize(reading.bytes) : 'HTTPS',
                  style: context.type.labelLarge?.copyWith(
                    color: colors.primaryFixed,
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
            SizedBox(height: compact ? 4 : 12),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 292 : 420),
                child: AspectRatio(
                  aspectRatio: 1.34,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _Arc(motion, primary, secondary, background),
                        ),
                      ),
                      const IgnorePointer(
                        child: ExcludeSemantics(child: _Scale()),
                      ),
                      Align(
                        alignment: const Alignment(0, .32),
                        child: FractionallySizedBox(
                          widthFactor: .68,
                          heightFactor: .61,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedSwitcher(
                                  duration: context.reduce
                                      ? Duration.zero
                                      : const Duration(milliseconds: 220),
                                  transitionBuilder: (child, a) =>
                                      FadeTransition(
                                        opacity: a,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0, .22),
                                            end: Offset.zero,
                                          ).animate(a),
                                          child: child,
                                        ),
                                      ),
                                  child: Text(
                                    label,
                                    key: ValueKey(phase),
                                    style: context.type.titleMedium?.copyWith(
                                      color: accent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  context.metric(speed),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 76,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -3,
                                    height: 1.2,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  'Mbps',
                                  style: context.type.titleMedium?.copyWith(
                                    color: colors.primaryFixed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: compact ? 6 : 14),
            SizedBox(
              width: 300,
              child: FilledButton.icon(
                key: const ValueKey('run'),
                onPressed: action,
                style: FilledButton.styleFrom(
                  backgroundColor: active ? colors.errorContainer : primary,
                  foregroundColor: active
                      ? colors.onErrorContainer
                      : background,
                  minimumSize: Size(0, compact ? 56 : 62),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(active ? 20 : 32),
                  ),
                ),
                icon: Icon(
                  active ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  size: 30,
                ),
                label: Text(caption, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Scale extends StatelessWidget {
  const _Scale();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 290 ||
          MediaQuery.textScalerOf(context).scale(12) > 16) {
        return const SizedBox.shrink();
      }
      final radius = box.maxWidth * .407;
      return Stack(
        children: [
          for (final value in [0, 10, 100, 1000, 10000])
            Builder(
              builder: (context) {
                final angle =
                    math.pi *
                    (.81 + 1.38 * math.log(1 + value) / math.log(10001));
                return Positioned(
                  width: 38,
                  height: 18,
                  left: box.maxWidth / 2 + math.cos(angle) * radius * .80 - 19,
                  top:
                      box.maxHeight * .632 + math.sin(angle) * radius * .80 - 9,
                  child: Center(
                    child: Text(
                      value >= 1000
                          ? '${context.integer(value ~/ 1000)}k'
                          : context.integer(value),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      );
    },
  );
}

class _Arc extends CustomPainter {
  _Arc(this.motion, this.primary, this.secondary, this.background)
    : super(repaint: motion);
  final AuroraMotion motion;
  final Color primary, secondary, background;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * .407;
    final center = Offset(size.width / 2, size.height * .632);
    final rect = Rect.fromCircle(center: center, radius: r);
    const start = math.pi * .81, sweep = math.pi * 1.38;
    final active = Color.lerp(primary, secondary, motion.mix)!;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * .114
      ..color = Colors.white.withValues(alpha: .16);
    canvas.drawArc(rect, start, sweep, false, paint);
    if (motion.needle > 0) {
      paint.color = active;
      canvas.drawArc(rect, start, sweep * motion.needle, false, paint);
    }
    for (var i = 0; i <= 60; i++) {
      final a = start + sweep * i / 60;
      final unit = Offset(math.cos(a), math.sin(a));
      final major = i % 10 == 0;
      paint
        ..strokeWidth = major ? 2.5 : 1.3
        ..color = i / 60 <= motion.needle
            ? active
            : major
            ? Colors.white70
            : Colors.white38;
      canvas.drawLine(
        center + unit * (r * 1.11),
        center + unit * (r * (major ? 1.18 : 1.14)),
        paint,
      );
    }
    final angle = start + sweep * motion.needle;
    final point = center + Offset(math.cos(angle), math.sin(angle)) * r;
    paint
      ..style = PaintingStyle.fill
      ..color = active;
    canvas.drawCircle(point, r * .081, paint);
    canvas.drawCircle(point, r * .038, paint..color = background);
    final bar = Rect.fromCenter(
      center: Offset(center.dx, size.height * .898),
      width: r * 1.08,
      height: 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(3)),
      paint..color = Colors.white24,
    );
    if (motion.progress > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.left, bar.top, bar.width * motion.progress, 4),
          const Radius.circular(3),
        ),
        paint..color = active,
      );
    }
  }

  @override
  bool shouldRepaint(_Arc old) =>
      old.motion != motion ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.background != background;
}

class Sparkline extends CustomPainter {
  Sparkline(this.points, this.color);
  final List<double> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withValues(alpha: .22)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(1, size.height - 2),
      Offset(size.width - 1, size.height - 2),
      p,
    );
    if (points.length < 2) return;
    final peak = points.reduce(math.max);
    if (peak <= 0) return;
    final line = Path();
    Offset at(int i) => Offset(
      i * size.width / (points.length - 1),
      size.height - 2 - (size.height - 5) * points[i] / peak,
    );
    line.moveTo(0, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      final a = at(i - 1), b = at(i), x = (a.dx + b.dx) / 2;
      line.cubicTo(x, a.dy, x, b.dy, b.dx, b.dy);
    }
    canvas.drawPath(
      line,
      p
        ..color = color
        ..strokeWidth = 2.4,
    );
    line
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      line,
      p
        ..style = PaintingStyle.fill
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .23), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(Sparkline old) =>
      old.color != color ||
      old.points.length != points.length ||
      old.points.lastOrNull != points.lastOrNull;
}
