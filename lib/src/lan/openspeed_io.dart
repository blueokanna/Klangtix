import 'dart:typed_data';

import '../payload.dart';

export '../payload.dart' show blockSize;

const mib = 1024 * 1024;
const idleTimeout = Duration(seconds: 5);

Stream<Uint8List> payload(int blocks) => payloadBytes(blocks * blockSize);
