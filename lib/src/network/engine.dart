import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'directory.dart';
import 'model.dart';
import 'transport.dart';

typedef Publish = void Function(Reading);

class Measurement {
  Measurement(this.options, this.publish, {this.connect = Endpoint.new});
  final RunOptions options;
  final Publish publish;
  final Endpoint Function(Node) connect;
  Reading _last = const Reading(Phase.selecting);

  void _emit(Reading reading) {
    _last = reading;
    publish(reading);
  }

  Future<Endpoint> _select() async {
    final selected = options.node;
    if (selected != null) {
      final endpoint = connect(selected);
      try {
        await endpoint.ping().timeout(const Duration(seconds: 6));
        return endpoint;
      } catch (_) {
        endpoint.close();
        rethrow;
      }
    }
    List<Node> nearby = [];
    final directory = DirectoryClient();
    try {
      nearby = await directory
          .search('', limit: 8)
          .timeout(const Duration(seconds: 3));
    } on Exception {
      // The anycast endpoint can operate independently of directory availability.
    } finally {
      directory.cancel();
    }
    final candidates = [Node.edge, ...nearby.take(4)];
    final probes = await Future.wait(
      candidates.map((node) async {
        final endpoint = connect(node);
        try {
          await endpoint.ping().timeout(const Duration(seconds: 3));
          final rtt = await endpoint.ping().timeout(const Duration(seconds: 2));
          return (endpoint, rtt);
        } on Exception {
          endpoint.close();
          return null;
        }
      }),
    );
    final healthy = probes.nonNulls.toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    if (healthy.isEmpty) throw const MeasurementException(Failure.noNodes);
    for (final probe in healthy.skip(1)) {
      probe.$1.close();
    }
    return healthy.first.$1;
  }

  Future<void> run() async {
    Endpoint? active;
    try {
      _emit(Reading(Phase.selecting, node: options.node));
      final endpoint = active = await _select();
      final node = endpoint.node;
      final samples = <double>[];
      for (int i = 0; i < 5; i++) {
        _emit(Reading(Phase.latency, node: node, progress: .05 + i * .02));
        samples.add(await endpoint.ping().timeout(const Duration(seconds: 3)));
      }
      final latency = Latency.from(samples);
      final down = await _measure(endpoint, latency);
      endpoint.close();
      final uploadEndpoint = active = connect(node);
      uploadEndpoint.sessionId = endpoint.sessionId;
      final up = await _measure(uploadEndpoint, latency, download: down);
      _emit(
        Reading(
          Phase.done,
          node: node,
          latency: latency,
          download: down,
          upload: up,
          progress: 1,
        ),
      );
    } on MeasurementException catch (e) {
      _emit(_last.end(Phase.failed, e));
    } on TimeoutException {
      _emit(
        _last.end(Phase.failed, const MeasurementException(Failure.timeout)),
      );
    } on FormatException {
      _emit(
        _last.end(
          Phase.failed,
          const MeasurementException(Failure.invalidData),
        ),
      );
    } on IOException {
      _emit(
        _last.end(Phase.failed, const MeasurementException(Failure.offline)),
      );
    } finally {
      active?.close();
    }
  }

  Future<Transfer> _measure(
    Endpoint endpoint,
    Latency latency, {
    Transfer? download,
  }) async {
    final uploading = download != null;
    final phase = uploading ? Phase.upload : Phase.download;
    final limit = Duration(seconds: options.profile.seconds);
    final budget = options.profile.bytes;
    final body = uploading ? _payload() : null;
    int reserved = 0, bytes = 0, previousBytes = 0, previousMicros = 0;
    int completed = 0, dropped = 0;
    bool sealed = false;
    final timer = Stopwatch()..start();
    void report() {
      final elapsed = timer.elapsed;
      final speed =
          (bytes - previousBytes) *
          8 /
          max(1, elapsed.inMicroseconds - previousMicros);
      previousBytes = bytes;
      previousMicros = elapsed.inMicroseconds;
      final fraction = max(
        bytes / budget,
        elapsed.inMicroseconds / limit.inMicroseconds,
      ).clamp(0.0, 1.0);
      final reading = Transfer(bytes, elapsed, speed, dropped: dropped);
      _emit(
        Reading(
          phase,
          node: endpoint.node,
          latency: latency,
          download: download ?? reading,
          upload: uploading ? reading : null,
          progress: (uploading ? .575 : .15) + fraction * .425,
        ),
      );
    }

    report();
    final tick = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => report(),
    );
    Future<void> lane() async {
      final minimum = uploading ? 4096 : 65536;
      int size = minimum;
      while (!sealed && reserved < budget && timer.elapsed < limit) {
        final target = min(size, budget - reserved);
        reserved += target;
        final started = timer.elapsedMicroseconds;
        if (body != null) {
          await endpoint.upload(Uint8List.sublistView(body, 0, target));
          if (!sealed) bytes += target;
        } else {
          await endpoint.download(target, (n) {
            if (!sealed) bytes += n;
          });
        }
        completed++;
        final duration = timer.elapsedMicroseconds - started;
        if (duration < 400000) {
          final factor = duration < 150000 ? 4 : 2;
          size = min(size * factor, body?.length ?? 16 * 1024 * 1024);
        }
        if (duration > 1000000) size = max(size ~/ 2, minimum);
      }
    }

    Future<void> guardedLane() async {
      try {
        await lane();
      } on Exception catch (e) {
        if (sealed) return;
        final disconnected =
            e is SocketException ||
            e is HttpException ||
            e is TimeoutException ||
            e is MeasurementException && e.reason == Failure.offline;
        // Never retry a reserved block or relax protocol validation on another stream.
        if (!disconnected || ++dropped == options.connections) rethrow;
      }
    }

    try {
      final lanes = Future.wait(
        List.generate(options.connections, (_) => guardedLane()),
        eagerError: true,
      );
      await lanes.timeout(
        limit,
        onTimeout: () {
          sealed = true;
          endpoint.close();
          return <void>[];
        },
      );
      timer.stop();
      if (bytes <= 0 || (completed == 0 && !sealed)) {
        throw const MeasurementException(Failure.timeout);
      }
      return Transfer(
        bytes,
        timer.elapsed,
        bytes * 8 / max(1, timer.elapsedMicroseconds),
        dropped: dropped,
      );
    } finally {
      sealed = true;
      tick.cancel();
    }
  }

  Uint8List _payload() {
    final random = Random();
    final words = Uint32List(512 * 1024);
    for (int i = 0; i < words.length; i++) {
      words[i] = random.nextInt(1 << 32);
    }
    return words.buffer.asUint8List();
  }
}

Future<void> _worker((RunOptions, SendPort) input) async {
  await Measurement(input.$1, input.$2.send).run();
}

class SpeedSession {
  Stream<Reading> start(RunOptions options) {
    final events = ReceivePort();
    Isolate? worker;
    bool closed = false;
    void release() {
      closed = true;
      events.close();
      worker?.kill(priority: Isolate.immediate);
    }

    late final StreamController<Reading> output;
    void finish(Reading reading) {
      if (closed) return;
      output.add(reading);
      if (!reading.running) {
        release();
        unawaited(output.close());
      }
    }

    const unexpected = Reading(
      Phase.failed,
      error: MeasurementException(Failure.interrupted),
    );
    output = StreamController<Reading>(
      onCancel: release,
      onListen: () async {
        events.listen((data) => finish(data is Reading ? data : unexpected));
        try {
          worker = await Isolate.spawn(
            _worker,
            (options, events.sendPort),
            onError: events.sendPort,
            onExit: events.sendPort,
            debugName: 'Klangtix measurement',
          );
          if (closed) release();
        } on IsolateSpawnException {
          finish(unexpected);
        }
      },
    );
    return output.stream;
  }
}
