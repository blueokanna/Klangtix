import 'package:flutter/physics.dart';

import 'design.dart';
import 'labels.dart';

class DockSelector extends StatefulWidget {
  const DockSelector({
    super.key,
    required this.index,
    required this.busy,
    required this.liquid,
    required this.onSelect,
  });

  final int index;
  final int? busy;
  final bool liquid;
  final ValueChanged<int> onSelect;

  @override
  State<DockSelector> createState() => _DockSelectorState();
}

class _DockSelectorState extends State<DockSelector>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  bool _reduced = false;
  bool _dragging = false;
  double _direction = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    _reduced = context.reduce;
    if (_direction != direction || _reduced) {
      _dragging = false;
      _position.value = widget.index.toDouble();
    }
    _direction = direction;
  }

  @override
  void didUpdateWidget(DockSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _dragging = false;
      _settle(widget.index, _position.velocity);
    }
  }

  void _settle(int index, double velocity) {
    final target = index.toDouble();
    if (_reduced || _position.value == target) {
      _position.value = target;
      return;
    }
    _position.animateWith(
      SpringSimulation(
        gaugeSpring,
        _position.value,
        target,
        velocity,
        snapToEnd: true,
      ),
    );
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _settle(widget.index, 0);
  }

  void _endDrag(double velocity) {
    if (!_dragging) return;
    _dragging = false;
    final target = (_position.value + velocity * .085).round().clamp(0, 2);
    _settle(target, velocity);
    if (target != widget.index) widget.onSelect(target);
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labels = [
      context.t('互联网', 'Internet'),
      context.t('局域网', 'Local network'),
      context.t('测速记录', 'History'),
    ];
    final highContrast = MediaQuery.highContrastOf(context);
    final interactive = widget.liquid && !_reduced && !highContrast;
    final tint = highContrast
        ? 0.0
        : widget.liquid
        ? .09
        : .035;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / labels.length;
        final large =
            MediaQuery.textScalerOf(context).scale(12) > 16 || width < 86;
        final compact = width < MediaQuery.textScalerOf(context).scale(108);
        final captions = [
          labels.first,
          if (compact) context.t('局域网', 'LAN') else labels[1],
          labels.last,
        ];
        return GestureDetector(
          excludeFromSemantics: true,
          onHorizontalDragStart: (_) {
            _position.stop();
            _dragging = true;
          },
          onHorizontalDragUpdate: (event) {
            if (!_dragging || width == 0) return;
            _position.value =
                (_position.value + _direction * event.delta.dx / width).clamp(
                  0.0,
                  2.0,
                );
          },
          onHorizontalDragEnd: (event) {
            final speed =
                _direction * event.velocity.pixelsPerSecond.dx / width;
            _endDrag(speed.clamp(-7.0, 7.0));
          },
          onHorizontalDragCancel: _cancelDrag,
          // Accepted gestures also receive drag-end after a platform cancellation.
          child: Listener(
            onPointerCancel: (_) => _cancelDrag(),
            child: SizedBox(
              height: large ? 54 : 58,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // The same clip reveals the indicator and its foreground. Neither
                  // the labels nor the surrounding backdrop need layout on a tick.
                  ExcludeSemantics(
                    child: RepaintBoundary(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _Captions(
                            labels: captions,
                            large: large,
                            active: false,
                            busy: widget.busy,
                          ),
                          ClipRRect(
                            key: const ValueKey('dock-indicator'),
                            clipper: _IndicatorClip(
                              _position,
                              _direction < 0,
                              interactive,
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color.alphaBlend(
                                      colors.onPrimary.withValues(alpha: tint),
                                      colors.primary,
                                    ),
                                    colors.primary,
                                  ],
                                ),
                              ),
                              child: _Captions(
                                labels: captions,
                                large: large,
                                active: true,
                                busy: widget.busy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < labels.length; i++)
                          Expanded(
                            child: Semantics(
                              selected: i == widget.index,
                              inMutuallyExclusiveGroup: true,
                              button: true,
                              label: labels[i],
                              value: widget.busy == i
                                  ? context.t('进行中', 'In progress')
                                  : null,
                              child: Tooltip(
                                message: labels[i],
                                excludeFromSemantics: true,
                                child: InkWell(
                                  key: ValueKey('tab-$i'),
                                  customBorder: const StadiumBorder(),
                                  onTap: () => widget.onSelect(i),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Captions extends StatelessWidget {
  const _Captions({
    required this.labels,
    required this.large,
    required this.active,
    required this.busy,
  });

  final List<String> labels;
  final bool large;
  final bool active;
  final int? busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = active ? colors.onPrimary : colors.onSurface;
    const icons = [
      Icons.speed_rounded,
      Icons.lan_rounded,
      Icons.history_rounded,
    ];
    final style = context.type.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: color,
    );
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: busy == i,
                  backgroundColor: active ? colors.onPrimary : colors.error,
                  child: Icon(icons[i], size: large ? 26 : 23, color: color),
                ),
                if (!large)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(labels[i], maxLines: 1, style: style),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _IndicatorClip extends CustomClipper<RRect> {
  _IndicatorClip(this.position, this.rtl, this.liquid)
    : super(reclip: position);

  final AnimationController position;
  final bool rtl;
  final bool liquid;

  @override
  RRect getClip(Size size) {
    final cell = size.width / 3;
    final index = position.value.clamp(0.0, 2.0);
    final center = (rtl ? 2.5 - index : index + .5) * cell;
    final stretch = liquid
        ? (position.velocity.abs() * .015).clamp(0.0, .16)
        : 0.0;
    final width = cell * (1 + stretch);
    final inset = 1 + stretch * size.height * .3;
    final left = (center - width / 2).clamp(0.0, size.width - width);
    final bounds = Rect.fromLTWH(left, inset, width, size.height - 2 * inset);
    return RRect.fromRectAndRadius(
      bounds,
      Radius.circular(bounds.height * (.5 - stretch)),
    );
  }

  @override
  bool shouldReclip(_IndicatorClip oldClipper) =>
      position != oldClipper.position ||
      rtl != oldClipper.rtl ||
      liquid != oldClipper.liquid;
}
