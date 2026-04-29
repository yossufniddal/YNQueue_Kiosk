import 'package:flutter/material.dart';

import 'pages/home_page.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await KioskSettings.load();
  runApp(KioskApp(settings: settings));
}

class KioskApp extends StatelessWidget {
  final KioskSettings settings;
  const KioskApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Queue Kiosk',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F172A),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      home: HomePage(settings: settings),
    );
  }
}
