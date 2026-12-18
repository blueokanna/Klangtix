import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/lan/openspeed.dart';

final _loopback = InternetAddress.loopbackIPv4;
const _mib = 1024 * 1024;

void main() {
  late OpenSpeedClient client;
  setUp(() {
    client = OpenSpeedClient();
    addTearDown(client.close);
  });

  group('OpenSpeedTest HTTP endpoints', () {
    late OpenSpeedServer server;
    late HttpClient http;
    Future<HttpClientRequest> open(String method, String path) =>
        http.open(method, _loopback.address, server.port, path);

    setUp(() async {
      server = await OpenSpeedServer.bind(_loopback, 0);
      addTearDown(server.close);
      http = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => http.close(force: true));
    });

    test('browser page negotiates language and text direction', () async {
      for (final (prefer, lang, label) in [
        ('de;q=0.2,zh-TW', 'zh-Hant', '開始測速'),
        ('ar-EG,fr;q=0.8', 'ar', 'dir="rtl"'),
        ('zh-CN', 'zh-Hans', '开始测速'),
      ]) {
        final request = await open('GET', '/');
        request.headers.set(HttpHeaders.acceptLanguageHeader, prefer);
        final response = await request.close();
        expect(response.headers.value(HttpHeaders.contentLanguageHeader), lang);
        expect(await utf8.decoder.bind(response).join(), contains(label));
      }
    });

    test('page, GET ping, HEAD and OPTIONS do not record transfers', () async {
      final results = server.results.toList();
      final page = await (await open('GET', '/')).close();
      expect(page.headers.contentType?.mimeType, 'text/html');
      expect(await utf8.decoder.bind(page).join(), contains('Start test'));
      for (final (method, path) in [
        ('GET', '/upload?n=0.42'),
        ('HEAD', '/upload'),
        ('OPTIONS', '/downloading'),
        ('HEAD', '/downloading?n=0.34'),
      ]) {
        final response = await (await open(method, path)).close();
        expect(response.statusCode, 200);
        expect(response.headers.value('cache-control'), contains('no-store'));
        if (method == 'HEAD' && path.startsWith('/downloading')) {
          expect(response.contentLength, 30 * _mib);
        }
        expect(await response.isEmpty, isTrue);
      }
      await server.close();
      expect(await results, isEmpty);
    });

    test('serves the stock download and drains a 30 MiB binary POST', () async {
      final results = server.results.toList();
      final response = await (await open('GET', '/downloading?n=0.35')).close();
      expect(response.statusCode, 200);
      expect(
        response.headers.contentType?.mimeType,
        'application/octet-stream',
      );
      expect(response.headers.value('content-encoding'), isNull);
      final length = await response.fold<int>(
        0,
        (n, chunk) => n + chunk.length,
      );
      expect(length, 30 * _mib);

      final request = await open('POST', '/upload?n=0.72');
      request.headers.contentType = ContentType.binary;
      request.contentLength = length;
      final block = Uint8List(64 * 1024);
      await request.addStream(
        Stream.fromIterable(Iterable.generate(480, (_) => block)),
      );
      final reply = await request.close();
      expect(reply.statusCode, 200);
      expect(await reply.isEmpty, isTrue);
      await server.close();
      final samples = await results;
      expect(samples.map((s) => (s.upload, s.bytes)), [
        (false, length),
        (true, length),
      ]);
      expect(samples.every((s) => s.elapsed > Duration.zero), isTrue);
    });

    test(
      'accepts upstream XHR preflight and ignores conditional cache dates',
      () async {
        const origin = 'http://127.0.0.1:3000';
        final preflight = await open('OPTIONS', '/downloading?n=0.42');
        preflight.headers
          ..set('Origin', origin)
          ..set('Access-Control-Request-Method', 'HEAD')
          ..set(
            'Access-Control-Request-Headers',
            'If-Modified-Since, X-Requested-With',
          );
        final reply = await preflight.close();
        expect(reply.statusCode, 200);
        expect(reply.headers.value('Access-Control-Allow-Origin'), origin);
        final allowed = reply.headers
            .value('Access-Control-Allow-Headers')!
            .split(', ');
        expect(allowed, containsAll(['if-modified-since', 'x-requested-with']));
        await reply.drain<void>();
        final probe = await open('HEAD', '/downloading?n=0.42');
        probe.headers
          ..set('Origin', origin)
          ..set('X-Requested-With', 'XMLHttpRequest')
          ..set(
            HttpHeaders.ifModifiedSinceHeader,
            HttpDate.format(DateTime.utc(2099)),
          );
        final response = await probe.close();
        expect(response.statusCode, 200);
        expect(response.contentLength, 30 * _mib);
        await response.drain<void>();
      },
    );

    test('restricts origins, preflight headers and allowed methods', () async {
      const origin = 'http://192.168.1.8:3000';
      final preflight = await open('OPTIONS', '/upload?n=0.123');
      preflight.headers
        ..set('Origin', origin)
        ..set('Access-Control-Request-Method', 'POST')
        ..set('Access-Control-Request-Headers', 'Content-Type, Cache-Control');
      final ok = await preflight.close();
      expect(ok.statusCode, 200);
      expect(ok.headers.value('Access-Control-Allow-Origin'), origin);
      expect(
        ok.headers.value('Access-Control-Allow-Methods'),
        contains('POST'),
      );
      expect(
        ok.headers.value('Access-Control-Allow-Headers'),
        contains('content-type'),
      );
      await ok.drain<void>();
      for (final (method, path, header, value, status) in [
        ('GET', '/upload', 'Origin', 'https://example.org', 403),
        ('GET', '/upload', 'Origin', 'null', 403),
        ('GET', '/upload', 'Host', 'example.org', 403),
        (
          'OPTIONS',
          '/upload',
          'Access-Control-Request-Headers',
          'X-Other',
          403,
        ),
        (
          'OPTIONS',
          '/downloading',
          'Access-Control-Request-Method',
          'POST',
          403,
        ),
        ('DELETE', '/upload', 'Origin', origin, 405),
        ('GET', '/unknown', 'Origin', origin, 404),
      ]) {
        final request = await open(method, path);
        request.headers.set(header, value);
        final response = await request.close();
        expect(response.statusCode, status, reason: '$method $path $value');
        expect(response.headers.value('Access-Control-Allow-Origin'), isNull);
        await response.drain<void>();
      }
    });

    test('rejects an oversized length immediately and handles chunked POSTs', () async {
      final results = server.results.toList();
      final socket = await Socket.connect(_loopback, server.port);
      addTearDown(socket.destroy);
      socket.write(
        'POST /upload HTTP/1.1\r\nHost: localhost\r\nContent-Length: ${35 * _mib + 1}\r\n\r\n',
      );
      await socket.flush();
      final reply = await ascii.decoder
          .bind(socket)
          .join()
          .timeout(const Duration(seconds: 2));
      expect(reply, startsWith('HTTP/1.1 413'));
      final request = await open('POST', '/upload');
      request.headers.chunkedTransferEncoding = true;
      request.add([1, 2, 3]);
      await request.flush();
      request.add([4, 5]);
      final response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
      await server.close();
      final sample = (await results).single;
      expect((sample.upload, sample.bytes), (true, 5));
    });

    test(
      'idle and cancelled bodies are discarded without stopping the listener',
      () async {
        final samples = server.results.toList();
        final stalled = await Socket.connect(_loopback, server.port);
        addTearDown(stalled.destroy);
        stalled.write(
          'POST /upload HTTP/1.1\r\nHost: localhost\r\nContent-Length: 1000\r\n\r\nabc',
        );
        await stalled.flush();
        final closed = stalled.drain<void>().timeout(
          const Duration(seconds: 8),
        );
        final response = await (await open('GET', '/downloading')).close();
        expect(await response.first, isNotEmpty);
        await closed;
        final ping = await (await open('GET', '/upload')).close();
        expect(ping.statusCode, 200);
        await ping.drain<void>();
        await server.close();
        expect(await samples, isEmpty);
      },
    );

    test('native client runs both directions against the LAN server', () async {
      final samples = server.results.toList();
      for (final upload in [false, true]) {
        final wall = Stopwatch()..start();
        final result = await client.run(
          _loopback,
          server.port,
          upload: upload,
          seconds: 1,
        );
        expect(result.bytes, greaterThan(0));
        expect(
          result.elapsed.inMilliseconds,
          inInclusiveRange(950, wall.elapsedMilliseconds),
        );
      }
      await server.close();
      expect((await samples).map((s) => s.upload).toSet(), {false, true});
    });
  });

  final upstreamPort = Platform.environment['OPENSPEEDTEST_PORT'];
  for (final upload in [false, true]) {
    test(
      'native ${upload ? 'upload' : 'download'} against loopback OpenSpeedTest',
      () async {
        final result = await client.run(
          _loopback,
          int.parse(upstreamPort!),
          upload: upload,
          seconds: 1,
        );
        expect(result.bytes, greaterThan(0));
        expect(result.elapsed.inMilliseconds, greaterThanOrEqualTo(950));
      },
      skip: upstreamPort == null
          ? 'Set OPENSPEEDTEST_PORT for a local server'
          : false,
    );
  }

  test('no wildcard, public, multicast or mapped public IPs', () async {
    for (final host in [
      '0.0.0.0',
      '::',
      '203.0.113.8',
      '224.0.0.1',
      '2001:db8::1',
      '::ffff:203.0.113.8',
    ]) {
      final address = InternetAddress(host);
      await expectLater(OpenSpeedServer.bind(address, 0), throwsArgumentError);
      await expectLater(
        client.run(address, 3000, upload: false, seconds: 1),
        throwsArgumentError,
      );
    }
  });

  test('counts only POSTs acknowledged by a stock-style endpoint', () async {
    final server = await HttpServer.bind(_loopback, 0);
    addTearDown(() => server.close(force: true));
    var requests = 0;
    var acknowledged = 0;
    server.listen((request) async {
      expect(request.method, 'POST');
      expect(request.uri.path, '/upload');
      expect(request.uri.queryParameters['n'], isNotEmpty);
      expect(request.headers.contentType?.mimeType, 'application/octet-stream');
      expect(request.contentLength, inInclusiveRange(1, 35 * _mib));
      final size = await request.fold<int>(0, (n, chunk) => n + chunk.length);
      expect(size, request.contentLength);
      if (++requests == 1) {
        acknowledged = size;
        request.response.contentLength = 0;
        await request.response.close();
      }
    });
    final result = await client.run(
      _loopback,
      server.port,
      upload: true,
      seconds: 1,
    );
    expect(requests, 2);
    expect(result.bytes, acknowledged);
  });

  test('counts actual bytes from an unfinished stock-style download', () async {
    final server = await HttpServer.bind(_loopback, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      expect(request.method, 'GET');
      expect(request.uri.path, '/downloading');
      expect(request.uri.queryParameters['n'], isNotEmpty);
      expect(request.headers.value('accept-encoding'), 'identity');
      request.response.contentLength = 30 * _mib;
      request.response.add(Uint8List(12345));
      await request.response.flush();
    });
    final result = await client.run(
      _loopback,
      server.port,
      upload: false,
      seconds: 1,
    );
    expect(result.bytes, 12345);
  });

  test('client rejects redirects without following the location', () async {
    final server = await HttpServer.bind(_loopback, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      await request.response.redirect(Uri.parse('/target'));
    });
    await expectLater(
      client.run(_loopback, server.port, upload: false, seconds: 1),
      throwsA(isA<HttpException>()),
    );
    expect(paths, ['/downloading']);
  });

  test('closing the client cancels a stalled response promptly', () async {
    final server = await HttpServer.bind(_loopback, 0);
    addTearDown(() => server.close(force: true));
    final started = Completer<void>();
    server.listen((request) => started.complete());
    final pending = expectLater(
      client.run(_loopback, server.port, upload: false, seconds: 10),
      throwsStateError,
    );
    await started.future;
    client.close();
    await pending.timeout(const Duration(seconds: 1));
  });
}
