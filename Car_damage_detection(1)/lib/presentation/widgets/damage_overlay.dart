// presentation/widgets/damage_overlay.dart
import 'package:flutter/material.dart';

class DamageOverlay extends StatelessWidget {
  final Map<String, dynamic> detectionResult;

  const DamageOverlay({super.key, required this.detectionResult});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    // Check if boundingBoxes exists and is not empty
    if (detectionResult['boundingBoxes'] == null ||
        detectionResult['boundingBoxes'].isEmpty) {
      return const SizedBox.shrink(); // Return empty widget if no boxes
    }

    return Stack(
      children: [
        // Custom painter for drawing bounding boxes
        CustomPaint(
          size: Size(screenWidth, screenHeight),
          painter: OBBPainter(
            boxes:
                List<Map<String, dynamic>>.from(detectionResult['boundingBoxes']),
            screenWidth: screenWidth,
            screenHeight: screenHeight,
          ),
        ),
        
        // Debug information overlay (optional)
        if (detectionResult['boundingBoxes'].isNotEmpty)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Detections: ${detectionResult['boundingBoxes'].length}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

class OBBPainter extends CustomPainter {
  final List<Map<String, dynamic>> boxes;
  final double screenWidth;
  final double screenHeight;

  OBBPainter({
    required this.boxes,
    required this.screenWidth,
    required this.screenHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Create maps of colors for different damage classes
    final Map<String, Color> classColors = {
      'Scratch': Colors.red,
      'Dent': Colors.orange,
      'Crack': Colors.purple,
      'Broken Light': Colors.yellow,
      'Minor Damage': Colors.green,
      // Add more colors for other classes
    };
    
    // Default color if class not in map
    final defaultColor = Colors.blue;

    for (final box in boxes) {
      final damageClass = box['class'] ?? 'Unknown';
      final classIndex = box['class_index'] ?? -1;
      final confidence = box['confidence'] ?? 0.0;
      
      // Select color based on damage class or fall back to default
      final color = classColors[damageClass] ?? defaultColor;
      
      // Create paint style for this box
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
        
      // Create filled paint for label background
      final fillPaint = Paint()
        ..color = color.withOpacity(0.3)
        ..style = PaintingStyle.fill;

      final textStyle = TextStyle(
        color: Colors.white,
        backgroundColor: color.withOpacity(0.7),
        fontSize: 16,
        fontWeight: FontWeight.bold,
      );

      // Use corners if available for OBB, otherwise fall back to rectangle
      if (box.containsKey('corners') &&
          box['corners'] is List &&
          box['corners'].isNotEmpty) {
        List<Map<String, double>> corners =
            List<Map<String, double>>.from(box['corners']);

        // Create path for the oriented bounding box
        final path = Path();

        // Move to first corner
        path.moveTo(
            corners[0]['x']!, corners[0]['y']!);

        // Add lines to other corners
        for (int i = 1; i < corners.length; i++) {
          path.lineTo(
              corners[i]['x']!, corners[i]['y']!);
        }

        // Close the path
        path.close();

        // Draw filled path first (semi-transparent)
        canvas.drawPath(path, fillPaint);
        
        // Then draw the outline
        canvas.drawPath(path, paint);

        // Draw label at top of box
        final textSpan = TextSpan(
          text: '$damageClass ${(confidence * 100).toStringAsFixed(0)}%',
          style: textStyle,
        );

        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        );

        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(corners[0]['x']!,
              corners[0]['y']! - textPainter.height - 5),
        );
      } else if (box.containsKey('x') &&
          box.containsKey('y') &&
          box.containsKey('width') &&
          box.containsKey('height')) {
        // Fallback for regular bounding boxes
        final x = box['x'] * screenWidth;
        final y = box['y'] * screenHeight;
        final width = box['width'] * screenWidth;
        final height = box['height'] * screenHeight;

        // Calculate rectangle coordinates
        final rect = Rect.fromCenter(
          center: Offset(x, y),
          width: width,
          height: height,
        );

        // Draw filled rectangle (semi-transparent)
        canvas.drawRect(rect, fillPaint);
        
        // Draw rectangle outline
        canvas.drawRect(rect, paint);

        // Draw label
        final textSpan = TextSpan(
          text: '$damageClass ${(confidence * 100).toStringAsFixed(0)}%',
          style: textStyle,
        );

        final textPainter = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        );

        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(rect.left, rect.top - textPainter.height - 5),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}