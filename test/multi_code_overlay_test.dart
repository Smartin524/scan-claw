import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/multi_code_overlay.dart';
import 'package:saomaxia/src/scanner/scan_target.dart';

void main() {
  test('maps camera coordinates with the same center crop as BoxFit.cover', () {
    final mapped = mapBarcodeCornersToViewport(
      corners: const <Offset>[
        Offset(25, 25),
        Offset(75, 25),
        Offset(75, 75),
        Offset(25, 75),
      ],
      captureSize: const Size(100, 100),
      viewportSize: const Size(200, 400),
    );

    expect(mapped, const <Offset>[
      Offset(0, 100),
      Offset(200, 100),
      Offset(200, 300),
      Offset(0, 300),
    ]);
  });

  testWidgets('places labels and red dots over each detected code', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    ScanTarget? selected;
    var cancelled = false;
    final targets = <DetectedCodeTarget>[
      DetectedCodeTarget(
        target: resolveScanTarget('weixin://wxpay/bizpayurl?pr=first'),
        corners: const <Offset>[
          Offset(40, 250),
          Offset(160, 250),
          Offset(160, 370),
          Offset(40, 370),
        ],
      ),
      DetectedCodeTarget(
        target: resolveScanTarget('https://qr.alipay.com/second'),
        corners: const <Offset>[
          Offset(240, 250),
          Offset(360, 250),
          Offset(360, 370),
          Offset(240, 370),
        ],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 800,
          child: MultiCodeOverlay(
            targets: targets,
            captureSize: const Size(400, 800),
            onSelected: (target) => selected = target,
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );

    expect(find.text('微信'), findsOneWidget);
    expect(find.text('支付宝'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('code-dot-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('code-dot-1')), findsOneWidget);
    expect(find.text('已定位 2 个二维码 · 点标签打开'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final firstDot = tester.getRect(
      find.byKey(const ValueKey<String>('code-dot-0')),
    );
    final firstLabel = tester.getRect(
      find.byKey(const ValueKey<String>('code-label-0')),
    );
    final secondDot = tester.getRect(
      find.byKey(const ValueKey<String>('code-dot-1')),
    );
    final secondLabel = tester.getRect(
      find.byKey(const ValueKey<String>('code-label-1')),
    );
    expect(firstDot.top - firstLabel.bottom, moreOrLessEquals(8, epsilon: 1));
    expect(secondLabel.top - secondDot.bottom, moreOrLessEquals(8, epsilon: 1));

    final rescanCenter = tester.getCenter(
      find.byKey(const ValueKey<String>('rescan-button')),
    );
    final hintCenter = tester.getCenter(find.text('已定位 2 个二维码 · 点标签打开'));
    expect(rescanCenter.dx, moreOrLessEquals(200, epsilon: 1));
    expect(rescanCenter.dy, greaterThan(hintCenter.dy));

    await tester.tap(find.byKey(const ValueKey<String>('code-label-1')));
    expect(selected?.destination, ScanDestination.alipay);

    await tester.tap(find.text('重新扫描'));
    expect(cancelled, isTrue);
  });
}
