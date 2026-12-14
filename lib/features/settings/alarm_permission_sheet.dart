import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_settings.dart';
import '../../models/permission_snapshot.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

/// Explains and requests the permissions the alarm needs before it is enabled.
///
/// Returns true only when every required permission is granted.
Future<bool> showAlarmPermissionSheet(BuildContext context, {bool forceSteps = false}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AlarmPermissionSheet(forceSteps),
  );
  return result ?? false;
}

class _AlarmPermissionSheet extends StatefulWidget {
  const _AlarmPermissionSheet(this.forceSteps);
  final bool forceSteps;

  @override
  State<_AlarmPermissionSheet> createState() => _AlarmPermissionSheetState();
}

class _AlarmPermissionSheetState extends State<_AlarmPermissionSheet>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _failed = false;
  PermissionSnapshot _snapshot = const PermissionSnapshot();
  late final bool _walking;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _walking = widget.forceSteps ||
        context.read<AppController>().settings.challengeType == ChallengeType.steps;
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  bool get _ready => _snapshot.readyForAlarm(walking: _walking) &&
      (_walking || context.read<AppController>().settings.normalizedQrPayload != null);

  Future<void> _check({DiagnosticPermission? request, bool enable = false}) async {
    if (_busy) return;
    final controller = context.read<AppController>();
    setState(() => _busy = true);
    try {
      var current = await controller.alarmReadiness(_walking);
      if (!mounted) return;
      if (request != null && !current.valueFor(request)) {
        await controller.requestPermission(request);
        current = await controller.alarmReadiness(_walking);
      }
      if (!mounted) return;
      _snapshot = current;
      _failed = false;
      if (enable && _ready && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } on Object {
      _failed = true;
      _snapshot = const PermissionSnapshot();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request(DiagnosticPermission permission) => _check(request: permission);

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final snapshot = _snapshot;
    final allRequiredGranted = _ready;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'صلاحيات المنبّه',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'قبل تشغيل المنبّه نحتاج الصلاحيات التالية. نشرح كل واحدة، ويمكنك منحها الآن.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            _PermissionRow(
              title: 'الإشعارات',
              reason: 'لإظهار المنبّه والتذكير قبل الفجر.',
              granted: snapshot.notifications,
              busy: _busy,
              onRequest: () => _request(DiagnosticPermission.notifications),
            ),
            if (Platform.isAndroid)
              _PermissionRow(
                title: 'المنبّه الدقيق',
                reason: 'لإطلاق المنبّه في وقته تماماً حتى في وضع السكون (Alarms & reminders).',
                granted: snapshot.exactAlarms,
                busy: _busy,
                onRequest: () => _request(DiagnosticPermission.exactAlarms),
              ),
            if (Platform.isAndroid)
              _PermissionRow(
                title: 'العرض فوق شاشة القفل',
                reason: 'لفتح تحدّي الاستيقاظ تلقائياً عند الرنين.',
                granted: snapshot.fullScreenIntent,
                busy: _busy,
                onRequest: () =>
                    _request(DiagnosticPermission.fullScreenIntent),
              ),
            const SizedBox(height: 8),
            if (_walking) ...[
              _PermissionRow(
                title: 'تحدّي المشي — ${controller.settings.safeTargetSteps} خطوة',
                reason: 'إذن النشاط مطلوب لعدّ الخطوات.',
                granted: snapshot.activityRecognition,
                busy: _busy,
                onRequest: () => _request(DiagnosticPermission.activityRecognition),
              ),
              if (snapshot.activityRecognition)
                Text(snapshot.stepCounter
                    ? '✓ مستشعر الخطوات متاح'
                    : 'لم نجد عدّاد الخطوات. أعد الفحص أو اختر تحدّي الرمز من الشاشة الرئيسية.'),
            ] else ...[
              _PermissionRow(
                title: 'الكاميرا',
                reason: 'لمسح رمز التحدّي.',
                granted: snapshot.camera,
                busy: _busy,
                onRequest: () => _request(DiagnosticPermission.camera),
              ),
              if (controller.settings.normalizedQrPayload == null)
                const Text('احفظ رمز التحدّي أولاً من إعدادات التحدّي.'),
            ],
            const Text('تحديد الموقع تلقائياً اختياري عند اختيار مدينة.'),
            if (_busy) const LinearProgressIndicator(),
            if (_failed) const Text('تعذّر فحص الجاهزية.'),
            if (!allRequiredGranted)
              TextButton(onPressed: _busy ? null : () => _check(), child: const Text('إعادة الفحص')),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: allRequiredGranted && !_busy
                  ? () => _check(enable: true)
                  : null,
              child: Text(widget.forceSteps ? 'اعتماد المشي' : 'تفعيل المنبّه'),
            ),
            if (!allRequiredGranted) ...[
              const SizedBox(height: 8),
              Text(
                'بعض الصلاحيات الأساسية غير ممنوحة بعد. يمكنك منحها من هنا أو لاحقاً من «الصلاحيات والتشخيص»، لكن المنبّه لن يعمل بشكل موثوق قبل ذلك.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton.icon(
                onPressed: _busy ? null : controller.openAppSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('فتح إعدادات التطبيق'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.title,
    required this.reason,
    required this.granted,
    required this.busy,
    required this.onRequest,
  });

  final String title;
  final String reason;
  final bool granted;
  final bool busy;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final color = granted
        ? AppTheme.seed
        : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.1),
            child: Icon(
              granted
                  ? Icons.check_rounded
                  : Icons.priority_high_rounded,
              color: color,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(reason, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (!granted)
            TextButton(
              onPressed: busy ? null : onRequest,
              child: const Text('منح'),
            ),
        ],
      ),
    );
  }
}

Future<void> chooseChallenge(BuildContext context, ChallengeType type) async {
  final controller = context.read<AppController>();
  if (type == controller.settings.challengeType) return;
  if (controller.settings.alarmEnabled && type == ChallengeType.steps) {
    if (!await showAlarmPermissionSheet(context, forceSteps: true) || !context.mounted) return;
  }
  await controller.setChallengeType(type);
}
