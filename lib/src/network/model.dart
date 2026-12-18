import 'dart:math' as math;

enum Source { global, mainland, regional, cloudflare, custom }

class Node {
  const Node._(
    this.source,
    this.host,
    this.city,
    this.region,
    this.operator,
    this.id,
  );

  static const edge = Node._(
    Source.cloudflare,
    'speed.cloudflare.com',
    'Cloudflare',
    'Anycast',
    'Cloudflare',
    'edge',
  );
  static final _authority = RegExp(
    r'^((?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63})(?::([0-9]{1,5}))?$',
  );

  static Node? parse(
    String authority, {
    Source source = Source.custom,
    String city = '',
    String region = '',
    String operator = '',
    String id = '',
  }) {
    final host = authority.toLowerCase().trim();
    final match = _authority.firstMatch(host);
    if (match == null ||
        match[1]!.length > 253 ||
        source == Source.cloudflare) {
      return null;
    }
    final port = int.parse(match[2] ?? '443');
    if (port != 443 && (port < 1024 || port > 65535)) return null;
    if ([
      '.localhost',
      '.internal',
      '.local',
      '.home.arpa',
      '.lan',
      '.onion',
    ].any(match[1]!.endsWith)) {
      return null;
    }
    if (source != Source.custom && (city.isEmpty || operator.isEmpty)) {
      return null;
    }
    return Node._(
      source,
      host,
      city.isEmpty ? host : city,
      region,
      operator,
      id,
    );
  }

  final Source source;
  final String host;
  final String city;
  final String region;
  final String operator;
  final String id;
  bool get libreSpeed =>
      source == Source.mainland && host == 'speed.nuaa.edu.cn';
  bool get mainlandAutoEligible => source == Source.mainland && !libreSpeed;
  String get name => [
    city,
    if (operator.isNotEmpty && !city.endsWith(operator)) operator,
  ].join(' · ');
  String get details => [
    if (region.isNotEmpty) region,
    if (libreSpeed) 'LibreSpeed',
    host,
  ].join(' · ');
  bool matches(String text) {
    if (text.isEmpty) return true;
    if (source == Source.mainland) {
      return MainlandQuery(text)
          .matches(region, city, operator, '$id $details');
    }
    final value = '$city $region $operator $id $host'.toLowerCase();
    return text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(value.contains);
  }
}

class MainlandQuery {
  MainlandQuery(String query) : terms = _normalize(query).trim().split(_spaces);
  final List<String> terms;
  static final _spaces = RegExp(r'\s+');
  static final _carrier = RegExp(r'中国(?=移动|联通|电信|广电)');
  static String _normalize(String text) => text
      .toLowerCase()
      .replaceAll(_carrier, '')
      .replaceAll('省', '')
      .replaceAll('市', '');

  static String index(String region, String city, String operator, String address) =>
      _normalize('$region$city$operator $region$operator $address');

  bool matchesIndex(String value) => terms.every(value.contains);

  bool matches(String region, String city, String operator, String address) =>
      matchesIndex(index(region, city, operator, address));
}

enum Profile {
  saver(16, 4),
  standard(128, 7),
  extended(512, 12);

  const Profile(this.mib, this.seconds);
  final int mib;
  final int seconds;
  int get bytes => mib * 1024 * 1024;
}

enum Phase { idle, selecting, latency, download, upload, done, stopped, failed }

enum Failure { offline, timeout, rejected, invalidData, noNodes, interrupted }

class MeasurementException implements Exception {
  const MeasurementException(this.reason, [this.status]);
  final Failure reason;
  final int? status;
  @override
  String toString() => '${reason.name}${status == null ? '' : ' ($status)'}';
}

class RunOptions {
  const RunOptions({
    this.node,
    this.profile = Profile.standard,
    this.parallel = true,
    this.automaticSource = Source.global,
    this.preferredNode,
  });
  final Node? node;
  final Profile profile;
  final bool parallel;

  /// The bundled or remote directory used when [node] is null.
  final Source automaticSource;

  /// A previously successful automatic candidate to try first after probing.
  final Node? preferredNode;
  int get connections => parallel ? 4 : 1;
}

class Latency {
  Latency.from(List<double> samples) {
    if (samples.length < 2) throw ArgumentError.value(samples);
    final sorted = samples.toList()..sort();
    median =
        (sorted[sorted.length ~/ 2] + sorted[(sorted.length - 1) ~/ 2]) / 2;
    double sum = 0;
    for (var i = 1; i < samples.length; i++) {
      sum += (samples[i] - samples[i - 1]).abs();
    }
    jitter = sum / (samples.length - 1);
  }
  late final double median;
  late final double jitter;
}

class Transfer {
  const Transfer(this.bytes, this.elapsed, this.instant, {this.dropped = 0});
  final int dropped;
  final int bytes;
  final Duration elapsed;
  final double instant;
  double get mbps => bytes * 8 / math.max(1, elapsed.inMicroseconds);
}

class Reading {
  const Reading(
    this.phase, {
    this.node,
    this.latency,
    this.download,
    this.upload,
    this.progress = 0,
    this.error,
  });
  final Phase phase;
  final Node? node;
  final Latency? latency;
  final Transfer? download;
  final Transfer? upload;
  final double progress;
  final MeasurementException? error;
  bool get running => switch (phase) {
    Phase.selecting || Phase.latency || Phase.download || Phase.upload => true,
    _ => false,
  };
  int get bytes => (download?.bytes ?? 0) + (upload?.bytes ?? 0);
  double? get speed => switch (phase) {
    Phase.download => download?.instant,
    Phase.upload => upload?.instant,
    Phase.done => download?.mbps,
    _ => null,
  };
  Reading end(Phase status, [MeasurementException? failure]) => Reading(
    status,
    node: node,
    latency: latency,
    download: phase == Phase.download ? null : download,
    upload: phase == Phase.upload && status != Phase.done ? null : upload,
    progress: status == Phase.done ? 1 : progress,
    error: failure,
  );
}
