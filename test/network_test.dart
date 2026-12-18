import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/network/directory.dart';
import 'package:klangtix/src/network/engine.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/network/probe.dart';
import 'package:klangtix/src/network/transport.dart';

Node _mainland(String name) => Node.parse(
  '$name.example.org',
  source: Source.mainland,
  city: name,
  region: name,
  operator: 'ISP',
)!;

class _MeasuredEndpoint extends Endpoint {
  _MeasuredEndpoint(
    super.node, {
    this.badUpload = false,
    this.shortDownload = false,
    this.slow = false,
    this.disconnects = 0,
  });
  int disconnects;
  final bool badUpload;
  final bool shortDownload;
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
    count(shortDownload ? size - 1 : size);
    received += size;
    inFlight--;
    if (slow) await Completer<void>().future;
  }

  @override
  Future<void> upload(int size) async {
    if (closed) throw StateError('closed');
    if (badUpload) throw const MeasurementException(Failure.invalidData);
    acknowledged += size;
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
  test('bundled loader selects the authorized mainland asset', () async {
    var requested = '';
    final nodes = await loadBundledNodes(Source.mainland, (asset) async {
      requested = asset;
      return '[{"host":"cn.example.org","city":"广州","province":"广东","operator":"电信","id":"1"}]';
    });
    expect(requested, 'assets/nodes/cn.json');
    expect(nodes.single.source, Source.mainland);
  });
  test(
    'candidate probes validate both directions with bounded concurrency',
    () async {
      final short = _mainland('short');
      final bad = _mainland('bad');
      final good = _mainland('good');
      final opened = <_MeasuredEndpoint>[];
      final verified = await probeMainland(
        [short, bad, good, good, Node.edge],
        preferred: bad,
        connect: (node) {
          expect(opened.where((e) => !e.closed).length, lessThan(2));
          final endpoint = _MeasuredEndpoint(
            node,
            shortDownload: node == short,
            badUpload: node == bad,
          );
          opened.add(endpoint);
          return endpoint;
        },
      );
      expect(verified.single.node, good);
      expect(opened.length, 3);
      expect(opened.every((e) => e.closed && e.received == 4096), isTrue);
      expect(opened.singleWhere((e) => e.node == short).acknowledged, 0);
      expect(opened.singleWhere((e) => e.node == good).acknowledged, 4096);
    },
  );
  test('candidate ordering keeps a preferred node and covers regions', () {
    final nodes = [
      Node.parse(
        'a.example.org',
        source: Source.mainland,
        city: '广州',
        region: '广东',
        operator: '电信',
      )!,
      Node.parse(
        'b.example.org',
        source: Source.mainland,
        city: '广州',
        region: '广东',
        operator: '联通',
      )!,
      Node.parse(
        'c.example.org',
        source: Source.mainland,
        city: '南京',
        region: '江苏',
        operator: '电信',
      )!,
    ];
    final ordered = prioritizeNodes(nodes, preferred: nodes[1]);
    expect(ordered.map((node) => node.host), [
      'b.example.org',
      'c.example.org',
      'a.example.org',
    ]);
  });
  test('mainland selection reaches beyond the first rows and stops after two verified nodes', () async {
    final nodes = await loadBundledNodes(
      Source.mainland,
      (asset) => File(asset).readAsString(),
    );
    final opened = <Node>[];
    final verified = await probeMainland(
      nodes,
      preferred: nodes.last,
      connect: (node) {
        opened.add(node);
        return _MeasuredEndpoint(node);
      },
    );
    expect(verified.first.node, nodes.last);
    expect(opened.map((node) => node.host), [
      nodes.last.host,
      'speedtest.dukekunshan.edu.cn:8080',
    ]);
  });
  test(
    'mainland fallback shares reservations without combining results',
    () async {
      final first = _mainland('first'), second = _mainland('second');
      final readings = <Reading>[];
      final opened = <_MeasuredEndpoint>[];
      await Measurement(
        RunOptions(
          automaticSource: Source.mainland,
          preferredNode: first,
          profile: Profile.saver,
          parallel: false,
        ),
        readings.add,
        automaticNodes: [first, second],
        connect: (node) {
          final endpoint = _MeasuredEndpoint(
            node,
            disconnects: node == first && opened.length >= 2 ? 1 : 0,
          );
          opened.add(endpoint);
          return endpoint;
        },
      ).run();
      expect(readings.last.phase, Phase.done);
      expect(readings.last.node, second);
      expect(readings.last.download!.bytes, Profile.saver.bytes - 65536);
      expect(readings.last.upload!.bytes, Profile.saver.bytes);
      expect(opened.every((e) => e.closed), isTrue);
    },
  );
  test(
    'an exhausted download budget prevents a restart after bad upload',
    () async {
      final first = _mainland('first'), second = _mainland('second');
      final readings = <Reading>[];
      var opened = 0;
      await Measurement(
        RunOptions(
          automaticSource: Source.mainland,
          preferredNode: first,
          profile: Profile.saver,
        ),
        readings.add,
        automaticNodes: [first, second],
        connect: (node) => _MeasuredEndpoint(node, badUpload: ++opened == 4),
      ).run();
      expect(readings.last.error?.reason, Failure.invalidData);
      expect(readings.last.node, first);
      expect(readings.last.download?.bytes, Profile.saver.bytes);
      expect(opened, 4);
    },
  );
  test(
    'asset failures close once and selecting is forwarded before worker exit',
    () async {
      const options = RunOptions(automaticSource: Source.mainland);
      final invalid = await SpeedSession(
        loadAsset: (_) async => throw StateError('missing'),
      ).start(options).toList();
      expect(invalid.single.error?.reason, Failure.invalidData);
      final empty = await SpeedSession(loadAsset: (_) async => '[]')
          .start(options)
          .toList();
      expect(empty.map((r) => r.phase), [Phase.selecting, Phase.failed]);
      expect(empty.last.error?.reason, Failure.noNodes);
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
