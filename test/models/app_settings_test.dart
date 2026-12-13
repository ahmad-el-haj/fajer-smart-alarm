import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

const _beirut = AppLocation(
  latitude: 33.8938,
  longitude: 35.5018,
  cityLabel: 'بيروت',
  countryCode: 'LB',
  countryName: 'لبنان',
  source: LocationSource.bundledCity,
);

const _gpsWithoutCountry = AppLocation(
  latitude: 33.9,
  longitude: 35.5,
  cityLabel: 'موقعك الحالي',
  countryCode: '',
  countryName: '',
  source: LocationSource.gps,
);

void main() {
  group('legacy settings compatibility', () {
    test('a full v1 document round-trips', () {
      const original = AppSettings(
        location: _beirut,
        alarmEnabled: true,
        preFajrReminderEnabled: true,
        challengeType: ChallengeType.qr,
        targetSteps: 30,
        qrPayload: ' WAKE-UP ',
        calculationMethod: CalculationMethodChoice.egyptian,
        madhab: MadhabChoice.hanafi,
        calculationMethodManuallySelected: true,
      );

      final restored = AppSettings.fromJson(original.toJson());

      expect(restored.location?.cityLabel, 'بيروت');
      expect(restored.alarmEnabled, isTrue);
      expect(restored.preFajrReminderEnabled, isTrue);
      expect(restored.challengeType, ChallengeType.qr);
      expect(restored.targetSteps, 30);
      expect(restored.normalizedQrPayload, 'WAKE-UP');
      expect(restored.calculationMethod, CalculationMethodChoice.egyptian);
      expect(restored.madhab, MadhabChoice.hanafi);
      expect(restored.calculationMethodManuallySelected, isTrue);
    });

    test('missing fields fall back to safe defaults', () {
      final restored = AppSettings.fromJson({'version': 1});

      expect(restored.location, isNull);
      expect(restored.alarmEnabled, isFalse);
      expect(restored.challengeType, ChallengeType.steps);
      expect(restored.targetSteps, 20);
      expect(
        restored.calculationMethod,
        CalculationMethodChoice.muslimWorldLeague,
      );
    });

    test('a retired custom-angle value loads as the default method', () {
      final restored = AppSettings.fromJson({
        'calculationMethod': 'other',
        'calculationMethodManuallySelected': true,
      });

      expect(
        restored.calculationMethod,
        CalculationMethodChoice.muslimWorldLeague,
      );
      expect(restored.calculationMethod.isSelectable, isTrue);
    });

    test('out-of-range steps are clamped', () {
      final restored = AppSettings.fromJson({'targetSteps': 999});
      expect(restored.safeTargetSteps, 50);
    });
  });

  group('location changes', () {
    test('without a country the calculation method is preserved', () {
      const settings = AppSettings(
        calculationMethod: CalculationMethodChoice.karachi,
      );

      final updated = settings.withLocation(_gpsWithoutCountry);

      expect(updated.location?.cityLabel, 'موقعك الحالي');
      expect(updated.calculationMethod, CalculationMethodChoice.karachi);
    });

    test('a recognised country applies its regional default', () {
      const settings = AppSettings();
      final updated = settings.withLocation(_beirut);
      expect(updated.calculationMethod, CalculationMethodChoice.egyptian);
    });

    test('an explicit manual choice always wins', () {
      const settings = AppSettings(
        calculationMethod: CalculationMethodChoice.turkey,
        calculationMethodManuallySelected: true,
      );
      final updated = settings.withLocation(_beirut);
      expect(updated.calculationMethod, CalculationMethodChoice.turkey);
    });
  });

  group('enable and disable', () {
    test('the alarm toggle is persisted', () {
      const settings = AppSettings();
      expect(settings.copyWith(alarmEnabled: true).alarmEnabled, isTrue);
      expect(
        settings
            .copyWith(alarmEnabled: true)
            .copyWith(alarmEnabled: false)
            .alarmEnabled,
        isFalse,
      );
    });
  });
}
