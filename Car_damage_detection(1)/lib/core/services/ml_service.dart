// core/services/ml_service.dart
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:camera/camera.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:flutter/foundation.dart';

class MLService {
  static final MLService instance = MLService._internal();

  bool _modelLoaded = false;
  Interpreter? _interpreter;

  // Keep original model input size for the tensor
  int modelInputWidth = 640;
  int modelInputHeight = 640;
  
  // Use higher resolution for processing - improve small damage detection
  int processingWidth = 480; // Increased from 320
  int processingHeight = 480; // Increased from 320
  
  // Frame counter for skipping frames
  int _frameCounter = 0;
  final int _frameSkip = 1; // Process every 2nd frame instead of every 3rd
  
  // Lower the confidence threshold to detect more objects
  final double confThreshold = 0.03; // Decreased from 0.05

  // Getter for model loaded status
  bool get isModelLoaded => _modelLoaded;

  // Store last detection result for debugging
  Map<String, dynamic> lastResult = {
    'hasDamage': false,
    'damageType': 'No Data',
    'confidence': 0.0,
    'boundingBoxes': [],
  };

  MLService._internal();

  Future<void> initialize() async {
    try {
      // Load TFLite model
      await _loadModel();
      _modelLoaded = true;
      debugPrint('Model loaded successfully');
    } catch (e) {
      debugPrint('Model initialization error: $e');
      rethrow; // Rethrow to allow caller to handle the error
    }
  }

  Future<void> _loadModel() async {
    try {
      // Define model asset path
      const String modelPath = 'assets/model.tflite';

      // First check if the model exists by trying to load with default options
      try {
        final options = InterpreterOptions()..threads = 4;
        _interpreter = await Interpreter.fromAsset(modelPath, options: options);
      } catch (e) {
        debugPrint('Error loading model: $e');
        throw Exception(
            'Failed to load model from assets. Make sure the model file exists at $modelPath and is correctly referenced in pubspec.yaml');
      }

      // If we reach here, model loaded successfully - now verify input/output shapes
      if (_interpreter != null) {
        final inputTensor = _interpreter!.getInputTensor(0);
        final outputTensor = _interpreter!.getOutputTensor(0);

        // Get actual input dimensions from the model
        final inputShape = inputTensor.shape;
        if (inputShape.length >= 3) {
          // NHWC format: [batch, height, width, channels]
          modelInputHeight = inputShape[1];
          modelInputWidth = inputShape[2];
          debugPrint('Original model dimensions: ${modelInputWidth}x${modelInputHeight}');
        }

        debugPrint('Model input shape: ${inputTensor.shape}');
        debugPrint('Model input type: ${inputTensor.type}');
        debugPrint('Model output shape: ${outputTensor.shape}');
        debugPrint('Model output type: ${outputTensor.type}');
        debugPrint('Using model input dimensions: ${modelInputWidth}x${modelInputHeight}');
        debugPrint('Using processing dimensions: ${processingWidth}x${processingHeight}');
      } else {
        throw Exception('Interpreter is null after initialization');
      }
    } catch (e) {
      debugPrint('Model initialization error: $e');
      rethrow;
    }
  }

  // Method to check if model can process images
  Future<bool> checkModelFunctionality() async {
    if (!_modelLoaded || _interpreter == null) {
      return false;
    }

    try {
      // Create a dummy input tensor of correct shape
      final dummyInput =
          Float32List(1 * modelInputHeight * modelInputWidth * 3);
      // Fill with zeros or small random values
      for (int i = 0; i < dummyInput.length; i++) {
        dummyInput[i] = 0.1;
      }

      // Create output tensor
      final outputShape = _interpreter!.getOutputTensor(0).shape;
      final outputSize = outputShape.reduce((a, b) => a * b);
      final outputTensor = Float32List(outputSize);

      // Try a test inference
      _interpreter!.run(dummyInput, outputTensor);
      return true;
    } catch (e) {
      debugPrint('Model functionality check failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> detectDamage(CameraImage image) async {
    if (!_modelLoaded || _interpreter == null) {
      return {
        'hasDamage': false,
        'damageType': 'Model not loaded',
        'confidence': 0.0,
        'boundingBoxes': [],
      };
    }

    // Skip frames to reduce inference frequency
    _frameCounter = (_frameCounter + 1) % (_frameSkip + 1);
    if (_frameCounter != 0) {
      // Return last result when skipping frames
      return lastResult;
    }

    try {
      // Convert camera image to the format expected by the model
      final inputData = await _prepareInputData(image);

      // Run inference
      final outputData = await _runInference(inputData);

      // Process output data
      final result = _processOutputData(outputData, image.width, image.height);
      
      // Store last result for frame skipping
      lastResult = result;
      return result;
    } catch (e) {
      debugPrint('Detection error: $e');
      return {
        'hasDamage': false,
        'damageType': 'Detection error',
        'confidence': 0.0,
        'boundingBoxes': [],
      };
    }
  }

  Future<Float32List> _prepareInputData(CameraImage image) async {
    // Convert YUV/NV21 camera image to RGB
    img.Image? rgbImage = await _convertYUVtoImage(image);
    if (rgbImage == null) {
      throw Exception('Failed to convert camera image');
    }

    // Two-step resize process:
    // 1. First resize to processing dimensions
    img.Image smallerImage = img.copyResize(rgbImage,
        width: processingWidth, height: processingHeight);
    
    // 2. Then resize to model input dimensions
    img.Image resizedImage = img.copyResize(smallerImage,
        width: modelInputWidth, height: modelInputHeight);

    // Create input tensor with the proper shape [1, height, width, 3]
    var inputData = Float32List(1 * modelInputWidth * modelInputHeight * 3);

    // Normalization parameters
    // YOLOv5/v8 models typically expect values in [0,1]
    // Some models might use different normalization values
    List<double> mean = [0, 0, 0]; // No mean subtraction for YOLO
    List<double> std = [1, 1, 1]; // No std division for YOLO

    // Convert RGB to normalized tensor format
    // NHWC format (batch, height, width, channels)
    for (int h = 0; h < modelInputHeight; h++) {
      for (int w = 0; w < modelInputWidth; w++) {
        final pixel = resizedImage.getPixel(w, h);

        // Get RGB values (0-255)
        final r = pixel.r.toDouble();
        final g = pixel.g.toDouble();
        final b = pixel.b.toDouble();

        // Calculate index in the flat array for NHWC format
        // For batch=0, the formula is: (h * width + w) * channels + c
        int baseIdx = (h * modelInputWidth + w) * 3;

        // R, G, B normalized values - YOLO expects [0,1]
        inputData[baseIdx + 0] = (r / 255.0 - mean[0]) / std[0]; // R
        inputData[baseIdx + 1] = (g / 255.0 - mean[1]) / std[1]; // G
        inputData[baseIdx + 2] = (b / 255.0 - mean[2]) / std[2]; // B
      }
    }

    return inputData;
  }

  Future<img.Image?> _convertYUVtoImage(CameraImage image) async {
    try {
      // For YUV_420_888 format (common in Android)
      if (image.format.group == ImageFormatGroup.yuv420) {
        // Get image dimensions
        final width = image.width;
        final height = image.height;

        // Get plane data
        final yPlane = image.planes[0];
        final uPlane = image.planes[1];
        final vPlane = image.planes[2];

        // Create RGB image
        final rgbImage = img.Image(width: width, height: height);

        int uvRowStride = uPlane.bytesPerRow;
        int uvPixelStride = uPlane.bytesPerPixel!;

        // Convert YUV to RGB
        for (int y = 0; y < height; y++) {
          int yRowOffset = y * yPlane.bytesPerRow;
          int uvRowOffset = (y ~/ 2) * uvRowStride;

          for (int x = 0; x < width; x++) {
            final yValue = yPlane.bytes[yRowOffset + x] & 0xFF;

            // Get UV values, shared across 2x2 pixels
            final uvX = (x ~/ 2) * uvPixelStride;
            final uValue = uPlane.bytes[uvRowOffset + uvX] & 0xFF;
            final vValue = vPlane.bytes[uvRowOffset + uvX] & 0xFF;

            // Convert YUV to RGB
            int r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
            int g = (yValue - 0.344 * (uValue - 128) - 0.714 * (vValue - 128))
                .round()
                .clamp(0, 255);
            int b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

            // Set pixel in the RGB image
            rgbImage.setPixelRgba(
                x, y, r, g, b, 255); // Add alpha value of 255 for full opacity
          }
        }

        return rgbImage;
      } else {
        debugPrint('Unsupported image format: ${image.format.group}');
        return null;
      }
    } catch (e) {
      debugPrint('YUV conversion error: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _runInference(Float32List inputData) async {
    try {
      if (_interpreter == null) {
        throw Exception('Interpreter is null');
      }

      // Get the actual input and output shapes from the model
      final inputTensor = _interpreter!.getInputTensor(0);
      final outputTensor = _interpreter!.getOutputTensor(0);
      final inputShape = inputTensor.shape;
      final outputShape = outputTensor.shape;

      debugPrint(
          'Running inference with shapes - Input: $inputShape, Output: $outputShape');

      // Create properly structured input and output tensors
      List<List<List<List<double>>>> reshapedInput = List.generate(
        1, // batch size
        (_) => List.generate(
          modelInputHeight,
          (h) => List.generate(
            modelInputWidth,
            (w) => List.generate(
              3, // RGB channels
              (c) => inputData[(h * modelInputWidth + w) * 3 + c].toDouble(),
            ),
          ),
        ),
      );

      // Create a properly structured output tensor matching [1, 36, 8400]
      List<List<List<double>>> outputTensorData = List.generate(
        1, // batch size
        (_) => List.generate(
          outputShape[1], // 36
          (_) => List.generate(
            outputShape[2], // 8400
            (_) => 0.0,
          ),
        ),
      );

      // Run inference with structured input and output
      _interpreter!.run(reshapedInput, outputTensorData);

      // Process YOLO v8 output
      List<Map<String, dynamic>> detections = [];

      int numRows = outputShape[1]; // 36
      int numBoxes = outputShape[2]; // 8400
      int numClasses = numRows - 5; // 31

      debugPrint(
          'Processing output tensor: rows=$numRows, boxes=$numBoxes, classes=$numClasses');

      // Updated class names - extend to match all classes in your model (up to 31)
      // Updated to include Class 30 which seems to be detected in your logs
      List<String> classNames = [
        'Scratch', // 0
        'Dent', // 1
        'Crack', // 2
        'Broken Light', // 3
        'Broken Window', // 4
        'Flat Tire', // 5
        'Missing Part', // 6
        'Rust', // 7
        'Paint Damage', // 8
        'Side Mirror Damage', // 9
        'Door Damage', // 10
        'Bumper Damage', // 11
        'Hood Damage', // 12
        'Roof Damage', // 13
        'Trunk Damage', // 14
        'Wheel Damage', // 15
        'Taillight Damage', // 16
        'Headlight Damage', // 17
        'Grille Damage', // 18
        'Windshield Damage', // 19
        'Undercarriage Damage', // 20
        'Hail Damage', // 21
        'Flood Damage', // 22
        'Fire Damage', // 23
        'Collision Damage', // 24
        'Vandalism', // 25
        'Animal Damage', // 26
        'Weather Damage', // 27
        'Structural Damage', // 28
        'Cosmetic Damage', // 29
        'Minor Damage', // 30 - This class seems to be detected based on logs
      ];

      // Process each detection box
      for (int i = 0; i < numBoxes; i++) {
        // Get objectness score (box confidence)
        double objectness = outputTensorData[0][4][i];

        if (objectness >= confThreshold) {
          // Box coordinates (x, y, w, h) are in the first 4 rows
          double x = outputTensorData[0][0][i]; // center x
          double y = outputTensorData[0][1][i]; // center y
          double w = outputTensorData[0][2][i]; // width
          double h = outputTensorData[0][3][i]; // height

          // Find class with highest probability
          int classIndex = -1;
          double maxProb = 0.0;

          // Class probabilities start at index 5
          for (int c = 0; c < numClasses; c++) {
            double classProb = outputTensorData[0][5 + c][i];
            if (classProb > maxProb) {
              maxProb = classProb;
              classIndex = c;
            }
          }

          // Calculate final confidence
          double finalConfidence = objectness * maxProb;

          // If we have a valid class with good confidence
          if (classIndex >= 0 && finalConfidence >= confThreshold) {
            // Map class index to class name
            String className = classIndex < classNames.length
                ? classNames[classIndex]
                : 'Class $classIndex';

            // Debug info for class 30 which is detected but not showing up
            if (classIndex == 30) {
              debugPrint('Found Class 30 (Minor Damage) with confidence $finalConfidence at [$x, $y, $w, $h]');
            }

            detections.add({
              'x': x,
              'y': y,
              'width': w,
              'height': h,
              'angle': 0.0, // YOLO doesn't provide rotation
              'confidence': finalConfidence,
              'class_index': classIndex,
              'label': className
            });

            debugPrint(
                'Detected: $className ($finalConfidence) at [$x, $y, $w, $h]');
          }
        }
      }

      debugPrint('Found ${detections.length} detections');
      return detections;
    } catch (e) {
      debugPrint('Inference error: $e');
      return []; // Return empty list instead of rethrowing
    }
  }

  Map<String, dynamic> _processOutputData(
      List<Map<String, dynamic>> output, int imageWidth, int imageHeight) {
    // Process the detection output
    try {
      if (output.isEmpty) {
        return {
          'hasDamage': false,
          'damageType': 'No Damage',
          'confidence': 0.0,
          'boundingBoxes': [],
        };
      }

      List<Map<String, dynamic>> boundingBoxes = [];
      String topDamageType = 'No Damage';
      double topConfidence = 0.0;
      bool hasDamage = false;

      // Scale factors to map from model input size to original image size
      double scaleX = imageWidth / modelInputWidth;
      double scaleY = imageHeight / modelInputHeight;

      // Process each detection
      for (var detection in output) {
        // Extract values from detection
        final confidence = detection['confidence'] as double;
        final label = detection['label'] as String;
        final classIndex = detection['class_index'] as int;

        // Skip if confidence is too low (using a lower threshold here for visualization)
        if (confidence < confThreshold) continue;

        // Extract bounding box data - YOLO outputs normalized coordinates
        double centerX = detection['x'];
        double centerY = detection['y'];
        double width = detection['width'];
        double height = detection['height'];
        double angle = detection['angle'] ?? 0.0; // Default to 0 if not provided

        // Calculate pixel coordinates for the original image
        double pixelX = centerX * imageWidth;
        double pixelY = centerY * imageHeight;
        double pixelWidth = width * imageWidth;
        double pixelHeight = height * imageHeight;

        // Calculate corner points of oriented bounding box
        List<Map<String, double>> corners =
            _calculateOBBCorners(pixelX, pixelY, pixelWidth, pixelHeight, angle);

        // Track highest confidence detection
        if (confidence > topConfidence) {
          topConfidence = confidence;
          topDamageType = label;
          hasDamage = true; // Consider any detection as damage
        }

        // Add bounding box to results - keep coordinates normalized for overlay
        boundingBoxes.add({
          'x': centerX,
          'y': centerY,
          'width': width,
          'height': height,
          'angle': angle,
          'corners': corners,
          'class': label,
          'class_index': classIndex,
          'confidence': confidence,
        });
      }

      return {
        'hasDamage': hasDamage,
        'damageType': topDamageType,
        'confidence': topConfidence,
        'boundingBoxes': boundingBoxes,
      };
    } catch (e) {
      debugPrint('Output processing error: $e');
      return {
        'hasDamage': false,
        'damageType': 'Error',
        'confidence': 0.0,
        'boundingBoxes': [],
      };
    }
  }

  List<Map<String, double>> _calculateOBBCorners(double centerX, double centerY,
      double width, double height, double angle) {
    // Calculate the corners of an oriented bounding box
    double cosA = cos(angle);
    double sinA = sin(angle);

    // Half dimensions
    double w2 = width / 2;
    double h2 = height / 2;

    // Calculate corners (top-left, top-right, bottom-right, bottom-left)
    List<Map<String, double>> corners = [
      {
        'x': centerX + (-w2 * cosA - h2 * sinA),
        'y': centerY + (-w2 * sinA + h2 * cosA)
      },
      {
        'x': centerX + (w2 * cosA - h2 * sinA),
        'y': centerY + (w2 * sinA + h2 * cosA)
      },
      {
        'x': centerX + (w2 * cosA + h2 * sinA),
        'y': centerY + (w2 * sinA - h2 * cosA)
      },
      {
        'x': centerX + (-w2 * cosA + h2 * sinA),
        'y': centerY + (-w2 * sinA - h2 * cosA)
      }
    ];

    return corners;
  }

  void dispose() {
    try {
      _interpreter?.close();
      _modelLoaded = false;
    } catch (e) {
      debugPrint('Error disposing interpreter: $e');
    }
  }
}