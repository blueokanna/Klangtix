import 'dart:io';

bool isLocal(InternetAddress address) {
  if (address.isLoopback) return true;
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv6) return b[0] & 0xfe == 0xfc;
  return address.type == InternetAddressType.IPv4 &&
      (b[0] == 10 ||
          b[0] == 172 && b[1] >= 16 && b[1] <= 31 ||
          b[0] == 192 && b[1] == 168);
}

void checkAddress(InternetAddress address) {
  if (!isLocal(address)) {
    throw ArgumentError.value(
      address,
      'address',
      'Expected a loopback or private IP',
    );
  }
}
