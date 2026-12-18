import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'address.dart';

part 'iperf_protocol.dart';

const _handshake = Duration(seconds: 5);
const _maxSeconds = 60;
const _blockSize = 128 * 1024;

typedef _Measurement = ({int bytes, Duration elapsed});
typedef _Result = ({int bytes, Duration elapsed, bool reverse});

/// One timed TCP stream to a loopback or private IP. Both connections
/// always go to the same address and port, including in reverse mode.
class IperfClient {
  _Session? _active;
  bool _closed = false;

  Future<({int bytes, Duration elapsed})> run(
    InternetAddress address,
    int port, {
    required bool reverse,
    required int seconds,
  }) async {
    if (_closed || _active != null) throw StateError('Client unavailable');
    checkAddress(address);
    RangeError.checkValueInInterval(port, 1, 65535, 'port');
    RangeError.checkValueInInterval(seconds, 1, _maxSeconds, 'seconds');
    final session = _active = _Session();
    try {
      final cookie = _newCookie();
      final control = await session.connect(address, port);
      control.send(cookie);
      await control.expect(_paramExchange);
      control.sendJson({
        'tcp': true,
        'omit': 0,
        'time': seconds,
        'num': 0,
        'blockcount': 0,
        'parallel': 1,
        'len': _blockSize,
        if (reverse) 'reverse': true,
      });
      await control.expect(_createStreams);
      final data = await session.connect(address, port);
      data.send(cookie);
      // A reverse sender may reach the data socket before TEST_RUNNING
      // arrives on the independent control connection.
      data.pause();
      await control.expect(_testStart);
      await control.expect(_testRunning);
      final result = await session.transfer(
        control,
        data,
        sender: !reverse,
        client: true,
        seconds: seconds,
      );
      control.sendJson(_report(result, sender: !reverse));
      _validateReport(await control.readJson());
      await control.expect(_displayResults);
      control.send([_done]);
      await control.socket.flush();
      return result;
    } finally {
      session.close();
      _active = null;
    }
  }

  void close() {
    _closed = true;
    _active?.close();
  }
}

/// Serves one iperf3 session at a time on the selected LAN interface.
class IperfServer {
  IperfServer._(this._listener) {
    _listener.listen(_accept, onError: _results.addError);
  }

  static Future<IperfServer> bind(InternetAddress address, int port) async {
    checkAddress(address);
    RangeError.checkValueInInterval(port, 0, 65535, 'port');
    return IperfServer._(await ServerSocket.bind(address, port, backlog: 4));
  }

  final ServerSocket _listener;
  final _results = StreamController<_Result>.broadcast();
  _Session? _active;
  Future<void>? _closing;

  int get port => _listener.port;
  Stream<({int bytes, Duration elapsed, bool reverse})> get results =>
      _results.stream;

  void _accept(Socket socket) {
    try {
      final peer = socket.remoteAddress;
      if (_closing != null || !isLocal(peer)) {
        socket.destroy();
        return;
      }
      final active = _active;
      if (active != null) {
        unawaited(active.acceptData(socket, peer));
        return;
      }
      final session = _active = _Session();
      unawaited(_serve(session, socket));
    } on SocketException {
      socket.destroy();
    }
  }

  Future<void> _serve(_Session session, Socket socket) async {
    try {
      final control = session.attach(socket);
      final cookie = await control.read(_cookieSize);
      _validateCookie(cookie);
      control.send([_paramExchange]);
      final options = _parameters(await control.readJson());
      final data = await session.waitForData(control, cookie);
      control.send([_testStart, _testRunning]);
      final result = await session.transfer(
        control,
        data,
        sender: options.reverse,
        client: false,
        seconds: options.seconds,
        blockSize: options.length,
      );
      control.send([_exchangeResults]);
      _validateReport(await control.readJson());
      control.sendJson(_report(result, sender: options.reverse));
      control.send([_displayResults]);
      await control.expect(_done);
      if (_closing == null) {
        _results.add((
          bytes: result.bytes,
          elapsed: result.elapsed,
          reverse: options.reverse,
        ));
      }
    } on IOException {
      // A disconnected peer only ends its own session.
    } on FormatException {
      // Discard incomplete and unsupported tests without publishing a result.
    } finally {
      session.close();
      _active = null;
    }
  }

  Future<void> close() => _closing ??= _shutdown();

  Future<void> _shutdown() async {
    _active?.close();
    await _listener.close();
    unawaited(_results.close());
  }
}

class _Session {
  _Session() {
    _limit(_handshake);
  }

  final _channels = <_Channel>{};
  ConnectionTask<Socket>? _connecting;
  Timer? _deadline;
  Timer? _end;
  bool _closed = false;
  Completer<_Channel>? _waiting;
  late InternetAddress _peer;
  late Uint8List _cookie;
  _Channel? _candidate;

  void _limit(Duration duration) {
    _deadline?.cancel();
    _deadline = Timer(duration, close);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _deadline?.cancel();
    _end?.cancel();
    _connecting?.cancel();
    _waiting?.completeError(const SocketException.closed());
    _waiting = null;
    for (final channel in _channels) {
      channel.close();
    }
  }

  _Channel attach(Socket socket) {
    if (_closed) {
      socket.destroy();
      throw const SocketException.closed();
    }
    final channel = _Channel(socket);
    _channels.add(channel);
    channel.onFailure = close;
    return channel;
  }

  Future<_Channel> connect(InternetAddress address, int port) async {
    if (_closed) throw const SocketException.closed();
    final task = _connecting = await Socket.startConnect(address, port);
    if (_closed) task.cancel();
    final socket = await task.socket;
    _connecting = null;
    return attach(socket);
  }

  Future<_Channel> waitForData(_Channel control, Uint8List cookie) async {
    _peer = control.socket.remoteAddress;
    _cookie = cookie;
    control.send([_createStreams]);
    control.onData = (_) => close();
    final waiting = _waiting = Completer<_Channel>();
    final data = await waiting.future;
    control.onData = null;
    return data;
  }

  Future<void> acceptData(Socket socket, InternetAddress peer) async {
    final waiting = _waiting;
    if (waiting == null || _candidate != null || peer != _peer) {
      // An unsolicited control connection expects a one-byte busy response.
      try {
        socket.done.ignore();
        socket.add([_accessDenied]);
        await socket.flush().timeout(_handshake, onTimeout: socket.destroy);
      } on IOException {
        // A disconnected contender must not affect the active session.
      } finally {
        socket.destroy();
      }
      return;
    }
    final candidate = _candidate = _Channel(socket);
    _channels.add(candidate);
    try {
      final cookie = await candidate.read(_cookieSize);
      if (_closed || !_sameCookie(cookie, _cookie) || candidate.hasPending) {
        return;
      }
      _waiting = null;
      candidate.onFailure = close;
      waiting.complete(candidate);
    } on IOException {
      // Allow a new data connection within the original setup deadline.
    } finally {
      if (_waiting != null || _closed) {
        candidate.close();
        _channels.remove(candidate);
      }
      _candidate = null;
    }
  }

  Future<_Measurement> transfer(
    _Channel control,
    _Channel data, {
    required bool sender,
    required bool client,
    required int seconds,
    int blockSize = _blockSize,
  }) async {
    final duration = Duration(seconds: seconds);
    _limit(duration + _handshake);
    final watch = Stopwatch()..start();
    var bytes = 0;
    var ended = false;
    void stop() {
      ended = true;
      watch.stop();
    }

    _end = Timer(duration, () {
      stop();
      if (client) control.send([_testEnd]);
    });
    data.onFailure = () {
      if (!ended) close();
    };
    data.onData = (chunk) {
      if (sender) {
        close();
      } else if (!ended) {
        bytes += chunk.length;
      }
    };
    data.resume();
    Future<void> pump() async {
      final block = Uint8List(blockSize);
      final random = Random();
      for (var i = 0; i < block.length; i++) {
        block[i] = random.nextInt(256);
      }
      try {
        while (!ended && !_closed) {
          data.send(block);
          await data.socket.flush();
          if (data._closed) return;
          bytes += block.length;
          // Fast flushes can starve socket events and the stop timer.
          if (bytes % (8 * blockSize) == 0) {
            await Future<void>.delayed(Duration.zero);
          }
        }
      } on IOException {
        if (!ended) close();
      }
    }

    final sending = sender ? pump() : null;
    await control.expect(client ? _exchangeResults : _testEnd);
    if ((client && !ended) ||
        watch.elapsed < duration - const Duration(milliseconds: 250)) {
      throw const FormatException('Premature iperf3 test end');
    }
    _end?.cancel();
    stop();
    // Include the last in-flight block only if it actually flushed. A peer
    // that stopped reading must not hold up the results exchange.
    await sending?.timeout(
      const Duration(milliseconds: 250),
      onTimeout: data.close,
    );
    if (_closed) throw const SocketException.closed();
    _limit(_handshake);
    if (bytes == 0) throw const FormatException('No iperf3 data');
    return (bytes: bytes, elapsed: watch.elapsed);
  }
}
