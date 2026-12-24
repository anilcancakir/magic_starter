/// [seconds] as `m:ss`, or `h:mm:ss` from an hour up: a server's day limit
/// makes waits that long.
String magicStarterWaitClock(int seconds) {
  String two(int part) => '$part'.padLeft(2, '0');

  final int minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes:${two(seconds % 60)}';

  return '${minutes ~/ 60}:${two(minutes % 60)}:${two(seconds % 60)}';
}
