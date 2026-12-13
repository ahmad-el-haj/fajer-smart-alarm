import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pedometer/pedometer.dart';
import 'package:provider/provider.dart';

import '../../models/permission_snapshot.dart';
import '../../services/step_challenge_policy.dart';
import '../../services/step_delta_counter.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

class StepChallenge extends StatefulWidget {
  const StepChallenge({
    super.key,
    required this.targetSteps,
    required this.onSolved,
    required this.onFallback,
  });

  final int targetSteps;
  final VoidCallback onSolved;
  final VoidCallback onFallback;

  @override
  State<StepChallenge> createState() => _StepChallengeState();
}

enum _StepState { requesting, listening, denied, unavailable }

class _StepChallengeState extends State<StepChallenge> {
  final _counter = StepDeltaCounter();
  StreamSubscription<StepCount>? _subscription;
  Timer? _readingTimer;
  _StepState _state = _StepState.requesting;
  bool _noReadings = false;
  bool _solved = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final controller = context.read<AppController>();
    final granted = await controller.requestPermission(
      DiagnosticPermission.activityRecognition,
    );
    if (!mounted || _solved) return;
    if (!granted) {
      setState(() => _state = _StepState.denied);
      return;
    }

    try {
      final stream = Pedometer.stepCountStream;
      _subscription = stream.listen(
        _onSteps,
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted || _solved) return;
          setState(() => _state = _StepState.unavailable);
        },
        onDone: () {
          if (!mounted || _solved) return;
          setState(() => _state = _StepState.unavailable);
        },
      );
      if (!mounted) return;
      setState(() => _state = _StepState.listening);
      // The safe option appears only when the sensor never delivered a single
      // reading. A working sensor keeps the challenge strict no matter how long
      // the alarm has been ringing.
      _readingTimer = Timer(StepChallengePolicy.noReadingsGrace, () {
        if (!mounted || _solved || _counter.hasBaseline) return;
        setState(() => _noReadings = true);
      });
    } on Object {
      if (!mounted) return;
      setState(() => _state = _StepState.unavailable);
    }
  }

  void _onSteps(StepCount event) {
    if (!mounted || _solved) return;
    final result = _counter.add(event.steps);
    setState(() {
      if (_state == _StepState.requesting) _state = _StepState.listening;
      _noReadings = false;
    });
    if (!_solved && result.delta >= widget.targetSteps) {
      _solved = true;
      _subscription?.cancel();
      _readingTimer?.cancel();
      widget.onSolved();
    }
  }

  Future<void> _confirmFallback() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('المتابعة دون تحدّي الخطوات؟'),
        content: const Text(
          'المستشعر أو الصلاحية غير متاحة. يمكنك إيقاف المنبّه بأمان، وسيُسجّل ذلك محلياً كبديل للمستشعر.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('محاولة مرة أخرى'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('متابعة بأمان'),
          ),
        ],
      ),
    );
    if (confirmed == true) widget.onFallback();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _readingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_counter.delta / widget.targetSteps)
        .clamp(0.0, 1.0)
        .toDouble();
    final reason = StepChallengePolicy.evaluate(
      permissionDenied: _state == _StepState.denied,
      sensorUnavailable: _state == _StepState.unavailable,
      hasBaseline: _counter.hasBaseline,
      noReadingsAfterGrace: _noReadings,
    );
    final unavailable = reason != StepFallbackReason.none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.seed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              Icon(
                unavailable
                    ? Icons.directions_walk_outlined
                    : Icons.directions_walk_rounded,
                size: 42,
                color: unavailable
                    ? Theme.of(context).colorScheme.error
                    : AppTheme.seed,
              ),
              const SizedBox(height: 12),
              Text(
                '${_counter.delta} / ${widget.targetSteps}',
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 4),
              const Text('خطوة بعد بدء المنبّه'),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 10,
                  backgroundColor: Colors.white,
                  color: AppTheme.seed,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_state == _StepState.requesting)
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 8),
              Text('جارٍ تجهيز مستشعر الخطوات…'),
            ],
          )
        else if (reason != StepFallbackReason.none)
          Text(
            StepChallengePolicy.messageFor(reason),
            textAlign: TextAlign.center,
          )
        else
          Text(
            _counter.hasBaseline
                ? 'يبدأ العدّ من أول قراءة بعد فتح التحدي، لا من مجموع خطواتك السابق.'
                : 'بانتظار أول قراءة من المستشعر… ابدأ بالمشي.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (reason != StepFallbackReason.none) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _confirmFallback,
            icon: const Icon(Icons.health_and_safety_outlined),
            label: const Text('المتابعة بأمان'),
          ),
          if (_state == _StepState.denied) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: context.read<AppController>().openAppSettings,
              child: const Text('فتح إعدادات الصلاحية'),
            ),
          ],
        ],
      ],
    );
  }
}
