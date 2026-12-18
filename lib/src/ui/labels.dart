import '../network/model.dart';
import 'design.dart';
import 'translations.dart';

extension Labels on BuildContext {
  String t(String zh, String en) =>
      translate(Localizations.localeOf(this), zh, en);
  String status(Phase phase) => switch (phase) {
    Phase.idle => t('准备就绪', 'Ready'),
    Phase.selecting => t('正在连接', 'Connecting'),
    Phase.latency => t('正在测量延迟', 'Measuring latency'),
    Phase.download => t('正在下载', 'Downloading'),
    Phase.upload => t('正在上传', 'Uploading'),
    Phase.done => t('平均下载速率', 'Average download'),
    Phase.stopped => t('已停止', 'Stopped'),
    Phase.failed => t('未完成', 'Incomplete'),
  };
  String describe(MeasurementException e) => switch (e.reason) {
    Failure.timeout => t(
      '测速节点响应超时。请重试或选择其他节点。',
      'The node timed out. Retry or choose another node.',
    ),
    Failure.offline => t(
      '连接失败或中断。请检查网络连接、关闭并行连接或选择其他测速节点。',
      'Connection failed or dropped. Check your network, try one stream or switch nodes.',
    ),
    Failure.rejected => t(
      '测速节点拒绝了请求（HTTP ${e.status}）。',
      'The node rejected the request (HTTP ${e.status}).',
    ),
    Failure.invalidData => t(
      '节点响应不符合测速协议，已丢弃本阶段的测量数据。',
      'Invalid response. The current phase was discarded.',
    ),
    Failure.noNodes => t(
      '无法连接到任何测速节点。请检查网络连接或手动选择节点。',
      'No reachable node. Check the connection or select a node.',
    ),
    Failure.interrupted => t(
      '测速中断，请重试。',
      'Measurement interrupted. Please retry.',
    ),
  };
  String profile(Profile p) => switch (p) {
    Profile.saver => t('省流量', 'Saver'),
    Profile.standard => t('标准', 'Standard'),
    Profile.extended => t('扩展', 'Extended'),
  };
  String get automatic => t('自动选择', 'Automatic');
  String get download => t('下载', 'Download');
  String get upload => t('上传', 'Upload');
  String get latency => t('延迟', 'Latency');
  String get jitter => t('延迟抖动', 'Jitter');
  String get history => t('本次会话的测速记录', 'Session history');
  String get settings => t('测速设置', 'Test settings');
  String get nodes => t('选择测速节点', 'Choose node');
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  bool get reduce => MediaQuery.disableAnimationsOf(this);
  bool get dark => colors.brightness == Brightness.dark;
  Color get downColor => colors.primary;
  Color get upColor => colors.tertiary;
}

