import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/controller.dart';
import 'package:klangtix/src/network/directory.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/ui/design.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  Future<void> measure(WidgetTester tester, {Node? node}) async {
    final dashboard = Dashboard()
      ..configure(RunOptions(
        node: node,
        automaticSource: Source.mainland,
        profile: Profile.saver,
      ));
    addTearDown(dashboard.dispose);
    await tester.pumpWidget(Klangtix(dashboard: dashboard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('run')));
    final clock = Stopwatch()..start();
    while (dashboard.current.running && clock.elapsed < const Duration(seconds: 100)) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    final result = dashboard.current;
    expect(result.phase, Phase.done, reason: '${result.node?.host} ${result.error}');
    expect(result.node!.source, Source.mainland);
    expect(result.node!.libreSpeed, node != null);
    expect(result.download!.bytes, inInclusiveRange(1, Profile.saver.bytes));
    expect(result.upload!.bytes, inInclusiveRange(1, Profile.saver.bytes));
    expect(dashboard.history.single.result, same(result));
    debugPrint('${result.node!.name} ${result.node!.host} '
        'down=${result.download!.bytes} up=${result.upload!.bytes} '
        'HTTP=${result.latency!.median} ms elapsed=${clock.elapsed}');
  }

  testWidgets('mainland auto-selection completes a bounded HTTPS transfer', measure);
  testWidgets('manual LibreSpeed selection completes both directions', (tester) async {
    final nodes = await loadBundledNodes(Source.mainland, rootBundle.loadString);
    await measure(tester, node: nodes.singleWhere((node) => node.libreSpeed));
  });
}
