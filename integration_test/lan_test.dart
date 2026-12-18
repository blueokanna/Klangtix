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
      await tester.tap(find.byKey(ValueKey(key)));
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
    final server = LanSession();
    addTearDown(server.dispose);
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
      await server.start(options(true));
      await waitFor(server, LanPhase.listening);
      await local.start(options(false));
      await waitFor(local, LanPhase.complete);
      expect(local.download!.bytes, greaterThan(0));
      expect(local.upload!.bytes, greaterThan(0));
      debugPrint(
        '${protocol.label} down=${local.download!.bytes} up=${local.upload!.bytes}',
      );
      server.stop();
      await server.released;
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
