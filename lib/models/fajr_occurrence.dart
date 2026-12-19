import 'package:flutter/foundation.dart';

import 'app_settings.dart';

@immutable
class FajrOccurrence {
  const FajrOccurrence({
    this.source = 'تقدير فلكي',
    required this.fajr,
    required this.cityLabel,
    required this.calculationMethod,
    required this.isTomorrow,
  });

  final String source;
  final DateTime fajr;
  final String cityLabel;
  final CalculationMethodChoice calculationMethod;
  final bool isTomorrow;

  DateTime get reminderTime => fajr.subtract(const Duration(minutes: 10));

  Duration countdownFrom(DateTime now) {
    final difference = fajr.difference(now);
    return difference.isNegative ? Duration.zero : difference;
  }
}
