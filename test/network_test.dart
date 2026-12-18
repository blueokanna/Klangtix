import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/network/directory.dart';
import 'package:klangtix/src/network/engine.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/network/transport.dart';

class _MeasuredEndpoint extends Endpoint {
  _MeasuredEndpoint(
    super.node, {
    this.badUpload = false,
    this.slow = false,
    this.disconnects = 0,
  });
  int disconnects;
  final bool badUpload;
  final bool slow;
  int pings = 0, received = 0, acknowledged = 0, inFlight = 0, peak = 0;
  bool closed = false;
  @override
  Future<double> ping() async => [800.0, 5.0, 2.0, 3.0, 40.0, 6.0][pings++];
  @override
  Future<void> download(int size, void Function(int) count) async {
    if (closed) throw StateError('closed');
    if (disconnects-- > 0) throw const SocketException('Connection lost');
    inFlight++;
    if (inFlight > peak) peak = inFlight;
    await Future<void>.delayed(const Duration(milliseconds: 1));
    count(size);
    received += size;
    inFlight--;
    if (slow) await Completer<void>().future;
  }

  @override
  Future<void> upload(Uint8List body) async {
    if (closed) throw StateError('closed');
    if (badUpload) throw const MeasurementException(Failure.invalidData);
    acknowledged += body.length;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

void main() {
  test('directory discards malformed, duplicate and non-TLS authorities', () {
    final nodes = parseDirectory('''[
      {"id":3,"name":"London","host":"edge.example.org:8080","https_functional":1,"sponsor":"London ISP"},
      {"name":"Duplicate","host":"EDGE.EXAMPLE.ORG:8080","https_functional":"1","sponsor":"ISP"},
      {"name":"HTTP","host":"other.example.org","https_functional":0,"sponsor":"ISP"},
      {"name":"Redirect","host":"user@other.example.org","https_functional":1,"sponsor":"ISP"},
      null,[],{"name":null}
    ]''', Source.global);
    expect(nodes.single.matches('lonDON 3'), isTrue);
    expect(nodes.single.host, 'edge.example.org:8080');
    for (final host in [
      '127.0.0.1',
      '[::1]:8080',
      'localhost',
      'x.local',
      'a.example.com:22',
      'x.com:99999',
      'domain.com/path',
      'a.com?x',
      'user@domain.com',
      'x.com#z',
    ]) {
      expect(Node.parse(host), isNull, reason: host);
    }
  });
  test(
    'both bundled directories load with unique searchable authorities',
    () async {
      for (final asset in {
        'cn': Source.mainland,
        'regional': Source.regional,
      }.entries) {
        final data = await File('assets/nodes/${asset.key}.json')
            .readAsString();
        final nodes = parseDirectory(data, asset.value);
        expect(nodes, isNotEmpty);
        expect(nodes.map((e) => e.host).toSet().length, nodes.length);
        expect(
          nodes.every((n) => n.matches(n.operator) && n.matches(n.city)),
          isTrue,
        );
      }
    },
  );
  test('resolved public DNS must not route to private or special networks', () {
    for (final addr in [
      '0.0.0.0',
      '127.0.0.1',
      '10.2.4.8',
      '172.16.0.1',
      '192.168.1.1',
      '169.254.169.254',
      '100.64.0.1',
      '224.1.1.1',
      '::',
      '::1',
      '::ffff:127.0.0.1',
      'fd00::1',
      'fe80::1',
      '2001:db8::1',
    ]) {
      expect(routable(InternetAddress(addr)), isFalse, reason: addr);
    }
    expect(routable(InternetAddress('1.1.1.1')), isTrue);
    expect(routable(InternetAddress('2606:4700:4700::1111')), isTrue);
  });
  for (final parallel in [true, false]) {
    test(
      'shared transfer budget, sampling order and cleanup (parallel $parallel)',
      () async {
        final events = <Reading>[];
        final phases = <_MeasuredEndpoint>[];
        final options = RunOptions(
          node: Node.edge,
          profile: Profile.saver,
          parallel: parallel,
        );
        await Measurement(
          options,
          events.add,
          connect: (node) {
            final endpoint = _MeasuredEndpoint(node);
            phases.add(endpoint);
            return endpoint;
          },
        ).run();
        final result = events.last;
        expect(result.phase, Phase.done);
        expect(result.latency!.median, 5);
        expect(result.latency!.jitter, 18.75);
        expect(phases.first.peak, options.connections);
        expect(phases.first.received, options.profile.bytes);
        expect(phases.last.acknowledged, options.profile.bytes);
        expect(result.bytes, 2 * options.profile.bytes);
        expect(
          result.upload!.mbps,
          result.upload!.bytes * 8 / result.upload!.elapsed.inMicroseconds,
        );
        expect(phases.every((e) => e.closed), isTrue);
        expect(
          events.map((e) => e.progress),
          orderedEquals(events.map((e) => e.progress).toList()..sort()),
        );
      },
    );
  }
  test(
    'a lost lane does not erase verified bytes, losing every lane fails',
    () async {
      for (final failures in [1, 4]) {
        final events = <Reading>[];
        await Measurement(
          const RunOptions(node: Node.edge, profile: Profile.saver),
          events.add,
          connect: (node) => _MeasuredEndpoint(node, disconnects: failures),
        ).run();
        if (failures == 1) {
          expect(events.last.phase, Phase.done);
          expect(events.last.download!.dropped, 1);
          expect(events.last.download!.bytes, Profile.saver.bytes - 65536);
        } else {
          expect(events.last.error!.reason, Failure.offline);
          expect(events.last.download, isNull);
        }
      }
    },
  );
  test('a rejected upload cannot produce a full result', () async {
    final events = <Reading>[];
    await Measurement(
      const RunOptions(node: Node.edge, profile: Profile.saver),
      events.add,
      connect: (node) => _MeasuredEndpoint(node, badUpload: true),
    ).run();
    expect(events.last.phase, Phase.failed);
    expect(events.last.error!.reason, Failure.invalidData);
    expect(events.last.download!.bytes, Profile.saver.bytes);
    expect(events.last.upload, isNull);
  });
  test('reaching the download time limit leaves upload usable', () async {
    final events = <Reading>[];
    await Measurement(
      const RunOptions(node: Node.edge, profile: Profile.saver),
      events.add,
      connect: (node) => _MeasuredEndpoint(node, slow: true),
    ).run();
    expect(events.last.phase, Phase.done);
    expect(events.last.download!.bytes, lessThan(Profile.saver.bytes));
    expect(events.last.upload!.bytes, Profile.saver.bytes);
  });
}
