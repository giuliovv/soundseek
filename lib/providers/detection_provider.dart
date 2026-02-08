import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/detected_object.dart';
import '../services/camera_service.dart';
import '../services/detection_service.dart';
import '../services/audio_service.dart';
import 'filter_provider.dart';

/// State for the detection system.
class DetectionState {
  final bool isInitialized;
  final bool isRunning;
  final List<DetectedObject> detectedObjects;
  final String? error;

  const DetectionState({
    this.isInitialized = false,
    this.isRunning = false,
    this.detectedObjects = const [],
    this.error,
  });

  DetectionState copyWith({
    bool? isInitialized,
    bool? isRunning,
    List<DetectedObject>? detectedObjects,
    String? error,
  }) {
    return DetectionState(
      isInitialized: isInitialized ?? this.isInitialized,
      isRunning: isRunning ?? this.isRunning,
      detectedObjects: detectedObjects ?? this.detectedObjects,
      error: error,
    );
  }
}

/// Notifier that manages the detection pipeline.
class DetectionNotifier extends StateNotifier<DetectionState> {
  final CameraService _cameraService;
  final MLKitDetectionService _detectionService;
  final AudioService _audioService;
  final Ref _ref;
  StreamSubscription<CameraImage>? _imageSubscription;

  DetectionNotifier(
    this._cameraService,
    this._detectionService,
    this._audioService,
    this._ref,
  ) : super(const DetectionState());

  /// Initialize all services.
  Future<void> initialize() async {
    try {
      await _cameraService.initialize();
      await _detectionService.initialize();
      await _audioService.initialize();

      state = state.copyWith(isInitialized: true, error: null);
    } catch (e) {
      state = state.copyWith(error: 'Failed to initialize: $e');
    }
  }

  /// Start the detection pipeline.
  Future<void> start() async {
    if (!state.isInitialized || state.isRunning) return;

    _imageSubscription = _cameraService.imageStream.listen(_processFrame);
    state = state.copyWith(isRunning: true);
  }

  /// Stop the detection pipeline.
  Future<void> stop() async {
    await _imageSubscription?.cancel();
    _imageSubscription = null;
    await _audioService.stopAll();
    state = state.copyWith(isRunning: false, detectedObjects: []);
  }

  /// Process a single camera frame.
  Future<void> _processFrame(CameraImage image) async {
    if (!state.isRunning) return;

    // Get rotation from camera
    final rotation = _cameraService.controller?.description.sensorOrientation ?? 0;

    // Detect objects
    var objects = await _detectionService.processImage(image, rotation);

    // Apply filter
    final selectedFilter = _ref.read(filterProvider);
    if (selectedFilter == filterNone) {
      // Detect nothing
      objects = [];
    } else if (selectedFilter != filterAll) {
      // Detect only the selected object type
      objects = objects
          .where((obj) => getSoundForLabel(obj.label) == selectedFilter)
          .toList();
    }
    // If filterAll, keep all objects

    // Update audio positions
    await _audioService.updateAudio(objects);

    // Update state
    state = state.copyWith(detectedObjects: objects);
  }

  /// Get the camera controller for the preview widget.
  CameraController? get cameraController => _cameraService.controller;

  @override
  void dispose() {
    stop();
    _cameraService.dispose();
    _detectionService.dispose();
    _audioService.dispose();
    super.dispose();
  }
}

// Service providers
final cameraServiceProvider = Provider<CameraService>((ref) {
  final service = CameraService();
  ref.onDispose(() => service.dispose());
  return service;
});

final detectionServiceProvider = Provider<MLKitDetectionService>((ref) {
  final service = MLKitDetectionService();
  ref.onDispose(() => service.dispose());
  return service;
});

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService();
  ref.onDispose(() => service.dispose());
  return service;
});

// Main detection provider
final detectionProvider =
    StateNotifierProvider<DetectionNotifier, DetectionState>((ref) {
  return DetectionNotifier(
    ref.watch(cameraServiceProvider),
    ref.watch(detectionServiceProvider),
    ref.watch(audioServiceProvider),
    ref,
  );
});
