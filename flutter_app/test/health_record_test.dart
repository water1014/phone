import 'package:flutter_test/flutter_test.dart';
import 'package:xiaowo/features/health/health_page.dart';

void main() {
  group('HealthRecord', () {
    test('round trips a daily record without losing values', () {
      final original = HealthRecord(
        date: DateTime(2026, 12, 3),
        sleepHours: 7.5,
        waterMl: 1800,
        activityMinutes: 35,
        note: '散步后感觉不错',
      );

      final restored = HealthRecord.fromJson(original.toJson());

      expect(restored, isNotNull);
      expect(restored!.dayKey, '2026-12-03');
      expect(restored.sleepHours, 7.5);
      expect(restored.waterMl, 1800);
      expect(restored.activityMinutes, 35);
      expect(restored.note, '散步后感觉不错');
    });

    test('rejects invalid or unsafe metric values', () {
      expect(
        HealthRecord.fromJson({
          'date': '2026-12-03',
          'sleepHours': 25,
          'waterMl': 1000,
          'activityMinutes': 30,
        }),
        isNull,
      );
      expect(
        HealthRecord.fromJson({
          'date': '2026-12-03',
          'sleepHours': 7,
          'waterMl': -1,
          'activityMinutes': 30,
        }),
        isNull,
      );
    });
  });
}
