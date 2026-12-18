import 'dart:io';
import 'dart:typed_data';

import 'package:klangtix/src/network/directory.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/network/transport.dart';

Future<void> main(List<String> args) async {
  final List<Node> nodes;
  if (args.isEmpty) {
    nodes = [Node.edge];
  } else if (args.single == '--nearby') {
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
      await connection.download(65536, (n) => bytes += n).timeout(timeout);
      await connection.upload(Uint8List(4096)).timeout(timeout);
      stdout.writeln('Received $bytes bytes, confirmed 4096 uploaded bytes.');
    } finally {
      connection.close();
    }
  }
}
