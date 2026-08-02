import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'scan_result_launcher.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  final MobileScannerController _controller = MobileScannerController(
    cameraResolution: const Size(1920, 1080),
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
    autoZoom: true,
  );
  final ScanResultLauncher _launcher = const ScanResultLauncher();

  bool _handlingResult = false;
  bool _leftForBrowser = false;
  bool _torchEnabled = false;
  CameraLensType _selectedLens = CameraLensType.any;
  Set<CameraLensType> _supportedLenses = const <CameraLensType>{};
  String? _lastValue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadSupportedLenses());
  }

  Future<void> _loadSupportedLenses() async {
    try {
      final lenses = await _controller.getSupportedLenses(
        facing: CameraFacing.back,
      );
      if (mounted) {
        setState(() => _supportedLenses = lenses);
      }
    } on MobileScannerException {
      // Lens discovery is optional; scanning still works with the default lens.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _leftForBrowser = _handlingResult;
      unawaited(_controller.stop());
      return;
    }

    if (state == AppLifecycleState.resumed && _leftForBrowser) {
      _leftForBrowser = false;
      unawaited(_resumeAfterBrowser());
    }
  }

  Future<void> _resumeAfterBrowser() async {
    // Give the user time to move the phone away from the previous QR code.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;

    _handlingResult = false;
    try {
      await _controller.start();
    } on MobileScannerException {
      // The preview's errorBuilder reports camera failures to the user.
    }
  }

  Future<void> _handleDetection(BarcodeCapture capture) async {
    if (_handlingResult || capture.barcodes.isEmpty) return;

    final value = capture.barcodes.first.rawValue?.trim();
    if (value == null || value.isEmpty) return;

    _handlingResult = true;
    _lastValue = value;
    HapticFeedback.mediumImpact();
    await _controller.stop();

    final outcome = await _launcher.open(value);
    if (!mounted) return;

    if (outcome == LaunchOutcome.failed) {
      _handlingResult = false;
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开浏览器，已复制扫码内容')));
      await _controller.start();
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) {
        setState(() => _torchEnabled = !_torchEnabled);
      }
    } on MobileScannerException {
      _showMessage('手电筒暂不可用');
    }
  }

  Future<void> _selectLens(CameraLensType lens) async {
    if (_handlingResult || lens == _selectedLens) return;

    try {
      await _controller.switchCamera(
        SelectCamera(facingDirection: CameraFacing.back, lensType: lens),
      );
      if (mounted) {
        setState(() => _selectedLens = lens);
      }
    } on MobileScannerException {
      _showMessage('系统没有向第三方 App 开放该镜头');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MobileScanner(
            controller: _controller,
            onDetect: _handleDetection,
            tapToFocus: true,
            errorBuilder: _buildCameraError,
          ),
          const _ScannerShade(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                children: <Widget>[
                  _buildHeader(),
                  const Spacer(),
                  const Text(
                    '对准二维码',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '识别后自动用 Chrome 打开',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.68),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 22),
                  _buildControls(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFFF6B4A),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.qr_code_scanner_rounded, size: 22),
        ),
        const SizedBox(width: 11),
        const Text(
          '扫码虾',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        if (_lastValue != null)
          IconButton.filledTonal(
            tooltip: '复制上次结果',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _lastValue!));
              _showMessage('已复制上次扫码结果');
            },
            icon: const Icon(Icons.content_copy_rounded, size: 20),
          ),
      ],
    );
  }

  Widget _buildControls() {
    final hasTelephoto = _supportedLenses.contains(CameraLensType.zoom);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _RoundControl(
          icon:
              _torchEnabled
                  ? Icons.flashlight_on_rounded
                  : Icons.flashlight_off_rounded,
          label: '补光',
          selected: _torchEnabled,
          onPressed: _toggleTorch,
        ),
        const SizedBox(width: 18),
        _LensSelector(
          selectedLens: _selectedLens,
          telephotoAvailable: hasTelephoto,
          onSelected: _selectLens,
        ),
      ],
    );
  }

  Widget _buildCameraError(BuildContext context, MobileScannerException error) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.no_photography_rounded, size: 48),
              const SizedBox(height: 16),
              const Text(
                '无法使用相机',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                '请在 ColorOS 设置中允许“扫码虾”使用相机',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.65)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LensSelector extends StatelessWidget {
  const _LensSelector({
    required this.selectedLens,
    required this.telephotoAvailable,
    required this.onSelected,
  });

  final CameraLensType selectedLens;
  final bool telephotoAvailable;
  final ValueChanged<CameraLensType> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: <Widget>[
          _LensButton(
            label: '自动',
            selected: selectedLens == CameraLensType.any,
            onPressed: () => onSelected(CameraLensType.any),
          ),
          _LensButton(
            label: '长焦',
            selected: selectedLens == CameraLensType.zoom,
            enabled: telephotoAvailable,
            onPressed: () => onSelected(CameraLensType.zoom),
          ),
        ],
      ),
    );
  }
}

class _LensButton extends StatelessWidget {
  const _LensButton({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.38,
      duration: const Duration(milliseconds: 160),
      child: Material(
        color: selected ? const Color(0xFFFF6B4A) : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton.filled(
          onPressed: onPressed,
          style: IconButton.styleFrom(
            minimumSize: const Size(52, 52),
            backgroundColor:
                selected
                    ? const Color(0xFFFF6B4A)
                    : Colors.black.withValues(alpha: 0.55),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
          ),
          icon: Icon(icon),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _ScannerShade extends StatelessWidget {
  const _ScannerShade();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(child: CustomPaint(painter: _ScannerShadePainter()));
  }
}

class _ScannerShadePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final frameSize = (size.width * 0.72).clamp(240.0, 330.0);
    final frame = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.43),
      width: frameSize,
      height: frameSize,
    );
    final framePath =
        Path()
          ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(28)));
    final shadePath =
        Path()
          ..addRect(Offset.zero & size)
          ..addPath(framePath, Offset.zero)
          ..fillType = PathFillType.evenOdd;

    canvas.drawPath(shadePath, Paint()..color = Colors.black54);

    final cornerPaint =
        Paint()
          ..color = const Color(0xFFFF6B4A)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
    const cornerLength = 30.0;
    const radius = 28.0;

    final corners = <Path>[
      Path()
        ..moveTo(frame.left, frame.top + radius + cornerLength)
        ..lineTo(frame.left, frame.top + radius)
        ..quadraticBezierTo(
          frame.left,
          frame.top,
          frame.left + radius,
          frame.top,
        )
        ..lineTo(frame.left + radius + cornerLength, frame.top),
      Path()
        ..moveTo(frame.right - radius - cornerLength, frame.top)
        ..lineTo(frame.right - radius, frame.top)
        ..quadraticBezierTo(
          frame.right,
          frame.top,
          frame.right,
          frame.top + radius,
        )
        ..lineTo(frame.right, frame.top + radius + cornerLength),
      Path()
        ..moveTo(frame.right, frame.bottom - radius - cornerLength)
        ..lineTo(frame.right, frame.bottom - radius)
        ..quadraticBezierTo(
          frame.right,
          frame.bottom,
          frame.right - radius,
          frame.bottom,
        )
        ..lineTo(frame.right - radius - cornerLength, frame.bottom),
      Path()
        ..moveTo(frame.left + radius + cornerLength, frame.bottom)
        ..lineTo(frame.left + radius, frame.bottom)
        ..quadraticBezierTo(
          frame.left,
          frame.bottom,
          frame.left,
          frame.bottom - radius,
        )
        ..lineTo(frame.left, frame.bottom - radius - cornerLength),
    ];

    for (final corner in corners) {
      canvas.drawPath(corner, cornerPaint);
    }
  }

  @override
  bool shouldRepaint(_ScannerShadePainter oldDelegate) => false;
}
