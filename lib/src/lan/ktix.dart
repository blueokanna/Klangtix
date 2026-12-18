import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rust_lib_klangtix/ktix.dart';

import 'address.dart';

const _channel = MethodChannel('io.klangtix.app/ktix');
const echoCount = 5;

String? privateRouter(String? input) {
  if (input == null) return null;
  final text = input.trim();
  final ip = InternetAddress.tryParse(text);
  if (ip == null || ip.type != InternetAddressType.IPv4 || ip.address != text || ip.isLoopback || !isLocal(ip)) return null;
  return text;
}

class WifiLink {
  const WifiLink({this.receive, this.transmit, this.router});
  final double? receive;
  final double? transmit;
  final String? router;

  static Future<WifiLink> read(String override) async {
    final manual = privateRouter(override);
    if (override.trim().isNotEmpty && manual == null) throw const FormatException();
    try {
      final data = await _channel.invokeMapMethod<String, Object?>('readLink').timeout(const Duration(seconds: 3));
      if (data == null || data['wifi'] == false) return WifiLink(router: manual);
      double? rate(Object? value) => value is num && value.isFinite && value > 0 ? value.toDouble() : null;
      final detected = data['gateway'];
      return WifiLink(
        receive: rate(data['rxMbps']),
        transmit: rate(data['txMbps']),
        router: manual ?? privateRouter(detected is String ? detected : null),
      );
    } on Exception {
      return WifiLink(router: manual);
    }
  }
}

class LinkReport {
  const LinkReport(this.link, this.responses, this.medianMs);
  final WifiLink link;
  final int responses;
  final double? medianMs;
  bool get hasData => link.receive != null || link.transmit != null || responses > 0;
}

Future<LinkReport> measureLink(WifiLink link, {Future<double?> Function(String, int) echo = pingRouter, required bool Function() cancelled}) async {
  final times = <double>[];
  final address = privateRouter(link.router);
  if (address != null) {
    for (var i = 0; i < echoCount; i++) {
      if (cancelled()) break;
      // A missing native library must not discard rates already read from the OS.
      final double? value;
      try {
        value = await echo(address, i);
      } on ArgumentError {
        break;
      } on UnsupportedError {
        break;
      } on Exception {
        break;
      }
      if (value != null && value.isFinite && value >= 0) times.add(value);
      if (i + 1 < echoCount) await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }
  times.sort();
  final n = times.length;
  return LinkReport(link, n, n == 0 ? null : (times[(n-1) ~/ 2] + times[n ~/ 2]) / 2);
}
