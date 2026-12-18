import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/ui/design.dart';
import 'package:klangtix/src/ui/glass.dart';
import 'package:klangtix/src/ui/translations.dart';

void main() {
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
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lan-address')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: locale.toString());
    }
  });
}
