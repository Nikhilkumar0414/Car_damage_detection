// presentation/screens/camera_screen.dart
// ignore_for_file: prefer_const_constructors, use_key_in_widget_constructors, library_private_types_in_public_api, avoid_print

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import '../../core/services/ml_service.dart';
import '../widgets/damage_overlay.dart';

class CameraScreen extends StatefulWidget {
  final bool mlInitialized;

  const CameraScreen({super.key, this.mlInitialized = false});

  @override
  _CameraScreenState createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  late List<CameraDescription> cameras;
  CameraController? controller;
  bool isDetecting = false;
  bool isInitialized = false;
  bool hasError = false;
  String errorMessage = '';
  bool isCapturing = false;
  
  // Tracking camera states for better feedback
  bool isFlashOn = false;
  bool isFocusing = false;
  
  Map<String, dynamic> detectionResult = {
    'hasDamage': false,
    'damageType': 'None',
    'confidence': 0.0,
    'boundingBoxes': <Map<String, dynamic>>[]
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (controller == null || !controller!.value.isInitialized) return;
    
    if (state == AppLifecycleState.inactive) {
      controller?.stopImageStream();
      _showSnackBar('Camera paused');
    } else if (state == AppLifecycleState.resumed) {
      _resumeCamera();
      _showSnackBar('Camera resumed');
    }
  }

  void _showSnackBar(String message) {
    if (mounted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _initializeCamera() async {
    try {
      cameras = await availableCameras();
      
      if (cameras.isEmpty) {
        setState(() {
          hasError = true;
          errorMessage = 'No cameras available on this device';
        });
        return;
      }
      
      controller = CameraController(
        cameras[0],
        ResolutionPreset.medium, 
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      
      await controller!.initialize();
      
      // Start image stream for analysis
      await _startImageStream();

      if (mounted) {
        setState(() {
          isInitialized = true;
        });
        _showSnackBar('Camera ready');
      }
    } catch (e) {
      print('Error initializing camera: $e');
      if (mounted) {
        setState(() {
          hasError = true;
          errorMessage = 'Failed to initialize camera: ${e.toString()}';
        });
      }
    }
  }
  
  Future<void> _startImageStream() async {
    if (controller == null || !controller!.value.isInitialized) return;
    
    await controller!.startImageStream((CameraImage image) {
      if (!isDetecting) {
        isDetecting = true;
        _detectDamage(image).then((_) {
          // Add a small delay to reduce CPU usage
          Future.delayed(Duration(milliseconds: 100), () {
            isDetecting = false;
          });
        }).catchError((error) {
          print('Error during detection: $error');
          isDetecting = false;
        });
      }
    });
  }
  
  Future<void> _resumeCamera() async {
    if (controller == null) return;
    
    try {
      await controller!.initialize();
      await _startImageStream();
      if (mounted) setState(() {});
    } catch (e) {
      print('Error resuming camera: $e');
      _showSnackBar('Failed to resume camera');
    }
  }

  void _toggleFlash() async {
    try {
      final flashMode = isFlashOn ? FlashMode.off : FlashMode.torch;
      await controller!.setFlashMode(flashMode);
      setState(() {
        isFlashOn = !isFlashOn;
      });
      _showSnackBar(isFlashOn ? 'Flash turned on' : 'Flash turned off');
    } catch (e) {
      print('Error toggling flash: $e');
      _showSnackBar('Failed to toggle flash');
    }
  }

  void _focusCamera(TapDownDetails details) async {
    if (controller == null || !controller!.value.isInitialized) return;

    final screenSize = MediaQuery.of(context).size;
    final x = details.localPosition.dx / screenSize.width;
    final y = details.localPosition.dy / screenSize.height;

    setState(() {
      isFocusing = true;
    });

    try {
      await controller!.setFocusPoint(Offset(x, y));
      await controller!.setExposurePoint(Offset(x, y));
      
      // Show visual feedback that lasts for a moment
      await Future.delayed(Duration(milliseconds: 500));
    } catch (e) {
      print('Error focusing camera: $e');
    } finally {
      if (mounted) {
        setState(() {
          isFocusing = false;
        });
      }
    }
  }

  Future<void> _detectDamage(CameraImage image) async {
    // Only attempt detection if ML is initialized
    if (!widget.mlInitialized) {
      if (mounted) {
        setState(() {
          detectionResult = {
            'hasDamage': false,
            'damageType': 'ML not available',
            'confidence': 0.0,
            'boundingBoxes': <Map<String, dynamic>>[]
          };
        });
      }
      return;
    }
    
    try {
      final result = await MLService.instance.detectDamage(image);
      if (mounted) {
        setState(() {
          detectionResult = result;
          hasError = false;
        });
      }
    } catch (e) {
      print('Error during damage detection: $e');
      if (mounted) {
        setState(() {
          hasError = true;
          errorMessage = 'Detection error: ${e.toString()}';
        });
      }
    }
  }

  Future<void> _capturePicture() async {
    if (isCapturing) return;

    setState(() {
      isCapturing = true;
    });

    try {
      // Visual feedback that we're taking a picture
      _showSnackBar('Capturing image...');
      
      // Stop image stream before taking picture
      await controller!.stopImageStream();
      await Future.delayed(Duration(milliseconds: 200)); 
      
      // Take picture
      final image = await controller!.takePicture();
      
      _showSnackBar('Image captured successfully');

      // Navigate back with results
      // ignore: use_build_context_synchronously
      Navigator.pop(context, {
        'imagePath': image.path,
        'detectionResult': detectionResult,
      });
    } catch (e) {
      print('Error taking picture: $e');
      _showSnackBar('Failed to capture image');
      
      // Restart image stream if error occurs
      await _startImageStream();
      setState(() {
        isCapturing = false;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller?.stopImageStream();
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isInitialized || controller == null || !controller!.value.isInitialized) {
      return _buildLoadingOrErrorScreen();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Car Damage Detection'),
        actions: [
          // ML status indicator
          if (!widget.mlInitialized)
            Tooltip(
              message: 'ML Service not initialized',
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Icon(Icons.warning_amber, color: Colors.orange),
              ),
            ),
          // Flash toggle
          IconButton(
            icon: Icon(
              isFlashOn ? Icons.flash_on : Icons.flash_off,
              color: isFlashOn ? Colors.amber : Colors.white,
            ),
            tooltip: isFlashOn ? 'Turn flash off' : 'Turn flash on',
            onPressed: _toggleFlash,
          ),
        ],
      ),
      body: Stack(
        children: [
          // Camera preview with tap to focus
          GestureDetector(
            onTapDown: _focusCamera,
            child: Stack(
              children: [
                CameraPreview(controller!),
                // Focus animation indicator
                if (isFocusing)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: 300),
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 2),
                            borderRadius: BorderRadius.circular(40),
                          ),
                          child: Icon(Icons.center_focus_strong, color: Colors.white, size: 30),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // User guide overlay - appears when no damage is detected
          if (!hasError && !detectionResult['hasDamage'] && detectionResult['boundingBoxes']?.isEmpty)
            Positioned.fill(
              child: Center(
                child: Container(
                  padding: EdgeInsets.all(16),
                  margin: EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.center_focus_weak, color: Colors.white, size: 50),
                      SizedBox(height: 16),
                      Text(
                        'Point camera at car damage',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Keep the camera steady and ensure good lighting',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Error banner if needed
          if (hasError)
            Container(
              color: Colors.red.withOpacity(0.7),
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: Colors.white),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage,
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.refresh, color: Colors.white),
                    onPressed: () {
                      setState(() {
                        hasError = false;
                      });
                      _initializeCamera();
                    },
                  ),
                ],
              ),
            ),

          // ML not available warning
          if (!widget.mlInitialized)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.orange.withOpacity(0.7),
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: Colors.white),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ML Service not initialized - Detection disabled',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Activity indicator when detecting
          if (isDetecting && !hasError)
            Positioned(
              top: 60,
              right: 16,
              child: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16, 
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Analyzing',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),

          // Damage overlay
          if (!hasError && detectionResult['boundingBoxes'] != null && 
              detectionResult['boundingBoxes'].isNotEmpty)
            DamageOverlay(detectionResult: detectionResult),

          // Detection info panel with improved visuals
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.black54,
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Status indicator with color coding
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: detectionResult['hasDamage'] ? Colors.red : Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        detectionResult['hasDamage'] 
                            ? 'Damage Detected!'
                            : 'No damage detected',
                        style: TextStyle(
                          color: Colors.white, 
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  // Show more details when damage is detected
                  if (detectionResult['hasDamage']) ...[
                    Text(
                      'Type: ${detectionResult['damageType']}',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          'Confidence: ',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                        Expanded(
                          child: Stack(
                            children: [
                              Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  color: Colors.grey[700],
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: detectionResult['confidence'],
                                child: Container(
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: _getConfidenceColor(detectionResult['confidence']),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 8),
                        Text(
                          '${(detectionResult['confidence'] * 100).toStringAsFixed(1)}%',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                  ],
                  SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Damage areas: ${detectionResult['boundingBoxes']?.length ?? 0}',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      if (detectionResult['hasDamage'])
                        Text(
                          'Tap to capture image',
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _buildCaptureButton(),
    );
  }

  Color _getConfidenceColor(double confidence) {
    if (confidence < 0.5) return Colors.red;
    if (confidence < 0.7) return Colors.orange;
    if (confidence < 0.9) return Colors.yellow;
    return Colors.green;
  }

  Widget _buildCaptureButton() {
    return Stack(
      alignment: Alignment.center,
      children: [
        FloatingActionButton(
          backgroundColor: detectionResult['hasDamage'] ? Colors.red : Colors.blue,
          child: isCapturing 
              ? CircularProgressIndicator(color: Colors.white)
              : Icon(Icons.camera_alt),
          tooltip: 'Capture image',
          onPressed: isCapturing ? null : _capturePicture,
        ),
        // Ripple animation when damage is detected
        if (detectionResult['hasDamage'] && !isCapturing)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 1.0, end: 1.2),
            duration: Duration(milliseconds: 1000),
            curve: Curves.easeInOut,
            builder: (context, value, child) {
              return Container(
                width: 65 * value,
                height: 65 * value,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.3 * (2.0 - value)),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildLoadingOrErrorScreen() {
    return Scaffold(
      appBar: AppBar(title: Text('Car Damage Detection')),
      body: Center(
        child: hasError 
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, color: Colors.red, size: 60),
                  SizedBox(height: 16),
                  Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      errorMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        hasError = false;
                        isInitialized = false;
                      });
                      _initializeCamera();
                    },
                    icon: Icon(Icons.refresh),
                    label: Text('Retry'),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 24),
                  Text(
                    'Initializing camera...',
                    style: TextStyle(fontSize: 16),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Please wait a moment',
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                ],
              ),
      ),
    );
  }
}