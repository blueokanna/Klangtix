import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:klangtix/main.dart';
import 'package:klangtix/src/lan/session.dart';
import 'package:klangtix/src/ui/design.dart';
import 'package:klangtix/src/ui/glass.dart';
import 'package:klangtix/src/ui/local.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native glass navigation and timed LAN transfers', (
    tester,
  ) async {
    await tester.pumpWidget(const Klangtix());
    await tester.pumpAndSettle();
    debugPrint(
      'Shader filter support = ${ui.ImageFilter.isShaderFilterSupported}',
    );
    if (ui.ImageFilter.isShaderFilterSupported) {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/liquid.frag',
      );
      final shader = program.fragmentShader();
      ui.ImageFilter.shader(shader);
      shader.dispose();
    }
    Future<void> tap(String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('tab-1');
    final local = tester.widget<LocalPage>(find.byType(LocalPage)).session;
    await tap('appearance');
    await tester.tapAt(tester.getCenter(find.text('AeroGlass')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<GlassNavigation>(find.byType(GlassNavigation)).style,
      GlassStyle.aero,
    );
    await tap('appearance');
    await tester.tap(find.text('LiquidGlass'));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassNavigation>(find.byType(GlassNavigation)).style, GlassStyle.liquid);
    final peer = LanSession();
    addTearDown(peer.dispose);
    Future<void> waitFor(LanSession session, LanPhase target) async {
      final timeout = Stopwatch()..start();
      while (session.phase != target &&
          session.phase != LanPhase.failed &&
          timeout.elapsed.inSeconds < 25) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(session.phase, target);
    }

    for (final protocol in LanProtocol.values) {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();
      LanOptions options(bool listen) => LanOptions(
        protocol: protocol,
        server: listen,
        host: '127.0.0.1',
        port: port,
        seconds: 3,
      );
      await tap('lan-${protocol.name}');
      await tap('lan-duration-3');
      final field = find.byKey(const ValueKey('lan-port'));
      await tester.enterText(field, '$port');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await peer.start(options(true));
      await waitFor(peer, LanPhase.listening);
      await tap('lan-run');
      await waitFor(local, LanPhase.complete);
      expect(local.options!.protocol, protocol);
      expect(local.download!.bytes, greaterThan(0));
      expect(local.upload!.bytes, greaterThan(0));
      debugPrint('${protocol.label} UI client down=${local.download!.bytes} up=${local.upload!.bytes}');
      peer.stop();
      await peer.released;
      await tap('lan-server');
      await tap('lan-run');
      await waitFor(local, LanPhase.listening);
      expect(local.options!.endpoint, '127.0.0.1:$port');
      await tap('tab-2');
      await peer.start(options(false));
      await waitFor(peer, LanPhase.complete);
      await tester.pump(const Duration(milliseconds: 350));
      expect(local.latest?.bytes, greaterThan(0));
      debugPrint('${protocol.label} UI server down=${peer.download!.bytes} up=${peer.upload!.bytes}');
      await tap('tab-1');
      await tap('lan-run');
      await local.released;
      expect(local.phase, LanPhase.stopped);
      await tap('lan-client');
    }
    const hostPort = int.fromEnvironment('KTIX_LAN_PORT');
    if (Platform.isAndroid && hostPort > 0) {
      await local.start(
        LanOptions(
          protocol: LanProtocol.openSpeedTest,
          host: '10.0.2.2',
          port: hostPort,
          server: false,
          seconds: 3,
        ),
      );
      await waitFor(local, LanPhase.complete);
      expect(local.download!.bytes, greaterThan(0));
      expect(local.upload!.bytes, greaterThan(0));
      debugPrint(
        'Host LAN down=${local.download!.bytes} up=${local.upload!.bytes}',
      );
    }
    await tap('tab-2');
    await tap('tab-0');
    expect(tester.takeException(), isNull);
  });
}
