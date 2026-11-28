/// Pengaturan jam (band) yang diatur pengguna. Nilai `null` berarti belum pernah
/// diatur, sehingga tidak dikirim ke jam (jam memakai pengaturan bawaannya).
library;

/// Sakelar notifikasi HP ke jam.
class NotifyToggles {
  const NotifyToggles({
    this.call = true,
    this.sms = true,
    this.whatsapp = true,
    this.telegram = true,
  });

  final bool call;
  final bool sms;
  final bool whatsapp;
  final bool telegram;

  NotifyToggles copyWith({bool? call, bool? sms, bool? whatsapp, bool? telegram}) {
    return NotifyToggles(
      call: call ?? this.call,
      sms: sms ?? this.sms,
      whatsapp: whatsapp ?? this.whatsapp,
      telegram: telegram ?? this.telegram,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'call': call,
        'sms': sms,
        'whatsapp': whatsapp,
        'telegram': telegram,
      };

  static NotifyToggles fromJson(Object? raw) {
    if (raw is! Map) return const NotifyToggles();
    bool b(String k) => raw[k] is bool ? raw[k] as bool : true;
    return NotifyToggles(
      call: b('call'),
      sms: b('sms'),
      whatsapp: b('whatsapp'),
      telegram: b('telegram'),
    );
  }
}

/// Mask hari (7 bit): bit 0 = Senin ... bit 6 = Minggu. `127` = setiap hari, `0` = sekali.
const int everyDayMask = 127;

/// Pengingat berkala (air minum / duduk lama).
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.intervalMinutes = 60,
    this.startHour = 8,
    this.endHour = 22,
    this.repeatMask = everyDayMask,
    this.skipLunch = true,
    this.stepThreshold = 15,
  });

  final bool enabled;

  /// Selang pengingat dalam menit (kelipatan 15; duduk lama minimal 30).
  final int intervalMinutes;
  final int startHour;
  final int endHour;
  final int repeatMask;

  /// Jangan ingatkan saat istirahat makan siang (12:00–14:00).
  final bool skipLunch;

  /// Hanya duduk lama: ambang langkah yang dianggap "bergerak".
  final int stepThreshold;

  ReminderSettings copyWith({
    bool? enabled,
    int? intervalMinutes,
    int? startHour,
    int? endHour,
    int? repeatMask,
    bool? skipLunch,
    int? stepThreshold,
  }) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      startHour: startHour ?? this.startHour,
      endHour: endHour ?? this.endHour,
      repeatMask: repeatMask ?? this.repeatMask,
      skipLunch: skipLunch ?? this.skipLunch,
      stepThreshold: stepThreshold ?? this.stepThreshold,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'startHour': startHour,
        'endHour': endHour,
        'repeatMask': repeatMask,
        'skipLunch': skipLunch,
        'stepThreshold': stepThreshold,
      };

  static ReminderSettings? fromJson(Object? raw, {ReminderSettings? fallback}) {
    if (raw is! Map) return null;
    const ReminderSettings d = ReminderSettings();
    int i(String k, int def) => raw[k] is int ? raw[k] as int : def;
    bool b(String k, bool def) => raw[k] is bool ? raw[k] as bool : def;
    return ReminderSettings(
      enabled: b('enabled', d.enabled),
      intervalMinutes: i('intervalMinutes', d.intervalMinutes),
      startHour: i('startHour', d.startHour),
      endHour: i('endHour', d.endHour),
      repeatMask: i('repeatMask', d.repeatMask),
      skipLunch: b('skipLunch', d.skipLunch),
      stepThreshold: i('stepThreshold', d.stepThreshold),
    );
  }
}

/// Sakelar dengan rentang waktu (jangan ganggu, angkat tangan, pemantauan tidur).
class RangeSetting {
  const RangeSetting({
    this.enabled = false,
    this.startMinutes = 22 * 60,
    this.endMinutes = 7 * 60,
    this.allDay = false,
  });

  final bool enabled;

  /// Hanya angkat tangan: layar menyala sepanjang hari (mengabaikan rentang waktu).
  final bool allDay;

  /// Menit sejak tengah malam.
  final int startMinutes;
  final int endMinutes;

  RangeSetting copyWith({
    bool? enabled,
    int? startMinutes,
    int? endMinutes,
    bool? allDay,
  }) {
    return RangeSetting(
      enabled: enabled ?? this.enabled,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      allDay: allDay ?? this.allDay,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'enabled': enabled,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'allDay': allDay,
      };

  static RangeSetting? fromJson(Object? raw) {
    if (raw is! Map) return null;
    const RangeSetting d = RangeSetting();
    return RangeSetting(
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : d.enabled,
      startMinutes:
          raw['startMinutes'] is int ? raw['startMinutes'] as int : d.startMinutes,
      endMinutes: raw['endMinutes'] is int ? raw['endMinutes'] as int : d.endMinutes,
      allDay: raw['allDay'] is bool ? raw['allDay'] as bool : d.allDay,
    );
  }
}

/// Pengukuran detak jantung otomatis.
class HeartAutoSetting {
  const HeartAutoSetting({
    this.enabled = false,
    this.intervalMinutes = 60,
    this.startMinutes = 8 * 60,
    this.endMinutes = 22 * 60,
  });

  final bool enabled;
  final int intervalMinutes;
  final int startMinutes;
  final int endMinutes;

  HeartAutoSetting copyWith({
    bool? enabled,
    int? intervalMinutes,
    int? startMinutes,
    int? endMinutes,
  }) {
    return HeartAutoSetting(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
      };

  static HeartAutoSetting? fromJson(Object? raw) {
    if (raw is! Map) return null;
    const HeartAutoSetting d = HeartAutoSetting();
    return HeartAutoSetting(
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : d.enabled,
      intervalMinutes: raw['intervalMinutes'] is int
          ? raw['intervalMinutes'] as int
          : d.intervalMinutes,
      startMinutes:
          raw['startMinutes'] is int ? raw['startMinutes'] as int : d.startMinutes,
      endMinutes: raw['endMinutes'] is int ? raw['endMinutes'] as int : d.endMinutes,
    );
  }
}

/// Satu alarm jam. Alarm nonaktif tetap disimpan di HP tetapi tidak dikirim ke jam.
class AlarmEntry {
  const AlarmEntry({
    required this.id,
    required this.hour,
    required this.minute,
    this.repeatMask = 0,
    this.enabled = true,
  });

  /// Nomor slot 0..7 di jam.
  final int id;
  final int hour;
  final int minute;

  /// Mask hari (lihat [everyDayMask]); `0` = sekali pada kesempatan berikutnya.
  final int repeatMask;
  final bool enabled;

  AlarmEntry copyWith({int? hour, int? minute, int? repeatMask, bool? enabled}) {
    return AlarmEntry(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      repeatMask: repeatMask ?? this.repeatMask,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'id': id,
        'hour': hour,
        'minute': minute,
        'repeatMask': repeatMask,
        'enabled': enabled,
      };

  static AlarmEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? hour = raw['hour'];
    final Object? minute = raw['minute'];
    if (id is! int || hour is! int || minute is! int) return null;
    return AlarmEntry(
      id: id,
      hour: hour,
      minute: minute,
      repeatMask: raw['repeatMask'] is int ? raw['repeatMask'] as int : 0,
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : true,
    );
  }
}

/// Semua pengaturan band yang disimpan lokal.
class BandSettings {
  const BandSettings({
    this.notify = const NotifyToggles(),
    this.is24Hour,
    this.powerSave,
    this.leftHand,
    this.drink,
    this.sedentary,
    this.dnd,
    this.handRaise,
    this.sleep,
    this.heartAuto,
    this.alarms = const <AlarmEntry>[],
  });

  static const int maxAlarms = 5;

  final NotifyToggles notify;
  final bool? is24Hour;
  final bool? powerSave;

  /// `true` = dipakai di tangan kiri.
  final bool? leftHand;
  final ReminderSettings? drink;
  final ReminderSettings? sedentary;
  final RangeSetting? dnd;
  final RangeSetting? handRaise;
  final RangeSetting? sleep;
  final HeartAutoSetting? heartAuto;
  final List<AlarmEntry> alarms;

  BandSettings copyWith({
    NotifyToggles? notify,
    bool? is24Hour,
    bool? powerSave,
    bool? leftHand,
    ReminderSettings? drink,
    ReminderSettings? sedentary,
    RangeSetting? dnd,
    RangeSetting? handRaise,
    RangeSetting? sleep,
    HeartAutoSetting? heartAuto,
    List<AlarmEntry>? alarms,
  }) {
    return BandSettings(
      notify: notify ?? this.notify,
      is24Hour: is24Hour ?? this.is24Hour,
      powerSave: powerSave ?? this.powerSave,
      leftHand: leftHand ?? this.leftHand,
      drink: drink ?? this.drink,
      sedentary: sedentary ?? this.sedentary,
      dnd: dnd ?? this.dnd,
      handRaise: handRaise ?? this.handRaise,
      sleep: sleep ?? this.sleep,
      heartAuto: heartAuto ?? this.heartAuto,
      alarms: alarms ?? this.alarms,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'notify': notify.toJson(),
        'is24Hour': ?is24Hour,
        'powerSave': ?powerSave,
        'leftHand': ?leftHand,
        'drink': ?drink?.toJson(),
        'sedentary': ?sedentary?.toJson(),
        'dnd': ?dnd?.toJson(),
        'handRaise': ?handRaise?.toJson(),
        'sleep': ?sleep?.toJson(),
        'heartAuto': ?heartAuto?.toJson(),
        'alarms': alarms.map((AlarmEntry a) => a.toJson()).toList(),
      };

  static BandSettings fromJson(Object? raw) {
    if (raw is! Map) return const BandSettings();
    final Object? alarmsRaw = raw['alarms'];
    return BandSettings(
      notify: NotifyToggles.fromJson(raw['notify']),
      is24Hour: raw['is24Hour'] is bool ? raw['is24Hour'] as bool : null,
      powerSave: raw['powerSave'] is bool ? raw['powerSave'] as bool : null,
      leftHand: raw['leftHand'] is bool ? raw['leftHand'] as bool : null,
      drink: ReminderSettings.fromJson(raw['drink']),
      sedentary: ReminderSettings.fromJson(raw['sedentary']),
      dnd: RangeSetting.fromJson(raw['dnd']),
      handRaise: RangeSetting.fromJson(raw['handRaise']),
      sleep: RangeSetting.fromJson(raw['sleep']),
      heartAuto: HeartAutoSetting.fromJson(raw['heartAuto']),
      alarms: alarmsRaw is List
          ? alarmsRaw
              .map(AlarmEntry.fromJson)
              .whereType<AlarmEntry>()
              .toList()
          : const <AlarmEntry>[],
    );
  }
}
