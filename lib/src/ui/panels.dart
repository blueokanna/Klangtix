import 'dart:convert';

import 'package:flutter/services.dart';

import '../controller.dart';
import '../network/model.dart';
import 'design.dart';
import 'formatting.dart';
import 'glass.dart';
import 'labels.dart';

Future<RunOptions?> settingsPanel(BuildContext context, RunOptions current) {
  var profile = current.profile;
  var parallel = current.parallel;
  return showModalBottomSheet<RunOptions>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, change) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.settings, style: context.type.headlineSmall),
              const SizedBox(height: 16),
              Text(
                context.t(
                  '每个方向达到时长或流量上限即停止。',
                  'Each direction stops at the time or payload limit.',
                ),
              ),
              const SizedBox(height: 8),
              for (final value in Profile.values)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  selectedTileColor: context.colors.secondaryContainer,
                  selected: value == profile,
                  leading: Icon(
                    value == profile
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(context.profile(value)),
                  subtitle: Text(
                    '${context.integer(value.seconds)} s · ${context.integer(value.mib)} MiB ${context.t('每方向', 'per direction')}',
                  ),
                  onTap: () => change(() => profile = value),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.t('并行连接', 'Parallel connections')),
                subtitle: Text(
                  parallel
                      ? context.t('最多 4 路并发', 'Up to 4 connections')
                      : context.t('单连接', 'One connection'),
                ),
                value: parallel,
                onChanged: (v) => change(() => parallel = v),
              ),
              Text(
                context.t(
                  '测速节点可见你的公网 IP。上传内容为本地生成的随机字节。运营商计费可能包含额外的协议开销。',
                  'Nodes see your public IP. Uploads use generated random bytes. Carrier accounting may include protocol overhead.',
                ),
                style: context.type.bodySmall,
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  RunOptions(
                    node: current.node,
                    automaticSource: current.automaticSource,
                    profile: profile,
                    parallel: parallel,
                  ),
                ),
                child: Text(context.t('应用设置', 'Apply')),
              ),
              TextButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'Klangtix',
                  applicationLegalese: 'PolyForm Shield 1.0.0',
                ),
                child: Text(context.t('软件许可', 'Licenses')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> copyEntry(BuildContext context, RecordEntry entry) async {
  final data = entry.result;
  final node = data.node!;
  final json = jsonEncode({
    'completedUtc': entry.at.toUtc().toIso8601String(),
    'endpoint': node.host,
    'directory': node.source.name,
    'serverId': node.id,
    'uploadVerification': node.libreSpeed ? 'httpCompletion' : 'byteCount',
    'profile': entry.options.profile.name,
    'connections': entry.options.connections,
    'downloadDropped': data.download!.dropped,
    'uploadDropped': data.upload!.dropped,
    'httpMedianMs': data.latency!.median,
    'httpJitterMs': data.latency!.jitter,
    'downloadMbps': data.download!.mbps,
    'downloadBytes': data.download!.bytes,
    'downloadUs': data.download!.elapsed.inMicroseconds,
    'uploadMbps': data.upload!.mbps,
    'uploadBytes': data.upload!.bytes,
    'uploadUs': data.upload!.elapsed.inMicroseconds,
  });
  var success = true;
  try {
    await Clipboard.setData(ClipboardData(text: json));
  } on PlatformException {
    success = false;
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        margin: EdgeInsets.fromLTRB(16, 12, 16, dockInset(context) + 12),
        content: Text(
          success
              ? context.t('已复制 JSON 结果', 'JSON result copied')
              : context.t('剪贴板不可用', 'Clipboard unavailable'),
        ),
      ),
    );
}

class History extends StatelessWidget {
  const History({super.key, required this.dashboard});
  final Dashboard dashboard;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: dashboard,
    builder: (context, _) {
      final records = dashboard.history;
      return Scaffold(
        appBar: AppBar(
          title: Text(context.history),
          actions: [
            if (records.isNotEmpty)
              IconButton(
                tooltip: context.t('清空记录', 'Clear history'),
                onPressed: () async {
                  final clear = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(
                        context.t('清空本次会话的记录？', 'Clear session history?'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(context.t('取消', 'Cancel')),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(context.t('清空', 'Clear')),
                        ),
                      ],
                    ),
                  );
                  if (clear == true && context.mounted) {
                    dashboard.clearHistory();
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  dockInset(context) + 20,
                ),
                children: [
                  Text(
                    context.t(
                      '仅保留本次启动后最近 25 次完整测速。退出应用后清除。',
                      'Up to 25 completed tests are held in memory until exit.',
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (records.isEmpty)
                    Center(
                      child: Text(
                        context.t('暂无完整测速记录', 'No completed tests yet'),
                        style: context.type.titleMedium,
                      ),
                    ),
                  for (final entry in records)
                    Card.filled(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.result.node!.name,
                                    style: context.nodeStyle(
                                      entry.result.node!,
                                      base: context.type.titleMedium,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: context.t('复制 JSON', 'Copy JSON'),
                                  onPressed: () => copyEntry(context, entry),
                                  icon: const Icon(Icons.copy_rounded),
                                ),
                              ],
                            ),
                            Text(
                              '${context.localTime(entry.at)} · ${context.profile(entry.options.profile)} · ${context.dataSize(entry.result.bytes)}',
                              style: context.type.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 20,
                              runSpacing: 6,
                              children: [
                                Text(
                                  '↓ ${context.metric(entry.result.download!.mbps)} Mbps',
                                  style: context.type.titleMedium?.copyWith(
                                    color: context.downColor,
                                  ),
                                ),
                                Text(
                                  '↑ ${context.metric(entry.result.upload!.mbps)} Mbps',
                                  style: context.type.titleMedium?.copyWith(
                                    color: context.upColor,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '${context.latency} ${context.metric(entry.result.latency!.median)} ms   ·   ${context.jitter} ${context.metric(entry.result.latency!.jitter)} ms',
                            ),
                            SelectableText(
                              entry.result.node!.host,
                              textDirection: TextDirection.ltr,
                              style: context.type.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
