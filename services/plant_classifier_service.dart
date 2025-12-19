import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class PlantClassifierService {
  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isInitialized = false;

  static const int inputSize = 224;

  bool get isInitialized => _isInitialized;

  Future<void> initialize() async {
    try {
      _interpreter = await Interpreter.fromAsset('modelo/plant_disease_model.tflite');

      final labelsData = await rootBundle.loadString('modelo/plant_labels.txt');
      _labels = labelsData
          .split('\n')
          .where((line) => line.isNotEmpty)
          .map((line) => line.trim())
          .toList();

      // Imprimir información del modelo para debugging
      var inputTensor = _interpreter!.getInputTensor(0);
      var outputTensor = _interpreter!.getOutputTensor(0);

      print('=== Información del Modelo de Plantas ===');
      print('Input shape: ${inputTensor.shape}');
      print('Input type: ${inputTensor.type}');
      print('Output shape: ${outputTensor.shape}');
      print('Output type: ${outputTensor.type}');
      print('Etiquetas (${_labels.length}): ${_labels.take(5).toList()}...');

      _isInitialized = true;
      print('Modelo de plantas cargado exitosamente');
    } catch (e) {
      print('Error al inicializar el modelo de plantas: $e');
      _isInitialized = false;
    }
  }

  Future<Map<String, dynamic>?> classifyImage(Uint8List imageBytes) async {
    if (!_isInitialized || _interpreter == null) {
      print('El modelo no está inicializado');
      return null;
    }

    try {
      img.Image? image = img.decodeImage(imageBytes);
      if (image == null) {
        print('No se pudo decodificar la imagen');
        return null;
      }

      // Redimensionar imagen manteniendo la relación de aspecto y haciendo crop al centro
      img.Image resizedImage = img.copyResizeCropSquare(image, size: inputSize);

      var input = _imageToByteListFloat32(resizedImage);

      var output = List.filled(1 * _labels.length, 0.0).reshape([1, _labels.length]);

      _interpreter!.run(input, output);

      List<double> probabilities = List<double>.from(output[0]);

      // Aplicar softmax si es necesario para normalizar las probabilidades
      double sum = 0.0;
      for (var prob in probabilities) {
        sum += prob;
      }

      // Si la suma no está cerca de 1, probablemente necesitamos softmax
      if ((sum - 1.0).abs() > 0.1) {
        probabilities = _softmax(probabilities);
      }

      int maxIndex = 0;
      double maxProb = probabilities[0];
      for (int i = 1; i < probabilities.length; i++) {
        if (probabilities[i] > maxProb) {
          maxProb = probabilities[i];
          maxIndex = i;
        }
      }

      String detectedDisease = maxIndex < _labels.length ? _labels[maxIndex] : 'Desconocida';
      double confidence = maxProb * 100;

      // Obtener top 3 predicciones
      List<MapEntry<String, double>> top3 = _getTop3Predictions(probabilities);

      print('=== Resultado de Clasificación de Plantas ===');
      print('Enfermedad: $detectedDisease');
      print('Confianza: ${confidence.toStringAsFixed(2)}%');
      print('Top 3:');
      for (var entry in top3) {
        print('  ${entry.key}: ${entry.value.toStringAsFixed(2)}%');
      }

      return {
        'disease': detectedDisease,
        'confidence': confidence,
        'allProbabilities': Map.fromIterables(_labels, probabilities),
        'top3': top3,
      };
    } catch (e) {
      print('Error en la clasificación: $e');
      return null;
    }
  }

  List<MapEntry<String, double>> _getTop3Predictions(List<double> probabilities) {
    List<MapEntry<String, double>> entries = [];
    for (int i = 0; i < _labels.length && i < probabilities.length; i++) {
      entries.add(MapEntry(_labels[i], probabilities[i] * 100));
    }
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries.take(3).toList();
  }

  List<double> _softmax(List<double> logits) {
    double maxLogit = logits.reduce((a, b) => a > b ? a : b);
    List<double> expValues = logits.map((x) => exp(x - maxLogit)).toList();
    double sumExp = expValues.reduce((a, b) => a + b);
    return expValues.map((x) => x / sumExp).toList();
  }

  List<List<List<List<double>>>> _imageToByteListFloat32(img.Image image) {
    var input = List.generate(
      1,
      (_) => List.generate(
        inputSize,
        (y) => List.generate(
          inputSize,
          (x) {
            var pixel = image.getPixel(x, y);
            return [
              pixel.r / 255.0,
              pixel.g / 255.0,
              pixel.b / 255.0,
            ];
          },
        ),
      ),
    );

    return input;
  }

  void dispose() {
    _interpreter?.close();
    _isInitialized = false;
  }
}
