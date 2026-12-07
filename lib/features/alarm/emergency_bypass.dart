import 'dart:async';

import 'package:material_ui/material_ui.dart';

class EmergencyBypass extends StatefulWidget {
  const EmergencyBypass({super.key, required this.onConfirmed});

  final Future<void> Function(String reason) onConfirmed;

  @override
  State<EmergencyBypass> createState() => _EmergencyBypassState();
}

class _EmergencyBypassState extends State<EmergencyBypass>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  int? _pointer;
  Offset? _origin;
  bool _holding = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
      value: 0,
    );
    _progressController.addStatusListener(_onProgressStatus);
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _completed) return;
    _completed = true;
    _holding = false;
    unawaited(_askForReason());
  }

  Future<void> _askForReason() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _ReasonSheet(),
    );
    if (reason != null) await widget.onConfirmed(reason);
    if (!mounted) return;
    _completed = false;
    _progressController.reset();
  }

  void _cancelHold() {
    if (_completed) return;
    _holding = false;
    _pointer = null;
    _origin = null;
    _progressController.reverse();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (_completed) return;
        _pointer = event.pointer;
        _origin = event.position;
        _holding = true;
        _progressController.forward();
      },
      onPointerMove: (event) {
        if (!_holding || event.pointer != _pointer) return;
        final origin = _origin;
        if (origin != null && (event.position - origin).distance > 14) {
          _cancelHold();
        }
      },
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: AnimatedBuilder(
        animation: _progressController,
        builder: (context, _) {
          final seconds = (_progressController.value * 10).ceil();
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.error.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.error.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  height: 50,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: _progressController.value,
                        strokeWidth: 3,
                        backgroundColor: scheme.error.withValues(alpha: 0.12),
                        color: scheme.error,
                      ),
                      Icon(
                        Icons.pan_tool_outlined,
                        color: scheme.error,
                        size: 22,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'عذر شرعي / ظرف طارئ',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _holding
                            ? 'استمر بالضغط… $seconds ثانية'
                            : 'اضغط باستمرار ١٠ ثوانٍ ثم اختر السبب',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ReasonSheet extends StatefulWidget {
  const _ReasonSheet();

  @override
  State<_ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<_ReasonSheet> {
  String? _reason;

  static const reasons = ['عذر شرعي', 'سفر / مرض', 'ظرف طارئ'];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'تأكيد المتابعة دون إكمال التحدّي',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'اختر السبب. سيُسجّل محلياً فقط، ولن يظهر لأي جهة أخرى.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (value) => setState(() => _reason = value),
              child: Column(
                children: [
                  for (final reason in reasons)
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      value: reason,
                      title: Text(reason),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _reason == null
                    ? null
                    : () => Navigator.of(context).pop(_reason),
                child: const Text('تأكيد وإيقاف المنبّه'),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('العودة إلى التحدّي'),
            ),
          ],
        ),
      ),
    );
  }
}
