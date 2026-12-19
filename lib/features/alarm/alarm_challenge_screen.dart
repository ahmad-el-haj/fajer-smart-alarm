import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/alarm_payload.dart';
import '../../models/app_settings.dart';
import '../../services/alarm_session.dart';
import '../../services/dismissal_state.dart';
import '../../services/timetable.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import 'emergency_bypass.dart';
import 'qr_challenge.dart';
import 'step_challenge.dart';

class AlarmChallengeScreen extends StatefulWidget {
  const AlarmChallengeScreen({super.key});

  @override
  State<AlarmChallengeScreen> createState() => _AlarmChallengeScreenState();
}

class _AlarmChallengeScreenState extends State<AlarmChallengeScreen> {
  final _dismissal = DismissalState();
  String? _error;

  Future<void> _finish({
    required String kind,
    required String messageAr,
    String? reason,
  }) async {
    if (!_dismissal.begin()) return;
    setState(() => _error = null);
    try {
      final session = context.read<AlarmSession>();
      final stopped = await session.stopActive(
        kind: kind,
        messageAr: messageAr,
        reason: reason,
      );
      if (!mounted) return;
      if (stopped) {
        _dismissal.succeed();
      } else {
        _dismissal.fail();
        setState(
          () => _error = 'تعذّر إيقاف المنبّه. أعد المحاولة، أو استخدم خيار العذر إذا استمرت المشكلة.',
        );
      }
    } on Object {
      if (!mounted) return;
      _dismissal.fail();
      setState(
        () => _error = 'تعذّر إيقاف المنبّه. أعد المحاولة، أو استخدم خيار العذر إذا استمرت المشكلة.',
      );
    } finally {
      if (mounted) setState(() {});
    }
  }

  void _solveSteps() {
    unawaited(
      _finish(
        kind: 'challenge_completed',
        messageAr: 'تم إكمال تحدّي الخطوات وإيقاف المنبّه.',
      ),
    );
  }

  void _fallbackSteps() {
    unawaited(
      _finish(
        kind: 'sensor_fallback',
        messageAr:
            'تمت المتابعة بأمان لأن مستشعر الخطوات أو صلاحيته غير متاحة.',
      ),
    );
  }

  void _solveQr() {
    unawaited(
      _finish(
        kind: 'challenge_completed',
        messageAr: 'تم مسح رمز QR المطابق وإيقاف المنبّه.',
      ),
    );
  }

  void _fallbackQr() {
    unawaited(
      _finish(
        kind: 'camera_fallback',
        messageAr:
            'تمت المتابعة بأمان لأن الكاميرا أو الرمز المستهدف غير متاح.',
      ),
    );
  }

  Future<void> _bypass(String reason) async {
    await _finish(
      kind: 'EXCUSED_DISMISSAL',
      messageAr: 'تم إيقاف المنبّه بعذر مؤكّد دون إكمال التحدّي.',
      reason: reason,
    );
  }

  @override
  Widget build(BuildContext context) {
    final alarm = context.watch<AlarmSession>().activeAlarm;
    if (alarm == null) return const SizedBox.shrink();
    final settings = context.watch<AppController>().settings;
    final payload = AlarmPayload.fromAlarm(alarm, settings);
    final displayTime = settings.location == null ? payload.scheduledFor.toLocal()
        : atPlace(settings.location!, payload.scheduledFor);

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B3F3A), Color(0xFF155E55)],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                      child: Column(
                        children: [
                          Container(
                            width: 62,
                            height: 62,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.13),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.alarm_rounded,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'حان وقت الفجر',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${DateFormat('HH:mm', 'ar').format(displayTime)} · ${payload.cityLabel}',
                            style: const TextStyle(color: Color(0xFFCFE6DF)),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          color: AppTheme.cream,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(30),
                          ),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                payload.challengeType == ChallengeType.steps
                                    ? 'اخرج من السرير وأكمل الخطوات'
                                    : 'امسح الرمز لإيقاف المنبّه',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 14),
                              if (_error != null) ...[
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.error
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.error_outline_rounded,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (payload.challengeType == ChallengeType.steps)
                                StepChallenge(
                                  targetSteps: payload.targetSteps,
                                  onSolved: _solveSteps,
                                  onFallback: _fallbackSteps,
                                )
                              else
                                QrChallenge(
                                  targetPayload: payload.qrPayload,
                                  onSolved: _solveQr,
                                  onFallback: _fallbackQr,
                                ),
                              const SizedBox(height: 16),
                              EmergencyBypass(
                                key: ValueKey('${alarm.id}:${alarm.dateTime}'),
                                onConfirmed: (reason) async {
                                  final active = context.read<AlarmSession>().activeAlarm;
                                  if (active?.id == alarm.id && active?.dateTime == alarm.dateTime) {
                                    await _bypass(reason);
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'لا يوجد زر غفوة. خيار العذر مقصود لحالة طارئة فقط، ويتطلّب كتابة السبب وتأكيده.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 12,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_dismissal.isBusy)
                  const Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black38,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
