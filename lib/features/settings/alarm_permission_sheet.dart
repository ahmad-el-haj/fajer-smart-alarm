import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/permission_snapshot.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

/// Explains and requests the permissions the alarm needs before it is enabled.
///
/// Returns true only when every required permission is granted.
Future<bool> showAlarmPermissionSheet(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _AlarmPermissionSheet(),
  );
  return result ?? false;
}

class _AlarmPermissionSheet extends StatefulWidget {
  const _AlarmPermissionSheet();

  @override
  State<_AlarmPermissionSheet> createState() => _AlarmPermissionSheetState();
}

class _AlarmPermissionSheetState extends State<_AlarmPermissionSheet> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppController>().refreshPermissions();
    });
  }

  Future<void> _request(DiagnosticPermission permission) async {
    if (_busy) return;
    setState(() => _busy = true);
    await context.read<AppController>().requestPermission(permission);
    if (mounted) setState(() => _busy = false);
  }

  bool _isRequiredGranted(PermissionSnapshot snapshot) {
    final android = Platform.isAndroid;
    return snapshot.notifications &&
        (!android || snapshot.exactAlarms) &&
        (!android || snapshot.fullScreenIntent);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final snapshot = controller.permissions;
    final allRequiredGranted = _isRequiredGranted(snapshot);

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
            Text('اختياري', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            _PermissionRow(
              title: 'تعرّف النشاط',
              reason: 'لعدّ خطوات تحدّي الاستيقاظ. إذا رفضته يمكنك المتابعة بأمان عند الرنين.',
              granted: snapshot.activityRecognition,
              busy: _busy,
              optional: true,
              onRequest: () =>
                  _request(DiagnosticPermission.activityRecognition),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: allRequiredGranted && !_busy
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: const Text('تفعيل المنبّه'),
            ),
            if (!allRequiredGranted) ...[
              const SizedBox(height: 8),
              Text(
                'بعض الصلاحيات الأساسية غير ممنوحة بعد. يمكنك منحها من هنا أو لاحقاً من «الصلاحيات والتشخيص»، لكن المنبّه لن يعمل بشكل موثوق قبل ذلك.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton.icon(
                onPressed: controller.openAppSettings,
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
    this.optional = false,
  });

  final String title;
  final String reason;
  final bool granted;
  final bool busy;
  final bool optional;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final color = granted
        ? AppTheme.seed
        : optional
        ? const Color(0xFF9A762F)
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
                  : optional
                  ? Icons.info_outline_rounded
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
                    if (optional) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'اختياري',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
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
