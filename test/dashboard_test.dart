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
  testWidgets('phone shows the payload limit above the navigation capsule', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 865);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    final settings = tester.getRect(find.byKey(const ValueKey('settings')));
    final nav = tester.getRect(find.byKey(const ValueKey('tab-0')));
    expect(settings.bottom, lessThanOrEqualTo(nav.top - 10));
    expect(
      find.byKey(const ValueKey('settings')).hitTestable(),
      findsOneWidget,
    );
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

  testWidgets('mainland search keeps TCP checks out of throughput selection', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 865);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = Dashboard()
      ..configure(const RunOptions(automaticSource: Source.mainland));
    addTearDown(model.dispose);
    await tester.pumpWidget(Klangtix(dashboard: model));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nodes')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '南京市');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taier · TCP latency'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '２１８．２．１２２．２４６');
    await tester.pumpAndSettle();
    expect(find.text('南京 · 电信'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '南京市');
    await tester.pumpAndSettle();
    await tester.tap(find.text('All carriers'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('电信')));
    await tester.pumpAndSettle();
    expect(find.text('电信'), findsOneWidget);
    expect(find.text('南京 · 移动'), findsNothing);
    await tester.tap(find.text('南京 · 电信'));
    await tester.pumpAndSettle();
    expect(find.text('TCP connect time'), findsOneWidget);
    expect(find.text('Check link'), findsOneWidget);
    expect(model.options.node, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTTPS · Speed test'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nuaa');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('南京航空航天大学'));
    await tester.pumpAndSettle();
    expect(model.options.node?.libreSpeed, isTrue);
    expect(model.history, isEmpty);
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
    final manual = Node.parse(
      'speed.nuaa.edu.cn',
      source: Source.mainland,
      city: '南京',
      operator: '教育网',
    )!;
    model.configure(RunOptions(node: manual));
    model.start();
    session.streams.last.add(
      Reading(
        Phase.done,
        node: manual,
        download: sample,
        upload: sample,
        latency: Latency.from([2, 3]),
      ),
    );
    await session.streams.last.close();
    model.configure(const RunOptions(automaticSource: Source.mainland));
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

  testWidgets(
    'Chinese and German TCP directories fit large text on narrow phones',
    (tester) async {
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1;
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.textScaleFactorTestValue = 1.7;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        dispatcher.clearAllTestValues();
      });
      for (final (locale, tab, action) in const [
        (Locale('zh', 'CN'), '泰尔 · TCP 延迟', '检测链路'),
        (Locale('de', 'DE'), 'Taier · TCP-Latenz', 'Verbindung prüfen'),
      ]) {
        dispatcher.localesTestValue = [locale];
        final model = Dashboard()
          ..configure(const RunOptions(automaticSource: Source.mainland));
        addTearDown(model.dispose);
        await tester.pumpWidget(
          Klangtix(key: ValueKey(locale), dashboard: model),
        );
        await tester.pumpAndSettle();
        Future<void> open(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await open(find.byKey(const ValueKey('nodes')));
        await open(find.text(tab));
        await tester.enterText(find.byType(TextField), '江苏省南京市中国电信');
        await tester.pumpAndSettle();
        final site = find.text('南京 · 电信');
        await tester.scrollUntilVisible(
          site,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await open(site);
        await tester.ensureVisible(find.text(action));
        await tester.pumpAndSettle();
        expect(find.text(action).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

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
