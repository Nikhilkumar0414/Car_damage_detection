// presentation/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'camera_screen.dart';
import 'history_screen.dart';
import 'settings_screen.dart';
import '../../core/services/ml_service.dart';

class HomeScreen extends StatelessWidget {
  final bool mlInitialized;

  const HomeScreen({super.key, this.mlInitialized = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Car Damage Detector'),
        actions: [
          // Show ML service status indicator
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: mlInitialized
                ? Icon(Icons.check_circle, color: Colors.green)
                : Icon(Icons.error_outline, color: Colors.orange),
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/car_icon.png',
              height: 150,
              errorBuilder: (context, error, stackTrace) {
                // Handle missing image error
                return Container(
                  height: 150,
                  width: 150,
                  color: Colors.grey[300],
                  child: Icon(Icons.car_repair, size: 80),
                );
              },
            ),
            SizedBox(height: 30),
            Text(
              'Detect Car Damage in Real-Time',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),

            // Show ML status warning if not initialized
            if (!mlInitialized)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Card(
                  color: Colors.orange[100],
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.warning_amber,
                                color: Colors.orange[800]),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ML Service not initialized',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange[800],
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(
                          'The app will work, but damage detection may not function correctly. Make sure the model file exists in the assets folder.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            SizedBox(height: 50),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => CameraScreen(
                      mlInitialized: mlInitialized,
                    ),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 50, vertical: 15),
              ),
              child: Text('Start Detection', style: TextStyle(fontSize: 18)),
            ),
            SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => HistoryScreen()),
                );
              },
              child: Text('View History'),
            ),

            // Add ML initialization check button
            if (!mlInitialized)
              TextButton(
                onPressed: () async {
                  try {
                    await MLService.instance.initialize();
                    bool modelOk =
                        await MLService.instance.checkModelFunctionality();

                    // Show confirmation dialog
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          modelOk
                              ? 'ML Service initialized successfully!'
                              : 'ML Service initialized but model check failed',
                          style: TextStyle(color: Colors.white),
                        ),
                        backgroundColor: modelOk ? Colors.green : Colors.orange,
                      ),
                    );

                    // Rebuild home screen to refresh ML status indicator
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            HomeScreen(mlInitialized: modelOk),
                      ),
                    );
                  } catch (e) {
                    // Show error dialog
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text('ML Initialization Failed'),
                        content: Text('Error: ${e.toString()}'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text('OK'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: Text('Retry ML Initialization'),
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.camera),
            label: 'Camera',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
        currentIndex: 0,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    CameraScreen(mlInitialized: mlInitialized),
              ),
            );
          } else if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => SettingsScreen()),
            );
          }
        },
      ),
    );
  }
}
