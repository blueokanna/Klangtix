import 'model.dart';
import 'transport.dart';

class NodeProbe {
  const NodeProbe(this.node, this.rtt);
  final Node node;
  final double rtt;
}

Future<NodeProbe?> _probe(
  Node node,
  Endpoint Function(Node) connect,
  Duration timeout,
) async {
  Endpoint? endpoint;
  final clock = Stopwatch()..start();
  Duration remaining() => timeout - clock.elapsed;
  try {
    endpoint = connect(node);
    await endpoint.ping().timeout(remaining());
    final rtt = await endpoint.ping().timeout(remaining());
    var received = 0;
    await endpoint
        .download(4096, (count) => received += count)
        .timeout(remaining());
    if (received != 4096) return null;
    await endpoint.upload(4096).timeout(remaining());
    return NodeProbe(node, rtt);
  } on Exception {
    return null;
  } finally {
    endpoint?.close();
  }
}

List<Node> prioritizeNodes(Iterable<Node> nodes, {Node? preferred}) {
  final remaining = {
    for (final n in nodes)
      // Automatic selection requires a 4 KiB probe and an exact upload receipt.
      if (n.mainlandAutoEligible) n.host: n,
  };
  final ordered = <Node>[];
  final regions = <String>{};
  final cities = <String>{};
  final operators = <String>{};
  void add(Node node) {
    remaining.remove(node.host);
    ordered.add(node);
    regions.add(node.region);
    cities.add(node.city);
    operators.add(node.operator);
  }

  // These are ordering hints only. Every host must still be in this directory and pass HTTPS checks.
  for (final host in [preferred?.host, 'speedtest.dukekunshan.edu.cn:8080']) {
    final node = remaining[host];
    if (node != null) add(node);
  }
  final alternate = remaining.values.where((node) =>
      node.id == '429787' || node.id == '429788').firstOrNull;
  if (alternate != null && !cities.contains(alternate.city)) add(alternate);
  int score(Node node) =>
      (regions.contains(node.region) ? 0 : 4) +
      (operators.contains(node.operator) ? 0 : 2) +
      (cities.contains(node.city) ? 0 : 1);
  while (remaining.isNotEmpty && ordered.length < 8) {
    add(remaining.values.reduce((a, b) => score(a) >= score(b) ? a : b));
  }
  return ordered;
}

Future<List<NodeProbe>> probeMainland(
  Iterable<Node> nodes, {
  Node? preferred,
  Endpoint Function(Node) connect = Endpoint.new,
  Duration deadline = const Duration(seconds: 10),
}) async {
  final candidates = prioritizeNodes(
    nodes.toList()..shuffle(),
    preferred: preferred,
  );
  final results = <NodeProbe>[];
  final clock = Stopwatch()..start();
  for (var i = 0; i < candidates.length && results.length < 2; i += 2) {
    final remaining = deadline - clock.elapsed;
    if (remaining <= Duration.zero) break;
    const perNode = Duration(seconds: 6);
    final timeout = remaining < perNode ? remaining : perNode;
    final batch = await Future.wait(
      candidates.skip(i).take(2).map((node) => _probe(node, connect, timeout)),
    );
    results.addAll(batch.nonNulls);
  }
  results.sort((a, b) {
    final aPreferred = a.node.host == preferred?.host;
    final bPreferred = b.node.host == preferred?.host;
    if (aPreferred != bPreferred) return aPreferred ? -1 : 1;
    return a.rtt.compareTo(b.rtt);
  });
  return results.take(2).toList();
}
