// main.dart
import 'package:flutter/material.dart';
import 'presentation/screens/home_screen.dart';
import 'core/services/ml_service.dart';

void main() async {
  // Ensure Flutter is initialized before calling native code
  WidgetsFlutterBinding.ensureInitialized();

  // Set up error logging
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    print('FATAL ERROR: ${details.exception}');
    print('Stack trace: ${details.stack}');
  };

  // Initialize ML Service with improved error handling
  bool mlInitialized = false;
  try {
    await MLService.instance.initialize();
    mlInitialized = true;
    print('ML Service initialized successfully');
  } catch (e) {
    print('ML Service initialization error: $e');
    // Continue with app launch even if ML fails
  }

  // Run app with initialization status
  runApp(CarDamageDetectorApp(mlInitialized: mlInitialized));
}

class CarDamageDetectorApp extends StatelessWidget {
  final bool mlInitialized;

  // Constructor with required parameter
  const CarDamageDetectorApp({super.key, required this.mlInitialized});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Car Damage Detector',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: HomeScreen(mlInitialized: mlInitialized),
    );
  }
}
