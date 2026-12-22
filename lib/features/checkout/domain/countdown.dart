/// Whole seconds until [expiresAt], rounded up and never below zero.
int secondsLeft(DateTime expiresAt, DateTime now) {
  final left = expiresAt.difference(now);
  if (left <= Duration.zero) return 0;
  return (left.inMicroseconds / Duration.microsecondsPerSecond).ceil();
}

/// `mm:ss`.
String clockText(int seconds) {
  String two(int part) => part.toString().padLeft(2, '0');
  return '${two(seconds ~/ 60)}:${two(seconds % 60)}';
}
