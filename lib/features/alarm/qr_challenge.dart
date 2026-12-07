import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../services/qr_matching.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

class QrChallenge extends StatefulWidget {
  const QrChallenge({
    super.key,
    required this.targetPayload,
    required this.onSolved,
    required this.onFallback,
  });

  final String? targetPayload;
  final VoidCallback onSolved;
  final VoidCallback onFallback;

  @override
  State<QrChallenge> createState() => _QrChallengeState();
}

class _QrChallengeState extends State<QrChallenge> with WidgetsBindingObserver {
  late final MobileScannerController _controller;
  Timer? _fallbackTimer;
  DateTime? _lastErrorAt;
  bool _solved = false;
  bool _showFallback = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      autoStart: false,
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode],
    );
    WidgetsBinding.instance.addObserver(this);
    if (widget.targetPayload == null) {
      _error = 'لم يتم حفظ رمز QR مستهدف. يمكنك المتابعة بأمان.';
      _showFallback = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
    _fallbackTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && !_solved) setState(() => _showFallback = true);
    });
  }

  Future<void> _start() async {
    if (!mounted || _solved || widget.targetPayload == null) return;
    try {
      await _controller.start();
    } on MobileScannerException catch (error) {
      if (!mounted || _solved) return;
      setState(() {
        _error = error.errorCode == MobileScannerErrorCode.permissionDenied
            ? 'صلاحية الكاميرا مرفوضة. افتح الإعدادات أو تابع بأمان.'
            : 'تعذّر تشغيل الكاميرا على هذا الجهاز.';
        _showFallback = true;
      });
    } on Object {
      if (!mounted || _solved) return;
      setState(() {
        _error = 'تعذّر تشغيل الكاميرا.';
        _showFallback = true;
      });
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_solved || widget.targetPayload == null) return;
    for (final barcode in capture.barcodes) {
      final scanned = barcode.rawValue?.trim();
      if (scanned == null || scanned.isEmpty) continue;
      if (qrPayloadsMatch(scanned, widget.targetPayload)) {
        _solved = true;
        _fallbackTimer?.cancel();
        unawaited(_controller.stop());
        widget.onSolved();
        return;
      }
      final now = DateTime.now();
      if (_lastErrorAt == null ||
          now.difference(_lastErrorAt!) > const Duration(milliseconds: 800)) {
        _lastErrorAt = now;
        setState(() => _error = 'الرمز غير مطابق. ابحث عن الرمز المحفوظ.');
      }
    }
  }

  Future<void> _confirmFallback() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('المتابعة دون مسح الرمز؟'),
        content: const Text(
          'الكاميرا أو الرمز المستهدف غير متاح. يمكنك إيقاف المنبّه بأمان، وسيُسجّل البديل محلياً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('محاولة مرة أخرى'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('متابعة بأمان'),
          ),
        ],
      ),
    );
    if (confirmed == true) widget.onFallback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(_start());
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_controller.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fallbackTimer?.cancel();
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 310,
            child: widget.targetPayload == null
                ? _CameraMessage(
                    message: _error!,
                    onOpenSettings: context
                        .read<AppController>()
                        .openAppSettings,
                  )
                : MobileScanner(
                    controller: _controller,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => _CameraMessage(
                      message:
                          _error ??
                          'تعذّر تشغيل الكاميرا أو أن الصلاحية مرفوضة.',
                      onOpenSettings: context
                          .read<AppController>()
                          .openAppSettings,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        if (_error != null)
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppTheme.seed, fontWeight: FontWeight.w600),
            key: const ValueKey('qr-error'),
          )
        else
          const Text(
            'امسح الرمز الموضوع في وجهتك. المطابقة دقيقة بعد إزالة المسافات الطرفية.',
            textAlign: TextAlign.center,
          ),
        if (_showFallback) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _confirmFallback,
            icon: const Icon(Icons.health_and_safety_outlined),
            label: const Text('المتابعة بأمان'),
          ),
        ],
      ],
    );
  }
}

class _CameraMessage extends StatelessWidget {
  const _CameraMessage({required this.message, required this.onOpenSettings});

  final String message;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFE8ECE8),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, size: 40),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onOpenSettings,
                child: const Text('فتح الإعدادات'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
