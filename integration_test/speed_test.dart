import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/controller.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/ui/design.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native runner completes one bounded HTTPS measurement', (
    tester,
  ) async {
    final dashboard = Dashboard()
      ..configure(const RunOptions(node: Node.edge, profile: Profile.saver));
    addTearDown(dashboard.dispose);
    await tester.pumpWidget(Klangtix(dashboard: dashboard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('run')));
    final timeout = Stopwatch()..start();
    while (dashboard.current.running &&
        timeout.elapsed < const Duration(seconds: 40)) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    final result = dashboard.current;
    expect(result.phase, Phase.done, reason: result.error?.toString());
    expect(result.download!.bytes, inInclusiveRange(1, Profile.saver.bytes));
    expect(result.upload!.bytes, inInclusiveRange(1, Profile.saver.bytes));
    expect(dashboard.history, hasLength(1));
  });
}
