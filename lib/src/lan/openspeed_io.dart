import 'dart:math';
import 'dart:typed_data';

const mib = 1024 * 1024;
const blockSize = 64 * 1024;
const idleTimeout = Duration(seconds: 5);


// Reuse one block. addStream propagates socket backpressure to the producer.
final _random = Random();
final _block = Uint8List.fromList(
  List.generate(blockSize, (_) => _random.nextInt(256)),
);
Stream<Uint8List> payload(int blocks) =>
    Stream.fromIterable(Iterable.generate(blocks, (_) => _block));
