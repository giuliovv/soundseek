import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Special value meaning "detect nothing"
const String filterNone = '';

/// Special value meaning "detect all objects"
const String filterAll = '*';

/// Notifier for managing the object filter selection.
/// '' (empty) = detect nothing (default)
/// '*' = detect all objects
/// other string = only detect objects with this sound type
class FilterNotifier extends StateNotifier<String> {
  FilterNotifier() : super(filterNone); // Default: detect nothing

  /// Select a specific object type to find.
  void selectObject(String soundType) {
    state = soundType;
  }

  /// Detect all objects.
  void selectAll() {
    state = filterAll;
  }

  /// Detect nothing.
  void selectNone() {
    state = filterNone;
  }
}

/// Provider for the object filter selection.
final filterProvider = StateNotifierProvider<FilterNotifier, String>((ref) {
  return FilterNotifier();
});
