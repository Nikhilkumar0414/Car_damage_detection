// presentation/screens/history_screen.dart
// ignore_for_file: use_key_in_widget_constructors, prefer_const_constructors

import 'package:flutter/material.dart';

class HistoryScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Detection History'),
      ),
      body: ListView.builder(
        itemCount: 10, // Example count
        itemBuilder: (context, index) {
          return Card(
            // ignore: duplicate_ignore
            // ignore: prefer_const_constructors
            margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  width: 60,
                  height: 60,
                  color: Colors.grey[300],
                  child: Icon(Icons.car_repair),
                ),
              ),
              title: Text('Detection #${10 - index}'),
              subtitle: Text('Damage Type: ${_getDummyDamageType(index)}'),
              trailing: Text(_getDummyDate(index)),
              onTap: () {
                // Navigate to detail screen
              },
            ),
          );
        },
      ),
    );
  }

  String _getDummyDamageType(int index) {
    final types = ['Scratch', 'Dent', 'Crack', 'Broken Light', 'No Damage'];
    return types[index % types.length];
  }

  String _getDummyDate(int index) {
    final date = DateTime.now().subtract(Duration(days: index));
    return '${date.day}/${date.month}/${date.year}';
  }
}
