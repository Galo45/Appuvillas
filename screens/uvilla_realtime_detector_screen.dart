import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/classifier_service.dart';

class UvillaRealtimeDetectorScreen extends StatefulWidget {
  final List<CameraDescription> cameras;

  const UvillaRealtimeDetectorScreen({super.key, required this.cameras});

  @override
  State<UvillaRealtimeDetectorScreen> createState() => _UvillaRealtimeDetectorScreenState();
}

class _UvillaRealtimeDetectorScreenState extends State<UvillaRealtimeDetectorScreen> {
  CameraController? _cameraController;
  final ClassifierService _classifierService = ClassifierService();

  bool _isModelLoading = true;
  bool _isDetecting = false;
  String _detectedDisease = '';
  double _confidence = 0.0;
  Map<String, double> _allProbabilities = {};
  Timer? _detectionTimer;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _classifierService.initialize();
    await _initializeCamera();

    setState(() {
      _isModelLoading = false;
    });

    _startContinuousDetection();
  }

  Future<void> _initializeCamera() async {
    if (widget.cameras.isEmpty) {
      print('No hay cámaras disponibles');
      return;
    }

    _cameraController = CameraController(
      widget.cameras[0],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await _cameraController!.initialize();
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      print('Error al inicializar la cámara: $e');
    }
  }

  void _startContinuousDetection() {
    _detectionTimer = Timer.periodic(const Duration(milliseconds: 2000), (timer) {
      if (!_isDetecting &&
          _cameraController != null &&
          _cameraController!.value.isInitialized &&
          _cameraController!.value.isTakingPicture == false) {
        _detectDisease();
      }
    });
  }

  Future<void> _detectDisease() async {
    if (_isDetecting || !_classifierService.isInitialized || _cameraController == null) {
      return;
    }

    setState(() {
      _isDetecting = true;
    });

    try {
      final image = await _cameraController!.takePicture();
      final imageBytes = await image.readAsBytes();

      final result = await _classifierService.classifyImage(imageBytes);

      if (result != null && mounted) {
        setState(() {
          _detectedDisease = result['disease'];
          _confidence = result['confidence'];
          _allProbabilities = Map<String, double>.from(
            result['allProbabilities'].map((key, value) => MapEntry(key, value * 100.0))
          );
        });
      }
    } catch (e) {
      print('Error en la detección: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isDetecting = false;
        });
      }
    }
  }

  Color _getConfidenceColor(double confidence) {
    if (confidence >= 70) return Colors.green;
    if (confidence >= 50) return Colors.orange;
    return Colors.red;
  }

  IconData _getDiseaseIcon(String disease) {
    switch (disease.toLowerCase()) {
      case 'antracnosis':
        return Icons.coronavirus;
      case 'mildiu polvoriento':
        return Icons.cloud;
      case 'necrosis':
        return Icons.dangerous;
      case 'minador':
        return Icons.pest_control;
      case 'clorosis':
        return Icons.water_drop;
      case 'plagas':
        return Icons.bug_report;
      default:
        return Icons.science;
    }
  }

  @override
  void dispose() {
    _detectionTimer?.cancel();
    _cameraController?.dispose();
    _classifierService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isModelLoading) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.green),
              const SizedBox(height: 20),
              Text(
                'Cargando modelo de IA...',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
        ),
      );
    }

    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text(
            'Inicializando cámara...',
            style: TextStyle(color: Colors.white, fontSize: 18),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: CameraPreview(_cameraController!),
            ),

            Positioned(
              top: 20,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    'Detector de Enfermedades',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),

            if (_isDetecting)
              Positioned(
                top: 80,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.8),
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    ),
                  ),
                ),
              ),

            if (_detectedDisease.isNotEmpty)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withOpacity(0.9),
                        Colors.black.withOpacity(0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _getConfidenceColor(_confidence).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _getConfidenceColor(_confidence),
                            width: 2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              _getDiseaseIcon(_detectedDisease),
                              size: 50,
                              color: _getConfidenceColor(_confidence),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _detectedDisease,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: _getConfidenceColor(_confidence),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${_confidence.toStringAsFixed(1)}% de confianza',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (_allProbabilities.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Todas las probabilidades:',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ..._allProbabilities.entries.map((entry) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          entry.key,
                                          style: TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: LinearProgressIndicator(
                                          value: entry.value / 100,
                                          backgroundColor: Colors.white24,
                                          valueColor: AlwaysStoppedAnimation<Color>(
                                            _getConfidenceColor(entry.value),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 50,
                                        child: Text(
                                          '${entry.value.toStringAsFixed(1)}%',
                                          style: TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
