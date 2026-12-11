import 'dart:math';

final _requestIdPattern = RegExp(r'^[0-9a-f]{32}$');

bool isPlatformRequestId(Object? value) =>
    value is String && value.length == 32 && _requestIdPattern.hasMatch(value);

String newPlatformRequestId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
