import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/scan_history.dart';
import 'package:saomaxia/src/scanner/scan_history_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('scan history persists entries newest first', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repository = await ScanHistoryRepository.create();

    await repository.add(
      'https://first.example',
      scannedAt: DateTime(2026, 8, 2, 10),
    );
    await repository.add(
      'https://second.example',
      scannedAt: DateTime(2026, 8, 2, 11),
    );

    final reloaded = (await ScanHistoryRepository.create()).load(
      now: DateTime(2026, 8, 2, 12),
    );
    expect(reloaded.map((entry) => entry.value), <String>[
      'https://second.example',
      'https://first.example',
    ]);
  });

  test('scan history permanently prunes entries older than 90 days', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repository = await ScanHistoryRepository.create();
    final scannedAt = DateTime(2026, 1, 1, 12);

    await repository.add('https://expired.example', scannedAt: scannedAt);
    final now = scannedAt.add(const Duration(days: 91));
    final pruned = await repository.loadAndPrune(now: now);

    expect(pruned, isEmpty);
    expect(repository.load(now: now), isEmpty);
  });

  testWidgets('history page moves between pages', (tester) async {
    final entries = List<ScanHistoryEntry>.generate(
      13,
      (index) => ScanHistoryEntry(
        value: 'https://example.com/$index',
        scannedAt: DateTime(2026, 8, 2, 12, index),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: ScanHistoryPage(entries: entries),
      ),
    );

    expect(find.text('第 1 / 2 页'), findsOneWidget);
    expect(find.text('https://example.com/0'), findsOneWidget);
    expect(find.text('https://example.com/12'), findsNothing);

    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();

    expect(find.text('第 2 / 2 页'), findsOneWidget);
    expect(find.text('https://example.com/0'), findsNothing);
    expect(find.text('https://example.com/12'), findsOneWidget);
  });
}
