part of 'iperf.dart';

// ESnet iperf3: src/iperf_api.h (states), src/iperf_api.c (JSON exchange).
const _testStart = 1;
const _testRunning = 2;
const _testEnd = 4;
const _paramExchange = 9;
const _createStreams = 10;
const _exchangeResults = 13;
const _displayResults = 14;
const _done = 16;
const _accessDenied = 0xff; // ACCESS_DENIED is signed -1 on the wire.
const _cookieSize = 37;
const _maxJson = 8192;

Uint8List _newCookie() {
  const alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
  final random = Random.secure();
  final cookie = Uint8List(_cookieSize);
  for (var i = 0; i < cookie.length - 1; i++) {
    cookie[i] = alphabet.codeUnitAt(random.nextInt(alphabet.length));
  }
  return cookie;
}

void _validateCookie(Uint8List cookie) {
  if (cookie.last != 0 ||
      cookie.take(_cookieSize - 1).any((c) => c < 33 || c > 126)) {
    throw const FormatException('Invalid iperf3 cookie');
  }
}

bool _sameCookie(Uint8List a, Uint8List b) {
  var difference = 0;
  for (var i = 0; i < _cookieSize; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

({int seconds, bool reverse, int length}) _parameters(
  Map<String, dynamic> json,
) {
  final seconds = json['time'];
  final reverse = json['reverse'] ?? false;
  final length = json['len'] ?? _blockSize;
  if (json['tcp'] != true ||
      json['parallel'] != 1 ||
      seconds is! int ||
      seconds < 1 ||
      seconds > _maxSeconds ||
      reverse is! bool ||
      length is! int ||
      length < 1 ||
      length > 1024 * 1024 ||
      json.entries.any(
        (entry) => switch (entry.key) {
          'tcp' ||
          'time' ||
          'parallel' ||
          'len' ||
          'reverse' => entry.value == null,
          'omit' || 'num' || 'blockcount' => entry.value != 0,
          'pacing_timer' => entry.value is! int || (entry.value as int) < 0,
          'nodelay' => entry.value is! bool,
          'client_version' ||
          'title' ||
          'extra_data' ||
          'congestion_used' => entry.value is! String,
          'bandwidth' =>
            reverse || entry.value is! int || (entry.value as int) < 0,
          _ => true,
        },
      )) {
    throw const FormatException('Expected one timed iperf3 TCP stream');
  }
  return (seconds: seconds, reverse: reverse, length: length);
}

Map<String, dynamic> _report(_Measurement result, {required bool sender}) => {
  'cpu_util_total': 0,
  'cpu_util_user': 0,
  'cpu_util_system': 0,
  'sender_has_retransmits': sender ? 0 : -1,
  'streams': [
    {
      'id': 1,
      'bytes': result.bytes,
      'retransmits': -1,
      'jitter': 0,
      'errors': 0,
      'packets': 0,
      'omitted_errors': 0,
      'omitted_packets': 0,
      'start_time': 0,
      'end_time':
          result.elapsed.inMicroseconds / Duration.microsecondsPerSecond,
    },
  ],
};

void _validateReport(Map<String, dynamic> json) {
  bool finite(dynamic value) => value is num && value.isFinite;
  final streams = json['streams'];
  if (!finite(json['cpu_util_total']) ||
      !finite(json['cpu_util_user']) ||
      !finite(json['cpu_util_system']) ||
      !const {-1, 0, 1}.contains(json['sender_has_retransmits']) ||
      streams is! List ||
      streams.length != 1 ||
      streams.single is! Map<String, dynamic>) {
    throw const FormatException('Invalid iperf3 report');
  }
  final stream = streams.single as Map<String, dynamic>;
  final bytes = stream['bytes'];
  final start = stream['start_time'];
  final end = stream['end_time'];
  if (stream['id'] != 1 ||
      bytes is! int ||
      bytes <= 0 ||
      !finite(stream['retransmits']) ||
      !finite(stream['jitter']) ||
      !finite(stream['errors']) ||
      !finite(stream['packets']) ||
      (stream.containsKey('start_time') || stream.containsKey('end_time')) &&
          (start is! num ||
              end is! num ||
              !end.isFinite ||
              start < 0 ||
              end <= start)) {
    throw const FormatException('Invalid iperf3 stream');
  }
}

// Read exact fields across arbitrary TCP segmentation. Only control messages
// and the initial data cookie are buffered. Payload chunks go straight to the
// counter once both sides have entered TEST_RUNNING.
class _Channel {
  _Channel(this.socket) {
    _input = socket.listen(
      (chunk) {
        final consume = onData;
        if (consume != null) {
          consume(chunk);
        } else if (_buffer.length + chunk.length > _maxJson + 5) {
          close();
        } else {
          _buffer.add(chunk);
          if (_buffer.length >= _needed) _wake();
        }
      },
      onError: (Object _) => close(),
      onDone: close,
    );
    socket.done.then<void>((_) {}, onError: (Object _) => close());
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } on SocketException {
      close();
    }
  }

  final Socket socket;
  late final StreamSubscription<Uint8List> _input;
  final _buffer = BytesBuilder(copy: false);
  Completer<void>? _ready;
  int _needed = 0;
  bool _closed = false;
  void Function()? onFailure;
  void Function(Uint8List)? onData;

  bool get hasPending => _buffer.isNotEmpty;
  void pause() => _input.pause();
  void resume() => _input.resume();

  void _wake() {
    _ready?.complete();
    _ready = null;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    socket.destroy();
    _wake();
    onFailure?.call();
  }

  Future<Uint8List> read(int count) async {
    if (_buffer.length < count && !_closed) {
      _needed = count;
      _ready = Completer<void>();
      await _ready!.future;
    }
    if (_closed) throw const SocketException.closed();
    final bytes = _buffer.takeBytes();
    if (bytes.length > count) _buffer.add(Uint8List.sublistView(bytes, count));
    return Uint8List.sublistView(bytes, 0, count);
  }

  Future<void> expect(int state) async {
    final actual = (await read(1)).single;
    if (state == _paramExchange && actual == _accessDenied) {
      throw const SocketException('iperf3 server is busy');
    }
    if (actual != state) {
      throw FormatException('Expected iperf3 state $state, received $actual');
    }
    // TEST_START and TEST_RUNNING may be delivered together.
    if (state != _testStart && hasPending) {
      throw const FormatException('Unexpected trailing iperf3 control data');
    }
  }

  void send(List<int> bytes) {
    if (_closed) throw const SocketException.closed();
    if (hasPending) throw const FormatException('Premature iperf3 message');
    socket.add(bytes);
  }

  void sendJson(Map<String, dynamic> message) {
    final bytes = utf8.encode(jsonEncode(message));
    send((ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List());
    send(bytes);
  }

  Future<Map<String, dynamic>> readJson() async {
    final size = ByteData.sublistView(await read(4)).getUint32(0);
    if (size < 2 || size > _maxJson) {
      throw const FormatException('Invalid iperf3 frame length');
    }
    final message = jsonDecode(utf8.decode(await read(size)));
    if (message is! Map<String, dynamic>) {
      throw const FormatException('Expected an iperf3 JSON object');
    }
    return message;
  }
}
