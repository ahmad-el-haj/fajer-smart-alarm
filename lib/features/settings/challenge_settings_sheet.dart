import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_settings.dart';
import '../../state/app_controller.dart';
import 'alarm_permission_sheet.dart';
import 'qr_target_scanner.dart';

Future<void> showChallengeSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ChallengeSettingsSheet(),
  );
}

class _ChallengeSettingsSheet extends StatefulWidget {
  const _ChallengeSettingsSheet();

  @override
  State<_ChallengeSettingsSheet> createState() =>
      _ChallengeSettingsSheetState();
}

class _ChallengeSettingsSheetState extends State<_ChallengeSettingsSheet> {
  late final TextEditingController _qrController;
  late int _targetSteps;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppController>().settings;
    _qrController = TextEditingController(
      text: settings.normalizedQrPayload ?? '',
    );
    _targetSteps = settings.safeTargetSteps;
  }

  @override
  void dispose() {
    _qrController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final settings = controller.settings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'إعداد التحدّي',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            SegmentedButton<ChallengeType>(
              segments: const [
                ButtonSegment(
                  value: ChallengeType.steps,
                  icon: Icon(Icons.directions_walk_rounded),
                  label: Text('خطوات'),
                ),
                ButtonSegment(
                  value: ChallengeType.qr,
                  icon: Icon(Icons.qr_code_scanner_rounded),
                  label: Text('QR'),
                ),
              ],
              selected: {settings.challengeType},
              onSelectionChanged: (selection) =>
                  chooseChallenge(context, selection.first),
            ),
            const SizedBox(height: 22),
            if (settings.challengeType == ChallengeType.steps) ...[
              Text(
                'الهدف: $_targetSteps خطوة',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Slider(
                value: _targetSteps.toDouble(),
                min: 10,
                max: 50,
                divisions: 40,
                label: '$_targetSteps',
                // Keep dragging local, and save once when the finger lifts, so
                // a single drag does not trigger dozens of reschedules/log rows.
                onChanged: (value) =>
                    setState(() => _targetSteps = value.round()),
                onChangeEnd: (value) =>
                    controller.setTargetSteps(value.round()),
              ),
              Text(
                'يُعدّ ما تمشيته بعد بدء التحدي فقط، وليس مجموع خطوات اليوم. إذا كان المستشعر غير متاح ستظهر لك طريقة متابعة آمنة.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else ...[
              TextField(
                controller: _qrController,
                minLines: 2,
                maxLines: 4,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'نص رمز QR المستهدف',
                  hintText: 'مثال: WAKE-UP-BATHROOM-01',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final value = await Navigator.of(context).push<String>(
                          MaterialPageRoute(
                            builder: (_) => QrTargetScanner(
                              onScanned: (scanned) =>
                                  Navigator.of(context).pop(scanned),
                            ),
                          ),
                        );
                        if (!mounted || value == null) return;
                        setState(() => _qrController.text = value);
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('مسح الرمز'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        final value = _qrController.text.trim();
                        if (value.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('أدخل نص الرمز أو امسحه أولاً.'),
                            ),
                          );
                          return;
                        }
                        await controller.saveQrPayload(value);
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم حفظ رمز QR المستهدف.'),
                          ),
                        );
                      },
                      child: const Text('حفظ'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'ضع الرمز في مكان يتطلّب النهوض فعلياً، مثل منطقة الوضوء. المطابقة تكون بعد إزالة المسافات الطرفية فقط.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (_targetSteps != settings.safeTargetSteps) {
                    await controller.setTargetSteps(_targetSteps);
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                },
                child: const Text('تم'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
