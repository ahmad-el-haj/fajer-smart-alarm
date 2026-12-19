import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/permission_snapshot.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import '../settings/alarm_permission_sheet.dart';
import '../settings/location_sheet.dart';

Future<void> showDiagnosticsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _DiagnosticsSheet(),
  );
}

class _DiagnosticsSheet extends StatelessWidget {
  const _DiagnosticsSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final snapshot = controller.permissions;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الصلاحيات والتشخيص',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'الصلاحيات الأساسية مطلوبة لتشغيل المنبّه: الإشعارات، والمنبّه الدقيق، والعرض فوق شاشة القفل. الموقع اختياري بعد حفظ مدينة، والحركة والكاميرا حسب التحدّي المختار.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            _PermissionTile(
              title: 'الإشعارات',
              subtitle: 'لإظهار التذكير وتنبيه المنبّه',
              granted: snapshot.notifications,
              permission: DiagnosticPermission.notifications,
            ),
            if (Platform.isAndroid)
              _PermissionTile(
                title: 'المنبّه الدقيق',
                subtitle: 'لإطلاق المنبّه في وقته حتى في وضع السكون',
                granted: snapshot.exactAlarms,
                permission: DiagnosticPermission.exactAlarms,
              ),
            if (Platform.isAndroid)
              _PermissionTile(
                title: 'العرض فوق شاشة القفل',
                subtitle: 'مطلوب لفتح تحدّي الاستيقاظ تلقائياً',
                granted: snapshot.fullScreenIntent,
                permission: DiagnosticPermission.fullScreenIntent,
              ),
            _PermissionTile(
              title: 'الموقع',
              subtitle: controller.settings.location == null
                  ? 'لحساب الفجر محلياً؛ اختر مدينة أو استخدم GPS'
                  : 'اختياري: لديك مدينة محفوظة، ولا يلزم موقع دائم في الخلفية',
              granted: snapshot.location,
              permission: DiagnosticPermission.location,
              optional: controller.settings.location != null,
            ),
            _PermissionTile(
              title: 'تعرّف النشاط',
              subtitle: 'لتحدّي عدّ الخطوات',
              granted: snapshot.activityRecognition,
              permission: DiagnosticPermission.activityRecognition,
              optional: true,
            ),
            _PermissionTile(
              title: 'الكاميرا',
              subtitle: 'لتحدّي مسح رمز QR',
              granted: snapshot.camera,
              permission: DiagnosticPermission.camera,
              optional: true,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF9A762F).withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.battery_full_rounded,
                        color: Color(0xFF9A762F),
                      ),
                      SizedBox(width: 8),
                      Text('موثوقية الجهاز'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    Platform.isAndroid
                        ? 'على بعض أجهزة Samsung وXiaomi وHuawei أوقف تحسين البطارية لهذا التطبيق واسمح بالتشغيل التلقائي. لا يستطيع أي تطبيق Flutter تجاوز كل قيود الشركة المصنّعة.'
                        : 'على iOS أبقِ التطبيق مفتوحاً مرة بعد إعادة التشغيل أو الإغلاق القسري. وضع الصامت لا يُتجاوز إلا عبر إعداد الصوت في الخلفية، ولا يمكن ضمان الرنين بعد إنهاء iOS للتطبيق.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: controller.openAppSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('فتح إعدادات التطبيق'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => showAlarmPermissionSheet(context),
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('مراجعة صلاحيات المنبّه'),
            ),
            const SizedBox(height: 4),
            Text(
              'بعد تغيير أي صلاحية من إعدادات النظام ارجع إلى هذه الصفحة لتحديث الحالة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.permission,
    this.optional = false,
  });

  final String title;
  final String subtitle;
  final bool granted;
  final DiagnosticPermission permission;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<AppController>();
    final color = granted ? AppTheme.seed : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.1),
            child: Icon(
              granted ? Icons.check_rounded : Icons.priority_high_rounded,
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
                    Flexible(child: Text(title)),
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
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (!granted)
            TextButton(
              onPressed: permission == DiagnosticPermission.location
                  ? () => showLocationSheet(context, gps: true)
                  : () => controller.requestPermission(permission),
              child: const Text('تفعيل'),
            ),
        ],
      ),
    );
  }
}
