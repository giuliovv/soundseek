import 'package:flutter_test/flutter_test.dart';
import 'package:soundseek/models/detected_object.dart';

void main() {
  group('DetectedObject', () {
    test('calculates stereo pan correctly', () {
      // Object at left edge (centerX = 0.0)
      final leftObject = DetectedObject(
        label: 'Cup',
        confidence: 0.9,
        centerX: 0.0,
        centerY: 0.5,
        width: 0.2,
        height: 0.2,
        trackingId: 1,
      );
      expect(leftObject.stereoPan, equals(-1.0));

      // Object at center (centerX = 0.5)
      final centerObject = DetectedObject(
        label: 'Cup',
        confidence: 0.9,
        centerX: 0.5,
        centerY: 0.5,
        width: 0.2,
        height: 0.2,
        trackingId: 2,
      );
      expect(centerObject.stereoPan, equals(0.0));

      // Object at right edge (centerX = 1.0)
      final rightObject = DetectedObject(
        label: 'Cup',
        confidence: 0.9,
        centerX: 1.0,
        centerY: 0.5,
        width: 0.2,
        height: 0.2,
        trackingId: 3,
      );
      expect(rightObject.stereoPan, equals(1.0));
    });

    test('getSoundForLabel returns correct sound', () {
      expect(getSoundForLabel('Cup'), equals('cup'));
      expect(getSoundForLabel('Cell phone'), equals('phone'));
      expect(getSoundForLabel('Unknown'), isNull);
    });
  });
}
