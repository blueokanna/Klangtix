import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/ui/design.dart';
import 'package:klangtix/src/ui/glass.dart';
import 'package:klangtix/src/ui/translations.dart';

void main() {
  testWidgets('dock tracks drags, cancels without switching and mirrors in RTL', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearAllTestValues);
    final first = find.byKey(const ValueKey('tab-0'));
    final second = find.byKey(const ValueKey('tab-1'));
    final indicator = find.byKey(const ValueKey('dock-indicator'));
    double center() {
      final clip = tester.widget<ClipRRect>(indicator).clipper!;
      return tester.getTopLeft(indicator).dx + clip.getClip(tester.getSize(indicator)).center.dx;
    }

    for (final code in ['en', 'ar']) {
      dispatcher.localesTestValue = [Locale(code)];
      await tester.pumpWidget(Klangtix(key: ValueKey(code)));
      await tester.pumpAndSettle();
      final delta = tester.getCenter(second) - tester.getCenter(first);
      expect(center(), closeTo(tester.getCenter(first).dx, .1));
      final drag = await tester.startGesture(tester.getCenter(first));
      await drag.moveBy(delta * .2);
      await drag.moveBy(delta * .7);
      await tester.pump();
      expect((center() - tester.getCenter(first).dx) / delta.dx, inInclusiveRange(.6, .95));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(center(), closeTo(tester.getCenter(first).dx, .1));
      expect(find.byKey(const ValueKey('lan-address')), findsNothing);
      await tester.timedDrag(first, delta, const Duration(milliseconds: 420));
      await tester.pumpAndSettle();
      expect(center(), closeTo(tester.getCenter(second).dx, .1));
      expect(find.byKey(const ValueKey('lan-address')), findsOneWidget);
      final label = code == 'ar' ? 'الشبكة المحلية' : 'Local network';
      expect(tester.getSemantics(second).label, label);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('high contrast, reduced motion and desktop bypass glass effects', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearAllTestValues);
    final filter = find.descendant(of: find.byType(GlassNavigation), matching: find.byType(BackdropFilter));
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    expect(tester.widget<BackdropFilter>(filter).enabled, isTrue);
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(highContrast: true, disableAnimations: true);
    await tester.pumpAndSettle();
    expect(tester.widget<BackdropFilter>(filter).enabled, isFalse);
    await tester.tap(find.byKey(const ValueKey('tab-2')));
    await tester.pump();
    final indicator = find.byKey(const ValueKey('dock-indicator'));
    final clip = tester.widget<ClipRRect>(indicator).clipper!;
    final rect = clip.getClip(tester.getSize(indicator));
    expect(rect.right, closeTo(tester.getSize(indicator).width, .1));
    dispatcher.clearAccessibilityFeaturesTestValue();
    tester.view.physicalSize = const Size(1080, 750);
    await tester.pumpAndSettle();
    expect(tester.widget<BackdropFilter>(filter).enabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('local form preserves values, rejects public targets and switches default ports', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('lan-address')), '8.8.8.8');
    await tester.enterText(find.byKey(const ValueKey('lan-port')), '80');
    await tester.tap(find.byKey(const ValueKey('lan-run')));
    await tester.pumpAndSettle();
    expect(find.text('Use a private IPv4 address or loopback.'), findsOneWidget);
    expect(find.text('Use a port from 1024 to 65535.'), findsOneWidget);
    await tester.tap(find.text('iperf3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();
    expect(find.text('8.8.8.8'), findsOneWidget);
    expect(find.text('5201'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('appearance')));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('AeroGlass')));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassNavigation>(find.byType(GlassNavigation)).style, GlassStyle.aero);
    await tester.tap(find.byKey(const ValueKey('language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('繁體中文'));
    await tester.pumpAndSettle();
    expect(find.text('繁體中文'), findsNothing);
    expect(find.text('下載'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LAN preserves edits per protocol and accepts localized address digits', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await tap(find.byKey(const ValueKey('tab-1')));
    final host = find.byKey(const ValueKey('lan-address'));
    final port = find.byKey(const ValueKey('lan-port'));
    await tester.enterText(host, '8.8.8.8');
    for (final invalid in ['52010x', '520101', '52.01']) {
      await tester.enterText(port, invalid);
      await tap(find.byKey(const ValueKey('lan-run')));
      expect(find.text(invalid), findsOneWidget);
      expect(find.text('Use a port from 1024 to 65535.'), findsOneWidget);
    }
    await tester.enterText(host, '١٩٢.١٦٨.١.١٠');
    await tester.enterText(port, '８０８０');
    await tester.pumpAndSettle();
    expect(find.text('192.168.1.10'), findsOneWidget);
    expect(find.text('8080'), findsOneWidget);
    await tap(find.text('iperf3'));
    expect(find.text('5201'), findsOneWidget);
    await tester.enterText(port, '٥٣٠٠');
    await tap(find.text('OpenSpeedTest'));
    expect(find.text('8080'), findsOneWidget);
    await tap(find.byKey(const ValueKey('ktix')));
    await tap(find.text('iperf3'));
    expect(find.text('5300'), findsOneWidget);
    expect(find.text('192.168.1.10'), findsOneWidget);
  });

  testWidgets('ktix rejects non-private input without starting a throughput session', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ktix')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('ktix-router')), '8.8.8.8');
    await tester.tap(find.byKey(const ValueKey('ktix-run')));
    await tester.pumpAndSettle();
    expect(find.text('Use a private IPv4 address.'), findsOneWidget);
    expect(find.byKey(const ValueKey('lan-port')), findsNothing);
    expect(find.text('Download'), findsNothing);
  });

  testWidgets('all locales fit compact navigation and large text with correct direction', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    dispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(() {
      dispatcher.clearAllTestValues();
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });
    for (final locale in appLocales) {
      dispatcher.localesTestValue = [locale];
      await tester.pumpWidget(Klangtix(key: ValueKey(locale)));
      await tester.pumpAndSettle();
      final nav = tester.element(find.byType(GlassNavigation));
      expect(Directionality.of(nav), locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      await tester.tap(find.byKey(const ValueKey('appearance')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('AeroGlass'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AeroGlass'));
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(find.byType(GlassNavigation)).style, GlassStyle.aero);
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lan-address')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ktix')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ktix-run')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: locale.toString());
    }
  });
}
