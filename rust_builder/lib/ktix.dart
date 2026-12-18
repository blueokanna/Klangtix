import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show ExternalLibrary;

import 'src/rust/api/ktix.dart';
import 'src/rust/frb_generated.dart';

Future<void> _initialize() {
  final folder = File(Platform.resolvedExecutable).parent.uri;
  final library = switch (Platform.operatingSystem) {
    'windows' => ExternalLibrary.open(folder.resolve('rust_lib_klangtix.dll').toFilePath()),
    'linux' => ExternalLibrary.open(folder.resolve('lib/librust_lib_klangtix.so').toFilePath()),
    'android' || 'ohos' => ExternalLibrary.open('librust_lib_klangtix.so'),
    _ => null,
  };
  return RustLib.init(externalLibrary: library);
}

final _ready = _initialize();

/// Run on a worker isolate. A null result means no matching echo was received.
Future<double?> pingRouter(String address, int sequence) async {
  await _ready;
  return routerEcho(address: address, sequence: sequence);
}
