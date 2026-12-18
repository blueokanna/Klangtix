import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/lan/ktix.dart';
import 'package:klangtix/src/lan/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.klangtix.app/ktix');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('filters platform sentinels and never probes a public gateway', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => {'wifi': true,'rxMbps': 433, 'txMbps': -1, 'gateway': '8.8.8.8'});
    final session = LanSession();
    addTearDown(session.dispose);
    await session.startLink('');
    expect(session.phase, LanPhase.complete);
    expect(session.linkReport!.link.receive, 433);
    expect(session.linkReport!.link.transmit, isNull);
    expect(session.linkReport!.link.router, isNull);
    expect(session.linkReport!.medianMs, isNull);
    expect(session.download, isNull);
    expect(session.upload, isNull);
    await session.startLink('127.0.0.1');
    expect(session.phase, LanPhase.failed);
    expect(session.linkReport, isNull);
  });
  test('median uses only matching echoes and cancellation stops further sends', () async {
    var calls = 0;
    final report = await measureLink(const WifiLink(router:'192.168.1.1'), cancelled: () => calls == 4, echo: (ip, i) async {
      calls++;
      return [null, 1.5, 2.5, double.nan][i];
    });
    expect(calls, 4);
    expect(report.responses, 2);
    expect(report.medianMs, 2);
  });
  test('missing ICMP backend preserves negotiated rates without an RTT', () async {
    final report = await measureLink(
      const WifiLink(router: '192.168.1.1', receive: 866, transmit: 433),
      cancelled: () => false,
      echo: (_, _) async => throw ArgumentError('Native library unavailable'),
    );
    expect(report.link.receive, 866);
    expect(report.link.transmit, 433);
    expect(report.responses, 0);
    expect(report.medianMs, isNull);
  });
  test('a late platform reply cannot restart a stopped session', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      return {'wifi':true, 'gateway':'192.168.1.1'};
    });
    final session = LanSession();
    addTearDown(session.dispose);
    final running = session.startLink('');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    session.stop();
    await running;
    expect(session.phase, LanPhase.stopped);
    expect(session.linkReport, isNull);
  });
}
