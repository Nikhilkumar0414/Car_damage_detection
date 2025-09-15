// presentation/screens/settings_screen.dart
// ignore_for_file: prefer_const_constructors, library_private_types_in_public_api, use_key_in_widget_constructors

import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  @override
  _SettingsScreenState createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool detectionEnabled = true;
  bool saveHistory = true;
  double confidenceThreshold = 0.1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Enable Real-time Detection'),
            subtitle: const Text('Process frames from camera in real-time'),
            value: detectionEnabled,
            onChanged: (value) {
              setState(() {
                detectionEnabled = value;
              });
            },
          ),
          SwitchListTile(
            title: const Text('Save Detection History'),
            subtitle:
                const Text('Store detection results for future reference'),
            value: saveHistory,
            onChanged: (value) {
              setState(() {
                saveHistory = value;
              });
            },
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Confidence Threshold'),
                const Text(
                  'Minimum confidence level to display detection results',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        min: 0.1,
                        max: 0.9,
                        divisions: 8,
                        value: confidenceThreshold,
                        label:
                            '${(confidenceThreshold * 100).toStringAsFixed(0)}%',
                        onChanged: (value) {
                          setState(() {
                            confidenceThreshold = value;
                          });
                        },
                      ),
                    ),
                    Text('${(confidenceThreshold * 100).toStringAsFixed(0)}%'),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            title: const Text('Model Information'),
            subtitle: const Text('PyTorch model v1.0'),
            trailing: const Icon(Icons.info_outline),
            onTap: () {
              // Show model info dialog
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Model Information'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Model: Car Damage Detection v1.0'),
                      Text('Framework: PyTorch'),
                      Text('Size: 25MB'),
                      Text('Last Updated: 01/04/2025'),
                      Text('Accuracy: 92.7%'),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
          ),
          ListTile(
            title: const Text('Reset All Settings'),
            trailing: const Icon(Icons.restore),
            onTap: () {
              // Reset settings confirmation
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Reset Settings'),
                  content: const Text(
                      'Are you sure you want to reset all settings to default?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          detectionEnabled = true;
                          saveHistory = true;
                          confidenceThreshold = 0.7;
                        });
                        Navigator.pop(context);
                      },
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
