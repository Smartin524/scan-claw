import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/scan_page.dart';
import 'package:saomaxia/src/scanner/scan_target.dart';

void main() {
  testWidgets('offers both detected QR codes and can resume scanning', (
    tester,
  ) async {
    ScanTarget? selected;
    var cancelled = false;
    final targets = <ScanTarget>[
      resolveScanTarget('weixin://wxpay/bizpayurl?pr=first'),
      resolveScanTarget('https://qr.alipay.com/second'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 400,
              child: ScanChoicePanel(
                targets: targets,
                onSelected: (target) => selected = target,
                onCancel: () => cancelled = true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('检测到两个二维码'), findsOneWidget);
    expect(find.text('用微信打开'), findsOneWidget);
    expect(find.text('用支付宝打开'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('用支付宝打开'));
    expect(selected?.destination, ScanDestination.alipay);

    await tester.tap(find.text('继续扫码'));
    expect(cancelled, isTrue);
  });
}
