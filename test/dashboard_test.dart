import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/controller.dart';
import 'package:klangtix/src/network/engine.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/ui/design.dart';

class _Session extends SpeedSession {
  final streams = <StreamController<Reading>>[];
  @override
  Stream<Reading> start(RunOptions options) {
    final controller = StreamController<Reading>(sync: true);
    streams.add(controller);
    return controller.stream;
  }
}

void main() {
  testWidgets('start, stop, restart and discard stale samples', (tester) async {
    final session = _Session();
    final model = Dashboard(session: session);
    addTearDown(model.dispose);
    await tester.pumpWidget(Klangtix(dashboard: model));
    await tester.pumpAndSettle();
    final run = find.byKey(const ValueKey('run'));
    await tester.tap(run);
    model.start();
    await tester.pump();
    expect(session.streams, hasLength(1));
    final first = session.streams.single;
    first.add(
      const Reading(
        Phase.download,
        node: Node.edge,
        download: Transfer(1000000, Duration(seconds: 1), 8),
        progress: .3,
      ),
    );
    await tester.pumpAndSettle();
    expect(model.down, [8]);
    await tester.tap(run);
    await tester.pumpAndSettle();
    expect(first.hasListener, isFalse);
    expect(model.current.phase, Phase.stopped);
    expect(model.current.download, isNull);
    expect(model.down, isEmpty);
    await tester.tap(run);
    first.add(const Reading(Phase.failed));
    await tester.pump();
    expect(model.current.running, isTrue);
    expect(model.down, isEmpty);
    final next = session.streams.last;
    next.add(
      Reading(
        Phase.done,
        node: Node.edge,
        latency: Latency.from([2, 4, 3]),
        download: const Transfer(2000000, Duration(seconds: 2), 8),
        upload: const Transfer(500000, Duration(seconds: 1), 4),
        progress: 1,
      ),
    );
    unawaited(next.close());
    await tester.pumpAndSettle();
    expect(model.history.single.result.bytes, 2500000);
    expect(tester.takeException(), isNull);
    unawaited(first.close());
  });

  testWidgets('Chinese narrow view, reduced motion, dark mode and settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.localesTestValue = const [
      Locale('zh', 'CN'),
    ];
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.binding.platformDispatcher.clearAllTestValues();
    });
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    expect(find.text('开始测速'), findsOneWidget);
    final settings = find.byKey(const ValueKey('settings'));
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('节流'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('应用设置'));
    await tester.tap(find.text('应用设置'));
    await tester.pumpAndSettle();
    expect(find.textContaining('32 MiB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop can select and retain a custom node without a network request',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final model = Dashboard()
        ..configure(RunOptions(node: Node.parse('a.example.org:8080')));
      addTearDown(model.dispose);
      await tester.pumpWidget(Klangtix(dashboard: model));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nodes')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'b.example.org:8080');
      await tester.pump();
      await tester.tap(find.text('Use this node'));
      await tester.pumpAndSettle();
      expect(model.options.node!.host, 'b.example.org:8080');
      expect(tester.takeException(), isNull);
    },
  );
}
