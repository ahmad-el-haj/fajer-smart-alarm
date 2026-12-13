import 'package:fajr_smart_alarm/utils/formatting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatCountdown', () {
    test('renders hours, padded minutes, and padded seconds', () {
      expect(
        formatCountdown(const Duration(hours: 5, minutes: 36, seconds: 12)),
        '5:36:12',
      );
      expect(
        formatCountdown(const Duration(hours: 0, minutes: 4, seconds: 9)),
        '0:04:09',
      );
      expect(formatCountdown(Duration.zero), '0:00:00');
    });

    test('never leaks a function representation or negative zero', () {
      final value = formatCountdown(const Duration(seconds: -5));
      expect(value, '0:00:00');
      expect(value.contains('Closure'), isFalse);
    });

    test('keeps counting past 24 hours', () {
      expect(
        formatCountdown(const Duration(hours: 27, minutes: 2, seconds: 3)),
        '27:02:03',
      );
    });
  });

  group('formatClockTime', () {
    test('pads hour and minute', () {
      expect(formatClockTime(DateTime(2026, 12, 14, 4, 7)), '04:07');
    });
  });
}
