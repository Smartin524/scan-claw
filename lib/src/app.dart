import 'package:flutter/material.dart';

import 'scanner/scan_page.dart';

class ScanShrimpApp extends StatelessWidget {
  const ScanShrimpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '扫码虾',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF6B4A),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      home: const ScanPage(),
    );
  }
}
