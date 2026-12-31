import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../constants/app_assets.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_modal.dart';

class _DemoBarcodeChip {
  const _DemoBarcodeChip({required this.label, required this.barcode});

  final String label;
  final String barcode;
}

class BarcodeScannerHelper {
  BarcodeScannerHelper._();

  static const List<_DemoBarcodeChip> _demoChips = [
    _DemoBarcodeChip(label: 'زيت ذرة (قطعة)', barcode: '6221001001011'),
    _DemoBarcodeChip(label: 'زيت ذرة (كرتونة)', barcode: '6221001001019'),
    _DemoBarcodeChip(label: 'شاي ناعم (قطعة)', barcode: '6221001001035'),
    _DemoBarcodeChip(label: 'حليب 1 لتر (كرتونة)', barcode: '6221001001064'),
    _DemoBarcodeChip(label: 'أرز مصري (كود)', barcode: 'PRD-102'),
  ];

  static bool get _supportsMobileCamera => Platform.isAndroid || Platform.isIOS;

  /// Scans a barcode via mobile camera (Android/iOS) or desktop USB/manual
  /// input modal (Windows/macOS/Linux) and returns the scanned code.
  static Future<String?> scan(
    BuildContext context, {
    String title = 'مسح الباركود',
  }) {
    return showAdaptiveModal<String>(
      context: context,
      title: title,
      builder: (_) => _BarcodeScannerModalBody(
        useCamera: _supportsMobileCamera,
        demoChips: _demoChips,
      ),
    );
  }
}

class _BarcodeScannerModalBody extends StatefulWidget {
  const _BarcodeScannerModalBody({
    required this.useCamera,
    required this.demoChips,
  });

  final bool useCamera;
  final List<_DemoBarcodeChip> demoChips;

  @override
  State<_BarcodeScannerModalBody> createState() =>
      _BarcodeScannerModalBodyState();
}

class _BarcodeScannerModalBodyState extends State<_BarcodeScannerModalBody> {
  final TextEditingController _manualController = TextEditingController();
  MobileScannerController? _scannerController;
  bool _manualEntryVisible = false;
  bool _torchEnabled = false;
  bool _hasPopped = false;

  @override
  void initState() {
    super.initState();
    _manualEntryVisible = !widget.useCamera;
    if (widget.useCamera) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _manualController.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _completeScan(String rawCode, {bool fromCamera = false}) {
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty || _hasPopped) return;
    _hasPopped = true;
    if (fromCamera) {
      HapticFeedback.mediumImpact();
    }
    Navigator.of(context).pop(trimmed);
  }

  Future<void> _toggleTorch() async {
    final controller = _scannerController;
    if (controller == null) return;
    await controller.toggleTorch();
    if (mounted) {
      setState(() => _torchEnabled = !_torchEnabled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.useCamera && !_manualEntryVisible) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 250,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    onDetect: (capture) {
                      for (final barcode in capture.barcodes) {
                        final value = barcode.rawValue;
                        if (value != null && value.isNotEmpty) {
                          _completeScan(value, fromCamera: true);
                          break;
                        }
                      }
                    },
                  ),
                  const IgnorePointer(
                    child: _ScanOverlayFrame(),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Material(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(24),
                      child: IconButton(
                        onPressed: _toggleTorch,
                        tooltip: _torchEnabled ? 'إطفاء الكشاف' : 'تشغيل الكشاف',
                        icon: Icon(
                          _torchEnabled
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              setState(() => _manualEntryVisible = true);
            },
            icon: const Icon(Icons.keyboard_rounded),
            label: const Text('إدخال الكود يدوياً (في حال تلف الباركود)'),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.lightBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.lightBorder),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      AppAssets.barcodeScan,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.useCamera
                        ? 'أدخل رقم الباركود أو كود الصنف يدوياً واضغط بحث.'
                        : 'جاهز لقارئ الباركود USB (اضغط Enter للإرسال فوراً) أو أدخل الكود يدوياً.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _manualController,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: _completeScan,
            decoration: const InputDecoration(
              labelText: 'رقم الباركود أو كود الصنف',
              hintText: 'مثال: 6221001001011',
              prefixIcon: Icon(Icons.barcode_reader),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'اختبار سريع (باركودات تجريبية):',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.demoChips.map((chip) {
              return ActionChip(
                label: Text(chip.label),
                avatar: const Icon(Icons.qr_code_2_rounded, size: 16),
                onPressed: () => _completeScan(chip.barcode),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.useCamera) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() => _manualEntryVisible = false);
                    },
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('الكاميرا'),
                  ),
                ),
                const SizedBox(width: 10),
              ] else ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إلغاء'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _completeScan(_manualController.text),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('تأكيد'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ScanOverlayFrame extends StatelessWidget {
  const _ScanOverlayFrame();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScanFramePainter(
        borderColor: AppColors.primaryLight,
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  _ScanFramePainter({required this.borderColor});

  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final overlayPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.38)
      ..style = PaintingStyle.fill;

    final boxWidth = size.width * 0.72;
    final boxHeight = size.height * 0.56;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: boxWidth,
      height: boxHeight,
    );

    final backgroundPath = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(backgroundPath, overlayPaint);

    final strokePaint = Paint()
      ..color = borderColor
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(14)),
      strokePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter oldDelegate) {
    return oldDelegate.borderColor != borderColor;
  }
}
