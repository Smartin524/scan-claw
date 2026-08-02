import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'scan_target.dart';

class DetectedCodeTarget {
  const DetectedCodeTarget({required this.target, required this.corners});

  final ScanTarget target;
  final List<Offset> corners;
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
            CustomPaint(painter: _CodeOutlinePainter(mappedTargets)),
            for (final mapped in mappedTargets)
              _CodeSelectionTarget(
                mapped: mapped,
                viewportSize: viewportSize,
                onPressed: () => onSelected(mapped.detected.target),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _CancelButton(onPressed: onCancel),
                    const Spacer(),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: _MultiCodeHint(count: mappedTargets.length),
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
    const markerWidth = 108.0;
    const markerHeight = 44.0;
    final bounds = mapped.bounds;
    final stagger = mapped.index.isOdd ? 50.0 : 0.0;
    final preferredTop = bounds.top - markerHeight - 10 - stagger;
    final top =
        preferredTop >= 82
            ? preferredTop
            : (bounds.bottom + 10).clamp(82.0, viewportSize.height - 160);
    final left = (bounds.center.dx - markerWidth / 2).clamp(
      12.0,
      viewportSize.width - markerWidth - 12,
    );

    return Stack(
      children: <Widget>[
        Positioned.fromRect(
          rect: bounds.inflate(14),
          child: Semantics(
            button: true,
            label:
                '用${mapped.detected.target.destinationLabel}'
                '打开二维码 ${mapped.index + 1}',
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onPressed,
            ),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: markerWidth,
          height: markerHeight,
          child: _TargetLabel(
            target: mapped.detected.target,
            onPressed: onPressed,
          ),
        ),
      ],
    );
  }
}

class _TargetLabel extends StatelessWidget {
  const _TargetLabel({required this.target, required this.onPressed});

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
  const _CancelButton({required this.onPressed});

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

class _CodeOutlinePainter extends CustomPainter {
  const _CodeOutlinePainter(this.targets);

  final List<_MappedCodeTarget> targets;

  @override
  void paint(Canvas canvas, Size size) {
    for (final mapped in targets) {
      final color = _destinationColor(mapped.detected.target.destination);
      final path = Path()..addPolygon(mapped.corners, true);
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.16)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_CodeOutlinePainter oldDelegate) =>
      oldDelegate.targets != targets;
}

Color _destinationColor(ScanDestination destination) => switch (destination) {
  ScanDestination.wechat => const Color(0xFF24C267),
  ScanDestination.alipay => const Color(0xFF2C86FF),
  ScanDestination.chrome => const Color(0xFFFF6B4A),
};
