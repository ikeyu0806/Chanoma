import 'dart:convert';

/// FNV-1a 64-bit hash of the UTF-8 bytes of [input], as 16 lowercase hex digits.
/// Unlike `String.hashCode` it is stable across runs.
String stableHash(String input) {
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(input)) {
    hash ^= byte;
    hash = hash * 0x100000001b3;
  }
  // Dart ints are signed 64-bit; go through BigInt for unsigned hex.
  return BigInt.from(hash).toUnsigned(64).toRadixString(16).padLeft(16, '0');
}
