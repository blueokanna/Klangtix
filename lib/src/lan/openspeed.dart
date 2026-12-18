import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'address.dart';
import 'openspeed_io.dart';

export 'openspeed_server.dart' show OpenSpeedServer;

final _random = Random();

/// Runs one timed HTTP transfer at a time. Closing cancels the active run.
class OpenSpeedClient {
  Completer<void>? _cancel;
  bool _closed = false;

  Future<({int bytes, Duration elapsed})> run(
    InternetAddress address,
    int port, {
    required bool upload,
    required int seconds,
  }) async {
    if (_closed || _cancel != null) {
      throw StateError('Client is closed or busy');
    }
    checkAddress(address);
    RangeError.checkValueInInterval(port, 1, 65535, 'port');
    RangeError.checkValueInInterval(seconds, 1, 120, 'seconds');
    final http = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = idleTimeout
      ..idleTimeout = idleTimeout
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (_, _, _) => Socket.startConnect(address, port);
    final endpoint = Uri(
      scheme: 'http',
      host: address.address,
      port: port,
      path: upload ? '/upload' : '/downloading',
    );
    final cancel = _cancel = Completer<void>();
    final duration = Duration(seconds: seconds);
    final watch = Stopwatch()..start();
    var bytes = 0;

    Future<void> transfer() async {
      var blocks = 4;
      while (watch.isRunning && watch.elapsed < duration) {
        final start = watch.elapsedMicroseconds;
        final uri = endpoint.replace(query: 'n=${_random.nextDouble()}');
        final request = await http.openUrl(upload ? 'POST' : 'GET', uri);
        request.followRedirects = false;
        request.headers
          ..set(HttpHeaders.acceptEncodingHeader, 'identity')
          ..set(HttpHeaders.cacheControlHeader, 'no-store');
        if (upload) {
          request.headers.contentType = ContentType.binary;
          request.contentLength = blocks * blockSize;
          request.bufferOutput = false;
          // A disconnect during addStream can also complete done with an error.
          request.done.ignore();
          await request.addStream(payload(blocks)).timeout(idleTimeout);
        }
        final response = await request.close().timeout(idleTimeout);
        final encoding = response.headers.value(
          HttpHeaders.contentEncodingHeader,
        );
        if (response.statusCode != HttpStatus.ok ||
            encoding != null && encoding.toLowerCase() != 'identity' ||
            response.headers.contentType?.mimeType == 'text/html') {
          throw HttpException(
            'Unexpected speed test response (${response.statusCode})',
            uri: uri,
          );
        }
        final limit = upload ? 4096 : 64 * mib;
        if (response.contentLength > limit) {
          throw const HttpException('Response too large');
        }
        var received = 0;
        await for (final chunk in response.timeout(idleTimeout)) {
          received += chunk.length;
          if (received > limit) throw const HttpException('Response too large');
          if (!upload) bytes += chunk.length;
          if (!watch.isRunning || watch.elapsed >= duration) return;
        }
        if (response.contentLength >= 0 && received != response.contentLength) {
          throw const HttpException('Incomplete response');
        }
        if (upload) {
          // Count only acknowledged POSTs. Target short requests so even slow
          // links get samples and little data is in flight at the deadline.
          bytes += blocks * blockSize;
          final micros = max(1, watch.elapsedMicroseconds - start);
          blocks = (blocks * 125000 ~/ micros).clamp(1, 8 * mib ~/ blockSize);
        } else if (received == 0) {
          throw const HttpException('Empty download');
        }
      }
    }

    try {
      await Future.any([transfer(), cancel.future])
          .timeout(duration, onTimeout: () {});
      if (_closed) throw StateError('OpenSpeedTest cancelled');
      if (bytes == 0) throw TimeoutException('No transfer completed', duration);
      return (bytes: bytes, elapsed: watch.elapsed);
    } finally {
      watch.stop();
      http.close(force: true);
      _cancel = null;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _cancel?.complete();
  }
}
