import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/controller.dart';
import 'package:klangtix/src/network/engine.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/ui/design.dart';

class _Session extends SpeedSession {
  final streams = <StreamController<Reading>>[];
  late RunOptions lastRun;
  @override
  Stream<Reading> start(RunOptions options) {
    lastRun = options;
    final controller = StreamController<Reading>(sync: true);
    streams.add(controller);
    return controller.stream;
  }
}

void main() {
  testWidgets('phone shows the payload limit above the navigation capsule', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 865);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    final settings = tester.getRect(find.byKey(const ValueKey('settings')));
    final nav = tester.getRect(find.byKey(const ValueKey('tab-0')));
    expect(settings.bottom, lessThanOrEqualTo(nav.top - 10));
    expect(find.byKey(const ValueKey('settings')).hitTestable(), findsOneWidget);
  });

  testWidgets('China selection survives profile and color changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 890);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = Dashboard()
      ..configure(RunOptions(node: Node.parse('a.example.org:8080')));
    addTearDown(model.dispose);
    await tester.pumpWidget(Klangtix(dashboard: model));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nodes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('china-auto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    final material = find.byType(MaterialApp);
    final original = tester
        .widget<MaterialApp>(material)
        .theme!
        .colorScheme
        .primary;
    await tester.tap(find.byKey(const ValueKey('appearance')));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Indigo')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(material).theme!.colorScheme.primary,
      isNot(original),
    );
    expect(model.options.node, isNull);
    expect(model.options.automaticSource, Source.mainland);
    expect(model.options.profile, Profile.saver);
    expect(tester.takeException(), isNull);
  });

  test('mainland failover clears both traces and only remembers the successful node', () async {
    final session = _Session();
    final model = Dashboard(session: session)
      ..configure(const RunOptions(automaticSource: Source.mainland))
      ..start();
    addTearDown(model.dispose);
    final first = Node.parse(
      'first.example.org',
      source: Source.mainland,
      city: '苏州',
      operator: '教育网',
    )!;
    final second = Node.parse(
      'second.example.org',
      source: Source.mainland,
      city: '绥化',
      operator: '广电',
    )!;
    const sample = Transfer(1000000, Duration(seconds: 1), 8);
    final events = session.streams.single;
    events.add(Reading(Phase.download, node: first, download: sample));
    events.add(
      Reading(Phase.upload, node: first, download: sample, upload: sample),
    );
    expect(model.down, [8]);
    expect(model.up, [8]);
    events.add(Reading(Phase.selecting, node: second));
    expect(model.down, isEmpty);
    expect(model.up, isEmpty);
    events.add(
      Reading(
        Phase.done,
        node: second,
        latency: Latency.from([2, 3, 4]),
        download: sample,
        upload: sample,
        progress: 1,
      ),
    );
    await events.close();
    model.start();
    expect(session.lastRun.preferredNode, second);
    expect(session.lastRun.node, isNull);
    model.stop();
    await session.streams.last.close();
    model.clearHistory();
    model.start();
    expect(session.lastRun.preferredNode, isNull);
    model.stop();
    await session.streams.last.close();
  });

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
    await tester.tap(find.text('省流量'));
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
