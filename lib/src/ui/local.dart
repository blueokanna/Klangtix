import 'package:flutter/services.dart';

import '../lan/session.dart';
import 'link_panel.dart';
import 'design.dart';
import 'formatting.dart';
import 'glass.dart';
import 'labels.dart';

class LocalPage extends StatefulWidget {
  const LocalPage({super.key, required this.session, required this.onStart, required this.onLink});
  final ValueChanged<String> onLink;
  final LanSession session;
  final ValueChanged<LanOptions> onStart;

  @override
  State<LocalPage> createState() => _LocalPageState();
}

class _LocalPageState extends State<LocalPage> {
  static final _portPattern = RegExp(r'^[0-9]{4,5}$');
  final _form = GlobalKey<FormState>();
  final _host = TextEditingController(text: '127.0.0.1');
  final _ports = {
    for (final protocol in LanProtocol.values)
      protocol: TextEditingController(text: '${protocol.port}'),
  };
  TextEditingController get _port => _ports[_protocol]!;
  LanProtocol _protocol = LanProtocol.openSpeedTest;
  bool _server = false;
  bool _router = false;
  int _seconds = 5;
  String _bind = '127.0.0.1';
  List<String> _interfaces = const ['127.0.0.1'];
  bool _refreshing = false;
  bool _unavailable = false;

  late bool _active;

  @override
  void initState() {
    super.initState();
    _active = widget.session.active;
    widget.session.addListener(_updateForm);
  }

  @override
  void didUpdateWidget(LocalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_updateForm);
      _active = widget.session.active;
      widget.session.addListener(_updateForm);
    }
  }

  void _updateForm() {
    final active = widget.session.active;
    if (active != _active) setState(() => _active = active);
  }

  @override
  void dispose() {
    widget.session.removeListener(_updateForm);
    _host.dispose();
    for (final controller in _ports.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing || widget.session.active) return;
    setState(() => _refreshing = true);
    try {
      final ips = await localInterfaces();
      if (!mounted || widget.session.active) return;
      _interfaces = ips;
      _unavailable = ips.length == 1;
      if (!ips.contains(_bind)) _bind = ips.first;
    } on Exception {
      _unavailable = true;
      _interfaces = const ['127.0.0.1'];
      _bind = _interfaces.first;
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _change(VoidCallback update) {
    if (widget.session.active) return;
    widget.session.reset();
    setState(update);
  }

  void _run() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.session.active) {
      widget.session.stop();
      return;
    }
    if (!_form.currentState!.validate()) return;
    widget.onStart(
      LanOptions(
        protocol: _protocol,
        server: _server,
        host: _server ? _bind : _host.text.trim(),
        port: int.parse(_port.text),
        seconds: _seconds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
      final active = _active;
      final colors = context.colors;
      final narrow =
          MediaQuery.sizeOf(context).width < 380 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      final heading = context.t('局域网', 'Local network');
      final start = _server
          ? context.t('启动服务', 'Start server')
          : context.t('开始局域网测速', 'Run local test');
      final stop = _server
          ? context.t('停止服务', 'Stop server')
          : context.t('停止测速', 'Stop test');
      final address = _server
          ? Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(_bind),
                    initialValue: _bind,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.t('网络接口', 'Network interface'),
                    ),
                    items: [
                      for (final ip in _interfaces)
                        DropdownMenuItem(
                          value: ip,
                          child: Text(
                            ip == '127.0.0.1'
                                ? context.t('仅限本机', 'This device only')
                                : ip,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: active || _refreshing
                        ? null
                        : (ip) {
                            if (ip != null) _change(() => _bind = ip);
                          },
                  ),
                ),
                IconButton(
                  tooltip: context.t('刷新接口', 'Refresh interfaces'),
                  onPressed: active || _refreshing ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            )
          : TextFormField(
              key: const ValueKey('lan-address'),
              controller: _host,
              textDirection: TextDirection.ltr,
              enabled: !active,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.url,
              inputFormatters: [networkDigits],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.t('服务器地址', 'Server address'),
                errorMaxLines: 4,
              ),
              validator: (text) => lanAddress(text ?? '') == null
                  ? context.t(
                      '请输入私有 IPv4 地址或回环地址。',
                      'Use a private IPv4 address or loopback.',
                    )
                  : null,
              onChanged: (_) => widget.session.reset(),
            );
      final port = TextFormField(
        key: const ValueKey('lan-port'),
        controller: _port,
        textDirection: TextDirection.ltr,
        enabled: !active,
        keyboardType: TextInputType.number,
        inputFormatters: [networkDigits],
        decoration: InputDecoration(
          labelText: context.t('端口', 'Port'),
          errorMaxLines: 5,
        ),
        validator: (text) {
          final port = text != null && _portPattern.hasMatch(text) ? int.parse(text) : 0;
          return port < 1024 || port > 65535
              ? context.t(
                  '端口范围为 1024 至 65535。',
                  'Use a port from 1024 to 65535.',
                )
              : null;
        },
        onChanged: (_) => widget.session.reset(),
      );
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, dockInset(context) + 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 6,
                  ),
                  child: Text(
                    heading,
                    style: context.type.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const ValueKey('ktix'),
                      avatar: const Icon(Icons.wifi_rounded, size: 18),
                      label: const Text('ktix'),
                      showCheckmark: false,
                      selected: _router,
                      onSelected: active ? null : (selected) {
                        if (selected) _change(() => _router = true);
                      },
                    ),
                    for (final protocol in LanProtocol.values)
                      ChoiceChip(
                        avatar: Icon(
                          protocol == LanProtocol.openSpeedTest ? Icons.speed_rounded : Icons.swap_horiz_rounded,
                          size: 18,
                        ),
                        key: ValueKey('lan-${protocol.name}'),
                        label: Text(protocol.label),
                        showCheckmark: false,
                        selected: !_router && _protocol == protocol,
                        onSelected: active ? null : (selected) {
                          if (!selected) return;
                          _change(() {
                            _router = false;
                            _protocol = protocol;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_router)
                  ListenableBuilder(
                    listenable: widget.session,
                    builder: (context, _) => LinkPanel(session: widget.session, onStart: widget.onLink),
                  )
                else ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(narrow ? 14 : 20),
                    child: Form(
                      key: _form,
                      child: Column(
                        key: ValueKey((_server, _protocol)),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: false,
                                icon: narrow
                                    ? null
                                    : const Icon(Icons.devices_rounded),
                                label: Text(context.t('客户端', 'Client'), key: const ValueKey('lan-client')),
                              ),
                              ButtonSegment(
                                value: true,
                                icon: narrow
                                    ? null
                                    : const Icon(Icons.dns_rounded),
                                label: Text(context.t('服务端', 'Server'), key: const ValueKey('lan-server')),
                              ),
                            ],
                            selected: {_server},
                            onSelectionChanged: active
                                ? null
                                : (value) {
                                    _change(() => _server = value.single);
                                    if (_server) _refresh();
                                  },
                          ),
                          const SizedBox(height: 16),
                          if (narrow || _server) ...[
                            address,
                            const SizedBox(height: 12),
                            port,
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 2, child: address),
                                const SizedBox(width: 12),
                                Expanded(child: port),
                              ],
                            ),
                          if (_server && _unavailable)
                            Text(
                              context.t(
                                '没有可用的局域网接口',
                                'Network interfaces unavailable',
                              ),
                            ),
                          if (!_server) ...[
                            const SizedBox(height: 16),
                            Text(
                              context.t('每个方向的时长', 'Duration per direction'),
                              style: context.type.labelLarge,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final seconds in [3, 5, 10])
                                  ChoiceChip(
                                    key: ValueKey('lan-duration-$seconds'),
                                    label: Text(
                                      '${context.integer(seconds)} s',
                                    ),
                                    selected: _seconds == seconds,
                                    onSelected: active ? null : (selected) {
                                      if (selected) _change(() => _seconds = seconds);
                                    },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _server && _bind != '127.0.0.1'
                                      ? context.t(
                                          '请使用可信网络。服务运行期间，网络中的其他设备可发送测速流量。',
                                          'Use a trusted network. Other devices on this network can send test traffic while the server is running.',
                                        )
                                      : context.t(
                                          '本地流量未加密，请仅测试受你控制的设备。',
                                          'Local traffic is unencrypted. Test only devices you control.',
                                        ),
                                  style: context.type.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            key: const ValueKey('lan-run'),
                            onPressed: _server && _refreshing ? null : _run,
                            style: FilledButton.styleFrom(
                              backgroundColor: active
                                  ? colors.error
                                  : colors.primary,
                              foregroundColor: active
                                  ? colors.onError
                                  : colors.onPrimary,
                              minimumSize: const Size(0, 56),
                            ),
                            icon: Icon(
                              active
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              active ? stop : start,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ListenableBuilder(
                  listenable: widget.session,
                  builder: (context, _) => _LocalReadout(
                    session: widget.session,
                    server: _server,
                    protocol: _protocol,
                  ),
                ),
                ],
              ],
            ),
          ),
        ),
      );
  }
}

class _LocalReadout extends StatelessWidget {
  const _LocalReadout({
    required this.session,
    required this.server,
    required this.protocol,
  });
  final LanSession session;
  final bool server;
  final LanProtocol protocol;

  @override
  Widget build(BuildContext context) {
    final phase = session.phase;
    final status = switch (phase) {
      LanPhase.idle => context.t('准备就绪', 'Ready'),
      LanPhase.binding => context.t('正在连接', 'Connecting'),
      LanPhase.listening => context.t('正在监听', 'Listening'),
      LanPhase.download => context.t('正在下载', 'Downloading'),
      LanPhase.upload => context.t('正在上传', 'Uploading'),
      LanPhase.complete => context.t('测速完成', 'Test complete'),
      LanPhase.stopped => context.t('已停止', 'Stopped'),
      LanPhase.failed when session.hasListened => context.t(
        '服务意外停止。',
        'Server stopped unexpectedly.',
      ),
      LanPhase.failed =>
        server
            ? context.t(
                '服务启动失败，请检查网络接口和端口。',
                'Could not start the server. Check the interface and port.',
              )
            : context.t(
                '连接失败，请检查服务器、地址、端口和防火墙。',
                'Connection failed. Check the server, address, port and firewall.',
              ),
    };
    final colors = context.colors;
    final failed = phase == LanPhase.failed;
    final endpoint = session.options?.endpoint;
    final address = protocol == LanProtocol.openSpeedTest
        ? 'http://$endpoint/'
        : endpoint;
    return AnimatedContainer(
      duration: context.reduce
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: failed ? colors.errorContainer : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(session.active ? 22 : 32),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: context.reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                width: 42,
                height: 42,
                decoration: ShapeDecoration(
                  shape: emblem(session.active),
                  color: failed ? colors.error : colors.primaryContainer,
                ),
                child: Icon(
                  failed
                      ? Icons.warning_rounded
                      : server
                      ? Icons.dns_rounded
                      : Icons.swap_vert_rounded,
                  color: failed ? colors.onError : colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    status,
                    style: context.type.titleMedium?.copyWith(
                      color: failed
                          ? colors.onErrorContainer
                          : colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (phase == LanPhase.listening && address != null) ...[
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    address,
                    textDirection: TextDirection.ltr,
                  ),
                ),
                IconButton(
                  tooltip: context.t('复制地址', 'Copy address'),
                  onPressed: () async {
                    final copied = context.t('地址已复制', 'Address copied');
                    final error = context.t('剪贴板不可用', 'Clipboard unavailable');
                    var message = copied;
                    try {
                      await Clipboard.setData(ClipboardData(text: address));
                    } on PlatformException {
                      message = error;
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(message),
                          margin: EdgeInsets.fromLTRB(
                            16,
                            12,
                            16,
                            dockInset(context) + 12,
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            Text(
              session.latest == null
                  ? context.t('等待客户端连接', 'Waiting for a client')
                  : context.t('最近一次传输', 'Last transfer'),
            ),
          ],
          if (protocol == LanProtocol.iperf3)
            Text(
              context.t('单路 TCP', 'One TCP stream'),
              style: context.type.bodySmall,
            ),
          if (!server || session.latest != null) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 32,
              runSpacing: 12,
              children: [
                if (!server || session.latest?.upload == false)
                  _reading(
                    context,
                    session.download,
                    server ? context.t('发送', 'Sending') : context.download,
                    context.downColor,
                  ),
                if (!server || session.latest?.upload == true)
                  _reading(
                    context,
                    session.upload,
                    server ? context.t('接收', 'Receiving') : context.upload,
                    context.upColor,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _reading(
    BuildContext context,
    LanSample? sample,
    String title,
    Color color,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(title, style: context.type.labelLarge),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${context.metric(sample?.mbps)} Mbps',
          style: context.type.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (sample != null)
        Text(
          '${context.dataSize(sample.bytes)} · ${context.metric(sample.elapsed.inMicroseconds / 1e6, digits: 2)} s',
          style: context.type.bodySmall,
        ),
    ],
  );
}
