import '../controller.dart';
import '../network/model.dart';
import 'design.dart';
import 'dial.dart';
import 'formatting.dart';
import 'glass.dart';
import 'labels.dart';
import 'motion.dart';
import 'nodes.dart';
import 'panels.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.dashboard, required this.onStart});
  final Dashboard dashboard;
  final VoidCallback onStart;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with SingleTickerProviderStateMixin {
  Dashboard get model => widget.dashboard;
  late final AuroraMotion motion;
  bool reduced = false;
  @override
  void initState() {
    super.initState();
    motion = AuroraMotion(this);
    model.addListener(_animate);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = context.reduce;
    _animate();
  }

  void _animate() => motion.update(model.current, reduce: reduced);
  @override
  void dispose() {
    model.removeListener(_animate);
    motion.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final selected = await Navigator.push<Selection>(
      context,
      MaterialPageRoute(
        builder: (_) => Nodes(
          selected: model.options.node,
          automaticSource: model.options.automaticSource,
        ),
      ),
    );
    if (selected != null && mounted) {
      model.configure(
        RunOptions(
          node: selected.node,
          automaticSource: selected.automaticSource,
          profile: model.options.profile,
          parallel: model.options.parallel,
        ),
      );
    }
  }

  Future<void> _configure() async {
    final options = await settingsPanel(context, model.options);
    if (options != null && mounted) model.configure(options);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, limits) {
            final wide = limits.maxWidth >= 820;
            final compact = !wide && limits.maxHeight < 940;
            final gap = wide
                ? 24.0
                : compact
                ? 10.0
                : 14.0;
            final inset = wide
                ? 32.0
                : limits.maxWidth < 360
                ? 12.0
                : 18.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                inset,
                compact ? 6 : 12,
                inset,
                dockInset(context) + (compact ? 0 : 20),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 1080,
                    minHeight: wide
                        ? (limits.maxHeight - 32).clamp(0, double.infinity)
                        : 0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ListenableBuilder(
                        listenable: model,
                        builder: (context, _) {
                          final state = model.current;
                          final dial = Dial(
                            compact: compact,
                            motion: motion,
                            reading: state,
                            action: state.running ? model.stop : widget.onStart,
                          );
                          final options = model.options;
                          final node = state.node ?? options.node;
                          final china =
                              options.automaticSource == Source.mainland;
                          final nodeStyle = node == null
                              ? null
                              : context.nodeStyle(node);
                          final details = Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (state.error case final error?) ...[
                                Semantics(
                                  liveRegion: true,
                                  child: Container(
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: context.colors.errorContainer,
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      context.describe(error),
                                      style: TextStyle(
                                        color: context.colors.onErrorContainer,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              _Pair(
                                a: _Metric(
                                  compact: compact,
                                  label: context.download,
                                  icon: Icons.south_rounded,
                                  color: context.downColor,
                                  value: state.download?.mbps,
                                  points: model.down,
                                ),
                                b: _Metric(
                                  compact: compact,
                                  label: context.upload,
                                  icon: Icons.north_rounded,
                                  color: context.upColor,
                                  value: state.upload?.mbps,
                                  points: model.up,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _Pair(
                                a: _Metric(
                                  compact: compact,
                                  label: context.latency,
                                  icon: Icons.timer_outlined,
                                  color: context.colors.onSurfaceVariant,
                                  value: state.latency?.median,
                                ),
                                b: _Metric(
                                  compact: compact,
                                  label: context.jitter,
                                  icon: Icons.vibration_rounded,
                                  color: context.colors.onSurfaceVariant,
                                  value: state.latency?.jitter,
                                ),
                              ),
                              SizedBox(height: compact ? 10 : 14),
                              Material(
                                clipBehavior: Clip.antiAlias,
                                color: context.colors.surfaceContainer,
                                borderRadius: BorderRadius.circular(28),
                                child: Column(
                                  children: [
                                    ListTile(
                                      key: const ValueKey('nodes'),
                                      dense: compact,
                                      enabled: !state.running,
                                      onTap: _choose,
                                      leading: const Icon(Icons.public_rounded),
                                      title: Text(
                                        node?.name ??
                                            (china
                                                ? context.t(
                                                    '中国大陆自动优选',
                                                    'China auto-select',
                                                  )
                                                : context.automatic),
                                        style: nodeStyle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        node?.details ??
                                            (china
                                                ? context.t(
                                                    '检测中国大陆节点的可用性',
                                                    'Test available mainland nodes',
                                                  )
                                                : context.t(
                                                    '附近节点与 Cloudflare 择优',
                                                    'Nearby servers and Cloudflare',
                                                  )),
                                        style: nodeStyle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      indent: 54,
                                      endIndent: 18,
                                      color: context.colors.outlineVariant,
                                    ),
                                    ListTile(
                                      key: const ValueKey('settings'),
                                      dense: compact,
                                      enabled: !state.running,
                                      onTap: _configure,
                                      leading: const Icon(Icons.tune_rounded),
                                      title: Text(
                                        '${context.profile(options.profile)} · ${options.parallel ? context.t('四路并行', '4 streams') : context.t('单连接', '1 stream')}',
                                      ),
                                      subtitle: Text(
                                        context.t(
                                          '上下行有效载荷合计最多 ${context.integer(options.profile.mib * 2)} MiB',
                                          'Up to ${context.integer(options.profile.mib * 2)} MiB of combined payload',
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if ((state.download?.dropped ?? 0) +
                                      (state.upload?.dropped ?? 0) >
                                  0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(
                                    context.t(
                                      '部分连接中断，仅统计有效数据。',
                                      'Some connections dropped. Only verified data is counted.',
                                    ),
                                  ),
                                ),
                              if (state.phase == Phase.done &&
                                  model.history.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: TextButton.icon(
                                    onPressed: () =>
                                        copyEntry(context, model.history.first),
                                    icon: const Icon(Icons.copy_rounded),
                                    label: Text(
                                      context.t(
                                        '复制 JSON 结果',
                                        'Copy JSON result',
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                          if (!wide) {
                            return Column(
                              children: [
                                dial,
                                SizedBox(height: gap),
                                details,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(flex: 10, child: dial),
                              SizedBox(width: gap),
                              Expanded(flex: 11, child: details),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair({required this.a, required this.b});
  final Widget a, b;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      if (limits.maxWidth < 310 ||
          MediaQuery.textScalerOf(context).scale(16) > 23) {
        return Column(children: [a, const SizedBox(height: 10), b]);
      }
      return Row(
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      );
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.compact,
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
    this.points,
  });
  final bool compact;
  final String label;
  final IconData icon;
  final Color color;
  final double? value;
  final List<double>? points;
  @override
  Widget build(BuildContext context) {
    final big = points != null;
    final text = context.metric(value);
    final unit = big ? 'Mbps' : 'ms';
    return Semantics(
      label: '$label $text $unit',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: big ? 16 : 14,
          vertical: compact
              ? 10
              : big
              ? 16
              : 14,
        ),
        decoration: BoxDecoration(
          color: big
              ? Color.alphaBlend(
                  color.withValues(alpha: context.dark ? .14 : .09),
                  context.colors.surface,
                )
              : context.colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(big ? 28 : 22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: context.type.titleSmall?.copyWith(color: color),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 4 : 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: text,
                  style:
                      (big
                              ? context.type.headlineLarge
                              : context.type.headlineSmall)
                          ?.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.7,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                  children: [
                    TextSpan(text: ' $unit', style: context.type.labelLarge),
                  ],
                ),
              ),
            ),
            if (big) ...[
              SizedBox(height: compact ? 4 : 8),
              RepaintBoundary(
                child: CustomPaint(
                  size: Size(double.infinity, compact ? 22 : 32),
                  painter: Sparkline(points!, color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
