import 'design.dart';
import 'glass.dart';
import 'labels.dart';

enum Palette {
  jade(Color(0xff006d59)),
  indigo(Color(0xff4356bc)),
  amber(Color(0xffad6600)),
  rose(Color(0xffaf395f));

  const Palette(this.color);
  final Color color;

  String nameFor(BuildContext context) => switch (this) {
    jade => context.t('翡翠绿', 'Jade'),
    indigo => context.t('靛蓝', 'Indigo'),
    amber => context.t('琥珀橙', 'Amber'),
    rose => context.t('玫瑰红', 'Rose'),
  };
}

class AppearanceSheet extends StatelessWidget {
  const AppearanceSheet({
    super.key,
    required this.mode,
    required this.glass,
    required this.palette,
  });

  final ThemeMode mode;
  final GlassStyle glass;
  final Palette palette;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget heading(String text) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 20, 4, 10),
      child: Text(text, style: context.type.titleSmall),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(context.t('外观', 'Appearance'), style: context.type.headlineSmall)),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final item in ThemeMode.values)
              ChoiceChip(
                avatar: Icon(switch (item) {
                  ThemeMode.system => Icons.brightness_auto_rounded,
                  ThemeMode.light => Icons.light_mode_rounded,
                  ThemeMode.dark => Icons.dark_mode_rounded,
                }, size: 18),
                label: Text(switch (item) {
                  ThemeMode.system => context.t('跟随系统', 'System'),
                  ThemeMode.light => context.t('浅色', 'Light'),
                  ThemeMode.dark => context.t('深色', 'Dark'),
                }),
                selected: mode == item,
                showCheckmark: false,
                onSelected: (_) => Navigator.pop(context, item),
              ),
          ]),
          heading(context.t('导航栏样式', 'Navigation style')),
          _OptionGrid(
            children: [
              for (final style in GlassStyle.values)
                _AppearanceOption(
                  value: style,
                  selected: style == glass,
                  label: style == GlassStyle.aero ? 'AeroGlass' : 'LiquidGlass',
                  icon: Icon(style == GlassStyle.aero ? Icons.blur_on_rounded : Icons.water_drop_rounded),
                ),
            ],
          ),
          heading(context.t('主题色', 'Theme color')),
          _OptionGrid(
            children: [
              for (final tone in Palette.values)
                _AppearanceOption(
                  value: tone,
                  selected: palette == tone,
                  label: tone.nameFor(context),
                  icon: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: emblem(palette == tone).copyWith(side: BorderSide(color: colors.outlineVariant)),
                      color: tone.color,
                    ),
                    child: const SizedBox.square(dimension: 26),
                  ),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}

class _OptionGrid extends StatelessWidget {
  const _OptionGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final single = box.maxWidth < MediaQuery.textScalerOf(context).scale(320);
      final width = single ? box.maxWidth : (box.maxWidth - 6) / 2;
      return Wrap(spacing: 6, runSpacing: 6, children: [
        for (final child in children) SizedBox(width: width, child: child),
      ]);
    },
  );
}

class _AppearanceOption extends StatelessWidget {
  const _AppearanceOption({
    required this.value,
    required this.label,
    required this.icon,
    required this.selected,
  });

  final Enum value;
  final String label;
  final Widget icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = selected ? colors.onPrimaryContainer : colors.onSurface;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(selected ? 26 : 14));
    return Semantics(
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceContainerHigh,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => Navigator.pop(context, value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: IconTheme.merge(
                data: IconThemeData(color: foreground),
                child: Row(children: [
                  icon,
                  const SizedBox(width: 8),
                  Expanded(child: Text(label, style: context.type.labelLarge?.copyWith(color: foreground))),
                  if (selected) const Icon(Icons.check_rounded, size: 18),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
