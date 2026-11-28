import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartwatch_app/data/protocol/s11_ble_protocol.dart';
import 'package:smartwatch_app/data/services/band_controller.dart';
import 'package:smartwatch_app/data/services/native_bridge.dart';
import 'package:smartwatch_app/data/services/notification_forwarder.dart';
import 'package:smartwatch_app/domain/models/band_settings.dart';
import 'package:smartwatch_app/data/services/s11_ble_service.dart';
import 'package:smartwatch_app/domain/models/s11_models.dart';
import 'package:smartwatch_app/main.dart';
import 'package:smartwatch_app/ui/core/app_controller.dart';
import 'package:smartwatch_app/ui/features/dashboard/view_models/s11_dashboard_view_model.dart';

class FakeS11BleAdapter implements S11BleAdapter {
  FakeS11BleAdapter({this.simulatedBatteryLevel = 87, this.autoAck = false});

  final int simulatedBatteryLevel;

  /// Bila true, setiap frame DF yang ditulis dijawab ACK sukses seperti jam sungguhan.
  final bool autoAck;
  final List<Uint8List> writtenPackets = <Uint8List>[];
  String? lastSavedDeviceIdReceived;
  int scanCalls = 0;
  final StreamController<int> _battery = StreamController<int>.broadcast();
  bool? lastForceScanReceived;
  void Function(List<int> data)? _onNotificationReceived;
  void Function()? _onDisconnected;

  @override
  Future<void> scanAndConnect({
    required String targetName,
    required Duration timeout,
    String? savedDeviceId,
    bool forceScan = false,
    required void Function(String deviceId, String deviceName) onDeviceConnected,
    required void Function(List<int> data) onNotificationReceived,
    required void Function() onDisconnected,
    void Function(String warning)? onWarning,
    void Function(String title, String details)? onGattDiscovered,
  }) async {
    scanCalls++;
    lastSavedDeviceIdReceived = savedDeviceId;
    lastForceScanReceived = forceScan;
    _onNotificationReceived = onNotificationReceived;
    _onDisconnected = onDisconnected;
    onGattDiscovered?.call(
      'Service 6e400001-b5a3-f393-e0a9-e50e24dcca9f',
      '6e400002-b5a3-f393-e0a9-e50e24dcca9f [WRITE, WRITE_NO_RESP]',
    );
    onDeviceConnected(savedDeviceId ?? '41:42:1A:84:D7:98', targetName);
  }

  void emitIncomingNotification(List<int> rawData) {
    _onNotificationReceived?.call(rawData);
  }

  @override
  Future<int?> readBatteryPercentage() async => simulatedBatteryLevel;

  @override
  Stream<int> get batteryUpdates => _battery.stream;

  void emitBattery(int level) => _battery.add(level);

  @override
  Future<List<int>?> readDeviceFunction() async => null;

  @override
  Future<bool> writeCommand(Uint8List packet) async {
    writtenPackets.add(packet);
    if (autoAck && packet.length > 6 && packet[0] == 0xDF) {
      final Uint8List ack = S11BleProtocol.buildAckPacket(
        cmd: packet[4],
        key: packet[6],
        param: packet.length,
      );
      scheduleMicrotask(() => _onNotificationReceived?.call(ack));
    }
    return true;
  }

  @override
  Future<void> disconnect() async {
    _onDisconnected?.call();
  }
}

void main() {
  group('Pengaturan band & notifikasi (protokol, model, penerus)', () {
    List<int> payloadOf(Uint8List frame) => frame.sublist(8);

    test('builder pengaturan band memakai format HryFine', () {
      expect(
        payloadOf(S11BleProtocol.buildDrinkWaterPacket(
          enabled: true, intervalMinutes: 60, startHour: 8, endHour: 22, repeatMask: 127, skipLunch: true,
        )),
        equals(<int>[1, 1, 4, 8, 22, 127]),
      );
      final Uint8List drink = S11BleProtocol.buildDrinkWaterPacket(
        enabled: false, intervalMinutes: 45, startHour: 9, endHour: 18, repeatMask: 31, skipLunch: false,
      );
      expect((drink[3], drink[5]), equals((2, 33)));
      expect(payloadOf(drink), equals(<int>[0, 0, 3, 9, 18, 31]));

      final Uint8List sed = S11BleProtocol.buildSedentaryPacket(
        enabled: true, stepThreshold: 15, intervalMinutes: 45, startHour: 9, endHour: 18, repeatMask: 127, skipLunch: true,
      );
      expect((sed[3], sed[5]), equals((2, 5)));
      expect(payloadOf(sed), equals(<int>[1, 1, 0, 15, 1, 9, 18, 127]));

      final Uint8List dnd = S11BleProtocol.buildRangeSwitchPacket(
        key: S11BleProtocol.keyDnd, enabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60,
      );
      expect((dnd[3], dnd[5]), equals((2, 20)));
      expect(payloadOf(dnd), equals(<int>[1, 5, 0x28, 1, 0xA4]));

      expect(
        payloadOf(S11BleProtocol.buildHeartAutoPacket(
          enabled: true, intervalMinutes: 60, startMinutes: 8 * 60, endMinutes: 22 * 60,
        )),
        equals(<int>[1, 0, 0, 60, 1, 0xE0, 5, 0x28]),
      );
      expect(payloadOf(S11BleProtocol.buildHourFormatPacket(is24Hour: true)), equals(<int>[0]));
      expect(payloadOf(S11BleProtocol.buildHourFormatPacket(is24Hour: false)), equals(<int>[1]));
      expect(payloadOf(S11BleProtocol.buildWearingWayPacket(leftHand: true)), equals(<int>[1]));
      expect(payloadOf(S11BleProtocol.buildWearingWayPacket(leftHand: false)), equals(<int>[2]));
      final Uint8List save = S11BleProtocol.buildPowerSavePacket(enabled: true);
      expect((save[3], save[5]), equals((26, 9))); // settingPowerSave HryFine
      expect(payloadOf(save), equals(<int>[1]));
      expect(S11BleProtocol.buildRestoreFactoryPacket()[3], equals(13));
      expect(S11BleProtocol.buildUnbindPacket()[3], equals(4));
    });

    test('nama pengguna dan layar sepanjang hari memakai key HryFine', () {
      final Uint8List name = S11BleProtocol.buildUserNamePacket('  Ryan  ');
      expect((name[3], name[5]), equals((2, 36)));
      expect(payloadOf(name), equals(<int>[4, ...utf8.encode('Ryan')]));
      // Nama panjang dipotong aman di 16 byte UTF-8.
      final Uint8List long = S11BleProtocol.buildUserNamePacket('Muhammad Abdurrahman Wahid');
      expect(payloadOf(long)[0], lessThanOrEqualTo(S11BleProtocol.maxUserNameBytes));
      expect(payloadOf(long).length, equals(1 + payloadOf(long)[0]));

      final Uint8List allDay = S11BleProtocol.buildAllDayLightUpPacket(enabled: true);
      expect((allDay[3], allDay[5]), equals((2, 58)));
      expect(payloadOf(allDay), equals(<int>[1]));
      expect(payloadOf(S11BleProtocol.buildAllDayLightUpPacket(enabled: false)), equals(<int>[0]));
    });

    test('alarm dikemas 5 byte per alarm; daftar kosong menghapus semua', () {
      final Uint8List one = S11BleProtocol.buildAlarmListPacket(
        <({DateTime when, int slot, int repeatMask})>[
          (when: DateTime(2026, 11, 28, 7, 30), slot: 2, repeatMask: 31),
        ],
      );
      expect((one[3], one[5]), equals((2, 2)));
      expect(payloadOf(one), equals(<int>[0x6A, 0xF8, 0x77, 0x90, 0x1F]));
      expect(S11BleProtocol.buildAlarmListPacket(<({DateTime when, int slot, int repeatMask})>[]).length, equals(8));
    });

    test('pesan diteruskan: emoji dibuang, spasi dirapikan, dibatasi 196 byte UTF-8', () {
      final Uint8List msg = S11BleProtocol.buildForwardedMessagePacket(
        appType: 21, title: 'Budi 😀', content: 'Halo\ndunia',
      );
      expect((msg[3], msg[5]), equals((2, 18)));
      final List<int> payload = payloadOf(msg);
      expect(payload.sublist(0, 3), equals(<int>[21, 0, 0]));
      expect(utf8.decode(payload.sublist(3)), equals('Budi:Halo dunia'));

      final Uint8List long = S11BleProtocol.buildForwardedMessagePacket(
        appType: 8, title: 'A', content: 'é' * 300,
      );
      expect(payloadOf(long).length, lessThanOrEqualTo(3 + S11BleProtocol.maxMessageUtf8Bytes));
      expect(() => utf8.decode(payloadOf(long).sublist(3)), returnsNormally);
    });

    test('sakelar notifikasi mengikuti pilihan pengguna', () {
      final Uint8List oldOff = S11BleProtocol.buildEnableNotifySwitchesPacket(
        call: false, sms: true, whatsapp: false, telegram: true,
      );
      expect(payloadOf(oldOff), equals(<int>[0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]));
      final Uint8List fresh = S11BleProtocol.buildEnableNewNotifySwitchesPacket(
        call: false, sms: true, whatsapp: true, telegram: false,
      );
      final List<int> p = payloadOf(fresh);
      expect(p.length, equals(20));
      expect(p[0], equals(0x31)); // call mati (show=1), sms hidup
      expect(p[5], equals(0x03)); // WhatsApp hidup
      expect(p[8], equals(0x10)); // Telegram mati (show=1)
    });

    test('BandSettings tersimpan dan terbaca kembali tanpa kehilangan data', () {
      final BandSettings original = BandSettings(
        notify: const NotifyToggles(telegram: false),
        is24Hour: false,
        leftHand: true,
        drink: const ReminderSettings(enabled: true, intervalMinutes: 90, repeatMask: 31),
        dnd: const RangeSetting(enabled: true, startMinutes: 1300, endMinutes: 400),
        heartAuto: const HeartAutoSetting(enabled: true, intervalMinutes: 30),
        alarms: const <AlarmEntry>[
          AlarmEntry(id: 3, hour: 6, minute: 45, repeatMask: 127, enabled: false),
        ],
      );
      final BandSettings back = BandSettings.fromJson(jsonDecode(jsonEncode(original.toJson())));
      expect(back.notify.telegram, isFalse);
      expect(back.is24Hour, isFalse);
      expect(back.leftHand, isTrue);
      expect(back.powerSave, isNull); // belum pernah diatur -> tidak dikirim
      expect(back.drink?.intervalMinutes, equals(90));
      expect(back.drink?.repeatMask, equals(31));
      expect(back.dnd?.endMinutes, equals(400));
      expect(back.heartAuto?.intervalMinutes, equals(30));
      expect(back.alarms.single.id, equals(3));
      expect(back.alarms.single.enabled, isFalse);
    });

    test('waktu alarm berikutnya: sekali dan berulang', () {
      final DateTime now = DateTime(2026, 11, 28, 8, 0); // Sabtu
      DateTime next(AlarmEntry a) => BandController.nextAlarmTime(now, a);
      expect(next(const AlarmEntry(id: 0, hour: 9, minute: 0)), equals(DateTime(2026, 11, 28, 9, 0)));
      expect(next(const AlarmEntry(id: 0, hour: 7, minute: 30)), equals(DateTime(2026, 11, 29, 7, 30)));
      // Hanya Senin (bit 0): Senin 30 November.
      expect(
        next(const AlarmEntry(id: 0, hour: 7, minute: 30, repeatMask: 1)),
        equals(DateTime(2026, 11, 30, 7, 30)),
      );
    });

    test('penerus notifikasi: hanya Telegram/WhatsApp/SMS, hormati sakelar, buang duplikat', () async {
      final StreamController<AppNotification> source = StreamController<AppNotification>();
      NotifyToggles toggles = const NotifyToggles(whatsapp: false);
      DateTime now = DateTime(2026, 11, 28, 8);
      final List<String> sent = <String>[];
      final NotificationForwarder forwarder = NotificationForwarder(
        source: source.stream,
        toggles: () => toggles,
        send: (ForwardedApp app, String title, String content) async {
          sent.add('${app.label}|$title|$content');
          return true;
        },
        clock: () => now,
      );
      Future<void> push(String pkg, String title, String text, {String? category}) async {
        source.add(AppNotification(package: pkg, title: title, text: text, category: category));
        await Future<void>.delayed(Duration.zero);
      }

      await push('org.telegram.messenger', 'Andi', 'Halo');
      await push('com.whatsapp', 'Budi', 'Pagi'); // sakelar WhatsApp mati
      await push('com.instagram.android', 'x', 'y'); // bukan aplikasi yang didukung
      await push('com.google.android.apps.messaging', 'Bank', 'OTP 123');
      await push('org.telegram.messenger', 'Andi', 'Halo'); // duplikat dalam 4 detik
      await push('org.telegram.messenger', 'Andi', 'Telepon', category: 'call'); // panggilan diabaikan
      expect(sent, equals(<String>['Telegram|Andi|Halo', 'SMS|Bank|OTP 123']));

      now = now.add(const Duration(seconds: 10)); // di luar jendela duplikat
      toggles = const NotifyToggles();
      await push('org.telegram.messenger', 'Andi', 'Halo');
      await push('com.whatsapp', 'Budi', 'Pagi');
      expect(sent.length, equals(4));
      expect(forwarder.forwardedCount, equals(4));
      forwarder.dispose();
      await source.close();
    });
  });

  group('S11BleProtocol Specification Tests', () {
    test('addSumCheck menyisipkan checksum di indeks 3 seperti HryFine', () {
      final Uint8List raw = S11BleProtocol.buildGetDeviceFeaturesPacket();
      final Uint8List framed = S11BleProtocol.addSumCheck(raw);
      // 0xDF + 0x05 + 0x19 + 0x01 = 0xFE
      expect(S11BleProtocol.toHexString(framed), equals('DF 00 05 FE 19 01 00 00 00'));
      expect(S11FrameAssembler.hasValidChecksum(framed), isTrue);
      // Frame non-DF tidak diubah.
      final Uint8List ack = S11BleProtocol.buildAckPacket(cmd: 2, key: 11);
      expect(S11BleProtocol.addSumCheck(ack), equals(ack));
    });

    test('parseIncomingSensorPacket membaca langkah (key 12) dan detak jantung (key 4) dari frame berchecksum', () {
      Uint8List frame(int key, List<int> payload) => S11BleProtocol.addSumCheck(
            S11BleProtocol.getSendByte(cmd: 5, key: key, payload: payload),
          );

      final S11SensorSnapshot? steps = S11BleProtocol.parseIncomingSensorPacket(
        frame(12, <int>[0, 0, 0x04, 0xD2, 0, 0, 0x03, 0x84, 0, 0, 0, 55]),
      );
      expect(steps?.steps, equals(1234));
      expect(steps?.distanceMeters, equals(900));
      expect(steps?.calories, equals(55));

      // Riwayat HR: 2 byte tanggal, 1 byte reserved, count=2, lalu 2 rekaman x 8 byte (bpm di byte ke-8).
      final List<int> hr = <int>[
        0x34, 0x7B, 0, 2,
        0, 0, 0x0E, 0x10, 0, 0, 0, 72,
        0, 0, 0x1C, 0x20, 0, 0, 0, 78,
      ];
      final S11SensorSnapshot? heart =
          S11BleProtocol.parseIncomingSensorPacket(frame(4, hr), current: steps);
      expect(heart?.heartRateBpm, equals(78));
      expect(heart?.steps, equals(1234)); // snapshot sebelumnya tetap terjaga
    });

    test('buildAckPacket meniru AckPackageConfigUtils.configAck', () {
      expect(
        S11BleProtocol.toHexString(S11BleProtocol.buildAckPacket(cmd: 2, key: 11)),
        equals('FD 00 05 10 02 0B 00 00 01'),
      );
    });

    test('S11FrameAssembler merakit frame DF yang terpecah dan ACK FD', () {
      final Uint8List frame = S11BleProtocol.addSumCheck(
        S11BleProtocol.getSendByte(cmd: 0xF3, key: 0, payload: List<int>.filled(20, 7)),
      );
      final S11FrameAssembler assembler = S11FrameAssembler();
      expect(assembler.feed(frame.sublist(0, 20)), isNull);
      expect(assembler.feed(frame.sublist(20)), equals(frame));
      final Uint8List ack = S11BleProtocol.buildAckPacket(cmd: 3, key: 0);
      expect(assembler.feed(ack), equals(ack));
    });

    test('getSendByte wraps empty payload with 8-byte 0xDF header', () {
      final Uint8List packet = S11BleProtocol.getSendByte(cmd: 2, key: 1);
      expect(
        packet,
        equals(Uint8List.fromList(<int>[0xDF, 0x00, 0x05, 0x02, 0x01, 0x01, 0x00, 0x00])),
      );
    });

    test('buildTimeSyncPacket bit-packs year, month, day, hour, minute, second', () {
      final DateTime sampleTime = DateTime(2026, 11, 27, 22, 30, 44);
      final Uint8List packet = S11BleProtocol.buildTimeSyncPacket(sampleTime);

      expect(packet.length, equals(12));
      expect(packet[0], equals(0xDF));
      expect(packet[1], equals(0x00));
      expect(packet[2], equals(0x09)); // payload(4) + 5
      expect(packet[3], equals(0x02)); // cmd = 2
      expect(packet[4], equals(0x01)); // version = 1 (IssuedUtil.PROTOCOL_VERSION)
      expect(packet[5], equals(0x01)); // key = 1
      expect(packet[6], equals(0x00));
      expect(packet[7], equals(0x04)); // payload length = 4

      // Verify exact formula from docs/S11_BLE_PROTOCOL.md
      const int y = 26;
      const int m = 11;
      const int d = 27;
      const int h = 22;
      const int min = 30;
      const int s = 44;
      expect(packet[8], equals(((y << 2) | ((m & 0xFF) >> 2)) & 0xFF));
      expect(packet[9], equals((((m & 3) << 6) | (d << 1) | (h >> 4)) & 0xFF));
      expect(packet[10], equals((((h & 15) << 4) | (min >> 2)) & 0xFF));
      expect(packet[11], equals((((min & 3) << 6) | s) & 0xFF));
    });

    test('buildTelegramNotificationPacket strips non-ASCII, caps at 40 chars, uses cmd=2, key=18, appType=21', () {
      final Uint8List packet = S11BleProtocol.buildTelegramNotificationPacket(
        title: 'Telegram • Andi 🔥',
        content: 'Halo, ini tes pesan S11 yang sangat panjang sekali',
      );

      expect(packet[0], equals(0xDF));
      expect(packet[3], equals(2)); // cmd = 2
      expect(packet[5], equals(18)); // key = 18 (0x12)
      expect(packet[8], equals(21)); // payload[0] = 21 (tipe Telegram asli)
      expect(packet[9], equals(0x00));
      expect(packet[10], equals(0x00));

      final String decoded = ascii.decode(packet.sublist(11));
      expect(decoded.length, lessThanOrEqualTo(40));
      expect(decoded, equals('Telegram  Andi: Halo, ini tes pesan S11 '));
    });

    test('default Telegram test text fits exact 40 ASCII chars', () {
      final Uint8List packet = S11BleProtocol.buildTelegramNotificationPacket(
        title: 'Telegram - Andi',
        content: 'Halo, ini tes pesan S11',
      );
      final String decoded = ascii.decode(packet.sublist(11));
      expect(decoded, equals('Telegram - Andi: Halo, ini tes pesan S11'));
      expect(decoded.length, equals(40));
    });

    test('truncateUtf8Safely caps at 196 bytes without corrupting multi-byte UTF-8', () {
      final String longMultibyte = 'Halo 🔥' * 50;
      final Uint8List truncated = S11BleProtocol.truncateUtf8Safely(
        longMultibyte,
        S11BleProtocol.maxMessageUtf8Bytes,
      );

      expect(truncated.length, lessThanOrEqualTo(196));
      expect(() => utf8.decode(truncated), returnsNormally);
    });

    test('buildIncomingCallPacket uses cmd=2, key=17, status=1 and UTF-8 caller name', () {
      final Uint8List packet = S11BleProtocol.buildIncomingCallPacket(
        callerName: 'Budi WhatsApp',
        status: S11BleProtocol.callStatusIncoming,
      );

      expect(packet[0], equals(0xDF));
      expect(packet[3], equals(2)); // cmd = 2
      expect(packet[5], equals(17)); // key = 17 (0x11)
      expect(packet[8], equals(1)); // payload[0] = 1 (incoming ringing)
      expect(packet[9], equals(0x00));
      expect(utf8.decode(packet.sublist(10)), equals('Budi WhatsApp'));
    });

    test('splitIntoChunks splits packets > 20 bytes into <= 20-byte chunks sequentially', () {
      final Uint8List largePacket = S11BleProtocol.buildTelegramNotificationPacket(
        title: 'Telegram • Andi',
        content: 'Halo! Ini pesan uji coba ke Smartwatch S11.',
      );
      expect(largePacket.length, greaterThan(20));

      final List<Uint8List> chunks = S11BleProtocol.splitIntoChunks(largePacket);
      expect(chunks.length, greaterThan(1));
      for (int i = 0; i < chunks.length; i++) {
        expect(chunks[i].length, lessThanOrEqualTo(20));
        if (i < chunks.length - 1) {
          expect(chunks[i].length, equals(20));
        }
      }

      final List<int> reassembled = chunks.expand((Uint8List c) => c).toList();
      expect(reassembled, equals(largePacket));
    });

    test('buildEnableNotifySwitchesPacket produces exact 19-byte cmd=2 key=7 frame', () {
      final Uint8List packet = S11BleProtocol.buildEnableNotifySwitchesPacket();
      expect(packet.length, equals(19));
      expect(
        S11BleProtocol.toHexString(packet),
        equals('DF 00 10 02 01 07 00 0B 01 01 00 00 01 00 00 00 01 00 00'),
      );
    });

    test('handshake builders produce exact GetFeatures, RequestBtStatus, and PairStatus frames', () {
      expect(
        S11BleProtocol.toHexString(S11BleProtocol.buildGetDeviceFeaturesPacket()),
        equals('DF 00 05 19 01 00 00 00'),
      );
      expect(
        S11BleProtocol.toHexString(
          S11BleProtocol.buildRequestBtConnectStatusPacket(),
        ),
        equals('DF 00 05 02 01 3C 00 00'),
      );
      expect(
        S11BleProtocol.toHexString(
          S11BleProtocol.buildPairStatusPacket(paired: true),
        ),
        equals('DF 00 06 1F 01 02 00 01 01'),
      );
      expect(
        S11BleProtocol.toHexString(
          S11BleProtocol.buildFindBraceletPacket(vibrate: true),
        ),
        equals('DF 00 06 02 01 0B 00 01 01'),
      );
    });
  });

  group('S11 Dashboard & BLE Service Integration Tests', () {
    const String savedMac = '41:42:1A:84:D7:98';
    final Map<String, Object> registered = <String, Object>{
      'app_onboarding_done': true,
      'app_user_profile': jsonEncode(<String, Object>{
        'name': 'Budi Santoso',
        'gender': 1,
        'age': 25,
        'heightCm': 172,
        'weightKg': 68,
        'stepGoal': 8000,
      }),
    };

    Future<(FakeS11BleAdapter, S11BleService)> boot(
      WidgetTester tester,
      Map<String, Object> prefs, {
      bool autoAck = true,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final FakeS11BleAdapter adapter =
          FakeS11BleAdapter(simulatedBatteryLevel: 92, autoAck: autoAck);
      final S11BleService service = S11BleService(
        adapter: adapter,
        clock: () => DateTime(2026, 11, 27, 22, 30, 0),
        batteryPollInterval: Duration.zero,
      );
      await tester.pumpWidget(
        S11CompanionApp(
          key: UniqueKey(),
          viewModel: S11DashboardViewModel(
            bleService: service,
            autoReconnectInterval: Duration.zero,
          ),
          appController: AppController(),
          splashDuration: Duration.zero,
        ),
      );
      await tester.pumpAndSettle();
      return (adapter, service);
    }

    void expectNoLayoutError(WidgetTester tester, String where) {
      final Object? error = tester.takeException();
      if (error != null) {
        final String detail = error is FlutterError ? error.toStringDeep() : '$error';
        fail('Error tata letak di $where: $detail');
      }
    }

    Future<void> reveal(WidgetTester tester, Finder target) async {
      await tester.scrollUntilVisible(
        target,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    Future<void> openTab(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    List<(int, int)> cmdKeys(FakeS11BleAdapter a) =>
        a.writtenPackets.map((Uint8List p) => (p[4], p[6])).toList();

    testWidgets('pengaturan band: kirim ke jam dan tersimpan; sakelar notifikasi', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, _) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      int sentSoFar = adapter.writtenPackets.length;

      await openTab(tester, 'nav_profile');
      final Finder open = find.byKey(const Key('open_band_settings'));
      await reveal(tester, open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan band'), findsWidgets);

      // Format 24 jam dimatikan -> (2, 26) dengan payload [1] (12 jam).
      final Finder h24 = find.byKey(const Key('band_24h'));
      await reveal(tester, h24);
      await tester.tap(h24);
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.length, equals(sentSoFar + 1));
      expect((adapter.writtenPackets.last[4], adapter.writtenPackets.last[6]), equals((2, 26)));
      expect(adapter.writtenPackets.last[9], equals(1));

      // Pengingat air minum: aktifkan -> (2, 33) [skipLunch, on, 4, 8, 22, 127].
      sentSoFar = adapter.writtenPackets.length;
      final Finder drink = find.byKey(const Key('band_drink'));
      await reveal(tester, drink);
      await tester.tap(drink);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('drink_enabled')));
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.length, equals(sentSoFar + 1));
      expect((adapter.writtenPackets.last[4], adapter.writtenPackets.last[6]), equals((2, 33)));
      expect(adapter.writtenPackets.last.sublist(9, 15), equals(<int>[1, 1, 4, 8, 22, 127]));
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Pengingat pesan: Telegram dimatikan -> kirim ulang sakelar lama (key 7) dan baru (key 34).
      sentSoFar = adapter.writtenPackets.length;
      final Finder notify = find.byKey(const Key('band_notify'));
      await reveal(tester, notify);
      await tester.tap(notify);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notification_access_status')), findsOneWidget);
      await tester.tap(find.byKey(const Key('notify_telegram')));
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.length, equals(sentSoFar + 2));
      expect(adapter.writtenPackets[sentSoFar][6], equals(7));
      expect(adapter.writtenPackets[sentSoFar + 1][6], equals(34));
      expect(adapter.writtenPackets[sentSoFar + 1][17], equals(0x10)); // Telegram mati

      // Pengaturan tersimpan lokal.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String saved = prefs.getString('app_band_settings') ?? '';
      expect(saved, contains('"is24Hour":false'));
      expect(saved, contains('"telegram":false'));
    });

    testWidgets('angkat tangan: kirim rentang (key 9) lalu sepanjang hari (key 58), pesan umum', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, _) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      final int before = adapter.writtenPackets.length;

      // Angkat tangan ditahan: tidak ada di Pengaturan band, hanya di Log & eksperimen.
      await openTab(tester, 'nav_profile');
      final Finder open = find.byKey(const Key('open_band_settings'));
      await reveal(tester, open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('band_hand_raise')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      final Finder devTools = find.byKey(const Key('open_dev_tools'));
      await reveal(tester, devTools);
      await tester.tap(devTools);
      await tester.pumpAndSettle();
      final Finder hand = find.byKey(const Key('dev_hand_raise'));
      await reveal(tester, hand);
      await tester.tap(hand);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('hand_raise_enabled')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(adapter.writtenPackets.length, equals(before + 2));
      final Uint8List range = adapter.writtenPackets[before];
      final Uint8List allDay = adapter.writtenPackets[before + 1];
      expect((range[4], range[6]), equals((2, 9)));
      expect(range.sublist(9, 14), equals(<int>[1, 1, 0x68, 5, 0x28])); // aktif, 06:00 - 22:00
      expect((allDay[4], allDay[6]), equals((2, 58)));
      expect(allDay[9], equals(1)); // bawaan: sepanjang hari

      // Umpan balik memakai bahasa sehari-hari.
      expect(find.text('Pengaturan disimpan.'), findsOneWidget);

      // Matikan "sepanjang hari" -> key 58 bernilai 0.
      await tester.tap(find.byKey(const Key('hand_raise_allday')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(adapter.writtenPackets.last[6], equals(58));
      expect(adapter.writtenPackets.last[9], equals(0));
    });

    testWidgets('jam tidak menjawab: pesan jujur di pengaturan dan peringatan koneksi', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, S11BleService service) = await boot(
        tester,
        <String, Object>{...registered, 's11_saved_remote_id': savedMac},
        autoAck: false,
      );
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(adapter.scanCalls, equals(1));
      final int beforeToggle = adapter.writtenPackets.length;
      // Tanpa ACK sama sekali, peringatan koneksi memang pantas muncul.
      expect(service.statusMessage, contains('Jam belum merespons'));

      await openTab(tester, 'nav_profile');
      final Finder open = find.byKey(const Key('open_band_settings'));
      await reveal(tester, open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      final Finder h24 = find.byKey(const Key('band_24h'));
      await reveal(tester, h24);
      await tester.tap(h24);
      await tester.pump();
      await tester.pump(const Duration(seconds: 8)); // lewat dua kali batas tunggu jawaban jam
      await tester.pump();
      expect(
        find.text('Pengaturan disimpan di HP, tetapi jam belum mengonfirmasi. Nyalakan layar jam lalu coba lagi.'),
        findsOneWidget,
      );
      // Paket yang tak dijawab dikirim ulang satu kali.
      final List<Uint8List> repeats = adapter.writtenPackets
          .skip(beforeToggle)
          .where((Uint8List p) => p[4] == 2 && p[6] == 26)
          .toList();
      expect(repeats.length, equals(2));
    });

    testWidgets('notifikasi nyata Telegram/WhatsApp diteruskan ke jam sesuai sakelar', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, S11BleService service) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      final int baseline = adapter.writtenPackets.length;

      Future<void> deliver(Map<String, Object?> event) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          's11/notifications',
          const StandardMethodCodec().encodeMethodCall(MethodCall('onNotification', event)),
          (ByteData? _) {},
        );
        await tester.pump();
      }

      await deliver(<String, Object?>{
        'package': 'org.telegram.messenger',
        'title': 'Andi 😀',
        'text': 'Halo, apa kabar?',
        'category': 'msg',
      });
      expect(adapter.writtenPackets.length, equals(baseline + 1));
      final Uint8List tg = adapter.writtenPackets.last;
      expect((tg[4], tg[6]), equals((2, 18)));
      expect(tg[9], equals(21)); // Telegram
      expect(utf8.decode(tg.sublist(12)), equals('Andi:Halo, apa kabar?'));

      await deliver(<String, Object?>{
        'package': 'com.whatsapp',
        'title': 'Budi',
        'text': 'Pagi',
        'category': 'msg',
      });
      expect(adapter.writtenPackets.length, equals(baseline + 2));
      expect(adapter.writtenPackets.last[9], equals(8)); // WhatsApp

      // Sakelar WhatsApp dimatikan dari UI -> tidak diteruskan lagi.
      await openTab(tester, 'nav_profile');
      final Finder open = find.byKey(const Key('open_band_settings'));
      await reveal(tester, open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      final Finder notify = find.byKey(const Key('band_notify'));
      await reveal(tester, notify);
      await tester.tap(notify);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notify_whatsapp')));
      await tester.pumpAndSettle();
      expect(service.notifyToggles.whatsapp, isFalse);

      final int afterToggle = adapter.writtenPackets.length;
      await deliver(<String, Object?>{
        'package': 'com.whatsapp',
        'title': 'Citra',
        'text': 'Sudah sampai?',
        'category': 'msg',
      });
      expect(adapter.writtenPackets.length, equals(afterToggle));

      // Telegram masih aktif -> tetap diteruskan.
      await deliver(<String, Object?>{
        'package': 'org.telegram.messenger',
        'title': 'Dewi',
        'text': 'Rapat jam 3',
        'category': 'msg',
      });
      expect(adapter.writtenPackets.length, equals(afterToggle + 1));
      expect(adapter.writtenPackets.last[9], equals(21));
    });

    testWidgets('tata letak muat di layar ponsel kecil (360x740) tanpa overflow', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final void Function(FlutterErrorDetails)? previousHandler = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.dumpErrorToConsole(details);
        previousHandler?.call(details);
      };
      addTearDown(() => FlutterError.onError = previousHandler);

      // Onboarding + pendaftaran di layar sempit.
      await boot(tester, <String, Object>{});
      expectNoLayoutError(tester, 'onboarding');
      await tester.tap(find.byKey(const Key('onboarding_skip_button')));
      await tester.pumpAndSettle();
      expect(find.text('Kenalan dulu, yuk'), findsOneWidget);
      expectNoLayoutError(tester, 'pendaftaran');

      // Dashboard terhubung: setiap tab dirender tanpa overflow.
      final (FakeS11BleAdapter adapter, _) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(adapter.scanCalls, equals(1));
      expectNoLayoutError(tester, 'beranda');
      for (final String tab in <String>['nav_control', 'nav_profile', 'nav_home']) {
        await openTab(tester, tab);
        expectNoLayoutError(tester, tab);
      }

      // Halaman pengaturan band dan sub-halamannya.
      await openTab(tester, 'nav_profile');
      final Finder bg = find.byKey(const Key('open_background_settings'));
      await reveal(tester, bg);
      await tester.tap(bg);
      await tester.pumpAndSettle();
      expectNoLayoutError(tester, 'latar belakang');
      await tester.pageBack();
      await tester.pumpAndSettle();

      final Finder band = find.byKey(const Key('open_band_settings'));
      await reveal(tester, band);
      await tester.tap(band);
      await tester.pumpAndSettle();
      expectNoLayoutError(tester, 'pengaturan band');
      for (final String row in <String>[
        'band_notify',
        'band_alarm',
        'band_drink',
        'band_sedentary',
        'band_sleep',
        'band_heart_auto',
        'band_dnd',
      ]) {
        final Finder tile = find.byKey(Key(row));
        await reveal(tester, tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expectNoLayoutError(tester, row);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('alur awal: onboarding -> daftar data diri -> dashboard', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, _) = await boot(tester, <String, Object>{});

      // Onboarding 3 halaman.
      expect(find.text('Sambungkan jam S11-mu'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pantau kesehatan harian'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Notifikasi di pergelangan'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();

      // Pendaftaran: validasi lalu isi data.
      expect(find.text('Kenalan dulu, yuk'), findsOneWidget);
      final Finder submit = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Isi nama dulu ya'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('register_name_field')), 'Budi Santoso');
      await tester.enterText(find.byKey(const Key('register_age_field')), '25');
      await tester.enterText(find.byKey(const Key('register_height_field')), '172');
      await tester.enterText(find.byKey(const Key('register_weight_field')), '68');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      // Masuk dashboard; tanpa jam tersimpan tidak ada koneksi otomatis.
      expect(find.byKey(const Key('home_greeting_name')), findsOneWidget);
      expect(find.text('Budi'), findsOneWidget);
      expect(adapter.scanCalls, equals(0));
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_user_profile'), contains('Budi Santoso'));
      expect(prefs.getBool('app_onboarding_done'), isTrue);
    });

    testWidgets('sambung otomatis, handshake memakai profil, baterai real-time', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, S11BleService autoService) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });

      // Dibuka -> langsung menyambung ke MAC tersimpan tanpa scan ulang.
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(adapter.scanCalls, equals(1));
      expect(adapter.lastSavedDeviceIdReceived, equals(savedMac));
      expect(adapter.lastForceScanReceived, isFalse);
      expect(find.text('Terhubung'), findsWidgets);
      // Jam hanya meng-ACK verifikasi (seperti S11): tidak ada peringatan palsu.
      expect(autoService.statusMessage, isNot(contains('Jam belum merespons')));

      // Urutan handshake: verifikasi, waktu, profil, sakelar notifikasi (lama+baru), fitur, kesehatan.
      expect(
        cmdKeys(adapter),
        equals(<(int, int)>[(0xF0, 0), (2, 1), (2, 4), (2, 36), (2, 7), (2, 34), (25, 0), (5, 6), (5, 1)]),
      );

      // Profil jam = data pendaftaran (laki-laki, 25 th, 172 cm, 68 kg).
      final Uint8List profile = adapter.writtenPackets.firstWhere((Uint8List p) => p[4] == 2 && p[6] == 4);
      expect(profile.sublist(9, 13), equals(<int>[0x99, 86, 8, 0x80]));

      // Baterai terbaca otomatis setelah koneksi, lalu mengikuti notifikasi jam.
      expect(find.text('92%'), findsOneWidget);
      adapter.emitBattery(64);
      await tester.pumpAndSettle();
      expect(find.text('64%'), findsOneWidget);
    });

    testWidgets('kontrol: Telegram tipe 21, cari jam, log, dan ubah profil terkirim ke jam', (WidgetTester tester) async {
      final (FakeS11BleAdapter adapter, _) = await boot(tester, <String, Object>{
        ...registered,
        's11_saved_remote_id': savedMac,
      });
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      final int baseline = adapter.writtenPackets.length;

      await openTab(tester, 'nav_control');

      // Telegram memakai tipe 21 (bukan slot Facebook = 4).
      final Finder telegram = find.byKey(const Key('test_telegram_notification_button'));
      await reveal(tester, telegram);
      await tester.tap(telegram);
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.length, equals(baseline + 1));
      final Uint8List tg = adapter.writtenPackets.last;
      expect(tg[6], equals(18));
      expect(tg[9], equals(21));
      expect(ascii.decode(tg.sublist(12)), equals('Telegram - Andi: Halo, ini tes pesan S11'));

      final Finder find1 = find.byKey(const Key('test_find_bracelet_button'));
      await reveal(tester, find1);
      await tester.tap(find1);
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.last[6], equals(11));
      expect(adapter.writtenPackets.last[9], equals(1));

      final Finder syncTime = find.byKey(const Key('manual_sync_time_button'));
      await reveal(tester, syncTime);
      await tester.tap(syncTime);
      await tester.pumpAndSettle();
      expect(adapter.writtenPackets.last[6], equals(1));
      await reveal(tester, find.byKey(const Key('last_sync_time_text')));
      expect(find.textContaining('2026-11-27 22:30:00'), findsOneWidget);

      // Log (di Profil, bukan menu utama) menampilkan paket Telegram bertipe 21 dan riwayat koneksi.
      await openTab(tester, 'nav_profile');
      final Finder devTools = find.byKey(const Key('open_dev_tools'));
      await reveal(tester, devTools);
      await tester.tap(devTools);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connection_history_line')), findsWidgets);
      expect(find.textContaining('Aplikasi dimulai'), findsOneWidget);
      expect(find.textContaining('Tersambung ke'), findsWidgets);
      await reveal(tester, find.textContaining('Push Telegram (cmd=2, key=18, tipe=21)'));
      expect(find.textContaining('Push Telegram (cmd=2, key=18, tipe=21)'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Ubah nama dan berat -> profil dan nama dikirim ulang ke jam.
      expect(find.byKey(const Key('profile_name_text')), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit_profile_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('register_name_field')), 'Ryan Pratama');
      await tester.enterText(find.byKey(const Key('register_weight_field')), '70');
      final Finder save = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      final Uint8List nameFrame = adapter.writtenPackets.last;
      final Uint8List profileFrame = adapter.writtenPackets[adapter.writtenPackets.length - 2];
      expect((profileFrame[4], profileFrame[6]), equals((2, 4)));
      expect(profileFrame.sublist(9, 13), equals(<int>[0x99, 86, 8, 0xC0])); // (70 & 7) << 5 = 0xC0
      expect((nameFrame[4], nameFrame[6]), equals((2, 36)));
      expect(nameFrame[9], equals('Ryan Pratama'.length));
      expect(utf8.decode(nameFrame.sublist(10)), equals('Ryan Pratama'));

      // Putuskan koneksi dari profil.
      await reveal(tester, find.byKey(const Key('disconnect_button')));
      await tester.tap(find.byKey(const Key('disconnect_button')));
      await tester.pumpAndSettle();
      expect(find.text('Terputus'), findsWidgets);
    });

    test('auth handshake: verifikasi -> unlock -> info -> bind digerakkan balasan jam', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final FakeS11BleAdapter adapter = FakeS11BleAdapter();
      final S11BleService service = S11BleService(adapter: adapter, batteryPollInterval: Duration.zero);

      Uint8List watchFrame(int cmd, List<int> payload) => S11BleProtocol.addSumCheck(
            S11BleProtocol.getSendByte(cmd: cmd, key: 0, payload: payload),
          );
      Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 40));
      List<int> cmds() => adapter.writtenPackets.map((Uint8List p) => p[4]).toList();

      final Future<void> connecting = service.scanAndConnect();
      await settle();

      // 1. App mengirim verifikasi 0xF0 dengan payload 8 byte.
      expect(adapter.writtenPackets.first[4], equals(0xF0));
      final List<int> code = adapter.writtenPackets.first.sublist(9, 17);
      final int expected = S11BleProtocol.verificationCodeOf(code);

      // 2. Jam membalas 0xF0 (byte indeks 10 = kode) -> app ACK lalu kirim unlock 0xF1.
      adapter.emitIncomingNotification(watchFrame(0xF0, <int>[0, expected]));
      await settle();
      expect(adapter.writtenPackets[1][0], equals(0xFD)); // ACK ke jam
      expect(adapter.writtenPackets[2][4], equals(0xF1)); // unlock

      // 3. Jam membalas 0xF1 -> app minta info 0xF3.
      adapter.emitIncomingNotification(watchFrame(0xF1, <int>[0]));
      await settle();
      expect(cmds().contains(0xF3), isTrue);

      // 4. Jam membalas 0xF3 -> app mengirim bind cmd=3 dengan kode 8 karakter.
      adapter.emitIncomingNotification(watchFrame(0xF3, <int>[0]));
      await settle();
      final Uint8List bind = adapter.writtenPackets.lastWhere((Uint8List p) => p[0] == 0xDF && p[4] == 3);
      expect(bind.length, equals(9 + 8 + 0));
      expect(S11FrameAssembler.hasValidChecksum(bind), isTrue);

      // 5. ACK sukses atas bind dari jam menyelesaikan handshake tanpa menunggu timeout.
      adapter.emitIncomingNotification(
        S11BleProtocol.buildAckPacket(cmd: 3, key: 0),
      );
      await connecting;
      expect(adapter.writtenPackets.last[4], equals(5)); // sinkron kesehatan terakhir
      expect(service.statusMessage, isNot(contains('belum menyelesaikan')));
    });
  });
}
