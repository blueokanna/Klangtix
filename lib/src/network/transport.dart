import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../payload.dart';
import 'model.dart';

bool routable(InternetAddress address) {
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv6) {
    return b[0] & 0xe0 == 0x20 &&
        !(b[0] == 0x20 && b[1] == 1 && b[2] == 0x0d && b[3] == 0xb8);
  }
  final a = b[0], c = b[1];
  return a != 0 &&
      a != 10 &&
      a != 127 &&
      a < 224 &&
      !(a == 100 && c >= 64 && c <= 127) &&
      !(a == 169 && c == 254) &&
      !(a == 172 && c >= 16 && c <= 31) &&
      !(a == 192 && (c == 168 || c == 0)) &&
      !(a == 198 && (c == 18 || c == 19 || c == 51 && b[2] == 100)) &&
      !(a == 203 && c == 0 && b[2] == 113);
}

HttpClient publicClient() {
  return HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 4)
    ..maxConnectionsPerHost = 4
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (uri, _, _) async {
      if (uri.scheme != 'https') {
        throw const MeasurementException(Failure.invalidData);
      }
      final addresses = await InternetAddress.lookup(uri.host)
          .timeout(const Duration(seconds: 4));
      final public = addresses.where(routable).toList();
      if (public.isEmpty) throw const MeasurementException(Failure.offline);
      // Pin the resolved address while validating TLS against the original hostname.
      Socket? pending;
      bool cancelled = false;
      Future<SecureSocket> connect() async {
        for (final address in public.take(4)) {
          if (cancelled) break;
          try {
            final socket = await Socket.connect(
              address,
              uri.port,
              timeout: const Duration(seconds: 2),
            );
            pending = socket;
            if (cancelled) {
              socket.destroy();
              break;
            }
            return await SecureSocket.secure(socket, host: uri.host);
          } on SocketException {
            pending?.destroy();
          }
        }
        throw const MeasurementException(Failure.offline);
      }

      return ConnectionTask.fromSocket(connect(), () {
        cancelled = true;
        pending?.destroy();
      });
    };
}

Future<HttpClientResponse> request(
  HttpClient client,
  Uri uri, {
  int? uploadSize,
}) async {
  final req = await client.openUrl(uploadSize == null ? 'GET' : 'POST', uri);
  req.followRedirects = false;
  req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
  req.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
  if (uploadSize != null) {
    req.headers.contentType = ContentType.binary;
    req.contentLength = uploadSize;
    req.bufferOutput = false;
    req.done.ignore();
    await req.addStream(payloadBytes(uploadSize));
  }
  final response = await req.close();
  if (response.statusCode != 200) {
    throw MeasurementException(Failure.rejected, response.statusCode);
  }
  final encoding = response.headers.value(HttpHeaders.contentEncodingHeader);
  if (encoding != null && encoding != 'identity') {
    throw const MeasurementException(Failure.invalidData);
  }
  return response;
}

Future<String> readText(HttpClientResponse response, {int limit = 4096}) async {
  final data = BytesBuilder(copy: false);
  if (response.contentLength > limit) {
    throw const MeasurementException(Failure.invalidData);
  }
  await for (final chunk in response) {
    if (data.length + chunk.length > limit) {
      throw const MeasurementException(Failure.invalidData);
    }
    data.add(chunk);
  }
  return utf8.decode(data.takeBytes()).trim();
}

class Endpoint {
  Endpoint(this.node, {HttpClient? client})
    : _client = client ?? publicClient();
  final Node node;
  final HttpClient _client;
  static final _random = Random.secure();
  static String _uuid() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String sessionId = _uuid();
  bool get _edge => node.source == Source.cloudflare;
  bool get _domestic =>
      node.source == Source.mainland &&
      node.host.split(':').first.endsWith('.speedtest.cn');
  static const _fixedSize = 10 * 1024 * 1024;
  bool _fixedDownload = false;
  static const _mib = 1024 * 1024;
  int get initialDownloadSize => node.libreSpeed
      ? _mib
      : _fixedDownload
      ? _fixedSize
      : 65536;
  Uri _libreUri([int? size]) {
    if (size != null && size != _mib && size != 2 * _mib) {
      throw const MeasurementException(Failure.invalidData);
    }
    return Uri.https(
      node.host,
      size == null ? '/backend/empty.php' : '/backend/garbage.php',
      {'r': _uuid(), if (size != null) 'ckSize': '${size ~/ _mib}'},
    );
  }

  Future<void> _emptyResponse({int? uploadSize}) async {
    final response = await request(
      _client,
      _libreUri(),
      uploadSize: uploadSize,
    );
    await readText(response, limit: 0);
  }

  Uri _uri(String path, [int? size]) => Uri.https(node.host, path, {
    'nocache': _uuid(),
    if (!_edge) 'guid': sessionId,
    if (size != null) _edge ? 'bytes' : 'size': '$size',
  });

  Future<double> ping() async {
    final timer = Stopwatch()..start();
    if (node.libreSpeed) {
      await _emptyResponse();
      return timer.elapsedMicroseconds / 1000;
    }
    final response = await request(
      _client,
      _edge ? _uri('/__down', 0) : _uri('/hello'),
    );
    final text = await readText(response);
    if (_edge ? text.isNotEmpty : !text.toLowerCase().startsWith('hello')) {
      throw const MeasurementException(Failure.invalidData);
    }
    _fixedDownload =
        _domestic && RegExp(r'^hello v3\.\d+\.\d+$').hasMatch(text);
    return timer.elapsedMicroseconds / 1000;
  }

  Future<void> download(int size, void Function(int) count) async {
    final response = await request(
      _client,
      node.libreSpeed
          ? _libreUri(size)
          : _uri(_edge ? '/__down' : '/download', size),
    );
    // Some mainland v3 servers always send 10 MiB, even for a 4 KiB probe.
    final prefix =
        _fixedDownload &&
        size < _fixedSize &&
        response.contentLength == _fixedSize;
    final chunked = node.libreSpeed && response.headers.chunkedTransferEncoding;
    if ((!prefix && !chunked && response.contentLength != size) ||
        response.headers.contentType?.mimeType != 'application/octet-stream') {
      throw const MeasurementException(Failure.invalidData);
    }
    int received = 0;
    if (prefix) {
      // Cancelling an HTTP response may drain the remaining body for reuse.
      final socket = await response.detachSocket();
      if (_closed) {
        socket.destroy();
        throw const SocketException.closed();
      }
      _prefixSockets.add(socket);
      try {
        await for (final chunk in socket) {
          final used = min(chunk.length, size - received);
          received += used;
          count(used);
          if (received == size) break;
        }
      } finally {
        if (_prefixSockets.remove(socket)) socket.destroy();
      }
    } else {
      await for (final chunk in response) {
        received += chunk.length;
        if (received > size) {
          throw const MeasurementException(Failure.invalidData);
        }
        count(chunk.length);
      }
    }
    if (received != size) throw const MeasurementException(Failure.invalidData);
  }

  Future<void> upload(int size) async {
    RangeError.checkValueInInterval(size, 1, 2 * 1024 * 1024, 'size');
    if (node.libreSpeed) return _emptyResponse(uploadSize: size);
    final response = await request(
      _client,
      _uri(_edge ? '/__up' : '/upload'),
      uploadSize: size,
    );
    final reply = await readText(response);
    final ack = _edge
        ? response.headers.value('cf-meta-upload-bytes')
        : _domestic && reply.startsWith('upload size:')
        ? RegExp(r'^upload size:(\d+)$').firstMatch(reply)?.group(1)
        : RegExp(r'^size=(\d+)$').firstMatch(reply)?.group(1);
    if (int.tryParse(ack ?? '') != size) {
      throw const MeasurementException(Failure.invalidData);
    }
  }

  bool _closed = false;
  final _prefixSockets = <Socket>{};

  void close() {
    if (_closed) return;
    _closed = true;
    // destroy() can synchronously resume the download's finally block.
    while (_prefixSockets.isNotEmpty) {
      final socket = _prefixSockets.first;
      _prefixSockets.remove(socket);
      socket.destroy();
    }
    _client.close(force: true);
  }
}
