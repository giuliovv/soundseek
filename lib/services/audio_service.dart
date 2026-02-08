import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import '../models/detected_object.dart';

/// Service to manage spatial audio for detected objects.
class AudioService {
  final Map<String, AudioPlayer> _players = {};
  final Map<String, double> _currentPan = {};
  final Map<String, int> _lastSeenFrame = {}; // Track when each sound was last active
  int _frameCounter = 0;
  bool _isInitialized = false;

  // Smooth transition parameters
  static const double _panSmoothingFactor = 0.3;

  // Grace period: keep playing for N frames after object disappears (prevents flickering)
  static const int _gracePeriodFrames = 1;

  // Stereo amplification: multiply pan value for stronger left/right effect
  static const double _stereoAmplification = 1.5;

  /// Initialize the audio service and preload sounds.
  Future<void> initialize() async {
    if (_isInitialized) return;

    // Preload players for each sound type
    for (final soundName in _getSoundFiles()) {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setSource(AssetSource('sounds/$soundName.wav'));
      _players[soundName] = player;
      _currentPan[soundName] = 0.0;
    }

    _isInitialized = true;
  }

  /// Update audio based on currently detected objects.
  Future<void> updateAudio(List<DetectedObject> objects) async {
    if (!_isInitialized) return;

    _frameCounter++;

    // Get which sounds should be playing (pan and volume based on size/distance)
    final activeSounds = <String, ({double pan, double volume})>{};

    for (final obj in objects) {
      final soundName = getSoundForLabel(obj.label);
      if (soundName != null) {
        // If multiple objects of same type, use the one with highest confidence
        if (!activeSounds.containsKey(soundName)) {
          // Volume based on bounding box size (larger = closer = louder)
          // relativeSize ranges roughly 0.01 (far) to 0.5+ (very close)
          final volume = (obj.relativeSize * 3).clamp(0.2, 1.0);
          activeSounds[soundName] = (pan: obj.stereoPan, volume: volume);
        }
      }
    }

    // Update last seen frame for active sounds
    for (final soundName in activeSounds.keys) {
      _lastSeenFrame[soundName] = _frameCounter;
    }

    // Update each player
    for (final entry in _players.entries) {
      final soundName = entry.key;
      final player = entry.value;

      final lastSeen = _lastSeenFrame[soundName] ?? 0;
      final framesSinceLastSeen = _frameCounter - lastSeen;
      final isInGracePeriod = framesSinceLastSeen <= _gracePeriodFrames;

      if (activeSounds.containsKey(soundName)) {
        // This sound should be playing
        final data = activeSounds[soundName]!;

        // Amplify stereo effect and clamp to valid range
        final amplifiedPan = (data.pan * _stereoAmplification).clamp(-1.0, 1.0);

        // Smooth pan transition
        final currentPan = _currentPan[soundName] ?? 0.0;
        final newPan = _smoothPan(currentPan, amplifiedPan);
        _currentPan[soundName] = newPan;

        // Set stereo balance (-1.0 left, 1.0 right)
        await player.setBalance(newPan);

        // Set volume based on distance (larger object = closer = louder)
        await player.setVolume(data.volume);

        // Start playing if not already
        if (player.state != PlayerState.playing) {
          await player.resume();
        }
      } else if (isInGracePeriod) {
        // Keep playing during grace period (prevents flickering)
        // Don't update pan, keep last known position
      } else {
        // Grace period expired, stop the sound
        if (player.state == PlayerState.playing) {
          await player.pause();
          await player.seek(Duration.zero);
        }
      }
    }
  }

  /// Smooth pan transition to avoid jarring audio jumps.
  double _smoothPan(double current, double target) {
    return current + (target - current) * _panSmoothingFactor;
  }

  /// Stop all sounds.
  Future<void> stopAll() async {
    for (final player in _players.values) {
      await player.pause();
      await player.seek(Duration.zero);
    }
  }

  /// Dispose of all audio resources.
  Future<void> dispose() async {
    for (final player in _players.values) {
      await player.dispose();
    }
    _players.clear();
    _currentPan.clear();
    _isInitialized = false;
  }

  /// Get list of sound files to preload.
  List<String> _getSoundFiles() {
    // Get unique sound names from household objects mapping
    return householdObjects.values.toSet().toList();
  }
}
