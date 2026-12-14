import 'package:material_ui/material_ui.dart';

class EmergencyBypass extends StatefulWidget {
  const EmergencyBypass({super.key, required this.onConfirmed});

  final Future<void> Function(String reason) onConfirmed;

  @override
  State<EmergencyBypass> createState() => _EmergencyBypassState();
}

bool validExcuse(String value) {
  final letters = RegExp(r'\p{L}', unicode: true)
      .allMatches(value).map((match) => match.group(0));
  return letters.length >= 3 && letters.toSet().length > 1;
}

class _EmergencyBypassState extends State<EmergencyBypass> {
  bool _editing = false;
  bool _busy = false;
  String _reason = '';

  Future<void> _confirm() async {
    if (_busy || !validExcuse(_reason)) return;
    setState(() => _busy = true);
    try {
      await widget.onConfirmed(_reason);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      return OutlinedButton(
        onPressed: () => setState(() => _editing = true),
        child: const Text('عندي عذر'),
      );
    }
    // Keep the form on the ringing route so it disappears with this alarm.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        insetPadding: EdgeInsets.zero,
        title: const Text('عندي عذر'),
        content: TextField(
          autofocus: true,
          enabled: !_busy,
          maxLength: 240,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'اكتب سبباً واضحاً (٣ أحرف على الأقل)',
            helperText: 'يُحفظ محلياً ولا يُحتسب نجاحاً للتحدّي.',
            helperMaxLines: 2,
          ),
          onChanged: (text) => setState(() => _reason = text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => setState(() {
              _editing = false;
              _reason = '';
            }),
            child: const Text('العودة إلى التحدّي'),
          ),
          FilledButton(
            onPressed: _busy || !validExcuse(_reason) ? null : _confirm,
            child: const Text('تأكيد العذر وإيقاف المنبّه'),
          ),
        ],
      ),
    );
  }
}
