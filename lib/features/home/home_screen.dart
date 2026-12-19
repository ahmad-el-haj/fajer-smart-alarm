import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/app_location.dart';
import '../../models/app_settings.dart';
import '../../models/permission_snapshot.dart';
import '../../services/alarm_scheduler.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatting.dart';
import '../../widgets/section_card.dart';
import '../../widgets/toggle_tile.dart';
import '../diagnostics/diagnostics_sheet.dart';
import '../history/history_screen.dart';
import '../settings/alarm_permission_sheet.dart';
import '../settings/challenge_settings_sheet.dart';
import '../settings/location_sheet.dart';
import '../settings/prayer_settings_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final settings = controller.settings;
    final occurrence = controller.nextFajr;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.seed,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.wb_twilight_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Text('منبّه الفجر'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'سجل المنبّه',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            ),
            icon: const Icon(Icons.history_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: controller.resync,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const _LiveClockHeader(),
              const SizedBox(height: 18),
              if (settings.location == null)
                _LocationOnboarding(controller: controller)
              else if (occurrence != null)
                _FajrHero(controller: controller)
              else
                OutlinedButton(onPressed: () => showLocationSheet(context),
                    child: const Text('مراجعة الموقع والتوقيت')),
              if (settings.location != null) ...[
                const SizedBox(height: 12),
                _ScheduleHealthBanner(controller: controller),
              ],
              const SizedBox(height: 12),
              SectionCard(
                child: Column(
                  children: [
                    ToggleTile(
                      title: 'منبّه الفجر',
                      subtitle: settings.alarmEnabled
                          ? 'مفعّل يومياً — يتجدّد تلقائياً حتى توقفه'
                          : 'متوقف — لن يرنّ المنبّه الرئيسي',
                      value: settings.alarmEnabled,
                      icon: Icons.alarm_rounded,
                      onChanged: (value) => unawaited(
                        _handleAlarmToggle(context, controller, value),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Divider(),
                    const SizedBox(height: 18),
                    ToggleTile(
                      title: 'تذكير قبل الفجر',
                      subtitle: 'إشعار قبل ١٠ دقائق للاستعداد والسحور',
                      value: settings.preFajrReminderEnabled,
                      icon: Icons.notifications_active_outlined,
                      onChanged: controller.setPreFajrReminderEnabled,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ChallengeCard(controller: controller),
              const SizedBox(height: 12),
              SectionCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'طريقة الحساب والمذهب',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${settings.calculationMethod.labelAr} · ${settings.madhab.labelAr}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: () => showPrayerSettingsSheet(context),
                          icon: const Icon(Icons.tune_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _DiagnosticsSummary(controller: controller),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'يعمل الحساب والجدولة محلياً دون إنترنت بعد اختيار الموقع.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveClockHeader extends StatelessWidget {
  const _LiveClockHeader();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: Stream<DateTime>.periodic(
        const Duration(seconds: 1),
        (_) => DateTime.now(),
      ),
      builder: (context, snapshot) {
        final now = snapshot.data ?? DateTime.now();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('EEEE، d MMMM y', 'ar').format(now),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('HH:mm:ss', 'ar').format(now),
              style: Theme.of(context).textTheme.displaySmall,
            ),
          ],
        );
      },
    );
  }
}

class _LocationOnboarding extends StatelessWidget {
  const _LocationOnboarding({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      color: const Color(0xFFEAF3EF),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.location_on_outlined,
            color: AppTheme.seed,
            size: 30,
          ),
          const SizedBox(height: 12),
          Text('ابدأ بموقعك', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'نحتاج إحداثيات مرة واحدة فقط لحساب الفجر محلياً. يمكنك لاحقاً تغيير الموقع دون اتصال.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (controller.locationError != null) ...[
            const SizedBox(height: 12),
            Text(
              controller.locationError!,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: controller.isLocating ? null : () => showLocationSheet(context, gps: true),
            icon: controller.isLocating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded),
            label: Text(
              controller.isLocating ? 'جارٍ تحديد الموقع…' : 'استخدم موقعي',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showLocationSheet(context),
            icon: const Icon(Icons.list_alt_rounded),
            label: const Text('اختر مدينة أو إحداثيات'),
          ),
        ],
      ),
    );
  }
}

class _FajrHero extends StatelessWidget {
  const _FajrHero({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final occurrence = controller.nextFajr!;
    final place = controller.settings.location!;
    final updated = DateTime.tryParse(place.confirmedAt)?.toLocal();
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF155E55), Color(0xFF0B3F3A)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppTheme.seed.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: StreamBuilder<DateTime>(
        stream: Stream<DateTime>.periodic(
          const Duration(seconds: 1),
          (_) => DateTime.now(),
        ),
        builder: (context, snapshot) {
          final now = snapshot.data ?? DateTime.now();
          final remaining = occurrence.countdownFrom(now);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusPill(
                    label: occurrence.isTomorrow ? 'فجر الغد' : 'فجر اليوم',
                    icon: Icons.wb_twilight_rounded,
                    color: Colors.white,
                    background: Colors.white.withValues(alpha: 0.14),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Semantics(
                      button: true,
                      label: 'تغيير الموقع، ${occurrence.cityLabel}',
                      child: Tooltip(
                        message: 'تغيير الموقع',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => showLocationSheet(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: Colors.white70,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    occurrence.cityLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_left_rounded,
                                  size: 16,
                                  color: Colors.white70,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text([
                place.source == LocationSource.gps ? (place.approximate ? 'GPS تقريبي' : 'GPS') : 'اختيار يدوي',
                if (place.countryName.isNotEmpty) place.countryName,
                place.zone.isEmpty ? 'توقيت الجهاز — أكّد الموقع' : place.zone,
                if (updated != null) 'تحديث الموقع: ${DateFormat('dd/MM/y HH:mm').format(updated)}',
              ].join(' · '), style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 6),
              Text(
                DateFormat('HH:mm', 'ar').format(occurrence.fajr),
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(color: Colors.white, fontSize: 58),
              ),
              const SizedBox(height: 4),
              Text(
                'متبقّي ${formatCountdown(remaining)}',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: const Color(0xFFCFE6DF)),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calculate_outlined,
                      size: 16,
                      color: Colors.white70,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${occurrence.source} · ${occurrence.calculationMethod.labelAr}'
                        ' · تعديل ${controller.settings.adjustment} د',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: Colors.white),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تغيير طريقة الحساب',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showPrayerSettingsSheet(context),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScheduleHealthBanner extends StatelessWidget {
  const _ScheduleHealthBanner({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final status = controller.scheduleStatus;
    if (status.health == ScheduleHealth.scheduled && status.warning == null) {
      return const SizedBox.shrink();
    }
    final isGood =
        status.health == ScheduleHealth.disabled ||
        status.health == ScheduleHealth.ringing;
    final color = isGood
        ? AppTheme.seed
        : status.health == ScheduleHealth.permissionMissing ||
              status.health == ScheduleHealth.failed
        ? Theme.of(context).colorScheme.error
        : const Color(0xFF9A762F);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isGood ? Icons.check_circle_outline : Icons.info_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              status.warning ?? status.message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
          if (!isGood)
            TextButton(
              onPressed: () => showDiagnosticsSheet(context),
              child: const Text('إصلاح'),
            ),
        ],
      ),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'تحدّي الاستيقاظ',
            subtitle: 'لا يوجد زر غفوة أو إيقاف مباشر عند رنّ المنبّه',
            trailing: IconButton.filledTonal(
              onPressed: () => showChallengeSettingsSheet(context),
              icon: const Icon(Icons.tune_rounded),
            ),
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
                label: Text('رمز QR'),
              ),
            ],
            selected: {settings.challengeType},
            onSelectionChanged: (selection) =>
                chooseChallenge(context, selection.first),
          ),
          const SizedBox(height: 16),
          if (settings.challengeType == ChallengeType.steps)
            Row(
              children: [
                Icon(
                  Icons.directions_walk_rounded,
                  color: AppTheme.seed,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Text(
                  '${settings.safeTargetSteps} خطوة',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => showChallengeSettingsSheet(context),
                  child: const Text('تعديل الهدف'),
                ),
              ],
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: settings.normalizedQrPayload == null
                    ? Theme.of(context).colorScheme.error
                          .withValues(alpha: 0.07)
                    : AppTheme.seed.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    settings.normalizedQrPayload == null
                        ? Icons.warning_amber_rounded
                        : Icons.qr_code_rounded,
                    color: settings.normalizedQrPayload == null
                        ? Theme.of(context).colorScheme.error
                        : AppTheme.seed,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      settings.normalizedQrPayload == null
                          ? 'لم يتم حفظ رمز QR بعد'
                          : 'تم حفظ الرمز المستهدف',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => showChallengeSettingsSheet(context),
                    child: Text(
                      settings.normalizedQrPayload == null ? 'إعداد' : 'تعديل',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DiagnosticsSummary extends StatelessWidget {
  const _DiagnosticsSummary({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final snapshot = controller.permissions;
    // A saved city makes the location permission optional; it is only required
    // when no location has been chosen yet.
    final requiredMissing =
        !snapshot.notifications ||
        !snapshot.exactAlarms ||
        !snapshot.fullScreenIntent ||
        (controller.settings.challengeType == ChallengeType.steps
            ? !snapshot.activityRecognition
            : !snapshot.camera) ||
        (controller.settings.location == null && !snapshot.location);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showDiagnosticsSheet(context),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:
              (requiredMissing
                      ? Theme.of(context).colorScheme.error
                      : AppTheme.seed)
                  .withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              requiredMissing
                  ? Icons.warning_amber_rounded
                  : Icons.verified_user_outlined,
              color: requiredMissing
                  ? Theme.of(context).colorScheme.error
                  : AppTheme.seed,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الصلاحيات والتشخيص',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${snapshot.grantedCount} من ${DiagnosticPermission.values.length} مفعّلة — اضغط للمراجعة',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded),
          ],
        ),
      ),
    );
  }
}

/// Checks the required permissions, with Arabic explanations, before the alarm
/// is switched on.
Future<void> _handleAlarmToggle(
  BuildContext context,
  AppController controller,
  bool enabled,
) async {
  if (!enabled) {
    await controller.setAlarmEnabled(false);
    return;
  }

  if (controller.settings.location == null) {
    await showLocationSheet(context);
    if (!context.mounted || controller.settings.location == null) return;
  }

  final granted = await showAlarmPermissionSheet(context);
  if (!context.mounted) return;
  if (granted) {
    await controller.setAlarmEnabled(true);
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text(
        'لم يتم تفعيل المنبّه لأن بعض الصلاحيات الأساسية غير ممنوحة. يمكنك منحها من «الصلاحيات والتشخيص».',
      ),
    ),
  );
}
