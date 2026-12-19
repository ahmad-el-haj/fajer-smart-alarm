import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_settings.dart';
import '../../state/app_controller.dart';

Future<void> showPrayerSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _PrayerSettingsSheet(),
  );
}

class _PrayerSettingsSheet extends StatelessWidget {
  const _PrayerSettingsSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final settings = controller.settings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الحساب والمذهب',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'اختر الطريقة المعتمدة في منطقتك. لن تتغيّر الطريقة تلقائياً عند تغيير الموقع.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<CalculationMethodChoice>(
              initialValue: settings.calculationMethod,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'طريقة الحساب'),
              items: CalculationMethodChoice.selectable
                  .map(
                    (method) => DropdownMenuItem(
                      value: method,
                      child: Text(method.labelAr),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) controller.setCalculationMethod(value);
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: settings.adjustment,
              decoration: const InputDecoration(labelText: 'تعديل الفجر بالدقائق'),
              items: [for (var i = -30; i <= 30; i++)
                DropdownMenuItem(value: i, child: Text(i == 0 ? 'بلا تعديل' : '$i د'))],
              onChanged: (value) {
                if (value != null) controller.adjustFajr(value);
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<MadhabChoice>(
              initialValue: settings.madhab,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المذهب'),
              items: MadhabChoice.values
                  .map(
                    (madhab) => DropdownMenuItem(
                      value: madhab,
                      child: Text(madhab.labelAr),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) controller.setMadhab(value);
              },
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'عند خط عرض ٤٨° فأعلى شمالاً أو جنوباً نستخدم تقدير سُبع الليل. إذا تعذّر تحديد الشروق لن نعرض موعداً غير موثوق.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('تم'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
