import 'package:flutter/foundation.dart';

/// Converts a cumulative since-boot sensor reading into steps taken since the
/// first sample of this challenge. A sensor reset preserves already-earned
/// progress instead of producing a negative delta.
@immutable
class StepDeltaResult {
  const StepDeltaResult({
    required this.delta,
    required this.baseline,
    required this.didReset,
  });

  final int delta;
  final int baseline;
  final bool didReset;
}

class StepDeltaCounter {
  int? _baseline;
  int? _previous;
  int _delta = 0;

  int get delta => _delta;
  int? get baseline => _baseline;
  bool get hasBaseline => _baseline != null;

  StepDeltaResult add(int cumulative) {
    if (cumulative < 0 || !hasBaseline) {
      _baseline = cumulative < 0 ? 0 : cumulative;
      _previous = _baseline;
      return StepDeltaResult(
        delta: _delta,
        baseline: _baseline!,
        didReset: false,
      );
    }

    final previous = _previous!;
    if (cumulative >= previous) {
      _delta += cumulative - previous;
      _previous = cumulative;
      return StepDeltaResult(
        delta: _delta,
        baseline: _baseline!,
        didReset: false,
      );
    }

    // Android can reset the counter after reboot; some vendors also reset it
    // when the sensor service restarts. Re-baseline without erasing progress.
    _baseline = cumulative;
    _previous = cumulative;
    return StepDeltaResult(delta: _delta, baseline: cumulative, didReset: true);
  }

  void reset() {
    _baseline = null;
    _previous = null;
    _delta = 0;
  }
}
