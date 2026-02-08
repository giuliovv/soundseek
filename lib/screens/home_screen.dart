import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/detected_object.dart';
import '../providers/detection_provider.dart';
import '../providers/filter_provider.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  bool _hasPermission = false;
  bool _showSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _requestPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final notifier = ref.read(detectionProvider.notifier);
    if (state == AppLifecycleState.paused) {
      notifier.stop();
    } else if (state == AppLifecycleState.resumed && _hasPermission) {
      notifier.start();
    }
  }

  Future<void> _requestPermissions() async {
    final status = await Permission.camera.request();
    if (status.isGranted) {
      setState(() => _hasPermission = true);
      await _initializeDetection();
    } else {
      setState(() => _hasPermission = false);
    }
  }

  Future<void> _initializeDetection() async {
    final notifier = ref.read(detectionProvider.notifier);
    await notifier.initialize();
    await notifier.start();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(detectionProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Camera preview or placeholder
            if (!_hasPermission)
              _buildPermissionRequest()
            else if (state.error != null)
              _buildError(state.error!)
            else if (!state.isInitialized)
              _buildLoading()
            else
              _buildCameraPreview(state),

            // Detected objects overlay
            if (state.isInitialized && state.detectedObjects.isNotEmpty)
              _buildDetectionOverlay(state),

            // Status bar at bottom
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildStatusBar(state),
            ),

            // Settings button (top-right)
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: Icon(
                  _showSettings ? Icons.close : Icons.settings,
                  color: Colors.white,
                  size: 32,
                ),
                onPressed: () => setState(() => _showSettings = !_showSettings),
              ),
            ),

            // Settings panel overlay
            if (_showSettings) _buildSettingsPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsPanel() {
    final selectedFilter = ref.watch(filterProvider);

    return Positioned(
      top: 56,
      right: 8,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Looking for:',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButton<String>(
              value: selectedFilter,
              dropdownColor: Colors.grey[900],
              style: const TextStyle(color: Colors.white, fontSize: 16),
              underline: Container(
                height: 1,
                color: Colors.white54,
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: filterNone,
                  child: Text('Nothing (off)'),
                ),
                const DropdownMenuItem<String>(
                  value: filterAll,
                  child: Text('All objects'),
                ),
                ...allSoundTypes.map((soundType) => DropdownMenuItem<String>(
                      value: soundType,
                      child: Text(soundTypeDisplayNames[soundType] ?? soundType),
                    )),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref.read(filterProvider.notifier).selectObject(value);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionRequest() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.camera_alt_outlined,
              size: 80,
              color: Colors.white54,
            ),
            const SizedBox(height: 24),
            const Text(
              'Camera Permission Required',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            const Text(
              'This app needs camera access to detect objects and provide spatial audio guidance.',
              style: TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _requestPermissions,
              child: const Text('Grant Permission'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 80,
              color: Colors.red,
            ),
            const SizedBox(height: 24),
            Text(
              error,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _initializeDetection,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 24),
          Text(
            'Initializing...',
            style: TextStyle(color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraPreview(DetectionState state) {
    final controller = ref.read(detectionProvider.notifier).cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return _buildLoading();
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.previewSize!.height,
          height: controller.value.previewSize!.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _buildDetectionOverlay(DetectionState state) {
    return Positioned.fill(
      child: CustomPaint(
        painter: DetectionOverlayPainter(state.detectedObjects),
      ),
    );
  }

  Widget _buildStatusBar(DetectionState state) {
    final objectCount = state.detectedObjects.length;
    final labels = state.detectedObjects.map((o) => o.label).toSet().join(', ');

    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                state.isRunning ? Icons.visibility : Icons.visibility_off,
                color: state.isRunning ? Colors.green : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                state.isRunning ? 'Scanning' : 'Paused',
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(width: 16),
              Text(
                '$objectCount object${objectCount == 1 ? '' : 's'} detected',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
          if (labels.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              labels,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Painter for detection overlay (shows bounding boxes).
class DetectionOverlayPainter extends CustomPainter {
  final List<dynamic> objects;

  DetectionOverlayPainter(this.objects);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
    );

    for (final obj in objects) {
      // Draw bounding box
      final left = obj.centerX * size.width - (obj.width * size.width / 2);
      final top = obj.centerY * size.height - (obj.height * size.height / 2);
      final width = obj.width * size.width;
      final height = obj.height * size.height;

      canvas.drawRect(
        Rect.fromLTWH(left, top, width, height),
        paint,
      );

      // Draw label
      textPainter.text = TextSpan(
        text: '${obj.label} (${(obj.stereoPan > 0 ? 'R' : 'L')}${obj.stereoPan.abs().toStringAsFixed(1)})',
        style: const TextStyle(
          color: Colors.green,
          backgroundColor: Colors.black54,
          fontSize: 14,
        ),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(left, top - 20));
    }
  }

  @override
  bool shouldRepaint(covariant DetectionOverlayPainter oldDelegate) {
    return oldDelegate.objects != objects;
  }
}
