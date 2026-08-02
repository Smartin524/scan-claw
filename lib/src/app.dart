import 'package:flutter/material.dart';

import 'scanner/scan_page.dart';
import 'theme/app_colors.dart';

class ScanShrimpApp extends StatelessWidget {
  const ScanShrimpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '扫码虾',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const ScanPage(),
    );
  }
}

ThemeData _buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      brightness: brightness,
    ),
    scaffoldBackgroundColor: isDark ? Colors.black : const Color(0xFFF6F8FC),
    useMaterial3: true,
  );
}
