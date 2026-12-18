import 'package:flutter/services.dart';

import '../controller.dart';
import '../lan/session.dart';
import 'design.dart';
import 'glass.dart';
import 'home.dart';
import 'labels.dart';
import 'local.dart';
import 'motion.dart';
import 'panels.dart';
import 'translations.dart';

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

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.dashboard,
    required this.mode,
    required this.palette,
    required this.onPalette,
    required this.locale,
    required this.onTheme,
    required this.onLocale,
  });
  final Dashboard dashboard;
  final ThemeMode mode;
  final Palette palette;
  final ValueChanged<Palette> onPalette;
  final Locale? locale;
  final ValueChanged<ThemeMode> onTheme;
  final ValueChanged<Locale?> onLocale;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final local = LanSession();
  int tab = 0;
  final _pages = <int>{0};
  GlassStyle style = GlassStyle.liquid;
  int? busy;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.dashboard.addListener(_update);
    local.addListener(_update);
  }

  void _update() {
    final next = widget.dashboard.current.running
        ? 0
        : local.active
        ? 1
        : null;
    if (busy != next && mounted) setState(() => busy = next);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      local.stop();
      widget.dashboard.stop();
    }
  }

  @override
  void dispose() {
    widget.dashboard.removeListener(_update);
    local.removeListener(_update);
    local.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _select(int next) {
    if (next == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _pages.add(next);
      tab = next;
    });
  }

  void _start(LanOptions? options, {String? router}) {
    if (widget.dashboard.current.running || local.active) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.dashboard.current.running
                  ? context.t('请先停止当前测速', 'Stop the current test first')
                  : context.t('请先停止局域网任务', 'Stop the local session first'),
            ),
            margin: EdgeInsets.fromLTRB(16, 12, 16, dockInset(context) + 12),
          ),
        );
      return;
    }
    if (router != null) {
      local.startLink(router);
    } else if (options == null) {
      widget.dashboard.start();
    } else {
      local.start(options);
    }
  }

  Future<void> _language() async {
    final selection = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .72,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  context.t('语言', 'Language'),
                  style: context.type.headlineSmall,
                ),
              ),
              for (int i = -1; i < appLocales.length; i++)
                ListTile(
                  selected: i < 0
                      ? widget.locale == null
                      : widget.locale == appLocales[i],
                  selectedTileColor: context.colors.secondaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  leading: Icon(
                    (i < 0
                            ? widget.locale == null
                            : widget.locale == appLocales[i])
                        ? Icons.check_circle_rounded
                        : Icons.language_rounded,
                  ),
                  title: i < 0
                      ? Text(context.t('跟随系统', 'System default'))
                      : Text(
                          localeName(appLocales[i]),
                          locale: appLocales[i],
                          style: TextStyle(
                            fontFamilyFallback: fontFallback(appLocales[i]),
                          ),
                        ),
                  onTap: () => Navigator.pop(context, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && selection != null) {
      widget.onLocale(selection < 0 ? null : appLocales[selection]);
    }
  }

  Widget _appearance(BuildContext context) => PopupMenuButton<Object>(
    key: const ValueKey('appearance'),
    tooltip: context.t('外观', 'Appearance'),
    icon: const Icon(Icons.palette_rounded),
    onSelected: (choice) {
      if (choice is ThemeMode) {
        widget.onTheme(choice);
      } else if (choice is Palette) {
        widget.onPalette(choice);
      } else if (choice is GlassStyle) {
        setState(() => style = choice);
      }
    },
    itemBuilder: (context) => [
      for (final mode in ThemeMode.values)
        CheckedPopupMenuItem(
          value: mode,
          checked: widget.mode == mode,
          child: Text(switch (mode) {
            ThemeMode.system => context.t('跟随系统', 'System'),
            ThemeMode.light => context.t('浅色', 'Light'),
            ThemeMode.dark => context.t('深色', 'Dark'),
          }),
        ),
      const PopupMenuDivider(),
      PopupMenuItem(
        enabled: false,
        child: Text(
          context.t('导航栏样式', 'Navigation style'),
          style: context.type.labelLarge,
        ),
      ),
      for (final item in GlassStyle.values)
        CheckedPopupMenuItem(
          value: item,
          checked: item == style,
          child: Text(item == GlassStyle.aero ? 'AeroGlass' : 'LiquidGlass'),
        ),
      const PopupMenuDivider(),
      PopupMenuItem(enabled: false, child: Text(context.t('主题色', 'Theme color'), style: context.type.labelLarge)),
      for (final tone in Palette.values)
        CheckedPopupMenuItem(
          value: tone,
          checked: tone == widget.palette,
          child: Row(children: [
            Icon(Icons.circle, color: tone.color, size: 18),
            const SizedBox(width: 10),
            Flexible(child: Text(tone.nameFor(context))),
          ]),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final shade = context.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    final compact = MediaQuery.sizeOf(context).width < 860;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final dock = GlassNavigation(
      index: tab,
      onSelect: _select,
      style: style,
      busy: busy,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: shade.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: PopScope(
        canPop: tab == 0,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _select(0);
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 12 : 28,
                    vertical: compact ? 2 : 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Image.asset(
                              'assets/branding/mark-black.png',
                              width: 44,
                              height: 44,
                              cacheWidth: 144,
                              color: context.colors.onSurface,
                              excludeFromSemantics: true,
                            ),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Klangtix',
                                  style: context.type.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.9,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!compact)
                        Flexible(flex: 2, child: Center(child: dock)),
                      if (!compact) const Spacer(),
                      IconButton(
                        key: const ValueKey('language'),
                        tooltip: context.t('语言', 'Language'),
                        onPressed: _language,
                        icon: const Icon(Icons.translate_rounded),
                      ),
                      _appearance(context),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final (i, child) in <Widget>[
                            Home(
                              dashboard: widget.dashboard,
                              onStart: () => _start(null),
                            ),
                            LocalPage(session: local, onStart: _start, onLink: (ip) => _start(null, router: ip)),
                            History(dashboard: widget.dashboard),
                          ].indexed)
                            if (_pages.contains(i))
                              PageMotion(
                                key: ValueKey(i),
                                visible: tab == i,
                                immediate: _pages.length == 1 || context.reduce,
                                onHidden: () {
                                  if (mounted && tab != i && i != 1 && _pages.contains(i)) {
                                    setState(() => _pages.remove(i));
                                  }
                                },
                                child: child,
                              ),
                        ],
                      ),
                      if (compact && !keyboard) ...[
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 114,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: const [0, .45, 1],
                                  colors: [
                                    context.colors.surface.withValues(alpha: 0),
                                    context.colors.surface.withValues(alpha: style == GlassStyle.liquid ? .16 : .40),
                                    context.colors.surface.withValues(alpha: .84),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 10,
                          child: Center(child: dock),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
