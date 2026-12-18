import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/lan/session.dart';

Future<void> _until(LanSession session, LanPhase phase) async {
  final ready = Completer<void>();
  void check() {
    if (ready.isCompleted) return;
    if (session.phase == phase) {
      ready.complete();
    } else if (session.phase == LanPhase.failed) {
      ready.completeError(StateError('Worker failed while waiting for $phase'));
    }
  }

  session.addListener(check);
  try {
    check();
    await ready.future.timeout(const Duration(seconds: 18));
  } finally {
    session.removeListener(check);
  }
}

void main() {
  test('only canonical private IPv4 and loopback endpoints are admitted', () {
    for (final value in ['0.0.0.0', '172.32.0.1', '8.8.8.8', 'localhost', '127.1', '192.168.0.1:20', '::1', '1.0.0.1']) {
      expect(lanAddress(value), isNull, reason: value);
    }
    for (final value in ['127.0.0.1', '10.12.18.1', '192.168.255.1', '172.16.0.1', '172.31.255.1']) {
      expect(lanAddress(value)?.address, value);
    }
  });

  for (final protocol in LanProtocol.values) {
    test('${protocol.label} workers exchange both directions and release the port on rapid restart', () async {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();
      LanOptions options(bool server) => LanOptions(
        protocol: protocol,
        host: '127.0.0.1',
        port: port,
        server: server,
        seconds: 3,
      );
      final server = LanSession();
      final client = LanSession();
      addTearDown(() async {
        server.dispose();
        client.dispose();
        await Future.wait([server.released, client.released]);
      });
      await server.start(options(true));
      await _until(server, LanPhase.listening);
      server.stop();
      await server.start(options(true));
      await _until(server, LanPhase.listening);
      await client.start(options(false));
      await _until(client, LanPhase.complete);
      expect(client.download!.mbps, greaterThan(0));
      expect(client.upload!.mbps, greaterThan(0));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(server.latest?.upload, isTrue);
      server.stop();
      await server.released;
      final replacement = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await replacement.close();
    });
  }
}
