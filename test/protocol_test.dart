import 'dart:io';
import 'dart:typed_data';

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
    await endpoint.upload(Uint8List(500));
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
  test('a short acknowledgement fails even with HTTP 200', () async {
    server.listen((req) async {
      await req.drain<void>();
      req.response.write('size=99');
      await req.response.close();
    });
    await expectLater(
      endpoint.upload(Uint8List(100)),
      throwsA(
        isA<MeasurementException>().having(
          (e) => e.reason,
          'reason',
          Failure.invalidData,
        ),
      ),
    );
  });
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
