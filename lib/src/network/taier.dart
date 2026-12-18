import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'model.dart';
import 'transport.dart';

/// IP literals from the packaged directory are never HTTPS measurement nodes.
class TaierSite {
  TaierSite._(this.region, this.city, this.carrier, this.ip, this.port);

  final String region;
  final String city;
  final String carrier;
  final String ip;
  final int port;
  String get address => '$ip:$port';
  String get name => '$city · $carrier';
  late final _index = MainlandQuery.index(region, city, carrier, address);
  bool matches(MainlandQuery query) => query.matchesIndex(_index);

  static final _label = RegExp(r'^[\u3400-\u9fff]{1,24}$');
  static List<TaierSite> parse(String text) {
    if (text.length > 128 * 1024) {
      throw const FormatException('Directory too large');
    }
    final rows = jsonDecode(text);
    if (rows is! List || rows.length > 1024) {
      throw const FormatException('Invalid directory');
    }
    final seen = <String>{};
    final result = <TaierSite>[];
    for (final row in rows) {
      if (row case [
        String region,
        String city,
        String carrier,
        String ip,
        int port,
      ]) {
        if (port != 65499 && port != 9443) continue;
        if (!_label.hasMatch(region) ||
            !_label.hasMatch(city) ||
            !_label.hasMatch(carrier)) {
          continue;
        }
        final address = InternetAddress.tryParse(ip);
        if (address == null ||
            address.type != InternetAddressType.IPv4 ||
            address.rawAddress.join('.') != ip ||
            !routable(address) ||
            !seen.add(ip)) {
          continue;
        }
        result.add(TaierSite._(region, city, carrier, ip, port));
      }
    }
    if (result.isEmpty) throw const FormatException('No valid sites');
    return result;
  }
}

class TcpSample {
  TcpSample(this.attempts, List<double> samples)
    : times = List.unmodifiable(samples),
      latency = samples.length >= 2 ? Latency.from(samples) : null;
  final int attempts;
  final List<double> times;
  final Latency? latency;
  double? get median => times.length == 1 ? times.single : latency?.median;
}

/// One user-selected endpoint per run. No application data is sent.
class TcpCheck {
  TcpCheck(this.site, {this.connect = Socket.startConnect});
  final TaierSite site;
  final Future<ConnectionTask<Socket>> Function(InternetAddress, int) connect;
  static const attempts = 5;
  static const _timeout = Duration(milliseconds: 1500);
  final _stop = Completer<void>();

  void cancel() {
    if (!_stop.isCompleted) _stop.complete();
  }

  Future<double?> _time(InternetAddress address) async {
    final watch = Stopwatch()..start();
    ConnectionTask<Socket>? pending;
    var expired = false;
    Future<double> handshake() async {
      final task = await connect(address, site.port);
      pending = task;
      // Even a socket delivered after cancellation must be closed.
      final result = task.socket.then((socket) {
        watch.stop();
        socket.destroy();
        return watch.elapsedMicroseconds / 1000;
      });
      if (expired) task.cancel();
      return result;
    }

    final elapsed = await Future.any<double?>([
      handshake(),
      _stop.future.then((_) => null),
    ]).timeout(_timeout, onTimeout: () => null);
    if (elapsed == null) {
      expired = true;
      pending?.cancel();
    }
    return elapsed;
  }

  Stream<TcpSample> run() async* {
    final address = InternetAddress(site.ip);
    final times = <double>[];
    for (var i = 1; i <= attempts && !_stop.isCompleted; i++) {
      try {
        final elapsed = await _time(address);
        if (elapsed != null) times.add(elapsed);
      } on SocketException {
        // Failed attempts contribute to the count only.
      } on TimeoutException {
        // The deadline is per handshake.
      }
      if (_stop.isCompleted) return;
      yield TcpSample(i, times);
      if (i < attempts) {
        await _stop.future.timeout(
          const Duration(milliseconds: 180),
          onTimeout: () {},
        );
      }
    }
  }
}
