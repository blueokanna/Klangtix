import '../lan/ktix.dart';
import '../lan/session.dart';
import 'design.dart';
import 'formatting.dart';
import 'labels.dart';

class LinkPanel extends StatefulWidget {
  const LinkPanel({super.key, required this.session, required this.onStart});
  final LanSession session;
  final ValueChanged<String> onStart;

  @override
  State<LinkPanel> createState() => _LinkPanelState();
}

class _LinkPanelState extends State<LinkPanel> {
  final _form = GlobalKey<FormState>();
  String _router = '';

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final report = session.linkReport;
    final link = report?.link;
    final colors = context.colors;
    Widget metric(String title, String value, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.type.labelLarge),
        Text(value, textDirection: TextDirection.ltr, style: context.type.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
      ]),
    );
    String rate(double? value) => value == null ? '—' : '${context.metric(value, digits: value == value.roundToDouble() ? 0 : 1)} Mbps';
    return Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AnimatedContainer(
        duration: context.reduce ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(session.active ? 22 : 32)),
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            DecoratedBox(decoration: ShapeDecoration(color: colors.primaryContainer, shape: emblem(session.active)), child: Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.router_rounded, color: colors.onPrimaryContainer))),
            const SizedBox(width: 12),
            Expanded(child: Text(context.t('Wi-Fi 链路', 'Wi-Fi link'), style: context.type.titleLarge)),
          ]),
          const SizedBox(height: 14),
          Text(context.t('这里显示的是 Wi-Fi 协商速率。如需测量实际吞吐量，请连接测速服务器。', 'These are negotiated Wi-Fi rates. Use a server to measure throughput.')),
          const SizedBox(height: 18),
          TextFormField(
            key: const ValueKey('ktix-router'),
            textDirection: TextDirection.ltr,
            enabled: !session.active,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            inputFormatters: [networkDigits],
            decoration: InputDecoration(labelText: context.t('路由器地址', 'Router address'), hintText: link?.router ?? context.t('自动检测', 'Detected automatically'), floatingLabelBehavior: FloatingLabelBehavior.always, errorMaxLines: 4),
            validator: (value) => _router.isEmpty || privateRouter(_router) != null ? null : context.t('请输入私有 IPv4 地址。', 'Use a private IPv4 address.'),
            onChanged: (value) { _router = value.trim(); session.reset(); },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('ktix-run'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              if (session.active) {session.stop(); return;}
              if (_form.currentState!.validate()) widget.onStart(_router);
            },
            icon: Icon(session.active ? Icons.stop_rounded : Icons.wifi_tethering_rounded),
            label: Text(session.active ? context.t('停止测速', 'Stop test') : context.t('检测链路', 'Check link')),
          ),
          if (session.active) ...[const SizedBox(height: 12),const LinearProgressIndicator()],
        ]),
      ),
      const SizedBox(height: 12),
      Semantics(liveRegion: true, child: DecoratedBox(
        decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(30)),
        child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 16, children: [
            metric(context.t('接收链路速率', 'Receive link rate'), rate(link?.receive), colors.primary),
            metric(context.t('发送链路速率', 'Transmit link rate'), rate(link?.transmit), colors.tertiary),
          ]),
          if (link?.router != null) ...[
            const Divider(),
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 16, children: [
              metric(context.t('路由器往返延迟', 'Router latency'), report?.medianMs == null ? '—' : '${context.metric(report!.medianMs)} ms', colors.primary),
              metric(context.t('收到的回显应答', 'Echo replies'), '${context.integer(report!.responses)} / ${context.integer(echoCount)}', colors.secondary),
            ]),
          ],
          if (session.phase == LanPhase.failed || link?.router != null && report!.responses == 0)
            Text(context.t('未收到回显应答，或系统不支持 ICMP。', 'No echo reply or ICMP unavailable.'))
          else if (report != null && !report.hasData)
            Text(context.t('无法获取链路信息。请连接 Wi-Fi 或输入路由器地址。', 'No link data available. Connect to Wi-Fi or enter your router address.')),
        ])),
      )),
    ]));
  }
}
