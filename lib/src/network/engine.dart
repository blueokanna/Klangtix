import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';

import 'directory.dart';
import 'model.dart';
import 'probe.dart';
import 'transport.dart';

typedef Publish = void Function(Reading);

class Measurement {
  Measurement(
    this.options,
    this.publish, {
    this.connect = Endpoint.new,
    this.automaticNodes,
  });
  final RunOptions options;
  final Publish publish;
  final Endpoint Function(Node) connect;
  final List<Node>? automaticNodes;
  int _downloadRemaining = 0;
  int _uploadRemaining = 0;
  Reading _last = const Reading(Phase.selecting);

  void _emit(Reading reading) {
    _last = reading;
    publish(reading);
  }

  Future<Endpoint> _warmUp(Node node) async {
    final endpoint = connect(node);
    try {
      await endpoint.ping().timeout(const Duration(seconds: 6));
      return endpoint;
    } catch (_) {
      endpoint.close();
      rethrow;
    }
  }

  Future<Endpoint> _selectGlobal() async {
    List<Node> nearby = [];
    final directory = DirectoryClient();
    try {
      nearby = await directory
          .search('', limit: 8)
          .timeout(const Duration(seconds: 3));
    } on Exception {
      // Cloudflare remains available when the remote directory is unavailable.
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
    try {
      _downloadRemaining = options.profile.bytes;
      _uploadRemaining = options.profile.bytes;
      _emit(Reading(Phase.selecting, node: options.node));
      final selected = options.node;
      if (selected != null || options.automaticSource != Source.mainland) {
        await _runCandidate(
          selected == null ? await _selectGlobal() : await _warmUp(selected),
        );
        return;
      }
      final verified = await probeMainland(
        automaticNodes ?? const [],
        preferred: options.preferredNode,
        connect: connect,
      );
      if (verified.isEmpty) throw const MeasurementException(Failure.noNodes);
      for (final candidate in verified) {
        _emit(Reading(Phase.selecting, node: candidate.node));
        try {
          await _runCandidate(await _warmUp(candidate.node));
          return;
        } on Exception catch (error) {
          if (candidate == verified.last ||
              _downloadRemaining == 0 ||
              _uploadRemaining == 0 ||
              !(error is MeasurementException ||
                  error is IOException ||
                  error is TimeoutException ||
                  error is FormatException)) {
            rethrow;
          }
        }
      }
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
    }
  }

  Future<void> _runCandidate(Endpoint endpoint) async {
    final node = endpoint.node;
    Endpoint? active = endpoint;
    try {
      final samples = <double>[];
      for (int i = 0; i < 5; i++) {
        _emit(Reading(Phase.latency, node: node, progress: .05 + i * .02));
        samples.add(await endpoint.ping().timeout(const Duration(seconds: 3)));
      }
      final latency = Latency.from(samples);
      final down = await _measure(endpoint, latency);
      endpoint.close();
      active = null;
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
    final budget = uploading ? _uploadRemaining : _downloadRemaining;
    int bytes = 0, previousBytes = 0, previousMicros = 0;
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
      final minimum = uploading ? 4096 : endpoint.initialDownloadSize;
      int size = minimum;
      while (!sealed && timer.elapsed < limit) {
        final target = min(
          size,
          uploading ? _uploadRemaining : _downloadRemaining,
        );
        if (target == 0) break;
        // A failed lane or candidate must never reclaim a reserved block.
        if (uploading) {
          _uploadRemaining -= target;
        } else {
          _downloadRemaining -= target;
        }
        final started = timer.elapsedMicroseconds;
        if (uploading) {
          await endpoint.upload(target);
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
          size = min(size * factor, max(minimum, 2 * 1024 * 1024));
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
}

Future<void> _worker((RunOptions, SendPort, List<Node>?) input) async {
  await Measurement(input.$1, input.$2.send, automaticNodes: input.$3).run();
}

class SpeedSession {
  SpeedSession({AssetTextLoader? loadAsset})
    : _loadAsset = loadAsset ?? rootBundle.loadString;
  final AssetTextLoader _loadAsset;

  Stream<Reading> start(RunOptions options) {
    ReceivePort? events;
    Isolate? worker;
    bool closed = false;
    void release() {
      closed = true;
      events?.close();
      worker?.kill(priority: Isolate.immediate);
    }

    late final StreamController<Reading> output;
    void forward(Reading reading) {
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
        List<Node>? nodes;
        if (options.node == null &&
            options.automaticSource == Source.mainland) {
          try {
            nodes = await loadBundledNodes(Source.mainland, _loadAsset);
          } catch (_) {
            forward(
              const Reading(
                Phase.failed,
                error: MeasurementException(Failure.invalidData),
              ),
            );
            return;
          }
          if (closed) return;
        }
        // Keep readings and exit notifications ordered on the same port.
        final port = events = ReceivePort();
        port.listen((data) => forward(data is Reading ? data : unexpected));
        try {
          final spawned = await Isolate.spawn(
            _worker,
            (options, port.sendPort, nodes),
            onError: port.sendPort,
            onExit: port.sendPort,
            debugName: 'Klangtix measurement',
          );
          if (closed) {
            spawned.kill(priority: Isolate.immediate);
          } else {
            worker = spawned;
          }
        } on IsolateSpawnException {
          forward(unexpected);
        }
      },
    );
    return output.stream;
  }
}
