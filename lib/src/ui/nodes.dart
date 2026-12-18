import 'dart:async';

import 'package:flutter/services.dart';

import '../network/directory.dart';
import '../network/model.dart';
import 'design.dart';
import 'formatting.dart';
import 'labels.dart';
import 'taier.dart';

typedef Selection = ({Node? node, Source automaticSource});

class Nodes extends StatefulWidget {
  const Nodes({
    super.key,
    required this.selected,
    this.automaticSource = Source.global,
  });
  final Node? selected;
  final Source automaticSource;
  @override
  State<Nodes> createState() => _NodesState();
}

class _NodesState extends State<Nodes> {
  final _search = TextEditingController();
  final _directory = DirectoryClient();
  late Source _source;
  List<Node> _items = [];
  final _bundled = <Source, Future<List<Node>>>{};
  bool _loading = false, _failed = false;
  bool _taier = false;
  int _version = 0;
  Timer? _debounce;
  @override
  void initState() {
    super.initState();
    _source = switch (widget.selected?.source) {
      Source.custom => Source.custom,
      Source.mainland => Source.mainland,
      Source.regional => Source.regional,
      null => widget.automaticSource,
      _ => Source.global,
    };
    if (_source == Source.custom) _search.text = widget.selected!.host;
    _fetch();
  }

  @override
  void dispose() {
    _version++;
    _debounce?.cancel();
    _search.dispose();
    _directory.cancel();
    super.dispose();
  }

  void _fetch({bool typing = false}) {
    final token = ++_version;
    final query = _search.text.trim();
    _debounce?.cancel();
    _directory.cancel();
    setState(() {
      _loading = _source != Source.custom && !_taier;
      _failed = false;
      _items = [];
    });
    if (!_loading) return;
    Future<void> load() async {
      try {
        final source = _source;
        final nodes = source == Source.global
            ? await _directory.search(query)
            : (await _bundled.putIfAbsent(
                source,
                () => loadBundledNodes(source, rootBundle.loadString),
              )).where((item) => item.matches(query)).toList(growable: false);
        if (mounted && token == _version) {
          setState(() {
            _items = nodes;
            _loading = false;
          });
        }
      } on Exception {
        if (mounted && token == _version) {
          _bundled.remove(_source);
          setState(() {
            _failed = true;
            _loading = false;
          });
        }
      }
    }

    if (typing && _source == Source.global) {
      _debounce = Timer(const Duration(milliseconds: 500), load);
    } else {
      unawaited(load());
    }
  }

  void _select(Node? value, [Source automaticSource = Source.global]) =>
      Navigator.pop<Selection>(context, (
        node: value,
        automaticSource: automaticSource,
      ));
  @override
  Widget build(BuildContext context) {
    final custom = _source == Source.custom;
    final typed = Node.parse(_search.text);
    final sources = {
      Source.global: context.t('全球', 'Global'),
      Source.mainland: context.t('中国大陆', 'Mainland CN'),
      Source.regional: context.t('亚太', 'Asia Pacific'),
      Source.custom: context.t('自定义', 'Custom'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(context.nodes),
        actions: [
          if (_source == Source.global)
            IconButton(
              onPressed: () => _fetch(),
              icon: const Icon(Icons.refresh_rounded),
              tooltip: context.t('刷新', 'Refresh'),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Material(
                          color: context.colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(26),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              ListTile(
                                leading: const Icon(Icons.auto_awesome_rounded),
                                title: Text(context.automatic),
                                subtitle: Text(
                                  context.t(
                                    '比较附近节点与 Cloudflare 的延迟',
                                    'Compare nearby nodes with Cloudflare',
                                  ),
                                ),
                                onTap: () => _select(null),
                                trailing:
                                    widget.selected == null &&
                                        widget.automaticSource == Source.global
                                    ? const Icon(Icons.check_rounded)
                                    : null,
                              ),
                              ListTile(
                                key: const ValueKey('china-auto'),
                                leading: const Icon(Icons.cell_tower_rounded),
                                title: Text(
                                  context.t('中国大陆自动优选', 'China auto-select'),
                                ),
                                subtitle: Text(
                                  context.t(
                                    '检测中国大陆节点的可用性',
                                    'Test available mainland nodes',
                                  ),
                                ),
                                onTap: () => _select(null, Source.mainland),
                                trailing:
                                    widget.selected == null &&
                                        widget.automaticSource ==
                                            Source.mainland
                                    ? const Icon(Icons.check_rounded)
                                    : null,
                              ),
                              ListTile(
                                leading: const Icon(Icons.cloud_outlined),
                                title: const Text('Cloudflare'),
                                subtitle: Text(
                                  context.t(
                                    '由 Anycast 路由选址',
                                    'Anycast routing',
                                  ),
                                ),
                                onTap: () => _select(Node.edge),
                                trailing: widget.selected == Node.edge
                                    ? const Icon(Icons.check_rounded)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final source in sources.entries)
                              ChoiceChip(
                                showCheckmark: false,
                                label: Text(source.value),
                                selected: _source == source.key,
                                onSelected: (_) {
                                  if (_source == source.key) return;
                                  _source = source.key;
                                  _taier = false;
                                  _search.clear();
                                  _fetch();
                                },
                              ),
                          ],
                        ),
                        if (_source == Source.mainland) ...[
                          const SizedBox(height: 10),
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: false,
                                label: Text(
                                  'HTTPS · ${context.t('测速', 'Speed test')}',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text(
                                  context.t(
                                    '泰尔 · TCP 延迟',
                                    'Taier · TCP latency',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                            selected: {_taier},
                            onSelectionChanged: (values) {
                              _taier = values.single;
                              _fetch();
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          controller: _search,
                          inputFormatters: _source == Source.mainland ? [networkDigits] : null,
                          autocorrect: false,
                          enableSuggestions: false,
                          maxLength: custom ? 255 : 80,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => _fetch(typing: true),
                          onSubmitted: (_) {
                            if (custom && typed != null) {
                              _select(typed);
                            } else {
                              _fetch();
                            }
                          },
                          decoration: InputDecoration(
                            counterText: '',
                            filled: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: BorderSide.none,
                            ),
                            prefixIcon: Icon(
                              custom
                                  ? Icons.dns_outlined
                                  : Icons.search_rounded,
                            ),
                            hintText: _taier
                                ? context.t(
                                    '省市、运营商或 IP 地址',
                                    'City, carrier or IP address',
                                  )
                                : custom
                                ? 'speed.example.org:8080'
                                : _source == Source.global
                                ? context.t(
                                    '城市、国家或运营商，如 Tokyo',
                                    'City, country or ISP, e.g. Tokyo',
                                  )
                                : context.t(
                                    '省市、运营商或节点 ID',
                                    'City, network or ID',
                                  ),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: context.t('清除', 'Clear'),
                                    onPressed: () {
                                      _search.clear();
                                      _fetch();
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (custom) ...[
                          Text(
                            context.t(
                              '仅支持提供 /hello、/download、/upload 的公网 HTTPS 节点。请输入有权测试的域名和端口。',
                              'Enter an authorized public HTTPS host supporting /hello, /download and /upload.',
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: typed == null
                                ? null
                                : () => _select(typed),
                            child: Text(context.t('使用该节点', 'Use this node')),
                          ),
                        ] else if (_taier)
                          const SizedBox.shrink()
                        else if (_loading)
                          Center(
                            child: context.reduce
                                ? const Icon(Icons.hourglass_top)
                                : directoryLoader,
                          )
                        else if (_failed) ...[
                          Text(
                            context.t(
                              '无法读取目录。可尝试亚太、中国大陆或 Cloudflare。',
                              'Directory unavailable. Try Asia Pacific, Mainland CN or Cloudflare.',
                            ),
                          ),
                          TextButton(
                            onPressed: () => _fetch(),
                            child: Text(context.t('重试', 'Retry')),
                          ),
                        ] else if (_items.isEmpty)
                          Text(
                            context.t(
                              '没有匹配的节点。可换用英文地名搜索全球目录。',
                              'No matches. Try a different city or provider.',
                            ),
                          )
                        else
                          Text(
                            '${_source == Source.global ? 'Speedtest.net' : context.t('本地目录', 'Bundled directory')}  ·  ${context.integer(_items.length)}',
                            style: context.type.labelLarge?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_taier)
                  TaierList(query: _search.text)
                else
                  SliverList.builder(
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final node = _items[i];
                      final style = context.nodeStyle(node);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 4,
                        ),
                        title: Text(node.name, style: style),
                        subtitle: Text(
                          node.libreSpeed
                              ? '${node.details}\n${context.t('以 HTTP 请求完成计量上传，服务端不返回字节数。', 'Upload counts completed HTTP requests without a byte receipt.')}'
                              : node.details,
                          style: style,
                        ),
                        trailing: Icon(
                          widget.selected?.host == node.host
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                        ),
                        onTap: () => _select(node),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
