import 'package:flutter/foundation.dart';

import '../../domain/models/band_settings.dart';
import '../../domain/models/s11_models.dart' show BandSendResult;
import '../protocol/s11_ble_protocol.dart';
import 's11_ble_service.dart';
import 'app_storage.dart';

/// Menyimpan pengaturan band secara lokal dan mengirimnya ke jam.
///
/// Pengaturan yang belum pernah diubah pengguna tidak dikirim (jam memakai bawaannya).
/// Jika jam belum tersambung, perubahan disimpan dan dikirim otomatis saat sesi siap.
class BandController extends ChangeNotifier {
  BandController({
    required this._service,
    required this._storage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final S11BleService _service;
  final AppStorage _storage;
  final DateTime Function() _clock;

  BandSettings _settings = const BandSettings();
  BandSettings get settings => _settings;

  bool get isConnected => _service.isConnected;

  Future<void> load() async {
    _settings = await _storage.loadBandSettings();
    _service.notifyToggles = _settings.notify;
    notifyListeners();
  }

  Future<void> _commit(BandSettings next) async {
    _settings = next;
    notifyListeners();
    await _storage.saveBandSettings(next);
  }

  // ---- Perubahan pengaturan (mengembalikan true jika sudah terkirim ke jam) ----

  Future<BandSendResult> setNotify(NotifyToggles toggles) async {
    _service.notifyToggles = toggles;
    await _commit(_settings.copyWith(notify: toggles));
    if (!isConnected) return BandSendResult.notConnected;
    await _service.enableNotifySwitches();
    await _service.enableNewNotifySwitches();
    return BandSendResult.acknowledged;
  }

  Future<BandSendResult> setDrink(ReminderSettings value) async {
    await _commit(_settings.copyWith(drink: value));
    return _send('Pengingat Air Minum (key=33)', _drinkPacket(value));
  }

  Future<BandSendResult> setSedentary(ReminderSettings value) async {
    await _commit(_settings.copyWith(sedentary: value));
    return _send('Pengingat Duduk Lama (key=5)', _sedentaryPacket(value));
  }

  Future<BandSendResult> setDnd(RangeSetting value) async {
    await _commit(_settings.copyWith(dnd: value));
    return _send('Jangan Ganggu (key=20)', _rangePacket(S11BleProtocol.keyDnd, value));
  }

  Future<BandSendResult> setHandRaise(RangeSetting value) async {
    await _commit(_settings.copyWith(handRaise: value));
    return _sendHandRaise(value);
  }

  /// HryFine mengirim rentang waktu (key 9) lalu sakelar sepanjang hari (key 58).
  Future<BandSendResult> _sendHandRaise(RangeSetting value) async {
    final BandSendResult first = await _send(
      'Angkat Tangan Nyalakan Layar (key=9)',
      _rangePacket(S11BleProtocol.keyHandRaise, value),
    );
    if (first != BandSendResult.acknowledged) return first;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return _send(
      'Layar Menyala Sepanjang Hari (key=58)',
      S11BleProtocol.buildAllDayLightUpPacket(enabled: value.allDay),
    );
  }

  Future<BandSendResult> setSleep(RangeSetting value) async {
    await _commit(_settings.copyWith(sleep: value));
    return _send(
      'Pemantauan Tidur (key=15)',
      _rangePacket(S11BleProtocol.keySleepMonitor, value),
    );
  }

  Future<BandSendResult> setHeartAuto(HeartAutoSetting value) async {
    await _commit(_settings.copyWith(heartAuto: value));
    return _send('HR Otomatis (key=22)', _heartPacket(value));
  }

  Future<BandSendResult> setIs24Hour(bool value) async {
    await _commit(_settings.copyWith(is24Hour: value));
    return _send('Format Jam (key=26)', _hourPacket(value));
  }

  Future<BandSendResult> setPowerSave(bool value) async {
    await _commit(_settings.copyWith(powerSave: value));
    return _send('Mode Hemat Daya (cmd=26, key=9)', _powerPacket(value));
  }

  Future<BandSendResult> setLeftHand(bool value) async {
    await _commit(_settings.copyWith(leftHand: value));
    return _send('Tangan Pemakaian (key=6)', _wearingPacket(value));
  }

  Future<BandSendResult> setAlarms(List<AlarmEntry> alarms) async {
    final List<AlarmEntry> sorted = List<AlarmEntry>.of(alarms)
      ..sort((AlarmEntry a, AlarmEntry b) => a.id.compareTo(b.id));
    await _commit(_settings.copyWith(alarms: sorted));
    return _send('Alarm (key=2)', _alarmPacket(sorted));
  }

  /// Kirim ulang semua pengaturan yang pernah diatur (dipanggil saat sesi jam siap).
  Future<void> applyAll() async {
    final BandSettings s = _settings;
    _service.notifyToggles = s.notify;
    await _sendQuiet('Pengingat Air Minum (key=33)', s.drink, _drinkPacket);
    await _sendQuiet('Pengingat Duduk Lama (key=5)', s.sedentary, _sedentaryPacket);
    await _sendQuiet(
      'Jangan Ganggu (key=20)',
      s.dnd,
      (RangeSetting v) => _rangePacket(S11BleProtocol.keyDnd, v),
    );
    final RangeSetting? hand = s.handRaise;
    if (hand != null) {
      await _sendHandRaise(hand);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    await _sendQuiet(
      'Pemantauan Tidur (key=15)',
      s.sleep,
      (RangeSetting v) => _rangePacket(S11BleProtocol.keySleepMonitor, v),
    );
    await _sendQuiet('HR Otomatis (key=22)', s.heartAuto, _heartPacket);
    await _sendQuiet('Format Jam (key=26)', s.is24Hour, _hourPacket);
    await _sendQuiet('Mode Hemat Daya (cmd=26, key=9)', s.powerSave, _powerPacket);
    await _sendQuiet('Tangan Pemakaian (key=6)', s.leftHand, _wearingPacket);
    if (s.alarms.isNotEmpty) {
      await _send('Alarm (key=2)', _alarmPacket(s.alarms), waitForAck: false);
    }
  }

  // ---- Aksi berbahaya ----

  Future<BandSendResult> restoreFactory() => _send(
        'Kembalikan Pabrik (cmd=13)',
        S11BleProtocol.buildRestoreFactoryPacket(),
      );

  Future<BandSendResult> sendUnbind() =>
      _send('Lepaskan Perangkat (cmd=4)', S11BleProtocol.buildUnbindPacket());

  // ---- Pembuat paket ----

  Uint8List _drinkPacket(ReminderSettings v) => S11BleProtocol.buildDrinkWaterPacket(
        enabled: v.enabled,
        intervalMinutes: v.intervalMinutes,
        startHour: v.startHour,
        endHour: v.endHour,
        repeatMask: v.repeatMask,
        skipLunch: v.skipLunch,
      );

  Uint8List _sedentaryPacket(ReminderSettings v) =>
      S11BleProtocol.buildSedentaryPacket(
        enabled: v.enabled,
        stepThreshold: v.stepThreshold,
        intervalMinutes: v.intervalMinutes,
        startHour: v.startHour,
        endHour: v.endHour,
        repeatMask: v.repeatMask,
        skipLunch: v.skipLunch,
      );

  Uint8List _rangePacket(int key, RangeSetting v) =>
      S11BleProtocol.buildRangeSwitchPacket(
        key: key,
        enabled: v.enabled,
        startMinutes: v.startMinutes,
        endMinutes: v.endMinutes,
      );

  Uint8List _heartPacket(HeartAutoSetting v) => S11BleProtocol.buildHeartAutoPacket(
        enabled: v.enabled,
        intervalMinutes: v.intervalMinutes,
        startMinutes: v.startMinutes,
        endMinutes: v.endMinutes,
      );

  Uint8List _hourPacket(bool is24) =>
      S11BleProtocol.buildHourFormatPacket(is24Hour: is24);

  Uint8List _powerPacket(bool on) =>
      S11BleProtocol.buildPowerSavePacket(enabled: on);

  Uint8List _wearingPacket(bool left) =>
      S11BleProtocol.buildWearingWayPacket(leftHand: left);

  Uint8List _alarmPacket(List<AlarmEntry> alarms) {
    final DateTime now = _clock();
    return S11BleProtocol.buildAlarmListPacket(<({DateTime when, int slot, int repeatMask})>[
      for (final AlarmEntry a in alarms)
        if (a.enabled)
          (when: nextAlarmTime(now, a), slot: a.id, repeatMask: a.repeatMask),
    ]);
  }

  /// Waktu kejadian berikutnya sebuah alarm (tanggal dikirim ke jam untuk alarm sekali).
  static DateTime nextAlarmTime(DateTime now, AlarmEntry alarm) {
    DateTime candidate = DateTime(now.year, now.month, now.day, alarm.hour, alarm.minute);
    for (int i = 0; i < 8; i++) {
      final bool dayAllowed = alarm.repeatMask == 0 ||
          (alarm.repeatMask & (1 << (candidate.weekday - 1))) != 0;
      if (dayAllowed && candidate.isAfter(now)) return candidate;
      candidate = DateTime(candidate.year, candidate.month, candidate.day + 1, alarm.hour, alarm.minute);
    }
    return candidate;
  }

  Future<BandSendResult> _send(
    String title,
    Uint8List packet, {
    bool waitForAck = true,
  }) async {
    if (!isConnected) return BandSendResult.notConnected;
    return _service.sendBandPacket(title, packet, waitForAck: waitForAck);
  }

  /// Dipakai saat sesi baru siap: kirim tanpa menunggu jawaban agar koneksi tidak lambat.
  Future<void> _sendQuiet<T>(String title, T? value, Uint8List Function(T) build) async {
    if (value == null) return;
    await _send(title, build(value), waitForAck: false);
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }
}
