import 'dart:ui' as ui;

import 'design.dart';
import 'dock_selector.dart';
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

class _GlassNavigationState extends State<GlassNavigation> {
  static final _aero = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16);
  static final _soft = ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8);
  ui.FragmentShader? _lens;
  ui.ImageFilter? _refraction;
  bool _needed = false;
  bool _loading = false;

  void _syncLens() {
    _needed =
        widget.style == GlassStyle.liquid &&
        MediaQuery.sizeOf(context).width < 860 &&
        !MediaQuery.highContrastOf(context) &&
        ui.ImageFilter.isShaderFilterSupported;
    if (!_needed) {
      _releaseLens();
    } else if (_lens == null && !_loading) {
      _loadLens();
    }
  }

  void _releaseLens() {
    _refraction = null;
    _lens?.dispose();
    _lens = null;
  }

  Future<void> _loadLens() async {
    _loading = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/liquid.frag',
      );
      if (!mounted || !_needed) return;
      final lens = _lens = program.fragmentShader();
      final filter = ui.ImageFilter.compose(
        outer: ui.ImageFilter.shader(lens, filterQuality: FilterQuality.low),
        inner: _soft,
      );
      setState(() => _refraction = filter);
    } on Exception {
      _releaseLens();
    } on UnsupportedError {
      _releaseLens();
    } finally {
      _loading = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLens();
  }

  @override
  void didUpdateWidget(GlassNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style) _syncLens();
  }

  @override
  void dispose() {
    _releaseLens();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final liquid = widget.style == GlassStyle.liquid;
    final highContrast = MediaQuery.highContrastOf(context);
    final filter = liquid ? _refraction ?? _soft : _aero;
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
            enabled: !highContrast && MediaQuery.sizeOf(context).width < 860,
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
                child: DockSelector(
                  index: widget.index,
                  busy: widget.busy,
                  liquid: liquid,
                  onSelect: widget.onSelect,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
