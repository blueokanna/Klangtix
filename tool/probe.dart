import 'dart:io';

import 'package:klangtix/src/network/directory.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/network/taier.dart';
import 'package:klangtix/src/network/transport.dart';

Future<void> main(List<String> args) async {
  final List<Node> nodes;
  if (args case ['--taier', final address]) {
    final sites = TaierSite.parse(
      await File('assets/nodes/taier.json').readAsString(),
    );
    final site = sites.where((item) => item.address == address).firstOrNull;
    if (site == null) {
      throw const FormatException('Expected a bundled TCP endpoint');
    }
    final sample = await TcpCheck(site).run().last;
    final median = sample.median;
    final timing = median == null ? 'unavailable' : 'median=$median ms';
    stdout.writeln(
      '${site.name} ${site.address} ${sample.times.length}/${sample.attempts} TCP $timing',
    );
    if (sample.times.isEmpty) exitCode = 1;
    return;
  } else if (args case ['--mainland', final host]) {
    final all = await loadBundledNodes(
      Source.mainland,
      (key) => File(key).readAsString(),
    );
    nodes = all.where((node) => node.host == host).toList();
  } else if (args.isEmpty) {
    nodes = [Node.edge];
  } else if (args.length == 1 && args.single == '--nearby') {
    nodes = (await DirectoryClient().search('', limit: 4)).take(1).toList();
  } else {
    final node = Node.parse(args.single);
    if (node == null) throw const FormatException('Expected DNS name[:port]');
    nodes = [node];
  }
  if (nodes.isEmpty) throw const MeasurementException(Failure.noNodes);
  for (final node in nodes) {
    final connection = Endpoint(node);
    const timeout = Duration(seconds: 8);
    try {
      stdout.writeln(node.host);
      await connection.ping().timeout(timeout);
      var bytes = 0;
      final size = node.libreSpeed ? connection.initialDownloadSize : 65536;
      await connection.download(size, (n) => bytes += n).timeout(timeout);
      await connection.upload(4096).timeout(timeout);
      final verification = node.libreSpeed
          ? 'HTTP completion'
          : 'exact byte receipt';
      stdout.writeln(
        'Received $bytes bytes, uploaded 4096 bytes ($verification).',
      );
    } finally {
      connection.close();
    }
  }
}
