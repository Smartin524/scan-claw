import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'scan_result_launcher.dart';
import 'scan_target.dart';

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
    returnImage: true,
  );
  final ScanResultLauncher _launcher = const ScanResultLauncher();

  bool _handlingResult = false;
  bool _cameraSuspended = false;
  bool _launchingExternalApp = false;
  bool _torchEnabled = false;
  CameraLensType _selectedLens = CameraLensType.any;
  Set<CameraLensType> _supportedLenses = const <CameraLensType>{};
  List<ScanTarget>? _pendingTargets;
  Uint8List? _frozenImage;
  String? _lastValue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadSupportedLenses());
    });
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
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (!_cameraSuspended) {
          _cameraSuspended = true;
          unawaited(_controller.stop());
        }
        return;
      case AppLifecycleState.resumed:
        if (!_cameraSuspended) return;
        _cameraSuspended = false;

        if (_launchingExternalApp) {
          _launchingExternalApp = false;
          unawaited(_resumeAfterExternalApp());
        } else if (_pendingTargets == null) {
          unawaited(_resumeCamera());
        }
        return;
      case AppLifecycleState.detached:
        return;
    }
  }

  Future<void> _resumeAfterExternalApp() async {
    // Give the user time to move the phone away from the previous QR code.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;

    _handlingResult = false;
    setState(() {
      _pendingTargets = null;
      _frozenImage = null;
    });
    await _resumeCamera();
  }

  Future<void> _resumeCamera() async {
    if (!mounted || _pendingTargets != null) return;

    try {
      await _startSelectedCamera();
    } on MobileScannerException {
      // The preview's errorBuilder reports camera failures to the user.
    }
  }

  Future<void> _handleDetection(BarcodeCapture capture) async {
    if (_handlingResult || capture.barcodes.isEmpty) return;

    final values = <String>[];
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty && !values.contains(value)) {
        values.add(value);
      }
    }
    if (values.isEmpty) return;

    if (values.length > 1) {
      _handlingResult = true;
      HapticFeedback.mediumImpact();
      setState(() {
        _pendingTargets = values
            .take(2)
            .map(resolveScanTarget)
            .toList(growable: false);
        _frozenImage = capture.image;
      });
      await _controller.stop();
      return;
    }

    await _openValue(values.single);
  }

  Future<void> _openValue(String value) async {
    if (_handlingResult) return;

    _handlingResult = true;
    _lastValue = value;
    HapticFeedback.mediumImpact();
    await _controller.stop();

    _launchingExternalApp = true;
    final outcome = await _launcher.open(value);
    if (!mounted) return;

    if (outcome == LaunchOutcome.failed) {
      _launchingExternalApp = false;
      _handlingResult = false;
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      setState(() {
        _pendingTargets = null;
        _frozenImage = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开目标应用，已复制扫码内容')));
      await _startSelectedCamera();
    }
  }

  Future<void> _openPendingTarget(ScanTarget target) async {
    if (_pendingTargets == null) return;

    setState(() => _pendingTargets = null);
    _handlingResult = false;
    await _openValue(target.rawValue);
  }

  Future<void> _dismissPendingTargets() async {
    if (_pendingTargets == null) return;

    _handlingResult = false;
    setState(() {
      _pendingTargets = null;
      _frozenImage = null;
    });
    try {
      await _startSelectedCamera();
    } on MobileScannerException {
      // The preview's errorBuilder reports camera failures to the user.
    }
  }

  Future<void> _startSelectedCamera() {
    return _controller.start(
      cameraDirection: CameraFacing.back,
      cameraLensType: _selectedLens,
    );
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
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              return MobileScanner(
                controller: _controller,
                onDetect: _handleDetection,
                scanWindow: _scannerFrameFor(constraints.biggest),
                tapToFocus: true,
                errorBuilder: _buildCameraError,
              );
            },
          ),
          if (_frozenImage case final frozenImage?)
            Positioned.fill(
              child: Image.memory(
                frozenImage,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          const _ScannerShade(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                children: <Widget>[
                  _buildCopyAction(),
                  const Spacer(),
                  if (_pendingTargets case final pendingTargets?)
                    ScanChoicePanel(
                      targets: pendingTargets,
                      onSelected: _openPendingTarget,
                      onCancel: _dismissPendingTargets,
                    )
                  else
                    _buildControls(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCopyAction() {
    return Align(
      alignment: Alignment.centerRight,
      child: AnimatedOpacity(
        opacity: _lastValue == null ? 0 : 1,
        duration: const Duration(milliseconds: 180),
        child: IgnorePointer(
          ignoring: _lastValue == null,
          child: IconButton.filledTonal(
            tooltip: '复制上次结果',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _lastValue!));
              _showMessage('已复制上次扫码结果');
            },
            icon: const Icon(Icons.content_copy_rounded, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    return _ScannerControls(
      torchEnabled: _torchEnabled,
      selectedLens: _selectedLens,
      x3Available: _supportedLenses.contains(CameraLensType.x3),
      x6Available: _supportedLenses.contains(CameraLensType.x6),
      onToggleTorch: _toggleTorch,
      onSelectedLens: _selectLens,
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

class ScanChoicePanel extends StatelessWidget {
  const ScanChoicePanel({
    required this.targets,
    required this.onSelected,
    required this.onCancel,
    super.key,
  });

  final List<ScanTarget> targets;
  final ValueChanged<ScanTarget> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF151310).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            '检测到两个二维码',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < targets.length; index++) ...<Widget>[
            ScanChoiceButton(
              target: targets[index],
              onPressed: () => onSelected(targets[index]),
            ),
            if (index != targets.length - 1) const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          TextButton(onPressed: onCancel, child: const Text('继续扫码')),
        ],
      ),
    );
  }
}

class ScanChoiceButton extends StatelessWidget {
  const ScanChoiceButton({
    required this.target,
    required this.onPressed,
    super.key,
  });

  final ScanTarget target;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (target.destination) {
      ScanDestination.wechat => (
        Icons.chat_bubble_rounded,
        const Color(0xFF20C05C),
      ),
      ScanDestination.alipay => (
        Icons.account_balance_wallet_rounded,
        const Color(0xFF1677FF),
      ),
      ScanDestination.chrome => (
        Icons.language_rounded,
        const Color(0xFFFF6B4A),
      ),
    };

    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '用${target.destinationLabel}打开',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      target.rawValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.56),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white.withValues(alpha: 0.45),
                size: 15,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScannerControls extends StatelessWidget {
  const _ScannerControls({
    required this.torchEnabled,
    required this.selectedLens,
    required this.x3Available,
    required this.x6Available,
    required this.onToggleTorch,
    required this.onSelectedLens,
  });

  final bool torchEnabled;
  final CameraLensType selectedLens;
  final bool x3Available;
  final bool x6Available;
  final VoidCallback onToggleTorch;
  final ValueChanged<CameraLensType> onSelectedLens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFF151310).withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(31),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x52000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ControlButton(
            tooltip: '补光',
            icon:
                torchEnabled
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_off_rounded,
            selected: torchEnabled,
            onPressed: onToggleTorch,
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: '自动',
            selected: selectedLens == CameraLensType.any,
            onPressed: () => onSelectedLens(CameraLensType.any),
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: 'x3',
            selected: selectedLens == CameraLensType.x3,
            enabled: x3Available,
            onPressed: () => onSelectedLens(CameraLensType.x3),
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: 'x6',
            selected: selectedLens == CameraLensType.x6,
            enabled: x6Available,
            onPressed: () => onSelectedLens(CameraLensType.x6),
          ),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.selected,
    required this.onPressed,
    this.label,
    this.icon,
    this.tooltip,
    this.enabled = true,
  }) : assert(label != null || icon != null);

  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.38,
      duration: const Duration(milliseconds: 160),
      child: Tooltip(
        message: tooltip ?? label ?? '',
        child: SizedBox.square(
          dimension: 52,
          child: Material(
            color: selected ? const Color(0xFFFF6B4A) : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
            child: InkWell(
              onTap: enabled ? onPressed : null,
              borderRadius: BorderRadius.circular(26),
              child: Center(
                child:
                    icon != null
                        ? Icon(icon, size: 22, color: Colors.white)
                        : Text(
                          label!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
              ),
            ),
          ),
        ),
      ),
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
    final frame = _scannerFrameFor(size);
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

Rect _scannerFrameFor(Size size) {
  final frameSize = (size.width * 0.72).clamp(240.0, 330.0);
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height * 0.43),
    width: frameSize,
    height: frameSize,
  );
}
