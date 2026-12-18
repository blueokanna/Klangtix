import 'dart:ui' as ui;

import 'package:flutter/physics.dart';

import 'design.dart';
import 'labels.dart';

enum GlassStyle { aero, liquid }

double dockInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 860 &&
        MediaQuery.viewInsetsOf(context).bottom == 0
    ? 90
    : 0;

class GlassNavigation extends StatefulWidget {
  const GlassNavigation({
    super.key,
    required this.index,
    required this.onSelect,
    required this.style,
    this.busy,
  });
  final int index;
  final int? busy;
  final ValueChanged<int> onSelect;
  final GlassStyle style;
  @override
  State<GlassNavigation> createState() => _GlassNavigationState();
}

class _GlassNavigationState extends State<GlassNavigation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  ui.FragmentShader? _lens;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _loadLens();
  }

  Future<void> _loadLens() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/liquid.frag',
      );
      if (mounted) setState(() => _lens = program.fragmentShader());
    } on Exception {
      // Drivers without runtime effects keep the clipped blur and edge lighting.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = context.reduce;
    if (_reduced) _position.value = widget.index.toDouble();
  }

  @override
  void didUpdateWidget(GlassNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final target = widget.index.toDouble();
    if (_reduced) {
      _position.value = target;
      return;
    }
    _position.animateWith(
      SpringSimulation(
        gaugeSpring,
        _position.value,
        target,
        _position.velocity,
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    _lens?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final liquid = widget.style == GlassStyle.liquid;
    final highContrast = MediaQuery.highContrastOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final labels = [
      context.t('互联网', 'Internet'),
      context.t('局域网', 'Local network'),
      context.t('历史', 'History'),
    ];
    const icons = [
      Icons.speed_rounded,
      Icons.lan_rounded,
      Icons.history_rounded,
    ];
    final blur = ui.ImageFilter.blur(
      sigmaX: liquid ? 9 : 16,
      sigmaY: liquid ? 9 : 16,
    );
    final filter = liquid && _lens != null
        ? ui.ImageFilter.compose(
            outer: ui.ImageFilter.shader(
              _lens!,
              filterQuality: FilterQuality.low,
            ),
            inner: blur,
          )
        : blur;
    final surface = colors.surfaceContainerHigh;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 464),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: context.dark ? .26 : .13),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(48),
          child: BackdropFilter(
            filter: filter,
            enabled: !highContrast,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                      colors.primary.withValues(alpha: liquid ? .10 : .05),
                      surface,
                    ).withValues(
                      alpha: highContrast
                          ? 1
                          : liquid
                          ? .64
                          : .89,
                    ),
                    surface.withValues(
                      alpha: highContrast
                          ? 1
                          : liquid
                          ? .78
                          : .92,
                    ),
                    Color.alphaBlend(
                      colors.tertiary.withValues(alpha: .09),
                      surface,
                    ).withValues(alpha: highContrast ? 1 : .84),
                  ],
                ),
                borderRadius: BorderRadius.circular(48),
                border: Border.all(
                  color: context.dark
                      ? Colors.white.withValues(alpha: liquid ? .26 : .14)
                      : Colors.white.withValues(alpha: .9),
                  width: 1.2,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth / 3;
                    final large =
                        MediaQuery.textScalerOf(context).scale(12) > 16 ||
                        width < 86;
                    return SizedBox(
                      height: large ? 54 : 58,
                      child: Stack(
                        children: [
                          AnimatedBuilder(
                            animation: _position,
                            builder: (context, _) {
                              final p = _position.value.clamp(0.0, 2.0);
                              final stretch = liquid
                                  ? (_position.velocity.abs() * .012).clamp(
                                      0,
                                      .13,
                                    )
                                  : 0.0;
                              final side = width * stretch / 2;
                              return Positioned(
                                left: ((rtl ? 2 - p : p) * width - side).clamp(
                                  0.0,
                                  box.maxWidth - width - 2 * side,
                                ),
                                width: width + 2 * side,
                                top: 1 + side * .32,
                                bottom: 1 + side * .32,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color.alphaBlend(
                                          Colors.white.withValues(
                                            alpha: liquid ? .17 : .06,
                                          ),
                                          colors.primary,
                                        ),
                                        colors.primary,
                                      ],
                                    ),
                                    border: Border.all(
                                      color: colors.onPrimary.withValues(
                                        alpha: liquid ? .32 : .10,
                                      ),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: colors.primary.withValues(
                                          alpha: .19,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          Row(
                            children: [
                              for (int i = 0; i < 3; i++)
                                Expanded(
                                  child: Semantics(
                                    selected: widget.index == i,
                                    button: true,
                                    label: labels[i],
                                    excludeSemantics: true,
                                    onTap: () => widget.onSelect(i),
                                    child: Tooltip(
                                      message: labels[i],
                                      child: Material(
                                        type: MaterialType.transparency,
                                        child: InkWell(
                                          key: ValueKey('tab-$i'),
                                          customBorder: const StadiumBorder(),
                                          onTap: () => widget.onSelect(i),
                                          child: Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Badge(
                                                  isLabelVisible:
                                                      widget.busy == i,
                                                  backgroundColor: colors.error,
                                                  child: Icon(
                                                    icons[i],
                                                    size: 23,
                                                    color: widget.index == i
                                                        ? colors.onPrimary
                                                        : colors.onSurface,
                                                  ),
                                                ),
                                                if (!large)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                        ),
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        labels[i],
                                                        maxLines: 1,
                                                        style: context
                                                            .type
                                                            .labelMedium
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color:
                                                                  widget.index ==
                                                                      i
                                                                  ? colors
                                                                        .onPrimary
                                                                  : colors
                                                                        .onSurface,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
