import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../platform/app_task_controller.dart';
import '../theme/app_colors.dart';
import 'code_details.dart';
import 'multi_code_overlay.dart';
import 'scan_history.dart';
import 'scan_history_page.dart';
import 'scan_result_launcher.dart';
import 'scan_target.dart';
import 'shared_image_receiver.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  static const Duration _scanDecisionDelay = Duration(milliseconds: 500);

  final MobileScannerController _controller = MobileScannerController(
    cameraResolution: const Size(1920, 1080),
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    returnImage: true,
  );
  final ImagePicker _imagePicker = ImagePicker();
  final ScanResultLauncher _launcher = const ScanResultLauncher();
  final SharedImageReceiver _sharedImageReceiver = SharedImageReceiver();
  late final Future<ScanHistoryRepository> _historyRepository;
  final Map<String, DetectedCodeTarget> _bufferedTargets =
      <String, DetectedCodeTarget>{};

  Timer? _scanDecisionTimer;
  bool _handlingResult = false;
  bool _cameraSuspended = false;
  bool _historyOpen = false;
  bool _launchingExternalApp = false;
  bool _pickingGalleryImage = false;
  bool _torchEnabled = false;
  CameraLensType _selectedLens = CameraLensType.any;
  Set<CameraLensType> _supportedLenses = const <CameraLensType>{};
  List<DetectedCodeTarget>? _pendingTargets;
  DetectedCodeTarget? _confirmationTarget;
  List<ScanHistoryEntry> _scanHistory = const <ScanHistoryEntry>[];
  Uint8List? _frozenImage;
  Size _frozenCaptureSize = Size.zero;
  Uint8List? _bufferedImage;
  Size _bufferedCaptureSize = Size.zero;
  int _bestBufferedFrameTargetCount = 0;

  @override
  void initState() {
    super.initState();
    _historyRepository = ScanHistoryRepository.create();
    WidgetsBinding.instance.addObserver(this);
    _sharedImageReceiver.listen(_scanSharedImage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadSupportedLenses());
      unawaited(_loadScanHistory());
      unawaited(_consumeInitialSharedImage());
    });
  }

  Future<void> _consumeInitialSharedImage() async {
    final path = await _sharedImageReceiver.takeInitialImage();
    if (path != null && mounted) {
      await _scanSharedImage(path);
    }
  }

  Future<void> _loadScanHistory() async {
    final repository = await _historyRepository;
    final history = await repository.loadAndPrune();
    if (mounted) {
      setState(() => _scanHistory = history);
    }
  }

  Future<void> _recordScan(String value) async {
    final repository = await _historyRepository;
    final history = await repository.add(value);
    if (mounted) {
      setState(() => _scanHistory = history);
    }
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
        _clearDetectionBuffer();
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
        } else if (!_pickingGalleryImage &&
            !_handlingResult &&
            _pendingTargets == null) {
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
      _confirmationTarget = null;
      _frozenImage = null;
      _frozenCaptureSize = Size.zero;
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

  void _handleDetection(BarcodeCapture capture) {
    if (_handlingResult || capture.barcodes.isEmpty) return;

    var foundNewValue = false;
    var frameTargetCount = 0;
    final seenValues = <String>{};
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty && seenValues.add(value)) {
        frameTargetCount++;
        foundNewValue |= !_bufferedTargets.containsKey(value);
        _bufferedTargets[value] = DetectedCodeTarget(
          target: resolveScanTarget(value),
          corners: barcode.corners,
        );
      }
    }
    if (frameTargetCount == 0) return;

    if (frameTargetCount >= _bestBufferedFrameTargetCount) {
      _bestBufferedFrameTargetCount = frameTargetCount;
      _bufferedImage = capture.image;
      _bufferedCaptureSize = capture.size;
    }

    if (foundNewValue) {
      _scanDecisionTimer?.cancel();
      _scanDecisionTimer = Timer(
        _scanDecisionDelay,
        () => unawaited(_finalizeBufferedDetection()),
      );
    }
  }

  Future<void> _finalizeBufferedDetection() async {
    _scanDecisionTimer = null;
    if (!mounted || _handlingResult || _bufferedTargets.isEmpty) return;

    final targets = _bufferedTargets.values.take(4).toList(growable: false);
    final frozenImage = _bufferedImage;
    final captureSize = _bufferedCaptureSize;
    _clearDetectionBuffer();

    if (targets.length == 1) {
      _handlingResult = true;
      setState(() {
        _confirmationTarget = targets.single;
        _frozenImage = frozenImage;
        _frozenCaptureSize = captureSize;
      });
      await _controller.stop();
      await Future<void>.delayed(ScanConfirmationDot.animationDuration);
      if (!mounted) return;

      _handlingResult = false;
      setState(() => _confirmationTarget = null);
      await _openValue(targets.single.target.rawValue);
      return;
    }

    _handlingResult = true;
    HapticFeedback.mediumImpact();
    setState(() {
      _pendingTargets = targets;
      _frozenImage = frozenImage;
      _frozenCaptureSize = captureSize;
    });
    await _controller.stop();
  }

  void _clearDetectionBuffer() {
    _scanDecisionTimer?.cancel();
    _scanDecisionTimer = null;
    _bufferedTargets.clear();
    _bufferedImage = null;
    _bufferedCaptureSize = Size.zero;
    _bestBufferedFrameTargetCount = 0;
  }

  Future<void> _openValue(String value) async {
    if (_handlingResult) return;

    _handlingResult = true;
    HapticFeedback.mediumImpact();
    await _controller.stop();
    // Authenticator codes contain account secrets; keep them out of history.
    if (!isSecretPayload(value)) await _recordScan(value);
    if (!mounted) return;

    final target = resolveScanTarget(value);
    if (target.opensSheet) {
      await _showResultSheet(target);
    } else {
      await _launchValue(value);
    }
  }

  Future<void> _launchValue(String value) =>
      _runExternal(() => _launcher.open(value), value);

  /// Hands off to another app and closes the scanner; on failure explains why
  /// and returns to scanning. [value] is copied unless it holds a secret.
  Future<void> _runExternal(
    Future<LaunchOutcome> Function() launch,
    String value,
  ) async {
    _launchingExternalApp = true;
    final outcome = await launch();
    if (!mounted) return;

    if (outcome == LaunchOutcome.failed) {
      _launchingExternalApp = false;
      final secret = isSecretPayload(value);
      if (!secret && value.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: value));
      }
      if (!mounted) return;
      final message =
          isPasskeyPayload(value)
              ? '未找到通行密钥服务，请确认已安装 Google Play 服务'
              : isAuthenticatorPayload(value)
              ? '未找到验证器 App，请先安装 Microsoft Authenticator 等'
              : secret || value.isEmpty
              ? '无法打开目标应用'
              : '无法打开目标应用，已复制扫码内容';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      await _resetAndResumeScanning();
      return;
    }

    await AppTaskController.finish();
  }

  Future<void> _showResultSheet(ScanTarget target) async {
    final value = target.rawValue;
    Future<void> copy(String text, String message) async {
      await Clipboard.setData(ClipboardData(text: text));
      _showMessage(message);
      await _resetAndResumeScanning();
    }

    Future<void> openWeb(Uri uri) =>
        _runExternal(() => _launcher.openWeb(uri), uri.toString());
    Future<void> search(ProductStore store) =>
        _runExternal(() => _launcher.searchProduct(store, value), value);

    final (
      String title,
      List<DetailRow> rows,
      List<_SheetAction> actions,
    ) = switch (target.destination) {
      ScanDestination.product => (
        '商品条码',
        <DetailRow>[DetailRow('条码', value)],
        <_SheetAction>[
          _SheetAction('淘宝', () => search(ProductStore.taobao)),
          _SheetAction('京东', () => search(ProductStore.jd)),
          _SheetAction('谷歌', () => search(ProductStore.google)),
        ],
      ),
      ScanDestination.boardingPass => (
        '登机牌',
        parseBoardingPass(value)!.rows,
        <_SheetAction>[
          _SheetAction(
            '复制订座记录',
            () => copy(parseBoardingPass(value)!.bookingReference, '已复制订座记录'),
          ),
        ],
      ),
      ScanDestination.invoice => (
        parseInvoice(value)!.kind,
        parseInvoice(value)!.rows,
        <_SheetAction>[
          _SheetAction(
            '去查验',
            () => openWeb(Uri.https('inv-veri.chinatax.gov.cn', '/')),
          ),
          _SheetAction(
            '复制发票号码',
            () => copy(parseInvoice(value)!.number, '已复制发票号码'),
          ),
        ],
      ),
      ScanDestination.esim => (
        'eSIM 激活码',
        parseEsim(value)!.rows,
        <_SheetAction>[
          _SheetAction(
            '打开 SIM 设置',
            () => _runExternal(_launcher.openSimSettings, ''),
          ),
          // The full LPA string is what "enter code manually" screens expect.
          _SheetAction('复制激活码', () => copy(value, '已复制 eSIM 激活码')),
        ],
      ),
      _ => (
        '扫码内容',
        const <DetailRow>[],
        <_SheetAction>[
          _SheetAction('用支付宝打开', () => _launchValue(value)),
          if (looksLikeTrackingNumber(value))
            _SheetAction(
              '查快递',
              () => openWeb(
                Uri.https('m.kuaidi100.com', '/result.jsp', <String, String>{
                  'nu': value,
                }),
              ),
            ),
          _SheetAction('复制', () => copy(value, '已复制扫码内容')),
        ],
      ),
    };

    final index = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder:
          (BuildContext context) => _ResultSheet(
            title: title,
            rows: rows,
            text: rows.isEmpty ? value : null,
            actions: actions.map((action) => action.label).toList(),
          ),
    );
    if (!mounted) return;

    if (index == null) {
      await _resetAndResumeScanning();
    } else {
      await actions[index].run();
    }
  }

  Future<void> _resetAndResumeScanning() async {
    if (!mounted) return;

    _handlingResult = false;
    setState(() {
      _pendingTargets = null;
      _confirmationTarget = null;
      _frozenImage = null;
      _frozenCaptureSize = Size.zero;
    });
    await _resumeCamera();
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
      _frozenCaptureSize = Size.zero;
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
    _clearDetectionBuffer();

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

  Future<void> _scanGalleryImage() async {
    if (_handlingResult) return;

    _handlingResult = true;
    _pickingGalleryImage = true;
    _clearDetectionBuffer();
    try {
      await _controller.stop();
    } on MobileScannerException {
      // The camera can already be stopped during a lifecycle transition.
    }

    XFile? image;
    try {
      image = await _imagePicker.pickImage(source: ImageSource.gallery);
    } on PlatformException {
      _showMessage('无法打开图库');
    } finally {
      _pickingGalleryImage = false;
    }
    if (!mounted) return;

    if (image == null) {
      _handlingResult = false;
      await _resumeCamera();
      return;
    }

    await _analyzeImage(image.path);
  }

  Future<void> _scanSharedImage(String path) async {
    if (!mounted) {
      await _sharedImageReceiver.release(path);
      return;
    }
    if (_handlingResult) {
      await _sharedImageReceiver.release(path);
      _showMessage('请先完成当前扫码');
      return;
    }

    if (_historyOpen) {
      Navigator.of(context).pop();
      await Future<void>.delayed(Duration.zero);
    }

    _handlingResult = true;
    _clearDetectionBuffer();
    try {
      await _controller.stop();
    } on MobileScannerException {
      // The camera can already be stopped during a lifecycle transition.
    }

    try {
      await _analyzeImage(path);
    } finally {
      await _sharedImageReceiver.release(path);
    }
  }

  Future<void> _analyzeImage(String path) async {
    BarcodeCapture? capture;
    try {
      capture = await _controller.analyzeImage(path);
    } on MobileScannerBarcodeException {
      // Handled below as an image without a readable QR code.
    }
    if (!mounted) return;

    final targets = <ScanTarget>[];
    final seenValues = <String>{};
    for (final barcode in capture?.barcodes ?? const <Barcode>[]) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty && seenValues.add(value)) {
        targets.add(resolveScanTarget(value));
      }
    }

    if (targets.isEmpty) {
      _handlingResult = false;
      _showMessage('图片中未识别到二维码');
      await _resumeCamera();
      return;
    }

    if (targets.length == 1) {
      _handlingResult = false;
      await _openValue(targets.single.rawValue);
      return;
    }

    final selected = await showModalBottomSheet<ScanTarget>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => _GalleryCodePicker(targets: targets),
    );
    if (!mounted) return;

    _handlingResult = false;
    if (selected != null) {
      await _openValue(selected.rawValue);
    } else {
      await _resumeCamera();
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
    _clearDetectionBuffer();
    _sharedImageReceiver.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: _pendingTargets == null,
      onPopInvokedWithResult: (bool didPop, void result) {
        if (!didPop && _pendingTargets != null) {
          unawaited(_dismissPendingTargets());
        }
      },
      child: Scaffold(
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
            if (_historyOpen) const ColoredBox(color: Colors.black),
            if (_frozenImage case final frozenImage?)
              Positioned.fill(
                child: Image.memory(
                  frozenImage,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            if (_pendingTargets case final pendingTargets?)
              MultiCodeOverlay(
                targets: pendingTargets,
                captureSize: _frozenCaptureSize,
                onSelected: _openPendingTarget,
                onCancel: _dismissPendingTargets,
              )
            else ...<Widget>[
              const _ScannerShade(),
              if (_confirmationTarget == null &&
                  _frozenImage == null &&
                  !_historyOpen)
                ValueListenableBuilder<MobileScannerState>(
                  valueListenable: _controller,
                  builder:
                      (
                        BuildContext context,
                        MobileScannerState state,
                        Widget? child,
                      ) => state.isRunning ? child! : const SizedBox.shrink(),
                  child: const _ScanLine(),
                ),
              if (_confirmationTarget case final confirmationTarget?)
                ScanConfirmationDot(
                  target: confirmationTarget,
                  captureSize: _frozenCaptureSize,
                ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: Column(
                    children: <Widget>[
                      _buildHistoryAction(),
                      const Spacer(),
                      _buildControls(),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryAction() {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: _controlSurfaceDecoration(shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: 52,
          child: IconButton(
            tooltip: '扫描历史',
            style: IconButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _openScanHistory,
            icon: const Icon(Icons.history_rounded, size: 22),
          ),
        ),
      ),
    );
  }

  Future<void> _openScanHistory() async {
    _clearDetectionBuffer();
    setState(() => _historyOpen = true);
    try {
      await _controller.stop();
    } on MobileScannerException {
      // The camera may already be stopped while QR choices are displayed.
    }
    if (!mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder:
            (BuildContext context) => ScanHistoryPage(entries: _scanHistory),
      ),
    );

    if (mounted && !_handlingResult && _pendingTargets == null) {
      await _resumeCamera();
    }
    if (mounted) {
      setState(() => _historyOpen = false);
    }
  }

  Widget _buildControls() {
    return ValueListenableBuilder<MobileScannerState>(
      valueListenable: _controller,
      builder: (BuildContext context, MobileScannerState state, Widget? _) {
        return _ScannerControls(
          torchEnabled: _torchEnabled,
          selectedLens: _selectedLens,
          zoomRatio: state.zoomRatio,
          x3Available: _supportedLenses.contains(CameraLensType.x3),
          x6Available: _supportedLenses.contains(CameraLensType.x6),
          onToggleTorch: _toggleTorch,
          onPickGallery: _scanGalleryImage,
          onSelectedLens: _selectLens,
        );
      },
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

class _GalleryCodePicker extends StatelessWidget {
  const _GalleryCodePicker({required this.targets});

  final List<ScanTarget> targets;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                '图片中检测到多个二维码',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: targets.length,
                separatorBuilder:
                    (BuildContext context, int index) =>
                        const Divider(height: 1),
                itemBuilder: (BuildContext context, int index) {
                  final target = targets[index];
                  return ListTile(
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(target.actionLabel),
                    subtitle: Text(
                      target.rawValue,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.north_east_rounded),
                    onTap: () => Navigator.pop(context, target),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetAction {
  const _SheetAction(this.label, this.run);

  final String label;
  final Future<void> Function() run;
}

/// Shows a code's details (or raw text) with up to three actions; pops with
/// the index of the chosen action. The last action is the primary one.
class _ResultSheet extends StatelessWidget {
  const _ResultSheet({
    required this.title,
    required this.rows,
    required this.text,
    required this.actions,
  });

  final String title;
  final List<DetailRow> rows;
  final String? text;
  final List<String> actions;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                child:
                    text != null
                        ? SelectableText(
                          text!,
                          style: const TextStyle(height: 1.4),
                        )
                        : Column(
                          children: <Widget>[
                            for (final row in rows)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    SizedBox(
                                      width: 96,
                                      child: Text(
                                        row.label,
                                        style: TextStyle(color: muted),
                                      ),
                                    ),
                                    Expanded(
                                      child: SelectableText(
                                        row.value,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                for (final (index, label) in actions.indexed) ...<Widget>[
                  if (index > 0) const SizedBox(width: 12),
                  Expanded(
                    child:
                        index == actions.length - 1
                            ? FilledButton(
                              onPressed: () => Navigator.pop(context, index),
                              child: Text(label),
                            )
                            : OutlinedButton(
                              onPressed: () => Navigator.pop(context, index),
                              child: Text(label),
                            ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerControls extends StatelessWidget {
  const _ScannerControls({
    required this.torchEnabled,
    required this.selectedLens,
    required this.zoomRatio,
    required this.x3Available,
    required this.x6Available,
    required this.onToggleTorch,
    required this.onPickGallery,
    required this.onSelectedLens,
  });

  final bool torchEnabled;
  final CameraLensType selectedLens;

  /// Zoom applied on top of the selected lens, e.g. by automatic zoom.
  final double zoomRatio;
  final bool x3Available;
  final bool x6Available;
  final VoidCallback onToggleTorch;
  final VoidCallback onPickGallery;
  final ValueChanged<CameraLensType> onSelectedLens;

  /// Shows the effective magnification on the selected lens button, so an
  /// automatic zoom reads as e.g. ×1.8 instead of a stale ×1.
  String _lensLabel(CameraLensType lens, int baseZoom) {
    if (lens != selectedLens || zoomRatio < 1.05) return '×$baseZoom';
    final zoom = baseZoom * zoomRatio;
    final text = zoom >= 10 ? zoom.round().toString() : zoom.toStringAsFixed(1);
    return '×${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: _controlSurfaceDecoration(
        borderRadius: BorderRadius.circular(31),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ControlButton(
            tooltip: '补光',
            icon:
                torchEnabled
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_on_outlined,
            selected: torchEnabled,
            onPressed: onToggleTorch,
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: _lensLabel(CameraLensType.any, 1),
            selected: selectedLens == CameraLensType.any,
            onPressed: () => onSelectedLens(CameraLensType.any),
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: _lensLabel(CameraLensType.x3, 3),
            selected: selectedLens == CameraLensType.x3,
            enabled: x3Available,
            onPressed: () => onSelectedLens(CameraLensType.x3),
          ),
          const SizedBox(width: 4),
          _ControlButton(
            label: _lensLabel(CameraLensType.x6, 6),
            selected: selectedLens == CameraLensType.x6,
            enabled: x6Available,
            onPressed: () => onSelectedLens(CameraLensType.x6),
          ),
          const SizedBox(width: 4),
          _ControlButton(
            tooltip: '从图库扫码',
            icon: Icons.photo_library_outlined,
            selected: false,
            onPressed: onPickGallery,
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
            color: selected ? AppColors.brand : Colors.transparent,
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
        Path()..addRRect(
          RRect.fromRectAndRadius(frame, const Radius.circular(_frameRadius)),
        );
    final shadePath =
        Path()
          ..addRect(Offset.zero & size)
          ..addPath(framePath, Offset.zero)
          ..fillType = PathFillType.evenOdd;

    canvas.drawPath(shadePath, Paint()..color = const Color(0x73000000));

    final cornerPaint =
        Paint()
          ..color = AppColors.brand
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
    const cornerLength = 22.0;
    const radius = _frameRadius;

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

const double _frameRadius = 28;

/// Shared surface for the floating controls, so every control reads as one set.
BoxDecoration _controlSurfaceDecoration({
  BoxShape shape = BoxShape.rectangle,
  BorderRadius? borderRadius,
}) {
  return BoxDecoration(
    color: const Color(0xFF151310).withValues(alpha: 0.82),
    shape: shape,
    borderRadius: borderRadius,
    border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    boxShadow: const <BoxShadow>[
      BoxShadow(
        color: Color(0x52000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
  );
}

/// A soft brand-colored band sweeping down the scan frame while the camera is live.
class _ScanLine extends StatefulWidget {
  const _ScanLine();

  @override
  State<_ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<_ScanLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _ScanLinePainter(_animation)),
    );
  }
}

class _ScanLinePainter extends CustomPainter {
  _ScanLinePainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _scannerFrameFor(size).deflate(6);
    final t = Curves.easeInOut.transform(progress.value);
    // Fade in at the top and out at the bottom so the loop has no hard cut.
    final opacity = (math.min(t, 1 - t) * 6).clamp(0.0, 1.0);
    if (opacity == 0) return;

    final lineY = frame.top + frame.height * t;
    const bandHeight = 64.0;

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(frame, const Radius.circular(_frameRadius - 6)),
    );

    final band = Rect.fromLTRB(
      frame.left,
      lineY - bandHeight,
      frame.right,
      lineY,
    );
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.brand.withValues(alpha: 0),
            AppColors.brand.withValues(alpha: 0.22 * opacity),
          ],
        ).createShader(band),
    );

    final line = Rect.fromLTRB(frame.left, lineY - 1, frame.right, lineY + 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(line, const Radius.circular(1)),
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            AppColors.brand.withValues(alpha: 0),
            AppColors.brand.withValues(alpha: opacity),
            AppColors.brand.withValues(alpha: 0),
          ],
        ).createShader(line),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScanLinePainter oldDelegate) => false;
}

Rect _scannerFrameFor(Size size) {
  final frameSize = (size.width * 0.72).clamp(240.0, 330.0);
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height * 0.43),
    width: frameSize,
    height: frameSize,
  );
}
