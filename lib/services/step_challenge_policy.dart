/// Why the safe continuation option may be offered during the step challenge.
enum StepFallbackReason {
  none,
  permissionDenied,
  sensorUnavailable,
  noReadings,
}

/// Decides when the "continue safely" option is legitimate.
///
/// The option must not appear just because the alarm has been ringing for a
/// while: that would reduce the challenge to two taps. It is offered only when
/// the permission was refused, the sensor failed, or the sensor never delivered
/// a single reading after a long grace period. The long-press emergency bypass
/// remains available for someone who physically cannot walk.
class StepChallengePolicy {
  const StepChallengePolicy._();

  static const Duration noReadingsGrace = Duration(seconds: 45);

  static StepFallbackReason evaluate({
    required bool permissionDenied,
    required bool sensorUnavailable,
    required bool hasBaseline,
    required bool noReadingsAfterGrace,
  }) {
    if (permissionDenied) return StepFallbackReason.permissionDenied;
    if (sensorUnavailable) return StepFallbackReason.sensorUnavailable;
    if (!hasBaseline && noReadingsAfterGrace) {
      return StepFallbackReason.noReadings;
    }
    return StepFallbackReason.none;
  }

  static String messageFor(StepFallbackReason reason) {
    return switch (reason) {
      StepFallbackReason.permissionDenied => 'صلاحية تتبّع الخطوات مرفوضة. يمكنك منحها من الإعدادات، أو المتابعة بأمان.',
      StepFallbackReason.sensorUnavailable =>
        'مستشعر الخطوات غير متاح على هذا الجهاز. يمكنك المتابعة بأمان.',
      StepFallbackReason.noReadings => 'لم تصل أي قراءة من مستشعر الخطوات. يمكنك المحاولة مرة أخرى، أو المتابعة بأمان.',
      StepFallbackReason.none => '',
    };
  }
}
