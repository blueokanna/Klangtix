import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../ui/i18n_catalog.dart';
import 'address.dart';
import 'openspeed_io.dart';

part 'openspeed_page.dart';

const _downloadSize = 30 * mib;
const _uploadLimit = 35 * mib;
const _requestLimit = Duration(seconds: 90);
const _allowedHeaders = {
  'content-type',
  'cache-control',
  'pragma',
  'accept',
  'if-modified-since',
  'x-requested-with',
};

/// HTTP/1.1 endpoints for the OpenSpeedTest browser client.
class OpenSpeedServer {
  OpenSpeedServer._(this._http) : port = _http.port {
    _http.idleTimeout = idleTimeout;
    _http.listen(_serve, onError: _results.addError, onDone: _results.close);
  }

  static Future<OpenSpeedServer> bind(InternetAddress address, int port) async {
    checkAddress(address);
    RangeError.checkValueInInterval(port, 0, 65535, 'port');
    final http = await HttpServer.bind(address, port, backlog: 32);
    return OpenSpeedServer._(http);
  }

  final HttpServer _http;
  final int port;
  final _results =
      StreamController<
        ({int bytes, Duration elapsed, bool upload})
      >.broadcast();
  Future<void>? _closing;
  int _active = 0;

  /// One sample per completed, nonempty transfer, from the client's perspective.
  Stream<({int bytes, Duration elapsed, bool upload})> get results =>
      _results.stream;

  Future<void> close() => _closing ??= _shutdown();

  Future<void> _shutdown() async {
    await _http.close(force: true);
    await _results.close();
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    response.deadline = _requestLimit;
    _active++;
    try {
      response.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-store, no-cache, max-age=0, no-transform',
      );
      final peer = request.connectionInfo?.remoteAddress;
      if (peer == null || !isLocal(peer) || !_localHost(request.headers.host)) {
        return await _reject(request, HttpStatus.forbidden);
      }
      if (_active > 32) {
        return await _reject(request, HttpStatus.serviceUnavailable);
      }
      final path = request.uri.path;
      if (path != '/' && path != '/upload' && path != '/downloading') {
        return await _reject(request, HttpStatus.notFound);
      }
      final methods = ['GET', 'HEAD', if (path == '/upload') 'POST', 'OPTIONS'];
      if (!methods.contains(request.method)) {
        response.headers.set(HttpHeaders.allowHeader, methods.join(', '));
        return await _reject(request, HttpStatus.methodNotAllowed);
      }
      if (!_cors(request, methods)) {
        return await _reject(request, HttpStatus.forbidden);
      }
      final upload = request.method == 'POST';
      if (!upload &&
          (request.contentLength > 0 ||
              request.headers.chunkedTransferEncoding)) {
        return await _reject(request, HttpStatus.badRequest);
      }
      if (request.method == 'OPTIONS' || path == '/upload' && !upload) {
        response.contentLength = 0;
        await response.close();
        return;
      }
      if (path == '/') {
        response.headers
          ..contentType = ContentType.html
          ..set(
            'Content-Security-Policy',
            "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'",
          );
        if (request.method == 'GET') {
          final preferences = request.headers[HttpHeaders.acceptLanguageHeader];
          final language = _pageLanguage(preferences?.join(',') ?? '');
          response.headers.set(HttpHeaders.contentLanguageHeader, language);
          response.write(_page(language));
        }
        await response.close();
        return;
      }
      final watch = Stopwatch()..start();
      var bytes = 0;
      if (upload) {
        if (request.contentLength > _uploadLimit) {
          return await _reject(request, HttpStatus.requestEntityTooLarge);
        }
        await for (final chunk in request.timeout(idleTimeout)) {
          bytes += chunk.length;
          if (bytes > _uploadLimit) {
            response.persistentConnection = false;
            response.statusCode = HttpStatus.requestEntityTooLarge;
            await response.close();
            return;
          }
        }
        response.contentLength = 0;
        if (request.contentLength >= 0 && bytes != request.contentLength) {
          response.statusCode = HttpStatus.badRequest;
          await response.close();
          return;
        }
      } else {
        response.headers.contentType = ContentType.binary;
        response.contentLength = _downloadSize;
        if (request.method == 'GET') {
          await response.addStream(
            payload(_downloadSize ~/ blockSize).map((block) {
              bytes += block.length;
              final remaining = _requestLimit - watch.elapsed;
              response.deadline = remaining < idleTimeout
                  ? remaining
                  : idleTimeout;
              return block;
            }),
          );
          if (bytes != _downloadSize) return;
        }
      }
      // The upload is complete once the full request body has arrived.
      // Publish it before the acknowledgement can trigger server shutdown.
      if (!upload) await response.close();
      watch.stop();
      if (bytes > 0 && _closing == null && !_results.isClosed) {
        _results.add((bytes: bytes, elapsed: watch.elapsed, upload: upload));
      }
      if (upload) await response.close();
    } on IOException {
      // Browsers abort outstanding requests at the end of each phase.
      response.deadline = Duration.zero;
    } on TimeoutException {
      response.deadline = Duration.zero;
    } finally {
      _active--;
    }
  }
}

Future<void> _reject(HttpRequest request, int status) async {
  final response = request.response;
  response.statusCode = status;
  response.contentLength = 0;
  response.persistentConnection = false;
  // Prevent HttpResponse.close from waiting for an untrusted pending body.
  final pending = request.listen(null, onError: (Object _) {})..pause();
  try {
    await response.close();
  } finally {
    await pending.cancel();
  }
}

bool _localHost(String? host) {
  if (host == null) return false;
  if (host.toLowerCase() == 'localhost') return true;
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  final address = InternetAddress.tryParse(host);
  return address != null && isLocal(address);
}

bool _cors(HttpRequest request, List<String> methods) {
  final headers = request.headers;
  final origins = headers['origin'];
  final out = request.response.headers;
  out.set(HttpHeaders.varyHeader, 'Origin');
  if (origins != null) {
    if (origins.length != 1 || origins.single.length > 128) return false;
    final origin = origins.single;
    final uri = Uri.tryParse(origin);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !_localHost(uri.host) ||
        uri.origin != origin ||
        uri.port < 1 ||
        uri.port > 65535) {
      return false;
    }
  }
  if (request.method == 'OPTIONS') {
    final requested = headers['access-control-request-method'];
    if (requested != null &&
        (requested.length != 1 || !methods.contains(requested.single))) {
      return false;
    }
    final names = headers['access-control-request-headers']?.join(',');
    if (names != null &&
        (names.length > 128 ||
            names
                .split(',')
                .any(
                  (s) => !_allowedHeaders.contains(s.trim().toLowerCase()),
                ))) {
      return false;
    }
    out.set('Access-Control-Allow-Methods', methods.join(', '));
    out.set('Access-Control-Allow-Headers', _allowedHeaders.join(', '));
    out.set('Access-Control-Max-Age', '300');
  }
  if (origins != null) out.set('Access-Control-Allow-Origin', origins.single);
  return true;
}
