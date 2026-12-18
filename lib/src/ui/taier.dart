import 'package:flutter/services.dart';

import '../network/model.dart';
import '../network/taier.dart';
import 'design.dart';
import 'formatting.dart';
import 'labels.dart';

const _chinese = TextStyle(fontFamilyFallback: ['Noto Sans SC']);

class TaierList extends StatefulWidget {
  const TaierList({super.key, required this.query});
  final String query;
  @override
  State<TaierList> createState() => _TaierListState();
}

class _TaierListState extends State<TaierList> {
  Future<List<TaierSite>> _load() async {
    final text = await rootBundle.loadString('assets/nodes/taier.json', cache: false);
    final sites = TaierSite.parse(text);
    _regions = sites.map((s) => s.region).toSet().toList()..sort();
    _carriers = sites.map((s) => s.carrier).toSet().toList()..sort();
    return sites;
  }

  late Future<List<TaierSite>> _sites = _load();
  late List<String> _regions, _carriers;
  String _region = '', _carrier = '';

  Widget _filter(String label, List<String> choices, String value, ValueChanged<String> change) {
    return PopupMenuButton<String>(
      tooltip: label,
      initialValue: value,
      onSelected: change,
      itemBuilder: (_) => [
        for (final choice in ['', ...choices])
          CheckedPopupMenuItem(
            value: choice,
            checked: choice == value,
            child: Text(choice.isEmpty ? label : choice, style: choice.isEmpty ? null : _chinese),
          ),
      ],
      child: Chip(
        avatar: const Icon(Icons.arrow_drop_down_rounded),
        label: Text(value.isEmpty ? label : value, style: value.isEmpty ? null : _chinese),
        backgroundColor: value.isEmpty ? null : context.colors.secondaryContainer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<TaierSite>>(
    future: _sites,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return SliverToBoxAdapter(child: TextButton(
          onPressed: () => setState(() => _sites = _load()),
          child: Text(context.t('重试', 'Retry')),
        ));
      }
      final sites = snapshot.data;
      if (sites == null) {
        return SliverToBoxAdapter(child: Center(child: context.reduce ? const Icon(Icons.hourglass_top) : directoryLoader));
      }
      final query = MainlandQuery(widget.query);
      final matches = sites.where((site) =>
        (_region.isEmpty || _region == site.region) &&
        (_carrier.isEmpty || _carrier == site.carrier) &&
        (widget.query.isEmpty || site.matches(query)),
      ).toList(growable: false);
      return SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _filter(context.t('全部省份', 'All regions'), _regions, _region, (v) => setState(() => _region = v)),
              _filter(context.t('全部运营商', 'All carriers'), _carriers, _carrier, (v) => setState(() => _carrier = v)),
              Text('${context.integer(matches.length)} / ${context.integer(sites.length)}', style: context.type.labelLarge),
            ]),
            const SizedBox(height: 6),
            Text(context.t('仅测量所选节点的 TCP 建连时间，不测量下载或上传速率。', 'Measures TCP connection time to one selected node. No download or upload test.'), style: context.type.bodySmall),
            if (matches.isEmpty) Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(context.t('无匹配结果，请更换城市或运营商。', 'No matches. Try a different city or provider.')),
            ),
          ]),
        )),
        SliverList.builder(
          itemCount: matches.length,
          itemBuilder: (context, index) {
            final site = matches[index];
            return ListTile(
              key: ValueKey(site.address),
              title: Text(site.name, style: _chinese),
              subtitle: Text('${site.region} · ${site.address}', style: _chinese, textDirection: TextDirection.ltr),
              trailing: const Icon(Icons.timer_outlined),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _LinkSheet(site),
              ),
            );
          },
        ),
      ]);
    },
  );
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet(this.site);
  final TaierSite site;
  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  TcpCheck? _active;
  TcpSample? _sample;
  bool _failed = false;

  Future<void> _start() async {
    if (_active != null) return;
    final check = TcpCheck(widget.site);
    setState(() {
      _sample = null;
      _failed = false;
      _active = check;
    });
    try {
      await for (final value in check.run()) {
        if (!mounted || _active != check) return;
        setState(() => _sample = value);
      }
    } on Exception {
      if (mounted && _active == check) setState(() => _failed = true);
    } finally {
      check.cancel();
      if (mounted && _active == check) setState(() => _active = null);
    }
  }

  @override
  void dispose() {
    _active?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sample = _sample;
    final running = _active != null;
    final noReply = sample?.attempts == TcpCheck.attempts && sample!.times.isEmpty;
    String ms(double? value) => value == null ? '—' : '${context.metric(value)} ms';
    return PopScope<void>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _active?.cancel();
      },
      child: SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.site.name, style: context.type.headlineSmall?.merge(_chinese)),
        Text(widget.site.address, textDirection: TextDirection.ltr),
        const SizedBox(height: 20),
        Text(context.t('TCP 建连延迟', 'TCP connect time'), style: context.type.titleMedium),
        Text(ms(sample?.median), style: context.type.displaySmall?.copyWith(color: context.colors.primary)),
        Text('${context.jitter}  ${ms(sample?.latency?.jitter)}'),
        Text('${context.t('成功连接', 'Successful connections')}  ${context.integer(sample?.times.length ?? 0)} / ${context.integer(sample?.attempts ?? 0)}'),
        const SizedBox(height: 12),
        if (running) LinearProgressIndicator(value: (sample?.attempts ?? 0) / TcpCheck.attempts),
        if (_failed || noReply) Text(context.t('无法建立 TCP 连接，请更换节点或稍后重试。', 'TCP connection failed. Try another node or retry later.'), style: TextStyle(color: context.colors.error)),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: running ? () {
            _active?.cancel();
            setState(() => _active = null);
          } : _start,
          icon: Icon(running ? Icons.stop_rounded : Icons.play_arrow_rounded),
          label: Text(running ? context.t('停止测速', 'Stop test') : context.t('检测链路', 'Check link')),
        ),
      ]),
    )));
  }
}
