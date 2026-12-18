import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:klangtix/src/lan/ktix.dart';
import 'package:klangtix/src/lan/session.dart';
import 'package:rust_lib_klangtix/ktix.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native bridge, link metadata and worker lifecycle', (tester) async {
    expect(await pingRouter('127.0.0.1', 0), isNull);
    final link = await WifiLink.read('');
    const target = String.fromEnvironment('KTIX_TEST_ROUTER');
    final session = LanSession();
    addTearDown(session.dispose);
    await session.startLink(target);
    final timer = Stopwatch()..start();
    while (session.active && timer.elapsed.inSeconds < 12) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(session.phase, LanPhase.complete);
    final report = session.linkReport!;
    expect(report.link.router, target.isEmpty ? link.router : target);
    expect(report.responses, inInclusiveRange(0, echoCount));
    expect(report.medianMs == null, report.responses == 0);
    if (target.isNotEmpty) expect(report.responses, greaterThan(0));
    // ignore: avoid_print
    print('ktix rx=${link.receive} tx=${link.transmit} gateway=${link.router != null} replies=${report.responses} median=${report.medianMs}');
    await session.released;
  });
}
