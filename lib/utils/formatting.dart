/// Formats a duration as `H:MM:SS` for the countdown shown on the home screen.
///
/// Hours are not zero padded (they can exceed two digits), while minutes and
/// seconds always are, so the value stays stable while it counts down.
String formatCountdown(Duration duration) {
  final total = duration.isNegative ? Duration.zero : duration;
  final hours = total.inHours;
  final minutes = total.inMinutes.remainder(60);
  final seconds = total.inSeconds.remainder(60);
  String two(int value) => value.toString().padLeft(2, '0');
  return '$hours:${two(minutes)}:${two(seconds)}';
}

/// Formats the wall-clock time of [value] as `HH:mm`.
String formatClockTime(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.hour)}:${two(value.minute)}';
}
