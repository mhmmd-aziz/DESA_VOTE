import 'package:flutter/material.dart';
import 'core/api_service.dart';
import 'core/theme.dart';
import 'features/splash/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ApiService.init(); // Inisialisasi dan deteksi IP di latar belakang
  runApp(const GeuchikApp());
}

class GeuchikApp extends StatelessWidget {
  const GeuchikApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Geuchik Election',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
    );
  }
}
