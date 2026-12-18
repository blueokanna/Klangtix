import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/network/transport.dart';

class _LocalClient extends Fake implements HttpClient {
  _LocalClient(this.port);
  final int port;
  final inner = HttpClient();
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    return inner.openUrl(
      method,
      url.replace(scheme: 'http', host: '127.0.0.1', port: port),
    );
  }

  @override
  void close({bool force = false}) => inner.close(force: force);
}

void main() {
  late HttpServer server;
  late Endpoint endpoint;
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    endpoint = Endpoint(
      Node.parse('node.example.org:8080')!,
      client: _LocalClient(server.port),
    );
  });
  tearDown(() async {
    endpoint.close();
    await server.close(force: true);
  });
  test('one session UUID and unique request IDs, with byte-exact upload acknowledgement', () async {
    final requests = <Uri>[];
    server.listen((req) async {
      requests.add(req.uri);
      final bytes = await req.fold<int>(
        0,
        (total, data) => total + data.length,
      );
      req.response.write(
        req.uri.path == '/hello' ? 'hello 2.11' : 'size=$bytes',
      );
      await req.response.close();
    });
    await endpoint.ping();
    await endpoint.upload(500);
    await Future.wait([
      endpoint.upload(2 * 1024 * 1024),
      endpoint.upload(131073),
    ]);
    final id = requests.first.queryParameters['guid'];
    expect(
      id,
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
    expect(requests.last.queryParameters['guid'], id);
    expect(
      requests.first.queryParameters['nocache'],
      isNot(requests.last.queryParameters['nocache']),
    );
  });
  test(
    'LibreSpeed accepts only complete binary blocks and empty POST replies',
    () async {
      final node = Node.parse(
        'speed.nuaa.edu.cn',
        source: Source.mainland,
        city: '南京',
        operator: '教育网',
      )!;
      final libre = Endpoint(node, client: _LocalClient(server.port));
      addTearDown(libre.close);
      final uploads = <int>[];
      var truncate = false;
      server.listen((req) async {
        final bytes = await req.fold<int>(
          0,
          (sum, chunk) => sum + chunk.length,
        );
        if (req.uri.path == '/backend/garbage.php') {
          expect(req.uri.queryParameters['ckSize'], '1');
          req.response.headers.contentType = ContentType.binary;
          req.response.bufferOutput = false;
          req.response.add(List.filled(1024 * 1024 - (truncate ? 1 : 0), 1));
        } else {
          expect(req.uri.path, '/backend/empty.php');
          if (req.method == 'POST') {
            uploads.add(bytes);
            if (uploads.length > 1) req.response.write(' ');
          }
        }
        await req.response.close();
      });
      await libre.ping();
      var received = 0;
      await libre.download(libre.initialDownloadSize, (n) => received += n);
      expect(received, 1024 * 1024);
      await libre.upload(4096);
      await expectLater(
        libre.upload(8192),
        throwsA(isA<MeasurementException>()),
      );
      expect(uploads, [4096, 8192]);
      truncate = true;
      await expectLater(
        libre.download(libre.initialDownloadSize, (_) {}),
        throwsA(isA<MeasurementException>()),
      );
      await expectLater(
        libre.download(4096, (_) {}),
        throwsA(isA<MeasurementException>()),
      );
    },
  );
  test('custom hosts cannot opt into a receipt-free upload', () async {
    final custom = Endpoint(
      Node.parse('speed.nuaa.edu.cn')!,
      client: _LocalClient(server.port),
    );
    addTearDown(custom.close);
    server.listen((req) async {
      expect(req.uri.path, '/upload');
      await req.drain<void>();
      await req.response.close();
    });
    await expectLater(
      custom.upload(4096),
      throwsA(isA<MeasurementException>()),
    );
  });
  test('a short acknowledgement fails even with HTTP 200', () async {
    server.listen((req) async {
      await req.drain<void>();
      req.response.write('size=99');
      await req.response.close();
    });
    await expectLater(
      endpoint.upload(100),
      throwsA(
        isA<MeasurementException>().having(
          (e) => e.reason,
          'reason',
          Failure.invalidData,
        ),
      ),
    );
  });
  test(
    'mainland v3 counts a bounded prefix and requires exact upload size',
    () async {
      final v3 = Endpoint(
        Node.parse(
          'node.example.speedtest.cn:51090',
          source: Source.mainland,
          city: '绥化',
          operator: '广电',
        )!,
        client: _LocalClient(server.port),
      );
      addTearDown(v3.close);
      server.listen((req) async {
        final bytes = await req.fold<int>(
          0,
          (total, data) => total + data.length,
        );
        if (req.uri.path == '/hello') {
          req.response.write('hello v3.5.5');
        } else if (req.uri.path == '/download') {
          req.response.headers.contentType = ContentType.binary;
          req.response.contentLength = 10 * 1024 * 1024;
          req.response.bufferOutput = false;
          req.response.add(List.filled(8192, 42));
          await req.response.flush();
          return;
        } else {
          req.response.write(
            'upload size:${bytes == 4096 ? bytes : bytes - 1}',
          );
        }
        await req.response.close();
      });
      await v3.ping();
      var total = 0;
      await v3
          .download(4096, (count) => total += count)
          .timeout(const Duration(seconds: 3));
      expect(total, 4096);
      await v3.upload(4096);
      await expectLater(v3.upload(8192), throwsA(isA<MeasurementException>()));
    },
  );
  test(
    'closing a mainland probe interrupts a stalled fixed-length body',
    () async {
      final v3 = Endpoint(
        Node.parse(
          'node.example.speedtest.cn:51090',
          source: Source.mainland,
          city: '绥化',
          operator: '广电',
        )!,
        client: _LocalClient(server.port),
      );
      addTearDown(v3.close);
      server.listen((req) async {
        await req.drain<void>();
        if (req.uri.path == '/hello') {
          req.response.write('hello v3.5.5');
          await req.response.close();
          return;
        }
        req.response.headers.contentType = ContentType.binary;
        req.response.contentLength = 10 * 1024 * 1024;
        req.response.bufferOutput = false;
        req.response.add([42]);
        await req.response.flush();
      });
      await v3.ping();
      final stalled = Completer<void>();
      var total = 0;
      final transfers = List.generate(2, (_) {
        final download = v3.download(4096, (n) {
          total += n;
          if (total == 2) stalled.complete();
        });
        return expectLater(
          download.timeout(const Duration(seconds: 3)),
          throwsA(anyOf(isA<MeasurementException>(), isA<SocketException>())),
        );
      });
      await stalled.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      v3.close();
      await Future.wait(transfers);
      expect(total, 2);
    },
  );
  test(
    'an unlisted v3 host cannot opt into mainland length or receipt exceptions',
    () async {
      server.listen((req) async {
        await req.drain<void>();
        if (req.uri.path == '/hello') {
          req.response.write('hello v3.5.5');
        } else if (req.uri.path == '/upload') {
          req.response.write('upload size:4096');
        } else {
          req.response.headers.contentType = ContentType.binary;
          req.response.contentLength = 10 * 1024 * 1024;
          req.response.bufferOutput = false;
          req.response.add(List.filled(4096, 42));
          await req.response.flush();
          return;
        }
        await req.response.close();
      });
      await endpoint.ping();
      await expectLater(
        endpoint.upload(4096),
        throwsA(isA<MeasurementException>()),
      );
      var total = 0;
      await expectLater(
        endpoint.download(4096, (n) => total += n),
        throwsA(isA<MeasurementException>()),
      );
      expect(total, 0);
    },
  );
  test('a portal page is never counted as throughput', () async {
    server.listen((req) async {
      req.response.headers.contentType = ContentType.html;
      req.response.contentLength = 4;
      req.response.write('abcd');
      await req.response.close();
    });
    var count = 0;
    await expectLater(
      endpoint.download(4, (n) => count += n),
      throwsA(isA<MeasurementException>()),
    );
    expect(count, 0);
  });
  test('redirects are rejected before contacting the next resource', () async {
    var hits = 0;
    server.listen((req) async {
      hits++;
      await req.response.redirect(Uri.parse('/next'));
    });
    await expectLater(
      endpoint.ping(),
      throwsA(
        isA<MeasurementException>().having((e) => e.status, 'status', 302),
      ),
    );
    expect(hits, 1);
  });
}
