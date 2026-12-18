import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'address.dart';
import 'iperf.dart';
import 'ktix.dart';
import 'openspeed.dart';

enum LanProtocol {
  openSpeedTest('OpenSpeedTest', 3000),
  iperf3('iperf3', 5201);

  const LanProtocol(this.label, this.port);
  final String label;
  final int port;
}

enum LanPhase {
  idle,
  binding,
  listening,
  download,
  upload,
  complete,
  stopped,
  failed,
}

InternetAddress? lanAddress(String input) {
  final text = input.trim();
  final address = InternetAddress.tryParse(text);
  if (address == null ||
      address.type != InternetAddressType.IPv4 ||
      address.address != text) {
    return null;
  }
  return isLocal(address) ? address : null;
}

Future<List<String>> localInterfaces() async {
  final networks = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return {
    '127.0.0.1',
    for (final network in networks)
      for (final ip in network.addresses)
        if (lanAddress(ip.address) != null) ip.address,
  }.toList();
}

class LanOptions {
  LanOptions({
    required this.protocol,
    required this.server,
    required this.host,
    required this.port,
    required this.seconds,
  }) {
    if (lanAddress(host) == null ||
        port < 1024 ||
        port > 65535 ||
        !const [3, 5, 10].contains(seconds)) {
      throw ArgumentError('Invalid LAN test parameters');
    }
  }
  final LanProtocol protocol;
  final bool server;
  final String host;
  final int port;
  final int seconds;
  String get endpoint => '$host:$port';
}

class LanSample {
  const LanSample(this.bytes, this.elapsed, {required this.upload});
  final int bytes;
  final Duration elapsed;
  final bool upload;
  double get mbps => bytes * 8 / elapsed.inMicroseconds;
}

typedef LanEvent = ({LanPhase phase, LanSample? sample});

Future<void> _worker((LanOptions?, SendPort, WifiLink?) input) async {
  final (options, output, link) = input;
  void send(LanPhase phase, [LanSample? sample]) =>
      output.send((phase: phase, sample: sample));
  final cancel = ReceivePort();
  output.send(cancel.sendPort);
  final stopped = Completer<void>();
  Future<void> Function()? shutdown;
  void Function()? abort;
  cancel.listen((_) {
    if (!stopped.isCompleted) stopped.complete();
    abort?.call();
  });
  try {
    if (options == null) {
      final report = await measureLink(link!, cancelled: () => stopped.isCompleted);
      if (!stopped.isCompleted) output.send(report);
      return;
    }
    final address = lanAddress(options.host)!;
    final open = options.protocol == LanProtocol.openSpeedTest;
    if (options.server) {
      final Stream<LanSample> results;
      if (open) {
        final server = await OpenSpeedServer.bind(address, options.port);
        shutdown = server.close;
        results = server.results.map(
          (r) => LanSample(r.bytes, r.elapsed, upload: r.upload),
        );
      } else {
        final server = await IperfServer.bind(address, options.port);
        shutdown = server.close;
        results = server.results.map(
          (r) => LanSample(r.bytes, r.elapsed, upload: !r.reverse),
        );
      }
      // Batch short HTTP requests without losing the final sample of a burst.
      LanSample? pending;
      Timer? flush;
      final subscription = results.listen(
        (r) {
          if (r.bytes <= 0 || r.elapsed.inMicroseconds <= 0) return;
          pending = r;
          flush ??= Timer(const Duration(milliseconds: 150), () {
            send(LanPhase.listening, pending);
            flush = null;
          });
        },
        onError: (Object error) {
          if (!stopped.isCompleted) stopped.completeError(error);
        },
        onDone: () {
          if (!stopped.isCompleted) {
            stopped.completeError(StateError('Listener closed'));
          }
        },
      );
      send(LanPhase.listening);
      try {
        await stopped.future;
      } finally {
        flush?.cancel();
        await subscription.cancel();
      }
      return;
    }
    for (final upload in [false, true]) {
      if (stopped.isCompleted) return;
      final phase = upload ? LanPhase.upload : LanPhase.download;
      send(phase);
      final Future<({int bytes, Duration elapsed})> transfer;
      if (open) {
        final client = OpenSpeedClient();
        abort = client.close;
        transfer = client.run(
          address,
          options.port,
          upload: upload,
          seconds: options.seconds,
        );
      } else {
        final client = IperfClient();
        abort = client.close;
        transfer = client.run(
          address,
          options.port,
          reverse: !upload,
          seconds: options.seconds,
        );
      }
      final result = await transfer.timeout(
        Duration(seconds: options.seconds + 12),
      );
      abort();
      abort = null;
      if (result.bytes <= 0 || result.elapsed.inMicroseconds <= 0) {
        throw const FormatException();
      }
      send(phase, LanSample(result.bytes, result.elapsed, upload: upload));
    }
    send(LanPhase.complete);
  } catch (_) {
    if (!stopped.isCompleted || options?.server == true) send(LanPhase.failed);
  } finally {
    cancel.close();
    abort?.call();
    await shutdown?.call();
  }
}

class LanSession extends ChangeNotifier {
  LanPhase phase = LanPhase.idle;
  LanOptions? options;
  LinkReport? linkReport;
  LanSample? download, upload, latest;
  bool get active => switch (phase) {
    LanPhase.binding ||
    LanPhase.listening ||
    LanPhase.download ||
    LanPhase.upload => true,
    _ => false,
  };
  ReceivePort? _events;
  SendPort? _cancel;
  VoidCallback? _terminate;
  Future<void> _released = Future.value();
  Future<void> get released => _released;
  Timer? _watchdog;
  bool hasListened = false;
  bool _disposed = false;

  void reset() {
    if (active || phase == LanPhase.idle) return;
    download = upload = latest = null;
    options = null;
    linkReport = null;
    phase = LanPhase.idle;
    notifyListeners();
  }

  Future<void> start(LanOptions value) => _start(value, '');
  Future<void> startLink(String router) => _start(null, router);

  Future<void> _start(LanOptions? value, String router) async {
    if (_disposed || active) return;
    options = value;
    hasListened = false;
    linkReport = null;
    download = upload = latest = null;
    phase = value == null || value.server ? LanPhase.binding : LanPhase.download;
    final inbox = _events = ReceivePort();
    _watchdog = Timer(
      const Duration(seconds: 10),
      () => _finish(LanPhase.failed),
    );
    inbox.listen((message) {
      if (!identical(inbox, _events)) return;
      if (message is SendPort) {
        _cancel = message;
        return;
      }
      if (message is LinkReport) {
        linkReport = message;
        _finish(LanPhase.complete);
        return;
      }
      if (message is! LanEvent) {
        _finish(LanPhase.failed);
        return;
      }
      _watchdog?.cancel();
      phase = message.phase;
      if (phase == LanPhase.listening) hasListened = true;
      if (message.sample case final sample?) {
        latest = sample;
        if (sample.upload) {
          upload = sample;
        } else {
          download = sample;
        }
      }
      if (!active) {
        _finish(phase);
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
    // Wait for the previous OS listener to release its port before a restart.
    await _released;
    if (!identical(inbox, _events)) return;
    WifiLink? link;
    if (value == null) {
      try {
        link = await WifiLink.read(router);
      } on FormatException {
        if (identical(inbox, _events)) _finish(LanPhase.failed);
        return;
      }
      if (!identical(inbox, _events)) return;
      if (link.router == null) {
        linkReport = LinkReport(link, 0, null);
        _finish(LanPhase.complete);
        return;
      }
    }
    final exited = ReceivePort();
    final done = Completer<void>();
    _released = done.future;
    Timer? deadline;
    void release() {
      deadline?.cancel();
      exited.close();
      if (!done.isCompleted) done.complete();
    }

    exited.listen((_) {
      release();
      if (identical(inbox, _events)) _finish(LanPhase.failed);
    });
    try {
      final isolate = await Isolate.spawn(
        _worker,
        (value, inbox.sendPort, link),
        onExit: exited.sendPort,
        onError: inbox.sendPort,
        debugName: 'Klangtix ${value?.protocol.label ?? 'ktix'}',
      );
      void terminate() {
        if (done.isCompleted) return;
        deadline = Timer(const Duration(seconds: 1), () {
          isolate.kill(priority: Isolate.immediate);
        });
      }

      if (!identical(inbox, _events)) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _terminate = terminate;
      }
    } on IsolateSpawnException {
      release();
      if (identical(inbox, _events)) _finish(LanPhase.failed);
    }
  }

  void stop() {
    if (active) _finish(LanPhase.stopped);
  }

  void _finish(LanPhase end) {
    _watchdog?.cancel();
    _events?.close();
    _events = null;
    _cancel?.send(null);
    _cancel = null;
    _terminate?.call();
    _terminate = null;
    phase = end;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
