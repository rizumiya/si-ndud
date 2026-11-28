# Spesifikasi Protokol BLE & Arsitektur Pendamping Smartwatch S11 (HryFine)

Dokumen ini merupakan hasil *reverse engineering* dari `HryFine_3.8.26.apk` (`com.lianhezhuli.hyfit`) dan verifikasi GATT langsung menggunakan nRF Connect pada perangkat keras smartwatch **S11**.

---

## 1. Spesifikasi Bluetooth Low Energy (BLE)

* **Tipe Koneksi:** Bondless BLE (tanpa *system pairing* Bluetooth Android; terhubung langsung ke GATT server).
* **Target Perangkat:** Nama iklan BLE `S11` (contoh MAC: `41:42:1A:84:D7:98`).
* **Primary Communication Service (Nordic UART Service):**
  * **Service UUID:** `6e400001-b5a3-f393-e0a9-e50e24dcca9f`
  * **Write Characteristic (HP $\rightarrow$ Jam):** `6e400002-b5a3-f393-e0a9-e50e24dcca9f` (*Properties: `WRITE`, `WRITE NO RESPONSE`*)
  * **Notify Characteristic (Jam $\rightarrow$ HP):** `6e400003-b5a3-f393-e0a9-e50e24dcca9f` (*Properties: `NOTIFY`, `READ`*, Descriptor: `0x2902`)
* **Battery Service (Standar BLE):**
  * **Service UUID:** `0000180f-0000-1000-8000-00805f9b34fb` (`0x180F`)
  * **Battery Level Characteristic:** `00002a19-0000-1000-8000-00805f9b34fb` (`0x2A19`) — Byte pertama (`data[0] & 0xFF`) bernilai `0` sampai `100` (persentase baterai).

---

## 2. Format Frame (`IssuedUtil.getSendByte` + `NotifyWriteUtils.addSumCheck`)

Sumber: decompile `com.lianhezhuli.hyfit.ble.IssuedUtil` dan `NotifyWriteUtils` (HryFine 3.8.26).
`ACK_HEADER = -33` (**`0xDF`**), `ACK_RESPONSE_HEADER = -3` (`0xFD`), `PROTOCOL_VERSION = 1`.

`getSendByte(cmd, key, payload)` menghasilkan array 8 byte + payload. Sebelum dikirim,
`NotifyWriteUtils.write()` **menyisipkan byte checksum di indeks 3** untuk setiap frame
berheader `0xDF`, sehingga frame yang benar-benar tampil di udara adalah:

| Indeks Byte | Nilai / Rumus | Keterangan |
| :--- | :--- | :--- |
| `0` | `0xDF` | `ACK_HEADER` |
| `1` | `((payload.length + 5) >> 8) & 0xFF` | Panjang (High Byte); panjang total frame = nilai ini + 4 |
| `2` | `(payload.length + 5) & 0xFF` | Panjang (Low Byte) |
| `3` | `checksum` | Jumlah seluruh byte frame **tanpa** byte ini, `& 0xFF` |
| `4` | `cmd` | Command group (mis. `2` = pengaturan & notifikasi) |
| `5` | `0x01` | `PROTOCOL_VERSION` |
| `6` | `key` | Command ID spesifik |
| `7` | `(payload.length >> 8) & 0xFF` | Panjang payload (High Byte) |
| `8` | `payload.length & 0xFF` | Panjang payload (Low Byte) |
| `9 .. N` | `payload` | Isi perintah |

Contoh (Get Device Features, tanpa payload): `DF 00 05 FE 19 01 00 00 00`
(`0xDF + 0x05 + 0x19 + 0x01 = 0xFE`). Frame lebih dari 20 byte dipecah per 20 byte
(jeda 20 ms), ditulis dengan **Write Without Response**.

> **Penting:** tanpa checksum dan header `0xDF`, jam hanya membalas ACK berisi nilai
> acak dan tidak menjalankan perintah apa pun. Header `0xAB` yang dipakai di versi
> awal dokumen ini **salah**.

**Frame ACK dari app ke jam** (`AckPackageConfigUtils.configAck(cmd, key, param, status)`):
`FD 00 05 CS cmd key paramHi paramLo status`, `CS` = jumlah 9 byte (dengan `CS = 0`) `& 0xFF`.
App meng-ACK setiap frame data valid dari jam dengan `param = 0`, `status = 1`
(checksum gagal: `param = 3`, `status = 0`).

**ACK dari jam ke app** (header `0xFD`, 9 byte): `cmd = data[4]`, `key = data[5]`,
sukses jika `data[8] == 1`.

---

## 3. Daftar Perintah Keluar (HP $\rightarrow$ Smartwatch)

### A. Sinkronisasi Waktu (`cmd = 2`, `key = 1`)
* **Total Panjang Payload:** `4 byte` (dikirim otomatis setiap kali koneksi BLE berhasil tersambung).
* **Rumus Bit-Packing (Offset Tahun = 2000, valid 2000–2063):**
```dart
  final int y = now.year - 2000;
  final int m = now.month;
  final int d = now.day;
  final int h = now.hour;
  final int min = now.minute;
  final int s = now.second;

  final Uint8List payload = Uint8List.fromList([
    ((y << 2) | ((m & 0xFF) >> 2)) & 0xFF,
    (((m & 3) << 6) | (d << 1) | (h >> 4)) & 0xFF,
    (((h & 15) << 4) | (min >> 2)) & 0xFF,
    (((min & 3) << 6) | s) & 0xFF,
  ]);

```

### B. Push Notifikasi Pesan (`cmd = 2`, `key = 18` / `0x12`)

* **Struktur Payload:**
* `payload[0]`: **Kode Tipe Aplikasi/Ikon**
* `1` = SMS
* `8` = WhatsApp (`com.whatsapp`)
* `21` = **Telegram** (`org.telegram.messenger`) — tipe asli HryFine (`MsgPushHelper.getNewType`); `4` adalah Facebook


* `payload[1]`: `0x00` (Reserved)
* `payload[2]`: `0x00` (Reserved)
* `payload[3..]`: String UTF-8 berformat `"$title:$content"`, dipotong maksimal **196 byte** (potong aman pada batas karakter UTF-8 agar tidak merusak karakter multibyte).



### C. Push Panggilan Masuk (`cmd = 2`, `key = 17` / `0x11`)

Digunakan untuk meneruskan panggilan masuk **WhatsApp** (`com.whatsapp` dengan kategori/aksi panggilan) maupun panggilan telepon reguler ke smartwatch agar bergetar dan menampilkan nama penelepon.

* **Struktur Payload:**
* `payload[0]`: Status panggilan (`1` = Panggilan masuk / berdering, `0` atau `2` = Panggilan diangkat / berakhir)
* `payload[1]`: `0x00` (Reserved)
* `payload[2..]`: Nama kontak atau nomor penelepon dalam encoding **UTF-8**.


### D. Pengaktif Sakelar Notifikasi (`SettingIssuedUtils.settingNotify`, `cmd = 2`, `key = 7`)

Perintah ini **dikirim setelah sinkronisasi waktu (`key = 1`)** setiap kali koneksi BLE terbentuk, agar firmware smartwatch S11 mengizinkan penerimaan push notifikasi pesan (`key = 18`) dan panggilan masuk (`key = 17`).

* **Total Panjang Payload:** `11 byte` (switch bitmask, `1` = aktif, `0` = nonaktif)
* **Pemetaan Indeks Payload:**
  * `payload[0]`: `1` — Call (Panggilan Masuk)
  * `payload[1]`: `1` — SMS
  * `payload[2]`: `0` — Reserved / Aplikasi lain
  * `payload[3]`: `0` — Reserved / Aplikasi lain
  * `payload[4]`: `1` — Facebook (tidak dipakai untuk Telegram lagi)
  * `payload[5..7]`: `0, 0, 0`
  * `payload[8]`: `1` — WhatsApp
  * `payload[9..10]`: `0, 0`
* **Array Payload:** `[1, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0]`
* **Frame Lengkap (19 byte):**
  `DF 00 10 CS 02 01 07 00 0B 01 01 00 00 01 00 00 00 01 00 00` (`CS` = checksum)

### D2. Sakelar Notifikasi Versi Baru (`cmd = 2`, `key = 34`)

Dikirim setelah `key = 7` (`SettingIssuedUtils.settingNewNotify`). Payload 20 byte; tiap byte
memuat dua aplikasi: nibble bawah `show + (on << 1)`, nibble atas `(show << 4) + (on << 5)`.
Aplikasi ini mengaktifkan panggilan & SMS (byte 0 = `0x33`), WhatsApp (byte 5 = `0x03`), dan
**Telegram** (byte 8 = `0x30`):
`[33 00 00 00 00 03 00 00 30 00 00 00 00 00 00 00 00 00 00 00]`

### E. Handshake Autentikasi & Bind (wajib sebelum perintah lain)

Sumber: `MBleManager.onServicesDiscovered` / `onNotificationStateUpdate` dan
`NotifyWriteUtils.dataHandle`. Jam **tidak menjalankan perintah** sebelum rantai ini selesai.

Urutan koneksi HryFine: `requestMtu(min(28, maxMtu))` → tunggu 1 detik → aktifkan notify
`6e400003` (tulis CCCD `0x2902`) → rantai di bawah. Semua paket DF memakai checksum (bagian 2).

1. **Verifikasi (`cmd = 0xF0`, `key = 0`)** — app mengirim payload 8 karakter ASCII acak
   (hex dari UUID). Kode yang diharapkan: `sum(b ^ 0xFF) & 0xFF` atas 8 byte itu.
2. Jam membalas frame `cmd = 0xF0`. Jika `data[10] == kode`, app mengirim
   **Unlock (`cmd = 0xF1`, `key = 0`, payload `[0]`)**.
3. Jam membalas `cmd = 0xF1` → app mengirim **Device Info (`cmd = 0xF3`, `key = 0`)**.
4. Jam membalas `cmd = 0xF3` (versi firmware + nama proyek) → app mengirim
   **Bind (`cmd = 3`, `key = 0`, payload kode pengguna 8 karakter ASCII)**. Kode ini
   dibuat sekali lalu disimpan permanen (HryFine: `SHAREDPREFERENCES_USERID_CODE`).
5. Jam meng-ACK `cmd = 3` (`data[8] == 1`) → handshake selesai.

> **S11 tidak membalas verifikasi `0xF0`** (hanya meng-ACK), sehingga rantai berhenti di langkah 1,
> tetapi jam tetap menerima semua perintah. Aplikasi menunggu 2 detik lalu melanjutkan tanpa
> peringatan bila verifikasi sudah di-ACK.

Setelah itu aplikasi ini mengirim: **Sync Waktu** (`cmd 2, key 1`), **Set Profile**
(`cmd 2, key 4`), dan **Enable Notify Switches** (`cmd 2, key 7`), masing-masing berjeda 150 ms.
Jika jam tidak menyelesaikan bind dalam 4 detik, paket-paket itu tetap dikirim dan status
menampilkan peringatan.

**Set Profile (`cmd = 2`, `key = 4`, 4 byte payload):**
`[(gender << 7) + age, height >> 1, ((height & 1) << 7) + (weight >> 3), (weight & 7) << 5]`

> Paket "Pair Status (`cmd = 31`, `key = 2`)", "Get Device Features (`cmd = 25`)" dan
> "Request BT Connect Status (`key = 60`)" **bukan** bagian handshake HryFine dan tidak
> dikirim otomatis lagi.

### F. Catatan Push Panggilan (`key = 17`)

HryFine hanya mengirim `androidCall` bila `!isBLE3 || isPushCall`. Flag ini berasal dari
pembacaan karakteristik **`0x2A28`** (service `0x180A`): `isBLE3 = (data[1] & 0x80) != 0`,
`isPushCall = (data[14] & 0x20) != 0`. Jika jam menandai tidak mendukung push panggilan
lewat BLE, panggilan dikelola lewat Bluetooth klasik dan paket `key = 17` tidak akan
menampilkan apa pun di jam.

---

### G. Pengaturan Band (`SettingIssuedUtils`, semua `cmd = 2`)

| Fitur | `key` | Payload |
| :--- | :---: | :--- |
| Alarm | `2` | 5 byte per alarm: `[(y-2000)<<2 + m>>2, (m&3)<<6 + d<<1 + h>>4, (h&15)<<4 + min>>2, (min&3)<<6 + slot<<3, mask]`; daftar kosong = hapus semua |
| Pengingat duduk lama | `5` | `[lewatiMakanSiang, aktif, ambangHi, ambangLo, (menit-30)/15, jamMulai, jamAkhir, mask]` |
| Tangan pemakaian | `6` | `[1 = kiri, 2 = kanan]` |
| Mode hemat daya | `cmd = 26, key = 9` | `[0/1]` (`settingPowerSave`; `cmd 2 key 8` tidak dijawab S11) |
| Angkat tangan, layar menyala | `9` (+ `58`) | `[aktif, mulaiHi, mulaiLo, akhirHi, akhirLo]` lalu `key 58 = [sepanjang hari]`. Jam meng-ACK (status 1) tetapi layar belum terlihat menyala; ditahan di menu eksperimen |
| Pemantauan tidur | `15` | sama dengan angkat tangan |
| Jangan ganggu | `20` | sama dengan angkat tangan |
| HR otomatis | `22` | `[aktif, 0, selangHi, selangLo, mulaiHi, mulaiLo, akhirHi, akhirLo]` |
| Format jam | `26` | `[0 = 24 jam, 1 = 12 jam]` |
| Pengingat air minum | `33` | `[lewatiMakanSiang, aktif, menit/15, jamMulai, jamAkhir, mask]` |
| Kembalikan pabrik | `cmd = 13` | tanpa payload |
| Lepaskan perangkat | `cmd = 4` | tanpa payload |

`mask` hari = 7 bit, bit 0 = Senin ... bit 6 = Minggu; `127` = setiap hari, `31` = hari kerja,
`0` = sekali (`ReportUtils.getReport`). Pengaturan yang belum pernah diubah pengguna tidak dikirim.

Jam meng-ACK (`FD`, status `1`) perintah yang diterimanya. Saat layar jam mati, ACK bisa datang
lambat (pengingat menetap `key 5` dan jangan ganggu `key 20` pernah terlihat "tidak menjawab"
padahal jam bekerja), jadi aplikasi menunggu 2,5 detik, mengirim ulang sekali, lalu menunggu 4 detik
sebelum menyarankan menyalakan layar jam.
Nama pengguna dikirim lewat `key = 36`: `[panjang, UTF-8]` (maks. 16 byte).

**Pesan aplikasi diteruskan** memakai `messagePush` (`key = 18`): payload
`[tipe, 0, 0, "judul:isi" UTF-8 ≤ 196 byte]`, tipe `1` SMS, `8` WhatsApp, `21` Telegram.
Emoji dan karakter kontrol dibuang karena layar jam tidak menampilkannya.

---

## 4. Parser Data Kesehatan Masuk (Smartwatch $\rightarrow$ HP)

Data diterima melalui listener pada Characteristic `6e400003-b5a3-f393-e0a9-e50e24dcca9f`.

1. **Validasi Header & Ekstraksi Payload Sensor (`bArr2`):**
* Frame data jam berheader `0xDF` (panjang total = field panjang + 4) dan dapat terpecah beberapa notifikasi; perakit frame harus menggabungkannya. Validasi checksum (indeks 3) sebelum memproses, lalu kirim ACK (`FD ...`).
* Periksa panjang minimal `10 byte`; `cmd = data[4]`, `key = data[6]`, payload mulai indeks `9`.
* Panjang isi sensor: `int contentLen = ((data[1] & 0xFF) << 8 | (data[2] & 0xFF)) - 5` *(little-endian/big-endian disesuaikan dengan urutan `HexUtil.byte2IntLR(data[1], data[2])`: `(data[1] & 0xFF) + ((data[2] & 0xFF) << 8)` jika little-endian, atau big-endian sesuai header `getSendByte`; verifikasi log hex mentah saat testing)*.
* Jenis data ditentukan oleh `int dataType = data[6] & 0xFF` (indeks sudah memperhitungkan checksum).
* Potong array sensor `sensorData` mulai dari indeks ke-`9` (`data.sublist(9)`).


2. **Jenis Data Berdasarkan `data[6] & 0xFF`:**
* **`case 4` — Riwayat Detak Jantung (Heart Rate):**
* `int count = sensorData[3] & 0xFF;` (jumlah rekaman).
* Setiap rekaman berukuran **8 byte**, dimulai dari indeks `4` (`offset = 4 + (i * 8)`).
* Nilai BPM berada pada byte ke-7 dari masing-masing blok (`int bpm = sensorData[offset + 7] & 0xFF`).
* Filter validitas firmware: `40 <= bpm <= 160`.


* **`case 12` — Total Langkah, Jarak & Kalori Harian:**
* Terdiri dari 3 nilai integer 32-bit berturut-turut pada `sensorData[0..11]`:
* `steps` (indeks `0..3`) — valid jika `<= 240000`
* `distance` dalam meter (indeks `4..7`) — valid jika `<= 192000`
* `calorie` (indeks `8..11`) — valid jika `<= 4464000`


---

## 5. Arsitektur Android Native Bridge (`NotificationListenerService`)

Karena Android membatasi pembacaan notifikasi aplikasi lain dari proses latar belakang, sisi Android (`android/app/src/main/kotlin/...`) wajib mengimplementasikan:

1. **`S11NotificationListenerService extends NotificationListenerService`:**
* Mendaftarkan izin `android.permission.BIND_NOTIFICATION_LISTENER_SERVICE` di `AndroidManifest.xml`.
* Mengimplementasikan `onListenerDisconnected()` dengan memanggil `requestRebind(ComponentName)` serta Foreground Service ringan agar tidak dimatikan sistem saat aplikasi ditutup dari *recent apps*.
* **Filter Paket Target:**
* **`org.telegram.messenger`:** Ambil `android.title` dan `android.text`, kirim ke Flutter/BLE dengan tipe byte **`21`**.
* **`com.whatsapp`:**
* Deteksi apakah notifikasi merupakan panggilan masuk (cek `Notification.CATEGORY_CALL`, `extras.getBoolean("android.isGroupConversation") == false` dengan tag/channel panggilan, atau keberadaan `Notification.Action` terima/tolak panggilan). Jika panggilan masuk $\rightarrow$ panggil protokol **Panggilan Masuk (`cmd = 2, key = 17`)** dengan nama penelepon. Jika pesan chat biasa $\rightarrow$ kirim sebagai pesan dengan tipe byte **`8`**.


* **Panggilan Telepon Biasa (Opsional / Nonaktif by Default):** Dapat dimatikan melalui pengaturan UI Flutter sesuai preferensi pengguna.


2. **Komunikasi ke Flutter:** Menggunakan `MethodChannel` / `EventChannel` (atau langsung mengantrekan paket byte ke service BLE Android native agar notifikasi tetap terkirim ke jam meskipun UI Flutter sedang tertutup).

---

## 6. Koneksi Latar Belakang

Engine Flutter dibuat di `S11Application` (`S11Engine.kt`) dan dipertahankan oleh
`MainActivity` (`getCachedEngineId`, `shouldDestroyEngineWithHost = false`), sehingga logika
Dart (koneksi BLE, penerusan notifikasi) tidak bergantung pada Activity. `main()` memulai
koneksi ke jam tersimpan tanpa menunggu UI.

* `S11ConnectionService`: layanan foreground (`connectedDevice`) agar proses tidak dimatikan
  saat aplikasi ditutup dari recent apps; notifikasinya menampilkan status/baterai.
* `S11NotificationListener`: meneruskan notifikasi Android ke Dart (`s11/notifications`);
  Dart memilih Telegram, WhatsApp, dan SMS sesuai sakelar. Butuh izin "Akses notifikasi".
* Sambung ulang otomatis: saat aplikasi dibuka/kembali aktif dan tiap 20 detik bila jam
  terputus tanpa sengaja; berhenti bila pengguna memutus koneksi atau melepas perangkat.
* HP dengan manajemen baterai agresif (Xiaomi/HyperOS) perlu "Tanpa batasan" dan
  "Mulai otomatis" (lihat halaman Latar belakang & izin di aplikasi).
