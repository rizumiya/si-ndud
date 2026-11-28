import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/s11_models.dart';

/// Implementasi protokol biner HryFine untuk Smartwatch S11
/// sesuai spesifikasi `docs/S11_BLE_PROTOCOL.md`.
class S11BleProtocol {
  const S11BleProtocol._();

  /// Byte header paket kirim HryFine (`ACK_HEADER` = -33 = `0xDF`).
  static const int ackHeader = 0xDF;

  /// Header paket konfirmasi/balasan (`ACK_RESPONSE_HEADER`, -3).
  static const int ackResponseHeader = 0xFD;

  /// Versi protokol tetap (`0x01`).
  static const int protocolVersion = 0x01;

  /// Command group untuk pengaturan waktu, panggilan, dan push notifikasi (`cmd = 2`).
  static const int cmdSettingsAndNotification = 0x02;

  /// Command group informasi & kapabilitas perangkat (`cmd = 25` / `0x19`).
  static const int cmdDeviceInfo = 25;

  /// Command group kontrol binding / pairing HryFine (`cmd = 31` / `0x1F`).
  static const int cmdBindControl = 31;

  /// Command key sinkronisasi waktu (`key = 1`).
  static const int keyTimeSync = 0x01;

  /// Command key pengaktif sakelar notifikasi (`SettingIssuedUtils.settingNotify`, `key = 7`).
  static const int keyNotifySwitch = 7;

  /// Key profil pengguna (`setProfile`, cmd = 2, key = 4).
  static const int keySetProfile = 4;

  /// Command key cari jam / test getar motor (`findBracelet`, `key = 11` / `0x0B`).
  static const int keyFindBracelet = 11;

  /// Command key push panggilan masuk (`key = 17` / `0x11`).
  static const int keyIncomingCall = 17;

  /// Command key push notifikasi pesan (`key = 18` / `0x12`).
  static const int keyMessagePush = 18;

  /// Command key permintaan fitur perangkat (`cmd = 25`, `key = 0`).
  static const int keyGetDeviceFeatures = 0;

  /// Command key permintaan status koneksi BT Classic/BLE (`cmd = 2`, `key = 60` / `0x3C`).
  static const int keyRequestBtConnectStatus = 60;

  /// Command key status pairing HryFine (`cmd = 31`, `key = 2`).
  static const int keyPairStatus = 2;

  /// Kode tipe aplikasi pada `payload[0]` untuk Push Notifikasi Pesan (`key = 18`).
  static const int appTypeSms = 1;
  static const int appTypeTelegram = 21; // Tipe Telegram asli HryFine (MsgPushHelper.getNewType)
  static const int appTypeWhatsApp = 8;

  /// Status panggilan pada `payload[0]` untuk Push Panggilan Masuk (`key = 17`).
  static const int callStatusIncoming = 1;
  static const int callStatusEnded = 0;

  /// Batas maksimal panjang karakter teks notifikasi/panggilan uji coba agar aman dari buffer firmware.
  static const int maxNotificationTextChars = 40;

  /// Batas maksimal panjang UTF-8 string `"$title:$content"` pada paket pesan.
  static const int maxMessageUtf8Bytes = 196;

  /// Batas aman payload GATT per penulisan (default BLE ATT MTU 23 - 3 byte header = 20 byte).
  static const int maxBleMtuChunkBytes = 20;

  /// Menghapus seluruh karakter non-ASCII / emoji (di luar rentang 0x20..0x7E).
  static String sanitizeAscii(String text) {
    return text.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  }

  /// Membersihkan string ke ASCII lalu memotong maksimal [maxChars] karakter.
  static String sanitizeAndCapAscii(
    String text, {
    int maxChars = maxNotificationTextChars,
  }) {
    final String clean = sanitizeAscii(text);
    if (maxChars <= 0 || clean.isEmpty) return '';
    return clean.length <= maxChars ? clean : clean.substring(0, maxChars);
  }

  /// Membungkus `cmd`, `key`, dan `payload` dengan 8-byte header `0xDF` (`getSendByte`).
  ///
  /// Struktur Header (8 byte):
  /// - `[0]` : `0xDF` (`ACK_HEADER`)
  /// - `[1]` : `((payload.length + 5) >> 8) & 0xFF`
  /// - `[2]` : `(payload.length + 5) & 0xFF`
  /// - `[3]` : `cmd`
  /// - `[4]` : `0x01` (`PROTOCOL_VERSION`)
  /// - `[5]` : `key`
  /// - `[6]` : `(payload.length >> 8) & 0xFF`
  /// - `[7]` : `payload.length & 0xFF`
  /// - `[8..N]` : `payload`
  static Uint8List getSendByte({
    required int cmd,
    required int key,
    List<int> payload = const <int>[],
  }) {
    final int payloadLen = payload.length;
    final int frameLenAfterHeader = payloadLen + 5;
    final Uint8List packet = Uint8List(8 + payloadLen);

    packet[0] = ackHeader;
    packet[1] = (frameLenAfterHeader >> 8) & 0xFF;
    packet[2] = frameLenAfterHeader & 0xFF;
    packet[3] = cmd & 0xFF;
    packet[4] = protocolVersion;
    packet[5] = key & 0xFF;
    packet[6] = (payloadLen >> 8) & 0xFF;
    packet[7] = payloadLen & 0xFF;

    if (payloadLen > 0) {
      packet.setRange(8, 8 + payloadLen, payload);
    }
    return packet;
  }

  /// Menghasilkan 4-byte payload bit-packed untuk Sinkronisasi Waktu
  /// (Offset tahun = 2000, valid untuk 2000..2063).
  static Uint8List buildTimeSyncPayload(DateTime now) {
    final int y = (now.year - 2000).clamp(0, 63);
    final int m = now.month;
    final int d = now.day;
    final int h = now.hour;
    final int min = now.minute;
    final int s = now.second;

    return Uint8List.fromList(<int>[
      ((y << 2) | ((m & 0xFF) >> 2)) & 0xFF,
      (((m & 3) << 6) | (d << 1) | (h >> 4)) & 0xFF,
      (((h & 15) << 4) | (min >> 2)) & 0xFF,
      (((min & 3) << 6) | s) & 0xFF,
    ]);
  }

  /// Membentuk paket lengkap 12-byte Sinkronisasi Waktu (`cmd = 2`, `key = 1`).
  static Uint8List buildTimeSyncPacket([DateTime? dateTime]) {
    final Uint8List payload = buildTimeSyncPayload(dateTime ?? DateTime.now());
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyTimeSync,
      payload: payload,
    );
  }

  /// Membentuk paket 19-byte Pengaktif Sakelar Notifikasi (`SettingIssuedUtils.settingNotify`, `cmd = 2`, `key = 7`).
  ///
  /// Payload 11 byte `[1, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0]` mengaktifkan:
  /// - indeks `0`: Call (`1`)
  /// - indeks `1`: SMS (`1`)
  /// - indeks `4`: Facebook (`1`, tidak dipakai untuk Telegram lagi)
  /// - indeks `8`: WhatsApp (`1`)
  ///
  /// Menghasilkan frame: `DF 00 10 02 01 07 00 0B 01 01 00 00 01 00 00 00 01 00 00`.
  static Uint8List buildEnableNotifySwitchesPacket({
    bool call = true,
    bool sms = true,
    bool whatsapp = true,
    bool telegram = true,
  }) {
    // Indeks 4 (slot Facebook di jam lama) mengikuti sakelar Telegram.
    final List<int> payload = <int>[
      call ? 1 : 0,
      sms ? 1 : 0,
      0,
      0,
      telegram ? 1 : 0,
      0,
      0,
      0,
      whatsapp ? 1 : 0,
      0,
      0,
    ];
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyNotifySwitch,
      payload: payload,
    );
  }

  /// Key pengaturan sakelar notifikasi versi baru (`KEY_SETTING_NEW_REMIND`).
  static const int keyNewRemind = 34;

  /// Sakelar notifikasi versi baru (`SettingIssuedUtils.settingNewNotify`, `cmd = 2, key = 34`).
  ///
  /// Setiap byte memuat dua aplikasi: nibble bawah `show + (on << 1)` dan nibble atas
  /// `(show << 4) + (on << 5)`. Mengaktifkan: panggilan & SMS (byte 0), WhatsApp (byte 5),
  /// dan **Telegram** (byte 8, nibble atas).
  static Uint8List buildEnableNewNotifySwitchesPacket({
    bool call = true,
    bool sms = true,
    bool whatsapp = true,
    bool telegram = true,
  }) {
    // Setiap aplikasi: show + (on << 1) (nibble bawah) atau (show << 4) + (on << 5) (atas).
    final List<int> payload = <int>[
      (call ? 0x03 : 0x01) | (sms ? 0x30 : 0x10), // Tel (bawah) + SMS (atas)
      0, 0, 0,
      0, // Facebook + Twitter: tidak dipakai
      whatsapp ? 0x03 : 0x01, // WhatsApp (bawah), Snapchat tidak dipakai
      0, 0,
      telegram ? 0x30 : 0x10, // KakaoTalk (bawah) tak dipakai, Telegram (atas)
      0, 0, 0,
      0,
      0, // MAX
      0, 0, 0, 0, 0, 0,
    ];
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyNewRemind,
      payload: payload,
    );
  }

  /// Command data olahraga/kesehatan (`CommandID.COMMAND_ID_SPORT_INFO`).
  static const int cmdSportInfo = 5;
  static const int keySyncAllHistory = 1;
  static const int keyRealTimeStep = 6;

  /// Aktif/nonaktifkan dorongan langkah real-time (`SportIssuedUtil.realTimeStep`).
  static Uint8List buildRealTimeStepSwitchPacket({bool enabled = true}) =>
      getSendByte(
        cmd: cmdSportInfo,
        key: keyRealTimeStep,
        payload: <int>[enabled ? 1 : 0],
      );

  /// Minta jam mengirim seluruh riwayat (`SportIssuedUtil.syncAllHistory`).
  static Uint8List buildSyncAllHistoryPacket() =>
      getSendByte(cmd: cmdSportInfo, key: keySyncAllHistory);

  // ---- Pengaturan band (SettingIssuedUtils HryFine) ----
  static const int keySetAlarm = 2;
  static const int keySedentary = 5;
  static const int keyWearingWay = 6;
  static const int keyPowerSave = 8;
  static const int cmdGetFunction = 26;
  static const int keyPowerSaveSwitch = 9;
  static const int keyHandRaise = 9;
  static const int keySleepMonitor = 15;
  static const int keyDnd = 20;
  static const int keyHeartAuto = 22;
  static const int keyHourFormat = 26;
  static const int keyDrinkWater = 33;
  static const int keyUserName = 36;
  static const int keyAllDayLightUp = 58;
  static const int maxUserNameBytes = 16;
  static const int cmdRestoreFactory = 13;
  static const int cmdUnbindDevice = 4;

  static List<int> _minutes(int minutes) =>
      <int>[(minutes >> 8) & 0xFF, minutes & 0xFF];

  /// Alarm (`settingAlarmClock`): 5 byte per alarm; daftar kosong menghapus semua alarm.
  /// [entries] berisi `(tanggalAlarm, slot, maskHari)`; tanggal menentukan hari alarm sekali.
  static Uint8List buildAlarmListPacket(
    List<({DateTime when, int slot, int repeatMask})> entries,
  ) {
    final List<int> payload = <int>[];
    for (final ({DateTime when, int slot, int repeatMask}) e in entries) {
      final DateTime t = e.when;
      payload
        ..add((((t.year - 2000) << 2) + ((t.month & 15) >> 2)) & 0xFF)
        ..add((((t.month & 3) << 6) + (t.day << 1) + (t.hour >> 4)) & 0xFF)
        ..add((((t.hour & 15) << 4) + (t.minute >> 2)) & 0xFF)
        ..add((((t.minute & 3) << 6) + (e.slot << 3)) & 0xFF)
        ..add(e.repeatMask & 0x7F);
    }
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keySetAlarm,
      payload: payload,
    );
  }

  /// Pengingat air minum (`settingDrinkWater`, `key = 33`).
  static Uint8List buildDrinkWaterPacket({
    required bool enabled,
    required int intervalMinutes,
    required int startHour,
    required int endHour,
    required int repeatMask,
    required bool skipLunch,
  }) =>
      getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keyDrinkWater,
        payload: <int>[
          skipLunch ? 1 : 0,
          enabled ? 1 : 0,
          (intervalMinutes ~/ 15) & 0xFF,
          startHour & 0xFF,
          endHour & 0xFF,
          repeatMask & 0x7F,
        ],
      );

  /// Pengingat duduk lama (`settingSedentaryRemind`, `key = 5`).
  static Uint8List buildSedentaryPacket({
    required bool enabled,
    required int stepThreshold,
    required int intervalMinutes,
    required int startHour,
    required int endHour,
    required int repeatMask,
    required bool skipLunch,
  }) =>
      getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keySedentary,
        payload: <int>[
          skipLunch ? 1 : 0,
          enabled ? 1 : 0,
          (stepThreshold >> 8) & 0xFF,
          stepThreshold & 0xFF,
          ((intervalMinutes - 30) ~/ 15) & 0xFF,
          startHour & 0xFF,
          endHour & 0xFF,
          repeatMask & 0x7F,
        ],
      );

  /// Sakelar berentang: jangan ganggu (`20`), angkat tangan (`9`), pemantauan tidur (`15`).
  static Uint8List buildRangeSwitchPacket({
    required int key,
    required bool enabled,
    required int startMinutes,
    required int endMinutes,
  }) =>
      getSendByte(
        cmd: cmdSettingsAndNotification,
        key: key,
        payload: <int>[
          enabled ? 1 : 0,
          ..._minutes(startMinutes),
          ..._minutes(endMinutes),
        ],
      );

  /// Pengukuran detak jantung otomatis (`setHeartAuto`, `key = 22`).
  static Uint8List buildHeartAutoPacket({
    required bool enabled,
    required int intervalMinutes,
    required int startMinutes,
    required int endMinutes,
  }) =>
      getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keyHeartAuto,
        payload: <int>[
          enabled ? 1 : 0,
          0, // heartSleep
          ..._minutes(intervalMinutes),
          ..._minutes(startMinutes),
          ..._minutes(endMinutes),
        ],
      );

  /// Format jam (`settingHourUnit`, `key = 26`): `0` = 24 jam, `1` = 12 jam.
  static Uint8List buildHourFormatPacket({required bool is24Hour}) => getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keyHourFormat,
        payload: <int>[is24Hour ? 0 : 1],
      );

  /// Mode hemat daya yang dipakai menu HryFine (`settingPowerSave`, `cmd = 26, key = 9`).
  /// (`cmd = 2, key = 8` adalah penghemat daya sisi jam dan tidak dijawab S11.)
  static Uint8List buildPowerSavePacket({required bool enabled}) => getSendByte(
        cmd: cmdGetFunction,
        key: keyPowerSaveSwitch,
        payload: <int>[enabled ? 1 : 0],
      );

  /// Tangan pemakaian (`setWearingWay`, `key = 6`): `1` = kiri, `2` = kanan.
  static Uint8List buildWearingWayPacket({required bool leftHand}) => getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keyWearingWay,
        payload: <int>[leftHand ? 1 : 2],
      );

  /// Layar menyala sepanjang hari saat tangan diangkat (`sendAllDayLightup`, `key = 58`).
  static Uint8List buildAllDayLightUpPacket({required bool enabled}) => getSendByte(
        cmd: cmdSettingsAndNotification,
        key: keyAllDayLightUp,
        payload: <int>[enabled ? 1 : 0],
      );

  /// Nama pengguna yang tampil di jam (`settingUserName`, `key = 36`): `[panjang, UTF-8...]`.
  static Uint8List buildUserNamePacket(String name) {
    final Uint8List bytes = truncateUtf8Safely(name.trim(), maxUserNameBytes);
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyUserName,
      payload: <int>[bytes.length, ...bytes],
    );
  }

  /// Kembalikan pengaturan pabrik (`restoreFactory`, `cmd = 13`).
  static Uint8List buildRestoreFactoryPacket() =>
      getSendByte(cmd: cmdRestoreFactory, key: 0);

  /// Lepaskan/unbind perangkat (`unbandleDevice`, `cmd = 4`).
  static Uint8List buildUnbindPacket() => getSendByte(cmd: cmdUnbindDevice, key: 0);

  /// Membersihkan teks untuk layar jam: buang emoji/karakter kontrol, rapikan spasi.
  static String cleanDisplayText(String text) {
    final StringBuffer out = StringBuffer();
    for (final int rune in text.runes) {
      if (rune > 0xFFFF) continue; // emoji & simbol di luar BMP
      if (rune < 0x20 && rune != 0x0A) continue;
      out.writeCharCode(rune == 0x0A ? 0x20 : rune);
    }
    return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Pesan aplikasi yang diteruskan ke jam (`messagePush`, `cmd = 2, key = 18`):
  /// payload `[tipe, 0, 0, "judul:isi" UTF-8 maksimal 196 byte]`.
  static Uint8List buildForwardedMessagePacket({
    required int appType,
    required String title,
    required String content,
  }) {
    final String cleanTitle = cleanDisplayText(title);
    final String cleanContent = cleanDisplayText(content);
    final String combined = cleanTitle.isEmpty
        ? cleanContent
        : (cleanContent.isEmpty ? cleanTitle : '$cleanTitle:$cleanContent');
    final Uint8List body = truncateUtf8Safely(combined, maxMessageUtf8Bytes);
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyMessagePush,
      payload: <int>[appType & 0xFF, 0, 0, ...body],
    );
  }

  /// Command ID autentikasi/handshake HryFine (`CommandID` di HryFine 3.8.26).
  static const int cmdFirmwareQuery = 0xF0; // -16: paket verifikasi acak
  static const int cmdUnlock = 0xF1; // -15: dikirim setelah verifikasi cocok
  static const int cmdDeviceInfoQuery = 0xF3; // -13: versi firmware & nama proyek
  static const int cmdBindDevice = 3; // ikat perangkat dengan kode pengguna 8 karakter

  /// Menyisipkan byte checksum pada indeks 3 (`NotifyWriteUtils.addSumCheck`).
  ///
  /// Checksum = jumlah seluruh byte frame (tanpa checksum) & 0xFF. Hanya
  /// berlaku untuk frame ber-header `0xDF`; frame lain dikembalikan apa adanya.
  static Uint8List addSumCheck(Uint8List packet) {
    if (packet.length < 3 || packet[0] != ackHeader) return packet;
    int sum = 0;
    for (final int b in packet) {
      sum += b;
    }
    final Uint8List out = Uint8List(packet.length + 1);
    out.setRange(0, 3, packet);
    out[3] = sum & 0xFF;
    out.setRange(4, out.length, packet, 3);
    return out;
  }

  /// Frame ACK dari app ke jam (`AckPackageConfigUtils.configAck`).
  static Uint8List buildAckPacket({
    required int cmd,
    required int key,
    int param = 0,
    int status = 1,
  }) {
    final Uint8List packet = Uint8List.fromList(<int>[
      ackResponseHeader,
      0,
      5,
      0,
      cmd & 0xFF,
      key & 0xFF,
      (param >> 8) & 0xFF,
      param & 0xFF,
      status & 0xFF,
    ]);
    int sum = 0;
    for (final int b in packet) {
      sum += b;
    }
    packet[3] = sum & 0xFF;
    return packet;
  }

  /// Kode verifikasi yang diharapkan dari jam: jumlah `(b ^ 255)` & 0xFF.
  static int verificationCodeOf(List<int> code) {
    int sum = 0;
    for (final int b in code) {
      sum += (b & 0xFF) ^ 0xFF;
    }
    return sum & 0xFF;
  }

  /// Paket verifikasi (`getVerification`): `cmd = 0xF0, key = 0`, payload 8 karakter ASCII.
  static Uint8List buildVerificationPacket(List<int> code) =>
      getSendByte(cmd: cmdFirmwareQuery, key: 0, payload: code);

  /// Paket unlock (`cmd = 0xF1, key = 0, payload = [0]`).
  static Uint8List buildUnlockPacket() =>
      getSendByte(cmd: cmdUnlock, key: 0, payload: const <int>[0]);

  /// Permintaan info perangkat (`cmd = 0xF3, key = 0`).
  static Uint8List buildDeviceInfoQueryPacket() =>
      getSendByte(cmd: cmdDeviceInfoQuery, key: 0);

  /// Ikat perangkat (`bandleDevice`: `cmd = 3, key = 0`, payload kode pengguna ASCII).
  static Uint8List buildBindDevicePacket(String userCode) => getSendByte(
        cmd: cmdBindDevice,
        key: 0,
        payload: ascii.encode(userCode),
      );

  /// Membentuk paket profil pengguna (`setProfile`, `cmd = 2`, `key = 4`):
  /// gender, usia, tinggi (cm), berat dikemas lewat bit-shifting 4 byte.
  static Uint8List buildSetProfilePacket({
    int gender = 1,
    int age = 25,
    int height = 170,
    int weight = 65,
  }) {
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keySetProfile,
      payload: <int>[
        ((gender << 7) + age) & 0xFF,
        (height >> 1) & 0xFF,
        (((height & 1) << 7) + (weight >> 3)) & 0xFF,
        ((weight & 7) << 5) & 0xFF,
      ],
    );
  }

  /// Membentuk paket permintaan kapabilitas/fitur perangkat (`cmd = 25`, `key = 0`).
  ///
  /// Menghasilkan frame: `DF 00 05 19 01 00 00 00`.
  static Uint8List buildGetDeviceFeaturesPacket() {
    return getSendByte(
      cmd: cmdDeviceInfo,
      key: keyGetDeviceFeatures,
    );
  }

  /// Membentuk paket permintaan status koneksi Bluetooth (`cmd = 2`, `key = 60` / `0x3C`).
  ///
  /// Menghasilkan frame: `DF 00 05 02 01 3C 00 00`.
  static Uint8List buildRequestBtConnectStatusPacket() {
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyRequestBtConnectStatus,
    );
  }

  /// Membentuk paket status pairing HryFine (`cmd = 31`, `key = 2`).
  ///
  /// Menghasilkan frame saat `paired == true`: `DF 00 06 1F 01 02 00 01 01`.
  static Uint8List buildPairStatusPacket({bool paired = true}) {
    return getSendByte(
      cmd: cmdBindControl,
      key: keyPairStatus,
      payload: <int>[paired ? 1 : 0],
    );
  }

  /// Membentuk paket Cari Jam / Test Getar Motor (`findBracelet`, `cmd = 2`, `key = 11` / `0x0B`).
  ///
  /// Menghasilkan frame saat `vibrate == true`: `DF 00 06 02 01 0B 00 01 01`.
  static Uint8List buildFindBraceletPacket({bool vibrate = true}) {
    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyFindBracelet,
      payload: <int>[vibrate ? 1 : 0],
    );
  }

  /// Memotong string UTF-8 secara aman hingga maksimal [maxBytes] byte
  /// tanpa membelah karakter multibyte (emoji / karakter non-ASCII).
  static Uint8List truncateUtf8Safely(String text, int maxBytes) {
    if (maxBytes <= 0 || text.isEmpty) {
      return Uint8List(0);
    }

    final List<int> encoded = utf8.encode(text);
    if (encoded.length <= maxBytes) {
      return Uint8List.fromList(encoded);
    }

    int cutIndex = maxBytes;
    // Byte kelanjutan UTF-8 memiliki pola bit 10xxxxxx ((byte & 0xC0) == 0x80).
    // Mundur sampai menemukan awal karakter berikutnya agar tidak merusak karakter multibyte.
    while (cutIndex > 0 && (encoded[cutIndex] & 0xC0) == 0x80) {
      cutIndex--;
    }

    return Uint8List.fromList(encoded.sublist(0, cutIndex));
  }

  /// Membentuk paket Push Notifikasi Pesan (`cmd = 2`, `key = 18` / `0x12`).
  ///
  /// Struktur Payload:
  /// - `payload[0]`: Kode Tipe Aplikasi (`1` = SMS, `8` = WhatsApp, `21` = Telegram)
  /// - `payload[1]`: `0x00` (Reserved)
  /// - `payload[2]`: `0x00` (Reserved)
  /// - `payload[3..]`: ASCII `"$title: $content"` (maksimal [maxChars] karakter, default 40)
  static Uint8List buildMessagePushPacket({
    required int appType,
    required String title,
    required String content,
    int maxChars = maxNotificationTextChars,
  }) {
    final String cleanTitle = sanitizeAscii(title);
    final String cleanContent = sanitizeAscii(content);
    final String combined = switch ((cleanTitle.isEmpty, cleanContent.isEmpty)) {
      (true, true) => '',
      (false, true) => cleanTitle,
      (true, false) => cleanContent,
      (false, false) => '$cleanTitle: $cleanContent',
    };
    final String capped = sanitizeAndCapAscii(combined, maxChars: maxChars);
    final Uint8List textBytes =
        truncateUtf8Safely(capped, maxMessageUtf8Bytes);

    final Uint8List payload = Uint8List(3 + textBytes.length);
    payload[0] = appType & 0xFF;
    payload[1] = 0x00;
    payload[2] = 0x00;
    payload.setRange(3, 3 + textBytes.length, textBytes);

    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyMessagePush,
      payload: payload,
    );
  }

  /// Helper khusus untuk Push Notifikasi Telegram (`appType = 4`, `cmd = 2`, `key = 18`).
  static Uint8List buildTelegramNotificationPacket({
    required String title,
    required String content,
    int maxChars = maxNotificationTextChars,
  }) {
    return buildMessagePushPacket(
      appType: appTypeTelegram,
      title: title,
      content: content,
      maxChars: maxChars,
    );
  }

  /// Helper khusus untuk Push Notifikasi Pesan WhatsApp (`appType = 8`, `cmd = 2`, `key = 18`).
  static Uint8List buildWhatsAppMessagePacket({
    required String title,
    required String content,
    int maxChars = maxNotificationTextChars,
  }) {
    return buildMessagePushPacket(
      appType: appTypeWhatsApp,
      title: title,
      content: content,
      maxChars: maxChars,
    );
  }

  /// Membentuk paket Push Panggilan Masuk (`cmd = 2`, `key = 17` / `0x11`).
  ///
  /// Struktur Payload:
  /// - `payload[0]`: Status panggilan (`1` = Panggilan masuk / berdering, `0` atau `2` = Berakhir)
  /// - `payload[1]`: `0x00` (Reserved)
  /// - `payload[2..]`: Nama kontak atau nomor penelepon dalam ASCII bersih (maksimal 40 karakter)
  static Uint8List buildIncomingCallPacket({
    required String callerName,
    int status = callStatusIncoming,
    int maxChars = maxNotificationTextChars,
  }) {
    final String cappedCaller =
        sanitizeAndCapAscii(callerName, maxChars: maxChars);
    final Uint8List callerBytes =
        truncateUtf8Safely(cappedCaller, maxMessageUtf8Bytes);

    final Uint8List payload = Uint8List(2 + callerBytes.length);
    payload[0] = status & 0xFF;
    payload[1] = 0x00;
    payload.setRange(2, 2 + callerBytes.length, callerBytes);

    return getSendByte(
      cmd: cmdSettingsAndNotification,
      key: keyIncomingCall,
      payload: payload,
    );
  }

  /// Memecah [packet] menjadi potongan maksimal [chunkSize] byte secara berurutan
  /// agar aman dikirim melalui karakteristik BLE dengan batas MTU 20 byte.
  static List<Uint8List> splitIntoChunks(
    Uint8List packet, {
    int chunkSize = maxBleMtuChunkBytes,
  }) {
    if (chunkSize <= 0) {
      throw ArgumentError.value(chunkSize, 'chunkSize', 'Harus lebih besar dari 0');
    }
    if (packet.isEmpty) {
      return const <Uint8List>[];
    }
    if (packet.length <= chunkSize) {
      return <Uint8List>[packet];
    }

    final List<Uint8List> chunks = <Uint8List>[];
    for (int offset = 0; offset < packet.length; offset += chunkSize) {
      final int end =
          (offset + chunkSize < packet.length) ? offset + chunkSize : packet.length;
      chunks.add(Uint8List.sublistView(packet, offset, end));
    }
    return chunks;
  }

  /// Header paket masuk dari jam belum terverifikasi; terima header kirim
  /// (`0xDF`), balasan (`0xFD`), dan header lama (`0xAB`).
  static bool _isKnownHeader(int header) =>
      header == ackHeader || header == ackResponseHeader || header == 0xAB;

  /// Mem-parsing paket sensor kesehatan masuk dari `6e400003-b5a3-f393-e0a9-e50e24dcca9f`.
  static S11SensorSnapshot? parseIncomingSensorPacket(
    List<int> data, {
    S11SensorSnapshot? current,
  }) {
    if (data.length < 10 || !_isKnownHeader(data[0] & 0xFF)) {
      return null;
    }

    final int dataType = data[6] & 0xFF;
    final List<int> sensorData = data.sublist(9);
    final S11SensorSnapshot base = current ?? const S11SensorSnapshot();

    switch (dataType) {
      case 4: // Riwayat Detak Jantung (Heart Rate)
        if (sensorData.length < 4) return null;
        final int count = sensorData[3] & 0xFF;
        int? latestValidBpm;
        for (int i = 0; i < count; i++) {
          final int offset = 4 + (i * 8);
          if (offset + 7 >= sensorData.length) break;
          final int bpm = sensorData[offset + 7] & 0xFF;
          if (bpm >= 40 && bpm <= 160) {
            latestValidBpm = bpm;
          }
        }
        if (latestValidBpm == null) return null;
        return base.copyWith(heartRateBpm: latestValidBpm);

      case 12: // Total Langkah, Jarak & Kalori Harian
        if (sensorData.length < 12) return null;
        final int steps = _readUint32BigEndian(sensorData, 0);
        final int distance = _readUint32BigEndian(sensorData, 4);
        final int calorie = _readUint32BigEndian(sensorData, 8);
        return base.copyWith(
          steps: steps <= 240000 ? steps : base.steps,
          distanceMeters: distance <= 192000 ? distance : base.distanceMeters,
          calories: calorie <= 4464000 ? calorie : base.calories,
        );

      default:
        return null;
    }
  }

  static int _readUint32BigEndian(List<int> bytes, int offset) {
    return ((bytes[offset] & 0xFF) << 24) |
        ((bytes[offset + 1] & 0xFF) << 16) |
        ((bytes[offset + 2] & 0xFF) << 8) |
        (bytes[offset + 3] & 0xFF);
  }

  /// Mengubah array byte menjadi representasi string Hex (`DF 00 09 ...`).
  static String toHexString(List<int> bytes) {
    return bytes
        .map((int b) => (b & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
  }
}

/// Perakit frame masuk dari `6e400003` (`NotifyWriteUtils.dataHandle`).
///
/// Frame data jam berheader `0xDF` dengan panjang total `field panjang + 4`
/// dan bisa terpecah beberapa notifikasi; ACK berheader `0xFD` (9 byte).
class S11FrameAssembler {
  Uint8List? _buffer;
  int _filled = 0;

  /// Menambahkan satu notifikasi; mengembalikan frame lengkap atau `null`.
  Uint8List? feed(List<int> chunk) {
    if (chunk.isEmpty) return null;
    final int first = chunk[0] & 0xFF;
    final bool startsFrame =
        first == S11BleProtocol.ackHeader || first == S11BleProtocol.ackResponseHeader;

    if (_buffer != null && startsFrame) {
      // Frame sebelumnya tak lengkap; mulai ulang.
      _buffer = null;
      _filled = 0;
    }

    if (_buffer == null) {
      if (first == S11BleProtocol.ackResponseHeader) {
        return Uint8List.fromList(chunk);
      }
      if (first != S11BleProtocol.ackHeader || chunk.length < 3) return null;
      final int total = (((chunk[1] & 0xFF) << 8) + (chunk[2] & 0xFF)) + 4;
      _buffer = Uint8List(total);
      _filled = 0;
    }

    final Uint8List buffer = _buffer!;
    final int room = buffer.length - _filled;
    final int take = chunk.length < room ? chunk.length : room;
    buffer.setRange(_filled, _filled + take, chunk);
    _filled += take;

    if (_filled < buffer.length) return null;
    _buffer = null;
    _filled = 0;
    return buffer;
  }

  /// Checksum frame masuk valid jika jumlah semua byte selain indeks 3 sama dengan byte indeks 3.
  static bool hasValidChecksum(Uint8List frame) {
    if (frame.length < 4) return false;
    int sum = 0;
    for (int i = 0; i < frame.length; i++) {
      if (i != 3) sum += frame[i];
    }
    return (sum & 0xFF) == frame[3];
  }
}
