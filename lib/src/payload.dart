import 'dart:math';
import 'dart:typed_data';

const blockSize = 64 * 1024;

Uint8List _makeBlock() {
  final words = Uint32List(blockSize ~/ 4);
  final random = Random();
  for (var i = 0; i < words.length; i++) {
    words[i] = random.nextInt(1 << 32);
  }
  return words.buffer.asUint8List().asUnmodifiableView();
}

// One immutable block per sending isolate. The sink controls backpressure.
final _block = _makeBlock();
Stream<Uint8List> payloadBytes(int size) {
  final blocks = size ~/ blockSize;
  final tail = size.remainder(blockSize);
  return Stream.fromIterable(Iterable.generate(
    blocks + (tail > 0 ? 1 : 0),
    (i) => i < blocks ? _block : Uint8List.sublistView(_block, 0, tail),
  ));
}
