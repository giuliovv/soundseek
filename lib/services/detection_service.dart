import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../models/detected_object.dart' as model;

/// Abstract interface for detection services (extensibility for future models).
abstract class DetectionServiceInterface {
  Future<void> initialize();
  Future<List<model.DetectedObject>> processImage(CameraImage image, int rotation);
  void dispose();
}

/// TFLite based object detection service using SSD MobileNet.
class MLKitDetectionService implements DetectionServiceInterface {
  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isInitialized = false;
  int _nextTrackingId = 0;

  // Model input size (SSD MobileNet expects 300x300)
  static const int inputSize = 300;
  static const double confidenceThreshold = 0.5;

  // Cache for tracking IDs to maintain consistency across frames
  final Map<String, int> _labelTrackingIds = {};

  @override
  Future<void> initialize() async {
    print('DEBUG: initialize() called, _isInitialized=$_isInitialized');
    if (_isInitialized) return;

    try {
      // Load the model
      print('DEBUG: Loading model from assets...');
      final modelPath = await _getAssetPath('assets/ml/ssd_mobilenet_v1_coco.tflite');
      print('DEBUG: Model path: $modelPath');

      final modelFile = File(modelPath);
      print('DEBUG: Model file exists: ${modelFile.existsSync()}, size: ${modelFile.existsSync() ? modelFile.lengthSync() : 0}');

      _interpreter = Interpreter.fromFile(modelFile);
      print('DEBUG: Interpreter created');

      // Log input/output tensor info
      print('DEBUG: Input tensors: ${_interpreter!.getInputTensors()}');
      print('DEBUG: Output tensors: ${_interpreter!.getOutputTensors()}');

      // Load labels
      final labelsData = await rootBundle.loadString('assets/ml/coco_labels.txt');
      _labels = labelsData.split('\n').where((l) => l.isNotEmpty).toList();

      _isInitialized = true;
      print('DEBUG: TFLite interpreter initialized, ${_labels.length} labels loaded');
      print('DEBUG: First 5 labels: ${_labels.take(5).toList()}');
    } catch (e, stack) {
      print('ERROR: Failed to initialize TFLite: $e');
      print('Stack: $stack');
      rethrow;
    }
  }

  /// Copy asset to a file path accessible by TFLite.
  Future<String> _getAssetPath(String assetPath) async {
    final appDir = await getApplicationSupportDirectory();
    final file = File(path.join(appDir.path, path.basename(assetPath)));

    if (!await file.exists()) {
      final byteData = await rootBundle.load(assetPath);
      await file.writeAsBytes(
        byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
      );
    }

    return file.path;
  }

  static int _frameCount = 0;

  @override
  Future<List<model.DetectedObject>> processImage(
    CameraImage image,
    int rotation,
  ) async {
    _frameCount++;

    if (!_isInitialized || _interpreter == null) {
      if (_frameCount % 100 == 1) {
        print('DEBUG: Not initialized - isInitialized=$_isInitialized, interpreter=${_interpreter != null}');
      }
      return [];
    }

    try {
      // Convert camera image to RGB
      final rgbImage = _convertCameraImage(image, rotation);
      if (rgbImage == null) {
        if (_frameCount % 100 == 1) {
          print('DEBUG: Image conversion failed for format ${image.format.group}');
        }
        return [];
      }

      // Resize to model input size
      final resized = img.copyResize(rgbImage, width: inputSize, height: inputSize);

      // Prepare input tensor [1, 300, 300, 3]
      final input = _imageToByteList(resized);

      // Prepare output tensors
      // SSD MobileNet outputs (this model has 20 detections max):
      // 0: locations [1, 20, 4] - bounding boxes (top, left, bottom, right)
      // 1: classes [1, 20] - class indices
      // 2: scores [1, 20] - confidence scores
      // 3: numDetections [1] - number of valid detections
      final outputLocations = List.generate(1, (_) => List.generate(20, (_) => List.filled(4, 0.0)));
      final outputClasses = List.generate(1, (_) => List.filled(20, 0.0));
      final outputScores = List.generate(1, (_) => List.filled(20, 0.0));
      final numDetections = List.filled(1, 0.0);

      final outputs = {
        0: outputLocations,
        1: outputClasses,
        2: outputScores,
        3: numDetections,
      };

      // Run inference
      _interpreter!.runForMultipleInputs([input], outputs);

      // Log raw outputs periodically
      if (_frameCount % 30 == 1) {
        print('DEBUG: Frame $_frameCount - numDetections=${numDetections[0]}, scores=${outputScores[0].take(3).toList()}');
      }

      // Parse results
      return _parseDetections(
        outputLocations[0],
        outputClasses[0],
        outputScores[0],
        numDetections[0].toInt(),
      );
    } catch (e, stack) {
      print('Detection error: $e');
      print('Stack: $stack');
      return [];
    }
  }

  /// Convert CameraImage to img.Image (RGB format).
  img.Image? _convertCameraImage(CameraImage cameraImage, int rotation) {
    try {
      // Handle YUV420 and NV21 formats (Android)
      if (cameraImage.format.group == ImageFormatGroup.yuv420 ||
          cameraImage.format.group == ImageFormatGroup.nv21) {
        return _convertYUV420ToImage(cameraImage, rotation);
      }
      // Handle BGRA format (iOS)
      else if (cameraImage.format.group == ImageFormatGroup.bgra8888) {
        return _convertBGRA8888ToImage(cameraImage, rotation);
      }
      print('DEBUG: Unsupported image format: ${cameraImage.format.group}');
      return null;
    } catch (e) {
      print('Image conversion error: $e');
      return null;
    }
  }

  img.Image _convertYUV420ToImage(CameraImage cameraImage, int rotation) {
    final width = cameraImage.width;
    final height = cameraImage.height;
    final numPlanes = cameraImage.planes.length;

    if (_frameCount % 100 == 1) {
      print('DEBUG: Converting image: ${width}x$height, $numPlanes planes, format=${cameraImage.format.group}');
      for (int i = 0; i < numPlanes; i++) {
        print('DEBUG:   Plane $i: ${cameraImage.planes[i].bytes.length} bytes, bytesPerRow=${cameraImage.planes[i].bytesPerRow}');
      }
    }

    final yPlane = cameraImage.planes[0];
    final image = img.Image(width: width, height: height);

    // NV21 format: Y plane followed by interleaved VU plane
    // YUV420: Y plane, U plane, V plane (separate)
    // Some devices pack all data in one plane

    if (numPlanes == 1) {
      // All data in one plane: Y followed by interleaved VU
      final bytes = yPlane.bytes;
      final uvOffset = width * height;

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final yIndex = y * width + x;
          final uvIndex = uvOffset + (y ~/ 2) * width + (x ~/ 2) * 2;

          final yValue = bytes[yIndex];
          final vValue = (uvIndex < bytes.length) ? bytes[uvIndex] : 128;
          final uValue = (uvIndex + 1 < bytes.length) ? bytes[uvIndex + 1] : 128;

          // YUV to RGB conversion
          int r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
          int g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128)).round().clamp(0, 255);
          int b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

          image.setPixelRgb(x, y, r, g, b);
        }
      }
    } else if (numPlanes == 2) {
      // NV21: planes[0] = Y, planes[1] = interleaved VU
      final vuPlane = cameraImage.planes[1];

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final yIndex = y * yPlane.bytesPerRow + x;
          final vuIndex = (y ~/ 2) * vuPlane.bytesPerRow + (x ~/ 2) * 2;

          final yValue = yPlane.bytes[yIndex];
          final vValue = vuPlane.bytes[vuIndex];
          final uValue = vuPlane.bytes[vuIndex + 1];

          // YUV to RGB conversion
          int r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
          int g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128)).round().clamp(0, 255);
          int b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

          image.setPixelRgb(x, y, r, g, b);
        }
      }
    } else {
      // YUV420 / I420: separate U and V planes
      final uPlane = cameraImage.planes[1];
      final vPlane = cameraImage.planes[2];

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final yIndex = y * yPlane.bytesPerRow + x;
          final uvIndex = (y ~/ 2) * uPlane.bytesPerRow + (x ~/ 2);

          final yValue = yPlane.bytes[yIndex];
          final uValue = uPlane.bytes[uvIndex];
          final vValue = vPlane.bytes[uvIndex];

          // YUV to RGB conversion
          int r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
          int g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128)).round().clamp(0, 255);
          int b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

          image.setPixelRgb(x, y, r, g, b);
        }
      }
    }

    // Apply rotation if needed
    return _rotateImage(image, rotation);
  }

  img.Image _convertBGRA8888ToImage(CameraImage cameraImage, int rotation) {
    final bytes = cameraImage.planes[0].bytes;
    final width = cameraImage.width;
    final height = cameraImage.height;

    final image = img.Image(width: width, height: height);

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final index = (y * width + x) * 4;
        final b = bytes[index];
        final g = bytes[index + 1];
        final r = bytes[index + 2];
        image.setPixelRgb(x, y, r, g, b);
      }
    }

    return _rotateImage(image, rotation);
  }

  img.Image _rotateImage(img.Image image, int rotation) {
    switch (rotation) {
      case 90:
        return img.copyRotate(image, angle: 90);
      case 180:
        return img.copyRotate(image, angle: 180);
      case 270:
        return img.copyRotate(image, angle: 270);
      default:
        return image;
    }
  }

  /// Convert image to input tensor format.
  Uint8List _imageToByteList(img.Image image) {
    final bytes = Uint8List(1 * inputSize * inputSize * 3);
    int index = 0;

    for (int y = 0; y < inputSize; y++) {
      for (int x = 0; x < inputSize; x++) {
        final pixel = image.getPixel(x, y);
        bytes[index++] = pixel.r.toInt();
        bytes[index++] = pixel.g.toInt();
        bytes[index++] = pixel.b.toInt();
      }
    }

    return bytes;
  }

  /// Parse detection outputs into DetectedObject list.
  List<model.DetectedObject> _parseDetections(
    List<List<double>> locations,
    List<double> classes,
    List<double> scores,
    int numDetections,
  ) {
    final results = <model.DetectedObject>[];

    for (int i = 0; i < numDetections && i < 20; i++) {
      final score = scores[i];
      if (score < confidenceThreshold) continue;

      final classIndex = classes[i].toInt();
      if (classIndex < 0 || classIndex >= _labels.length) continue;

      final labelText = _labels[classIndex];

      // Skip if not a household object
      final soundName = model.getSoundForLabel(labelText);
      if (soundName == null) continue;

      // Bounding box: [top, left, bottom, right] normalized 0-1
      final top = locations[i][0];
      final left = locations[i][1];
      final bottom = locations[i][2];
      final right = locations[i][3];

      final centerX = (left + right) / 2;
      final centerY = (top + bottom) / 2;
      final width = right - left;
      final height = bottom - top;

      final trackingId = _getTrackingId(labelText);

      results.add(model.DetectedObject(
        label: labelText,
        confidence: score,
        centerX: centerX.clamp(0.0, 1.0),
        centerY: centerY.clamp(0.0, 1.0),
        width: width.clamp(0.0, 1.0),
        height: height.clamp(0.0, 1.0),
        trackingId: trackingId,
      ));

      print('DEBUG: Detected $labelText (${(score * 100).toStringAsFixed(1)}%) at ($centerX, $centerY)');
    }

    return results;
  }

  /// Get a consistent tracking ID for a label.
  int _getTrackingId(String label) {
    return _labelTrackingIds.putIfAbsent(label, () => _nextTrackingId++);
  }

  @override
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}
