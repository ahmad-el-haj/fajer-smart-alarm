import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';

import 'app_location.dart';

enum CalculationMethodChoice {
  muslimWorldLeague(
    'muslim_world_league',
    'رابطة العالم الإسلامي',
    'Muslim World League',
    CalculationMethod.muslim_world_league,
  ),
  egyptian(
    'egyptian',
    'الهيئة المصرية العامة للمساحة',
    'Egyptian General Authority of Survey',
    CalculationMethod.egyptian,
  ),
  karachi(
    'karachi',
    'جامعة العلوم الإسلامية بكراتشي',
    'University of Islamic Sciences, Karachi',
    CalculationMethod.karachi,
  ),
  ummAlQura(
    'umm_al_qura',
    'أم القرى',
    'Umm al-Qura University',
    CalculationMethod.umm_al_qura,
  ),
  dubai('dubai', 'دبي', 'Dubai', CalculationMethod.dubai),
  qatar('qatar', 'قطر', 'Qatar', CalculationMethod.qatar),
  kuwait('kuwait', 'الكويت', 'Kuwait', CalculationMethod.kuwait),
  singapore('singapore', 'سنغافورة', 'Singapore', CalculationMethod.singapore),
  northAmerica(
    'north_america',
    'أمريكا الشمالية (ISNA)',
    'Islamic Society of North America',
    CalculationMethod.north_america,
  ),
  turkey('turkey', 'تركيا (ديانة)', 'Diyanet', CalculationMethod.turkey),
  tehran(
    'tehran',
    'طهران',
    'Institute of Geophysics, Tehran',
    CalculationMethod.tehran,
  ),
  moonsightingCommittee(
    'moon_sighting_committee',
    'لجنة رؤية الهلال',
    'Moonsighting Committee',
    CalculationMethod.moon_sighting_committee,
  ),
  other('other', 'أخرى / زاوية مخصّصة', 'Other', CalculationMethod.other);

  const CalculationMethodChoice(
    this.storageKey,
    this.labelAr,
    this.labelEn,
    this.adhanMethod,
  );

  final String storageKey;
  final String labelAr;
  final String labelEn;
  final CalculationMethod adhanMethod;

  /// Methods offered in the UI.
  ///
  /// [other] is retired: it registers a zero Fajr angle and has no field for the
  /// missing angle, so it produced a "Fajr" after sunrise. The enum value stays
  /// only so old payloads and settings can still be decoded by
  /// [fromStorage]; it is never returned for storage.
  static const List<CalculationMethodChoice> selectable = [
    muslimWorldLeague,
    egyptian,
    karachi,
    ummAlQura,
    dubai,
    qatar,
    kuwait,
    singapore,
    northAmerica,
    turkey,
    tehran,
    moonsightingCommittee,
  ];

  bool get isSelectable => selectable.contains(this);

  CalculationParameters parameters() => adhanMethod.getParameters();

  /// Reads a stored method, mapping retired or unknown values to the existing
  /// calculation default instead of failing to load.
  static CalculationMethodChoice fromStorage(String? value) {
    for (final method in selectable) {
      if (method.storageKey == value) return method;
    }
    return CalculationMethodChoice.muslimWorldLeague;
  }

  /// A conservative regional default. Users can always override it.
  static CalculationMethodChoice defaultForCountry(String countryCode) {
    return switch (countryCode.toUpperCase()) {
      'SA' || 'QA' || 'KW' => CalculationMethodChoice.ummAlQura,
      'AE' => CalculationMethodChoice.dubai,
      'EG' ||
      'LB' ||
      'SY' ||
      'JO' ||
      'PS' ||
      'IQ' => CalculationMethodChoice.egyptian,
      'TR' => CalculationMethodChoice.turkey,
      'IR' => CalculationMethodChoice.tehran,
      'PK' || 'BD' || 'AF' || 'IN' => CalculationMethodChoice.karachi,
      'US' || 'CA' => CalculationMethodChoice.northAmerica,
      'SG' || 'MY' || 'ID' => CalculationMethodChoice.singapore,
      _ => CalculationMethodChoice.muslimWorldLeague,
    };
  }
}

enum MadhabChoice {
  shafi('shafi', 'الشافعي / الجمهور', Madhab.shafi),
  hanafi('hanafi', 'الحنفي', Madhab.hanafi);

  const MadhabChoice(this.storageKey, this.labelAr, this.adhanMadhab);

  final String storageKey;
  final String labelAr;
  final Madhab adhanMadhab;

  static MadhabChoice fromStorage(String? value) {
    return values.firstWhere(
      (madhab) => madhab.storageKey == value,
      orElse: () => MadhabChoice.shafi,
    );
  }
}

enum ChallengeType {
  steps('steps', 'عدّ الخطوات'),
  qr('qr', 'مسح رمز QR');

  const ChallengeType(this.storageKey, this.labelAr);

  final String storageKey;
  final String labelAr;

  static ChallengeType fromStorage(String? value) {
    return values.firstWhere(
      (type) => type.storageKey == value,
      orElse: () => ChallengeType.steps,
    );
  }
}

@immutable
class AppSettings {
  const AppSettings({
    this.location,
    this.alarmEnabled = false,
    this.preFajrReminderEnabled = false,
    this.challengeType = ChallengeType.steps,
    this.adjustment = 0,
    this.targetSteps = 20,
    this.qrPayload,
    this.calculationMethod = CalculationMethodChoice.muslimWorldLeague,
    this.madhab = MadhabChoice.shafi,
    this.calculationMethodManuallySelected = false,
  });

  final AppLocation? location;
  final bool alarmEnabled;
  final bool preFajrReminderEnabled;
  final ChallengeType challengeType;
  final int adjustment;
  final int targetSteps;
  final String? qrPayload;
  final CalculationMethodChoice calculationMethod;
  final MadhabChoice madhab;
  final bool calculationMethodManuallySelected;

  int get safeTargetSteps => targetSteps.clamp(10, 50);
  String? get normalizedQrPayload {
    final value = qrPayload?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  AppSettings copyWith({
    AppLocation? location,
    bool clearLocation = false,
    bool? alarmEnabled,
    bool? preFajrReminderEnabled,
    ChallengeType? challengeType,
    int? adjustment,
    int? targetSteps,
    String? qrPayload,
    bool clearQrPayload = false,
    CalculationMethodChoice? calculationMethod,
    MadhabChoice? madhab,
    bool? calculationMethodManuallySelected,
  }) {
    return AppSettings(
      location: clearLocation ? null : (location ?? this.location),
      alarmEnabled: alarmEnabled ?? this.alarmEnabled,
      preFajrReminderEnabled:
          preFajrReminderEnabled ?? this.preFajrReminderEnabled,
      challengeType: challengeType ?? this.challengeType,
      adjustment: (adjustment ?? this.adjustment).clamp(-30, 30),
      targetSteps: (targetSteps ?? this.targetSteps).clamp(10, 50),
      qrPayload: clearQrPayload ? null : (qrPayload ?? this.qrPayload),
      calculationMethod: calculationMethod ?? this.calculationMethod,
      madhab: madhab ?? this.madhab,
      calculationMethodManuallySelected:
          calculationMethodManuallySelected ??
          this.calculationMethodManuallySelected,
    );
  }

  AppSettings withLocation(AppLocation newLocation) {
    // Without a country there is no safe regional default to apply. Keeping the
    // current method avoids silently switching it (for example when GPS
    // reverse geocoding fails offline). An explicit manual choice always wins.
    final hasCountry = newLocation.countryCode.trim().isNotEmpty;
    final keepMethod = calculationMethodManuallySelected || !hasCountry;
    return copyWith(
      location: newLocation,
      calculationMethod: keepMethod
          ? calculationMethod
          : CalculationMethodChoice.defaultForCountry(newLocation.countryCode),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'location': location?.toJson(),
    'alarmEnabled': alarmEnabled,
    'preFajrReminderEnabled': preFajrReminderEnabled,
    'challengeType': challengeType.storageKey,
    'adjustment': adjustment,
    'targetSteps': safeTargetSteps,
    'qrPayload': normalizedQrPayload,
    'calculationMethod': calculationMethod.storageKey,
    'madhab': madhab.storageKey,
    'calculationMethodManuallySelected': calculationMethodManuallySelected,
  };

  static AppSettings fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AppSettings();
    final rawSteps = json['targetSteps'];
    final rawQrPayload = json['qrPayload'];
    final rawLocation = json['location'];
    return AppSettings(
      location: AppLocation.fromJson(
        rawLocation is Map<String, dynamic> ? rawLocation : null,
      ),
      alarmEnabled: _readBool(json['alarmEnabled']) ?? false,
      preFajrReminderEnabled:
          _readBool(json['preFajrReminderEnabled']) ?? false,
      challengeType: ChallengeType.fromStorage(
        _readString(json['challengeType']),
      ),
      adjustment: int.tryParse('${json['adjustment']}')?.clamp(-30, 30) ?? 0,
      targetSteps: (rawSteps is num ? rawSteps.round() : 20).clamp(10, 50),
      qrPayload: _readString(rawQrPayload)?.trim(),
      calculationMethod: CalculationMethodChoice.fromStorage(
        _readString(json['calculationMethod']),
      ),
      madhab: MadhabChoice.fromStorage(_readString(json['madhab'])),
      calculationMethodManuallySelected:
          _readBool(json['calculationMethodManuallySelected']) ?? false,
    );
  }

  static bool? _readBool(Object? value) => value is bool ? value : null;
  static String? _readString(Object? value) => value is String ? value : null;
}
