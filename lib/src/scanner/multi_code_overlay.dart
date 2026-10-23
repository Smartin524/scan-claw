import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'scan_target.dart';

class DetectedCodeTarget {
  const DetectedCodeTarget({required this.target, required this.corners});

  final ScanTarget target;
  final List<Offset> corners;
}

class ScanConfirmationDot extends StatelessWidget {
  const ScanConfirmationDot({
    required this.target,
    required this.captureSize,
    super.key,
  });

  static const Duration animationDuration = Duration(milliseconds: 280);

  final DetectedCodeTarget target;
  final Size captureSize;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const dotSize = 16.0;
        final viewportSize = constraints.biggest;
        final corners = mapBarcodeCornersToViewport(
          corners: target.corners,
          captureSize: captureSize,
          viewportSize: viewportSize,
        );
        if (corners.isEmpty) return const SizedBox.shrink();

        final bounds = Rect.fromPoints(
          Offset(
            corners.map((corner) => corner.dx).reduce(math.min),
            corners.map((corner) => corner.dy).reduce(math.min),
          ),
          Offset(
            corners.map((corner) => corner.dx).reduce(math.max),
            corners.map((corner) => corner.dy).reduce(math.max),
          ),
        );
        final center = Offset(
          bounds.center.dx.clamp(dotSize / 2, viewportSize.width - dotSize / 2),
          bounds.center.dy.clamp(
            dotSize / 2,
            viewportSize.height - dotSize / 2,
          ),
        );

        return Stack(
          children: <Widget>[
            Positioned(
              left: center.dx - dotSize / 2,
              top: center.dy - dotSize / 2,
              width: dotSize,
              height: dotSize,
              child: TweenAnimationBuilder<double>(
                duration: animationDuration,
                tween: Tween<double>(begin: 0, end: 1),
                builder: (
                  BuildContext context,
                  double progress,
                  Widget? child,
                ) {
                  final opacity = math.sin(math.pi * progress).clamp(0.0, 1.0);
                  final scaleProgress = Curves.easeOutCubic.transform(
                    (progress * 1.8).clamp(0.0, 1.0),
                  );
                  return Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: 0.55 + scaleProgress * 0.65,
                      child: child,
                    ),
                  );
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.brand,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(color: Color(0xB3287CFF), blurRadius: 12),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class MultiCodeOverlay extends StatelessWidget {
  const MultiCodeOverlay({
    required this.targets,
    required this.captureSize,
    required this.onSelected,
    required this.onCancel,
    super.key,
  });

  final List<DetectedCodeTarget> targets;
  final Size captureSize;
  final ValueChanged<ScanTarget> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final viewportSize = constraints.biggest;
        final mappedTargets = <_MappedCodeTarget>[
          for (var index = 0; index < targets.length; index++)
            _MappedCodeTarget(
              index: index,
              detected: targets[index],
              corners: mapBarcodeCornersToViewport(
                corners: targets[index].corners,
                captureSize: captureSize,
                viewportSize: viewportSize,
              ),
            ),
        ].where((target) => target.corners.length >= 4).toList(growable: false);

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
            for (final mapped in mappedTargets)
              _CodeSelectionTarget(
                mapped: mapped,
                viewportSize: viewportSize,
                onPressed: () => onSelected(mapped.detected.target),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 72),
                child: Column(
                  children: <Widget>[
                    const Spacer(),
                    _MultiCodeHint(count: mappedTargets.length),
                    const SizedBox(height: 10),
                    _CancelButton(
                      key: const ValueKey<String>('rescan-button'),
                      onPressed: onCancel,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

List<Offset> mapBarcodeCornersToViewport({
  required List<Offset> corners,
  required Size captureSize,
  required Size viewportSize,
}) {
  if (corners.isEmpty || captureSize.isEmpty || viewportSize.isEmpty) {
    return const <Offset>[];
  }

  final scale = math.max(
    viewportSize.width / captureSize.width,
    viewportSize.height / captureSize.height,
  );
  final horizontalCrop = (captureSize.width * scale - viewportSize.width) / 2;
  final verticalCrop = (captureSize.height * scale - viewportSize.height) / 2;

  return <Offset>[
    for (final corner in corners)
      Offset(
        corner.dx * scale - horizontalCrop,
        corner.dy * scale - verticalCrop,
      ),
  ];
}

class _MappedCodeTarget {
  const _MappedCodeTarget({
    required this.index,
    required this.detected,
    required this.corners,
  });

  final int index;
  final DetectedCodeTarget detected;
  final List<Offset> corners;

  Rect get bounds {
    final xs = corners.map((corner) => corner.dx);
    final ys = corners.map((corner) => corner.dy);
    return Rect.fromLTRB(
      xs.reduce(math.min),
      ys.reduce(math.min),
      xs.reduce(math.max),
      ys.reduce(math.max),
    );
  }
}

class _CodeSelectionTarget extends StatelessWidget {
  const _CodeSelectionTarget({
    required this.mapped,
    required this.viewportSize,
    required this.onPressed,
  });

  final _MappedCodeTarget mapped;
  final Size viewportSize;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const labelWidth = 108.0;
    const labelHeight = 44.0;
    const dotSize = 18.0;
    final bounds = mapped.bounds;
    final dotCenter = Offset(
      bounds.center.dx.clamp(dotSize / 2, viewportSize.width - dotSize / 2),
      bounds.center.dy.clamp(dotSize / 2, viewportSize.height - dotSize / 2),
    );
    final preferredLabelTop =
        mapped.index.isEven
            ? dotCenter.dy - dotSize / 2 - 8 - labelHeight
            : dotCenter.dy + dotSize / 2 + 8;
    final labelTop = preferredLabelTop.clamp(
      82.0,
      viewportSize.height - labelHeight - 150,
    );
    final labelLeft = (dotCenter.dx - labelWidth / 2).clamp(
      12.0,
      viewportSize.width - labelWidth - 12,
    );

    return Stack(
      children: <Widget>[
        Positioned.fromRect(
          rect: bounds.inflate(14),
          child: Semantics(
            button: true,
            label:
                '${mapped.detected.target.actionLabel}'
                ' 二维码 ${mapped.index + 1}',
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onPressed,
            ),
          ),
        ),
        Positioned(
          key: ValueKey<String>('code-dot-${mapped.index}'),
          left: dotCenter.dx - dotSize / 2,
          top: dotCenter.dy - dotSize / 2,
          width: dotSize,
          height: dotSize,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFF4D3D),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const <BoxShadow>[
                  BoxShadow(color: Color(0x80000000), blurRadius: 8),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: labelLeft,
          top: labelTop,
          width: labelWidth,
          height: labelHeight,
          child: _TargetLabel(
            key: ValueKey<String>('code-label-${mapped.index}'),
            target: mapped.detected.target,
            onPressed: onPressed,
          ),
        ),
      ],
    );
  }
}

class _TargetLabel extends StatelessWidget {
  const _TargetLabel({
    required this.target,
    required this.onPressed,
    super.key,
  });

  final ScanTarget target;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = _destinationColor(target.destination);

    return Material(
      color: const Color(0xF21A1815),
      borderRadius: BorderRadius.circular(22),
      elevation: 8,
      shadowColor: Colors.black54,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 5, 10, 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: color.withValues(alpha: 0.72)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  target.destinationLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(
                Icons.north_east_rounded,
                color: Colors.white70,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelButton extends StatelessWidget {
  const _CancelButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: const Color(0xB31A1815),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const StadiumBorder(),
      ),
      icon: const Icon(Icons.close_rounded, size: 18),
      label: const Text('重新扫描', style: TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

class _MultiCodeHint extends StatelessWidget {
  const _MultiCodeHint({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xE61A1815),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.touch_app_rounded,
            color: Color(0xFFFF8064),
            size: 19,
          ),
          const SizedBox(width: 8),
          Text(
            '已定位 $count 个二维码 · 点标签打开',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

Color _destinationColor(ScanDestination destination) => switch (destination) {
  ScanDestination.wechat => const Color(0xFF24C267),
  ScanDestination.alipay => const Color(0xFF2C86FF),
  ScanDestination.web => AppColors.brand,
  ScanDestination.wifi => const Color(0xFF7C5CFF),
  ScanDestination.authenticator ||
  ScanDestination.passkey => const Color(0xFF0FA968),
  // Handed to a system app.
  ScanDestination.esim ||
  ScanDestination.contact ||
  ScanDestination.event ||
  ScanDestination.phone ||
  ScanDestination.sms ||
  ScanDestination.email ||
  ScanDestination.map => const Color(0xFF0A9DB8),
  // Shown as details in the app.
  ScanDestination.product ||
  ScanDestination.boardingPass ||
  ScanDestination.invoice => const Color(0xFFFF9500),
  ScanDestination.text => const Color(0xFF8E8E93),
};
