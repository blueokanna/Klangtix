import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/lan/iperf.dart';

final _host = InternetAddress.loopbackIPv4;
const _short = Duration(seconds: 2);
const _limit = Duration(seconds: 10);
final _cookie = [...List.filled(36, 97), 0];
const _params = {'tcp': true, 'time': 1, 'parallel': 1};

List<int> _frame(Object value) {
  final body = utf8.encode(jsonEncode(value));
  return [
    ...(ByteData(4)..setUint32(0, body.length)).buffer.asUint8List(),
    ...body,
  ];
}

Future<IperfServer> _bind() async {
  final server = await IperfServer.bind(_host, 0);
  addTearDown(server.close);
  return server;
}

Future<Socket> _connect(int port) async {
  final socket = await Socket.connect(_host, port);
  addTearDown(socket.destroy);
  return socket;
}

Future<void> _state(StreamIterator<int> input, int state) async {
  expect(await input.moveNext().timeout(_short), isTrue);
  expect(input.current, state);
}

String? _executable() {
  final override = Platform.environment['IPERF3'];
  if (override != null) return override;
  final path = Platform.environment['PATH'] ?? '';
  final name = Platform.isWindows ? 'iperf3.exe' : 'iperf3';
  for (final dir in path.split(Platform.isWindows ? ';' : ':')) {
    if (dir.isEmpty) continue;
    final file = File('$dir${Platform.pathSeparator}$name');
    if (file.existsSync()) return file.path;
  }
  return null;
}

Future<Process> _start(String executable, List<String> args) async {
  final process = await Process.start(executable, args);
  addTearDown(() async {
    process.kill();
    await process.exitCode.timeout(_short);
  });
  return process;
}

class _Incoming extends StreamView<Socket> implements ServerSocket {
  _Incoming(this.controller) : super(controller.stream);
  final StreamController<Socket> controller;

  @override
  int get port => 5201;
  @override
  InternetAddress get address => _host;
  @override
  Future<ServerSocket> close() async {
    await controller.close();
    return this;
  }
}

class _OutsidePeer extends Fake implements Socket {
  @override
  final remoteAddress = InternetAddress('203.0.113.1');
  bool destroyed = false;
  @override
  void destroy() => destroyed = true;
}

void main() {
  test('non-LAN addresses fail before any bind or connect', () async {
    await IOOverrides.runZoned(
      () async {
        final client = IperfClient();
        addTearDown(client.close);
        for (final address in [
          InternetAddress.anyIPv4,
          InternetAddress.anyIPv6,
          InternetAddress('203.0.113.1'),
          InternetAddress('2001:db8::1'),
          InternetAddress('::ffff:203.0.113.1'),
          InternetAddress('224.0.0.1'),
        ]) {
          await expectLater(IperfServer.bind(address, 0), throwsArgumentError);
          await expectLater(
            client.run(address, 5201, reverse: true, seconds: 1),
            throwsArgumentError,
          );
        }
      },
      socketStartConnect: (host, port, {sourceAddress, sourcePort = 0}) =>
          fail('unexpected connection'),
      serverSocketBind: (
        host,
        port, {
        backlog = 0,
        v6Only = false,
        shared = false,
      }) => fail('unexpected bind'),
    );
  });

  test('non-LAN peers are closed before the cookie handshake', () async {
    final incoming = StreamController<Socket>(sync: true);
    final server = await IOOverrides.runZoned(
      _bind,
      serverSocketBind: (
        host,
        port, {
        backlog = 0,
        v6Only = false,
        shared = false,
      }) async => _Incoming(incoming),
    );
    final peer = _OutsidePeer();
    incoming.add(peer);
    expect(peer.destroyed, isTrue);
    await server.close();
  });

  test(
    'client rejects invalid ports and unbounded durations before connecting',
    () async {
      final client = IperfClient();
      addTearDown(client.close);
      for (final (port, seconds) in [(0, 1), (65536, 1), (1, 0), (1, 61)]) {
        await expectLater(
          client.run(_host, port, reverse: false, seconds: seconds),
          throwsRangeError,
        );
      }
    },
  );

  test('client close interrupts a stalled handshake', () async {
    final listener = await ServerSocket.bind(_host, 0);
    addTearDown(listener.close);
    final accepted = listener.first;
    final client = IperfClient();
    addTearDown(client.close);
    final pending = client.run(
      _host,
      listener.port,
      reverse: false,
      seconds: 60,
    );
    final peer = await accepted;
    addTearDown(peer.destroy);
    final input = StreamIterator(peer);
    expect(await input.moveNext().timeout(_short), isTrue);
    client.close();
    await expectLater(pending.timeout(_short), throwsA(isA<SocketException>()));
    expect(await input.moveNext().timeout(_short), isFalse);
  });

  test('client rejects out-of-order control states', () async {
    final listener = await ServerSocket.bind(_host, 0);
    addTearDown(listener.close);
    final accepted = listener.first;
    final client = IperfClient();
    addTearDown(client.close);
    final pending = client.run(_host, listener.port, reverse: true, seconds: 1);
    final peer = await accepted;
    addTearDown(peer.destroy);
    final input = StreamIterator(peer);
    expect(await input.moveNext().timeout(_short), isTrue);
    peer.add([10]);
    await expectLater(pending.timeout(_short), throwsFormatException);
  });

  test(
    'busy server sends ACCESS_DENIED without disturbing the control socket',
    () async {
      final server = await _bind();
      final control = await _connect(server.port);
      final states = StreamIterator(control.expand((chunk) => chunk));
      control.add(_cookie);
      await _state(states, 9);
      final other = await _connect(server.port);
      expect(await other.first.timeout(_short), [0xff]);
      final client = IperfClient();
      addTearDown(client.close);
      await expectLater(
        client
            .run(_host, server.port, reverse: false, seconds: 1)
            .timeout(_short),
        throwsA(
          isA<SocketException>().having(
            (e) => e.message,
            'message',
            contains('busy'),
          ),
        ),
      );
      control.add(_frame(_params));
      await _state(states, 10);
    },
  );

  test(
    'server close releases the listener and a partial data handshake',
    () async {
      final server = await _bind();
      final port = server.port;
      final control = await _connect(port);
      final states = StreamIterator(control.expand((chunk) => chunk));
      control.add(_cookie);
      await _state(states, 9);
      control.add(_frame(_params));
      await _state(states, 10);
      final data = await _connect(port);
      data.add(_cookie.sublist(0, 8));
      await data.flush();
      await server.close().timeout(_short);
      expect(await states.moveNext().timeout(_short), isFalse);
      expect(await data.isEmpty.timeout(_short), isTrue);
      final rebound = await ServerSocket.bind(_host, port);
      await rebound.close();
    },
  );

  test('server rejects a premature end and a malformed final report', () async {
    final server = await _bind();
    final results = server.results.toList();
    for (final early in [true, false]) {
      final control = await _connect(server.port);
      final states = StreamIterator(control.expand((chunk) => chunk));
      control.add(_cookie);
      await _state(states, 9);
      control.add(_frame(_params));
      await _state(states, 10);
      final data = await _connect(server.port);
      data.add(_cookie);
      await _state(states, 1);
      await _state(states, 2);
      data.add(List.filled(1024, 42));
      if (!early) await Future<void>.delayed(const Duration(seconds: 1));
      control.add([4]);
      if (!early) {
        await _state(states, 13);
        control.add(_frame({'streams': []}));
      }
      expect(await states.moveNext().timeout(_short), isFalse);
    }
    await server.close();
    expect(await results, isEmpty);
  });

  test(
    'server rejects malformed frames and unsupported modes, then recovers',
    () async {
      final server = await _bind();
      final results = server.results.toList();
      for (final frame in [
        [0, 0, 32, 1],
        [0, 0, 0, 2, 123, 0],
        _frame({..._params, 'time': 0}),
        _frame({..._params, 'time': 61}),
        _frame({..._params, 'udp': true}),
        _frame({..._params, 'parallel': 2}),
        _frame({..._params, 'bidirectional': true}),
        _frame({..._params, 'num': 1024}),
        _frame({..._params, 'reverse': 1}),
        _frame({..._params, 'len': 1048577}),
        _frame({..._params, 'reverse': true, 'bandwidth': 1000}),
      ]) {
        final socket = await _connect(server.port);
        final input = StreamIterator(socket.expand((chunk) => chunk));
        socket.add(_cookie);
        await _state(input, 9);
        socket.add(frame);
        expect(await input.moveNext().timeout(_short), isFalse);
      }
      await server.close();
      expect(await results, isEmpty);
    },
  );

  test(
    'fragmented input, wrong data cookie, and close during reverse transfer',
    () async {
      final server = await _bind();
      final port = server.port;
      final results = server.results.toList();
      final control = await _connect(port);
      final states = StreamIterator(control.expand((chunk) => chunk));
      control.add(_cookie.sublist(0, 2));
      await control.flush();
      control.add(_cookie.sublist(2));
      await _state(states, 9);
      final frame = _frame({..._params, 'reverse': true, 'time': 60});
      control.add(frame.sublist(0, 3));
      await control.flush();
      control.add(frame.sublist(3));
      await _state(states, 10);
      final wrong = await _connect(port);
      wrong.add([98, ..._cookie.skip(1)]);
      expect(await wrong.isEmpty.timeout(_short), isTrue);
      final data = await _connect(port);
      data.add(_cookie);
      await _state(states, 1);
      await _state(states, 2);
      final payload = StreamIterator(data);
      expect(await payload.moveNext().timeout(_short), isTrue);
      await server.close().timeout(_short);
      expect(await states.moveNext().timeout(_short), isFalse);
      while (await payload.moveNext().timeout(_short)) {}
      expect(await results, isEmpty);
      final rebound = await ServerSocket.bind(_host, port);
      await rebound.close();
    },
  );

  final executable = _executable();
  final skip = executable == null
      ? 'Install iperf3 or set IPERF3 to its path'
      : false;
  for (final reverse in [false, true]) {
    final direction = reverse ? 'reverse' : 'normal';
    test('closing a $direction client interrupts a long run', () async {
      final server = await _bind();
      final results = server.results.toList();
      final client = IperfClient();
      addTearDown(client.close);
      final pending = client.run(
        _host,
        server.port,
        reverse: reverse,
        seconds: 60,
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      client.close();
      await expectLater(
        pending.timeout(_short),
        throwsA(isA<SocketException>()),
      );
      await server.close();
      expect(await results, isEmpty);
    });

    test('Dart peers measure one $direction stream', () async {
      final server = await _bind();
      final client = IperfClient();
      addTearDown(client.close);
      final next = server.results.first;
      final local = await client.run(
        _host,
        server.port,
        reverse: reverse,
        seconds: 1,
      );
      final remote = await next.timeout(_short);
      expect(remote.reverse, reverse);
      expect(local.bytes, greaterThan(0));
      expect(remote.bytes, greaterThan(0));
      final sent = reverse ? remote.bytes : local.bytes;
      final received = reverse ? local.bytes : remote.bytes;
      expect(sent, greaterThanOrEqualTo(received));
      expect(local.elapsed.inMilliseconds, inInclusiveRange(900, 3000));
      expect(remote.elapsed.inMilliseconds, inInclusiveRange(900, 3000));
    });

    test('iperf3 CLI client measures $direction against Dart', () async {
      final server = await _bind();
      final next = server.results.first;
      final cli = await _start(executable!, [
        '-c',
        _host.address,
        '-p',
        '${server.port}',
        '-t',
        '1',
        '-J',
        if (reverse) '-R',
      ]);
      final output = cli.stdout.transform(utf8.decoder).join();
      final errors = cli.stderr.transform(utf8.decoder).join();
      final code = await cli.exitCode.timeout(_limit);
      final text = await output;
      expect(code, 0, reason: '$text\n${await errors}');
      final report = jsonDecode(text);
      expect(report['error'], isNull);
      final end = report['end'];
      final result = await next.timeout(_short);
      expect(result.reverse, reverse);
      expect(end['sum_received']['bytes'], greaterThan(0));
      expect(end['sum_sent']['bytes'], greaterThan(0));
      expect(end[reverse ? 'sum_sent' : 'sum_received']['bytes'], result.bytes);
      if (reverse) {
        expect(
          result.bytes,
          greaterThanOrEqualTo(end['sum_received']['bytes']),
        );
      }
    }, skip: skip);

    test('Dart client measures $direction against iperf3 CLI server', () async {
      final reserved = await ServerSocket.bind(_host, 0);
      final port = reserved.port;
      await reserved.close();
      final cli = await _start(executable!, [
        '-s',
        '-1',
        '-B',
        _host.address,
        '-p',
        '$port',
        '--forceflush',
      ]);
      final ready = Completer<void>();
      final output = cli.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .map((line) {
            if (line.contains('Server listening') && !ready.isCompleted) {
              ready.complete();
            }
            return line;
          })
          .join('\n');
      final errors = cli.stderr.transform(utf8.decoder).join();
      await ready.future.timeout(_limit);
      final client = IperfClient();
      addTearDown(client.close);
      final result = await client.run(
        _host,
        port,
        reverse: reverse,
        seconds: 1,
      );
      final code = await cli.exitCode.timeout(_limit);
      expect(code, 0, reason: await errors);
      expect(await output, contains(reverse ? 'sender' : 'receiver'));
      expect(result.bytes, greaterThan(0));
      expect(result.elapsed.inMilliseconds, inInclusiveRange(900, 3000));
    }, skip: skip);
  }
}
