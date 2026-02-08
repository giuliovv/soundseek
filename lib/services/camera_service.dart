import 'dart:async';
import 'dart:ui' show Size;
import 'package:camera/camera.dart';

/// Service to manage camera access and image streaming.
class CameraService {
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isInitialized = false;
  bool _isProcessing = false;

  final StreamController<CameraImage> _imageStreamController =
      StreamController<CameraImage>.broadcast();

  /// Stream of camera images for processing.
  Stream<CameraImage> get imageStream => _imageStreamController.stream;

  /// Whether the camera is initialized and ready.
  bool get isInitialized => _isInitialized;

  /// The camera controller (for preview widget).
  CameraController? get controller => _controller;

  /// Initialize the camera service.
  Future<void> initialize() async {
    if (_isInitialized) return;

    _cameras = await availableCameras();
    if (_cameras == null || _cameras!.isEmpty) {
      throw CameraException('NoCameras', 'No cameras available on this device');
    }

    // Use back camera for object detection
    final backCamera = _cameras!.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => _cameras!.first,
    );

    _controller = CameraController(
      backCamera,
      ResolutionPreset.medium, // Balance between quality and performance
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21, // Required for ML Kit on Android
    );

    await _controller!.initialize();
    _isInitialized = true;

    // Start streaming images
    await _startImageStream();
  }

  /// Start the camera image stream.
  Future<void> _startImageStream() async {
    if (_controller == null || !_isInitialized) return;

    await _controller!.startImageStream((CameraImage image) {
      // Throttle: only process if not already processing
      if (!_isProcessing) {
        _isProcessing = true;
        _imageStreamController.add(image);
        // Reset after a small delay to limit frame rate
        Future.delayed(const Duration(milliseconds: 100), () {
          _isProcessing = false;
        });
      }
    });
  }

  /// Pause the camera stream.
  Future<void> pause() async {
    if (_controller != null && _isInitialized) {
      await _controller!.stopImageStream();
    }
  }

  /// Resume the camera stream.
  Future<void> resume() async {
    if (_controller != null && _isInitialized) {
      await _startImageStream();
    }
  }

  /// Dispose of the camera resources.
  Future<void> dispose() async {
    await _imageStreamController.close();
    await _controller?.stopImageStream();
    await _controller?.dispose();
    _controller = null;
    _isInitialized = false;
  }

  /// Get camera preview size for coordinate mapping.
  Size? get previewSize {
    if (_controller == null || !_isInitialized) return null;
    return Size(
      _controller!.value.previewSize!.height,
      _controller!.value.previewSize!.width,
    );
  }
}
