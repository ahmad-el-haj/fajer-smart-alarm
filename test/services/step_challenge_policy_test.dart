import 'package:fajr_smart_alarm/services/step_challenge_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StepFallbackReason evaluate({
    bool permissionDenied = false,
    bool sensorUnavailable = false,
    bool hasBaseline = false,
    bool noReadingsAfterGrace = false,
  }) {
    return StepChallengePolicy.evaluate(
      permissionDenied: permissionDenied,
      sensorUnavailable: sensorUnavailable,
      hasBaseline: hasBaseline,
      noReadingsAfterGrace: noReadingsAfterGrace,
    );
  }

  test('no fallback while the sensor is delivering readings', () {
    expect(
      evaluate(hasBaseline: true, noReadingsAfterGrace: true),
      StepFallbackReason.none,
    );
  });

  test('no fallback shortly after the challenge starts', () {
    expect(evaluate(), StepFallbackReason.none);
  });

  test('denied permission offers the safe option', () {
    expect(
      evaluate(permissionDenied: true),
      StepFallbackReason.permissionDenied,
    );
  });

  test('a broken sensor offers the safe option', () {
    expect(
      evaluate(sensorUnavailable: true),
      StepFallbackReason.sensorUnavailable,
    );
  });

  test('no reading after the grace period offers the safe option', () {
    expect(evaluate(noReadingsAfterGrace: true), StepFallbackReason.noReadings);
  });

  test('every offer has Arabic guidance', () {
    for (final reason in StepFallbackReason.values) {
      if (reason == StepFallbackReason.none) continue;
      expect(StepChallengePolicy.messageFor(reason), isNotEmpty);
      expect(
        StepChallengePolicy.messageFor(reason).contains(RegExp('[A-Za-z]')),
        isFalse,
      );
    }
  });
}
