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
            for (final mapped in mappedTargets)
              _CodeSelectionTarget(
                mapped: mapped,
                viewportSize: viewportSize,
                onPressed: () => onSelected(mapped.detected.target),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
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
    const touchSize = 64.0;
    final center = Offset(
      mapped.bounds.center.dx.clamp(
        touchSize / 2 + 12,
        viewportSize.width - touchSize / 2 - 12,
      ),
      mapped.bounds.center.dy.clamp(
        touchSize / 2 + 82,
        viewportSize.height - touchSize / 2 - 150,
      ),
    );

    return Positioned(
      left: center.dx - touchSize / 2,
      top: center.dy - touchSize / 2,
      width: touchSize,
      height: touchSize,
      child: Semantics(
        key: ValueKey<String>('code-marker-${mapped.index}'),
        button: true,
        label:
            '用${mapped.detected.target.destinationLabel}'
            '打开二维码 ${mapped.index + 1}',
        child: Material(
          color: Colors.transparent,
          child: InkResponse(
            onTap: onPressed,
            radius: touchSize / 2,
            child: Center(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF4D3D),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x80000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.north_east_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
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
            '已定位 $count 个二维码 · 点红色标记打开',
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
