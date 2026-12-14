import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/alarm_log.dart';
import '../../state/app_controller.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppController>().reloadLogs();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final logs = controller.logs;
    final walks = logs.where((log) => log.kind == 'challenge_completed' &&
        log.messageAr.contains('الخطوات')).length;
    final excuses = logs.where((log) => log.kind == 'EXCUSED_DISMISSAL' ||
        log.kind == 'emergency_bypass').length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل المنبّه'),
        actions: [
          if (logs.isNotEmpty)
            IconButton(
              tooltip: 'مسح السجل',
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('مسح السجل؟'),
                    content: const Text('سيُحذف السجل المحلي من هذا الجهاز.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('إلغاء'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('مسح'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) await controller.clearLogs();
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: logs.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('لا توجد أحداث مسجّلة بعد.'),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: logs.length + 1,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) => index == 0
                    ? Text('في هذا السجل: نجاح المشي $walks • إيقاف بعذر $excuses')
                    : _LogTile(log: logs[index - 1]),
              ),
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.log});

  final AlarmLog log;

  @override
  Widget build(BuildContext context) {
    final isSuccess =
        log.kind == 'alarm_scheduled' ||
        log.kind == 'challenge_completed' ||
        log.kind == 'alarm_rang';
    final isProblem =
        log.kind.contains('failed') ||
        log.kind.contains('missed') ||
        log.kind.contains('missing') ||
        log.kind.contains('fallback');
    final color = isProblem
        ? Theme.of(context).colorScheme.error
        : isSuccess
        ? Theme.of(context).colorScheme.primary
        : const Color(0xFF9A762F);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_iconFor(log.kind), size: 19, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                log.messageAr,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                DateFormat('d MMM y، HH:mm', 'ar').format(log.createdAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (log.reason != null) ...[
                const SizedBox(height: 2),
                Text(
                  'السبب: ${log.reason}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  IconData _iconFor(String kind) {
    if (kind.contains('scheduled')) return Icons.alarm_on_rounded;
    if (kind.contains('completed')) return Icons.task_alt_rounded;
    if (kind == 'EXCUSED_DISMISSAL') return Icons.description_outlined;
    if (kind.contains('bypass') || kind.contains('fallback')) {
      return Icons.info_outline_rounded;
    }
    if (kind.contains('missed') || kind.contains('failed')) {
      return Icons.warning_amber_rounded;
    }
    return Icons.history_rounded;
  }
}
