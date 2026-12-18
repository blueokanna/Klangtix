import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'model.dart';
import 'transport.dart';

typedef AssetTextLoader = Future<String> Function(String asset);

Future<List<Node>> loadBundledNodes(
  Source source,
  AssetTextLoader load,
) async {
  final asset = switch (source) {
    Source.mainland => 'assets/nodes/cn.json',
    Source.regional => 'assets/nodes/regional.json',
    _ => throw ArgumentError.value(source, 'source'),
  };
  return parseDirectory(await load(asset), source);
}

List<Node> parseDirectory(String text, Source source) {
  final payload = jsonDecode(text);
  if (payload is! List) throw const MeasurementException(Failure.invalidData);
  final domestic = source == Source.mainland;
  final seen = <String>{};
  final result = <Node>[];
  for (final entry in payload) {
    if (entry is! Map<String, dynamic>) continue;
    String field(String key) {
      final value = entry[key];
      if (value is! String && value is! int) return '';
      final clean = value.toString().trim();
      if (clean.length > 255 ||
          clean.contains(
            RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'),
          )) {
        return '';
      }
      return clean;
    }

    if (source == Source.global && field('https_functional') != '1') continue;
    final node = Node.parse(
      field('host'),
      source: source,
      id: field('id'),
      city: field(domestic ? 'city' : 'name'),
      region: field(domestic ? 'province' : 'country'),
      operator: field(domestic ? 'operator' : 'sponsor'),
    );
    if (node != null && seen.add(node.host)) result.add(node);
  }
  return result;
}

class DirectoryClient {
  HttpClient? _active;
  void cancel() {
    _active?.close(force: true);
    _active = null;
  }

  Future<List<Node>> search(String query, {int limit = 100}) async {
    cancel();
    final client = _active = HttpClient()
      ..userAgent = 'Klangtix/1.0'
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 4);
    final proxy = Platform.environment['KLANGTIX_DIRECTORY_PROXY'];
    if (proxy != null &&
        RegExp(r'^[a-zA-Z0-9.-]+:[0-9]{1,5}$').hasMatch(proxy)) {
      client.findProxy = (_) => 'PROXY $proxy';
    }
    final uri = Uri.https('www.speedtest.net', '/api/js/servers', {
      'engine': 'js',
      'https_functional': '1',
      'limit': '$limit',
      if (query.trim().isNotEmpty) 'search': query.trim(),
    });
    try {
      final text = await request(client, uri)
          .then((r) => readText(r, limit: 1024 * 1024))
          .timeout(const Duration(seconds: 6));
      return parseDirectory(text, Source.global);
    } finally {
      client.close(force: true);
      if (identical(client, _active)) _active = null;
    }
  }
}
