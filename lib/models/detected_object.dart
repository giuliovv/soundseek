/// Represents an object detected by the camera with its position and type.
class DetectedObject {
  final String label;
  final double confidence;
  final double centerX;  // Normalized 0.0 to 1.0 (left to right)
  final double centerY;  // Normalized 0.0 to 1.0 (top to bottom)
  final double width;    // Normalized bounding box width
  final double height;   // Normalized bounding box height
  final int trackingId;  // For tracking the same object across frames

  const DetectedObject({
    required this.label,
    required this.confidence,
    required this.centerX,
    required this.centerY,
    required this.width,
    required this.height,
    required this.trackingId,
  });

  /// Calculate stereo pan value from horizontal position.
  /// Returns -1.0 (full left) to 1.0 (full right).
  double get stereoPan => (centerX * 2.0) - 1.0;

  /// Estimate relative size/proximity from bounding box area.
  /// Larger objects appear closer, returning higher values.
  double get relativeSize => width * height;

  @override
  String toString() => 'DetectedObject($label, pan: ${stereoPan.toStringAsFixed(2)})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DetectedObject &&
          runtimeType == other.runtimeType &&
          trackingId == other.trackingId;

  @override
  int get hashCode => trackingId.hashCode;
}

/// Household objects we're interested in detecting.
/// Maps COCO labels (lowercase) to our sound file names.
const Map<String, String> householdObjects = {
  'cup': 'cup',
  'cell phone': 'phone',
  'remote': 'remote',
  'bottle': 'bottle',
  'wine glass': 'bottle',
  'book': 'book',
  'chair': 'chair',
  'couch': 'chair',
  'backpack': 'bag',
  'handbag': 'bag',
  'suitcase': 'bag',
  'laptop': 'laptop',
  'keyboard': 'keyboard',
  'mouse': 'mouse',
  'clock': 'clock',
  'scissors': 'scissors',
  'teddy bear': 'teddy',
  'vase': 'vase',
  'toothbrush': 'toothbrush',
  'bowl': 'bowl',
  'banana': 'fruit',
  'apple': 'fruit',
  'orange': 'fruit',
  'sandwich': 'food',
  'pizza': 'food',
  'fork': 'utensil',
  'knife': 'utensil',
  'spoon': 'utensil',
};

/// Get the sound file name for a detected label, or null if not a household item.
String? getSoundForLabel(String label) {
  return householdObjects[label];
}

/// All unique sound types available for selection.
/// Maps sound file name to user-friendly display name.
const Map<String, String> soundTypeDisplayNames = {
  'cup': 'Cup',
  'phone': 'Phone',
  'remote': 'Remote',
  'bottle': 'Bottle',
  'book': 'Book',
  'chair': 'Chair/Couch',
  'bag': 'Bag',
  'laptop': 'Laptop',
  'keyboard': 'Keyboard',
  'mouse': 'Mouse',
  'clock': 'Clock',
  'scissors': 'Scissors',
  'teddy': 'Teddy Bear',
  'vase': 'Vase',
  'toothbrush': 'Toothbrush',
  'bowl': 'Bowl',
  'fruit': 'Fruit',
  'food': 'Food',
  'utensil': 'Utensil',
};

/// List of all sound types for dropdown selection.
List<String> get allSoundTypes => soundTypeDisplayNames.keys.toList();
