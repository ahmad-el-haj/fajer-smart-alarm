import 'package:fajr_smart_alarm/services/dismissal_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a successful stop moves to stopped and blocks further attempts', () {
    final state = DismissalState();
    expect(state.canStart, isTrue);

    expect(state.begin(), isTrue);
    expect(state.isBusy, isTrue);
    expect(state.begin(), isFalse, reason: 'double taps must be ignored');

    state.succeed();
    expect(state.isStopped, isTrue);
    expect(state.begin(), isFalse);
  });

  test('a failed stop clears the busy state so the UI can retry', () {
    final state = DismissalState();
    state.begin();
    state.fail();

    expect(state.isBusy, isFalse, reason: 'the overlay must not stay up');
    expect(state.hasFailed, isTrue);
    expect(state.canStart, isTrue);

    expect(state.begin(), isTrue);
    expect(state.attempts, 2);
    state.succeed();
    expect(state.isStopped, isTrue);
  });

  test('fail is ignored unless an attempt is in flight', () {
    final state = DismissalState();
    state.fail();
    expect(state.phase, DismissalPhase.idle);
  });
}
