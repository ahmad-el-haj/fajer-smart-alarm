enum DismissalPhase { idle, stopping, failed, stopped }

/// Tracks one attempt to stop the ringing alarm.
///
/// The challenge screen uses this to keep the interface usable when
/// `Alarm.stop` fails: the overlay is cleared, the failure is shown, and the
/// user can retry instead of the screen staying frozen behind a spinner.
class DismissalState {
  DismissalPhase _phase = DismissalPhase.idle;
  int _attempts = 0;

  DismissalPhase get phase => _phase;
  int get attempts => _attempts;
  bool get isBusy => _phase == DismissalPhase.stopping;
  bool get hasFailed => _phase == DismissalPhase.failed;
  bool get isStopped => _phase == DismissalPhase.stopped;

  bool get canStart =>
      _phase == DismissalPhase.idle || _phase == DismissalPhase.failed;

  /// Marks a new attempt. Returns false when one is already in flight or the
  /// alarm has been stopped.
  bool begin() {
    if (!canStart) return false;
    _phase = DismissalPhase.stopping;
    _attempts++;
    return true;
  }

  void fail() {
    if (_phase == DismissalPhase.stopping) {
      _phase = DismissalPhase.failed;
    }
  }

  void succeed() {
    if (_phase == DismissalPhase.stopping) {
      _phase = DismissalPhase.stopped;
    }
  }
}
