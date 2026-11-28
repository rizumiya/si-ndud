import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/band_settings.dart';
import '../../domain/models/s11_models.dart';
import '../../domain/models/user_profile.dart';
import '../protocol/s11_ble_protocol.dart';
import 'notification_forwarder.dart' show ForwardedApp;

/// Abstraksi operasi BLE tingkat rendah agar `S11BleService` dapat berjalan
/// di perangkat fisik menggunakan `FlutterBluePlus` sekaligus dapat diuji
/// secara deterministik pada unit/widget test.
abstract class S11BleAdapter {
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
  });

  Future<void> disconnect();

  Future<int?> readBatteryPercentage();

  /// Pembaruan baterai real-time dari notifikasi `0x2A19` (jika jam mendukung NOTIFY).
  Stream<int> get batteryUpdates;

  /// Membaca karakteristik fungsi perangkat `0x2A28` (service `0x180A`) berisi
  /// bitmask fitur jam; `null` jika tidak tersedia.
  Future<List<int>?> readDeviceFunction();

  Future<bool> writeCommand(Uint8List packet);
}

/// Implementasi nyata `S11BleAdapter` menggunakan `flutter_blue_plus`.
class FlutterBluePlusS11Adapter implements S11BleAdapter {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  BluetoothCharacteristic? _notifyCharacteristic;
  BluetoothCharacteristic? _batteryCharacteristic;
  BluetoothCharacteristic? _functionCharacteristic;

  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<BluetoothBondState>? _bondSubscription;
  StreamSubscription<List<int>>? _notifySubscription;
  StreamSubscription<List<int>>? _batterySubscription;
  final StreamController<int> _batteryController =
      StreamController<int>.broadcast();
  Future<void>? _ongoingDiscovery;

  @override
  Stream<int> get batteryUpdates => _batteryController.stream;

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
    // Saat proses baru dimulai, status adapter bisa belum diketahui. Tunggu sampai aktif
    // agar sambung otomatis di cold start tidak gagal.
    try {
      await FlutterBluePlus.adapterState
          .where((BluetoothAdapterState state) => state == BluetoothAdapterState.on)
          .first
          .timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw StateError('Bluetooth belum aktif.');
    }

    await _cancelScanSubscription();

    final String normalizedTarget = targetName.trim().toUpperCase();
    final Set<String> triedIds = <String>{};

    // 0. Fast-path: Jika MAC Address tersimpan ada & bukan scan ulang, langsung sambungkan via fromId
    final String? cleanSavedId = savedDeviceId?.trim();
    if (!forceScan && cleanSavedId != null && cleanSavedId.isNotEmpty) {
      triedIds.add(cleanSavedId);
      try {
        final BluetoothDevice directDevice =
            BluetoothDevice.fromId(cleanSavedId);
        await _establishGattSession(
          device: directDevice,
          onDeviceConnected: onDeviceConnected,
          onNotificationReceived: onNotificationReceived,
          onDisconnected: onDisconnected,
          onWarning: onWarning,
          onGattDiscovered: onGattDiscovered,
        );
        return;
      } catch (_) {
        // Fallback ke systemDevices / bondedDevices / BLE scan jika direct connect gagal
      }
    }

    final List<BluetoothDevice> priorityCandidates = <BluetoothDevice>[];

    void addCandidateIfMatches(BluetoothDevice device) {
      final String id = device.remoteId.str;
      if (triedIds.contains(id) ||
          priorityCandidates.any((BluetoothDevice d) => d.remoteId.str == id)) {
        return;
      }
      if (_matchesTargetName(
        target: normalizedTarget,
        platformName: device.platformName,
        advName: device.advName,
      )) {
        priorityCandidates.add(device);
      }
    }

    // 1. Cek perangkat GATT yang sudah terhubung di OS Android (systemDevices),
    //    perangkat yang aktif di app (connectedDevices), dan perangkat bonded.
    if (!forceScan) {
      try {
        final List<BluetoothDevice> sysDevices =
            await FlutterBluePlus.systemDevices(
          <Guid>[S11BleService.primaryServiceUuid],
        );
        for (final BluetoothDevice device in sysDevices) {
          addCandidateIfMatches(device);
        }
      } catch (_) {
        // Abaikan jika platform tidak mendukung systemDevices
      }

      for (final BluetoothDevice device in FlutterBluePlus.connectedDevices) {
        addCandidateIfMatches(device);
      }

      try {
        final List<BluetoothDevice> bonded =
            await FlutterBluePlus.bondedDevices;
        for (final BluetoothDevice device in bonded) {
          addCandidateIfMatches(device);
        }
      } catch (_) {
        // Abaikan jika platform tidak mendukung bondedDevices (mis. iOS)
      }
    }

    // Coba setiap kandidat S11 yang sudah diketahui OS/bonded (lewati MAC Classic
    // seperti :D7:CD jika tidak memiliki Nordic UART Service 6e400001-...).
    Object? lastCandidateError;
    for (final BluetoothDevice candidate in priorityCandidates) {
      triedIds.add(candidate.remoteId.str);
      try {
        await _establishGattSession(
          device: candidate,
          onDeviceConnected: onDeviceConnected,
          onNotificationReceived: onNotificationReceived,
          onDisconnected: onDisconnected,
          onWarning: onWarning,
          onGattDiscovered: onGattDiscovered,
        );
        return;
      } catch (error) {
        lastCandidateError = error;
      }
    }

    // 2. Jika belum ada kandidat tersimpan/OS yang berhasil (atau forceScan = true), lakukan BLE scan.
    final Completer<BluetoothDevice> foundCompleter =
        Completer<BluetoothDevice>();

    _scanSubscription = FlutterBluePlus.onScanResults.listen(
      (List<ScanResult> results) {
        for (final ScanResult result in results) {
          final String id = result.device.remoteId.str;
          if (!forceScan && triedIds.contains(id)) continue;

          final bool matched = _matchesTargetName(
            target: normalizedTarget,
            platformName: result.device.platformName,
            advName: result.advertisementData.advName.isNotEmpty
                ? result.advertisementData.advName
                : result.device.advName,
          );
          if (matched && !foundCompleter.isCompleted) {
            foundCompleter.complete(result.device);
            break;
          }
        }
      },
      onError: (Object error) {
        if (!foundCompleter.isCompleted) {
          foundCompleter.completeError(error);
        }
      },
    );

    await FlutterBluePlus.startScan(timeout: timeout);

    BluetoothDevice targetDevice;
    try {
      targetDevice = await foundCompleter.future.timeout(timeout);
    } catch (scanError) {
      if (lastCandidateError != null) {
        throw StateError(
          'Kandidat S11 tersambung/bonded gagal dihubungi ($lastCandidateError) dan pemindaian BLE tidak menemukan iklan baru.',
        );
      }
      rethrow;
    } finally {
      await FlutterBluePlus.stopScan();
      await _cancelScanSubscription();
    }

    await _establishGattSession(
      device: targetDevice,
      onDeviceConnected: onDeviceConnected,
      onNotificationReceived: onNotificationReceived,
      onDisconnected: onDisconnected,
      onWarning: onWarning,
      onGattDiscovered: onGattDiscovered,
    );
  }

  bool _matchesTargetName({
    required String target,
    required String platformName,
    required String advName,
  }) {
    final String pName = platformName.trim().toUpperCase();
    final String aName = advName.trim().toUpperCase();
    return pName == target || aName == target;
  }

  Future<void> _establishGattSession({
    required BluetoothDevice device,
    required void Function(String deviceId, String deviceName) onDeviceConnected,
    required void Function(List<int> data) onNotificationReceived,
    required void Function() onDisconnected,
    void Function(String warning)? onWarning,
    void Function(String title, String details)? onGattDiscovered,
  }) async {
    await device.connect(
      license: License.nonprofit,
      autoConnect: false,
      mtu: null,
      timeout: const Duration(seconds: 20),
    );
    _connectedDevice = device;

    await _connectionSubscription?.cancel();
    _connectionSubscription = device.connectionState.listen(
      (BluetoothConnectionState state) {
        if (state == BluetoothConnectionState.disconnected) {
          _clearCharacteristics();
          onDisconnected();
        }
      },
    );

    bool initialDiscoveryDone = false;
    BluetoothBondState? previousBondState;
    bool bondChangedToBondedDuringProcess = false;

    await _bondSubscription?.cancel();
    _bondSubscription = null;
    if (!kIsWeb && Platform.isAndroid) {
      _bondSubscription = device.bondState.listen(
        (BluetoothBondState bondState) {
          final bool transitionedToBonded =
              previousBondState != null &&
              previousBondState != BluetoothBondState.bonded &&
              bondState == BluetoothBondState.bonded;
          previousBondState = bondState;

          if (transitionedToBonded) {
            if (initialDiscoveryDone) {
              unawaited(_discoverAndBindCharacteristics(device));
            } else {
              bondChangedToBondedDuringProcess = true;
            }
          }
        },
        onError: (_) {
          // Abaikan error stream bondState agar tidak memutus sesi GATT
        },
      );
    }

    // Beri jeda 250ms setelah connect() sebelum discoverServices()
    await Future<void>.delayed(const Duration(milliseconds: 250));

    try {
      await _discoverAndBindCharacteristics(
        device,
        onGattDiscovered: onGattDiscovered,
      );
      initialDiscoveryDone = true;

      if (bondChangedToBondedDuringProcess) {
        bondChangedToBondedDuringProcess = false;
        await _discoverAndBindCharacteristics(
          device,
          onGattDiscovered: onGattDiscovered,
        );
      }
    } catch (error) {
      await _bondSubscription?.cancel();
      _bondSubscription = null;
      await _connectionSubscription?.cancel();
      _connectionSubscription = null;
      _clearCharacteristics();
      await device.disconnect();
      rethrow;
    }

    if (!kIsWeb && Platform.isAndroid) {
      try {
        await device.requestConnectionPriority(
          connectionPriorityRequest: ConnectionPriority.high,
        );
      } catch (_) {
        // Abaikan jika perangkat menolak requestConnectionPriority
      }
    }

    if (_notifyCharacteristic != null) {
      await _notifySubscription?.cancel();
      _notifySubscription =
          _notifyCharacteristic!.onValueReceived.listen(onNotificationReceived);
      try {
        await _notifyCharacteristic!.setNotifyValue(true);
      } catch (error) {
        onWarning?.call('Jam tersambung, tetapi pembaruan data dari jam belum aktif.');
      }
    }

    // Baterai real-time: 0x2A19 mendukung NOTIFY, jadi tidak perlu polling tombol.
    final BluetoothCharacteristic? batteryChar = _batteryCharacteristic;
    await _batterySubscription?.cancel();
    _batterySubscription = null;
    if (batteryChar != null && batteryChar.properties.notify) {
      _batterySubscription = batteryChar.onValueReceived.listen(
        (List<int> value) {
          if (value.isNotEmpty) {
            _batteryController.add((value[0] & 0xFF).clamp(0, 100));
          }
        },
        onError: (_) {
          // Abaikan error stream baterai agar sesi BLE tidak terganggu
        },
      );
      try {
        await batteryChar.setNotifyValue(true);
      } catch (_) {
        // Polling di S11BleService menjadi cadangan jika notify baterai ditolak
      }
    }

    // Beri jeda 200ms setelah setNotifyValue sebelum menulis paket sinkronisasi waktu
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final String resolvedName = device.platformName.trim().isNotEmpty
        ? device.platformName.trim()
        : (device.advName.trim().isNotEmpty
            ? device.advName.trim()
            : S11BleService.targetDeviceName);

    onDeviceConnected(device.remoteId.str, resolvedName);
  }

  Future<void> _discoverAndBindCharacteristics(
    BluetoothDevice device, {
    void Function(String title, String details)? onGattDiscovered,
  }) async {
    final Future<void>? inFlight = _ongoingDiscovery;
    if (inFlight != null) {
      await inFlight;
    }

    final Completer<void> completer = Completer<void>();
    _ongoingDiscovery = completer.future;

    try {
      List<BluetoothService> services = await device.discoverServices();
      if (services.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        services = await device.discoverServices();
      }

      // Catat seluruh tabel GATT (Service + Characteristic + properti) ke log [GATT]
      for (final BluetoothService service in services) {
        final String charSummary = service.characteristics.isEmpty
            ? '(tidak ada characteristic)'
            : service.characteristics.map((BluetoothCharacteristic c) {
                final List<String> props = <String>[];
                if (c.properties.read) props.add('READ');
                if (c.properties.write) props.add('WRITE');
                if (c.properties.writeWithoutResponse) {
                  props.add('WRITE_NO_RESP');
                }
                if (c.properties.notify) props.add('NOTIFY');
                if (c.properties.indicate) props.add('INDICATE');
                return '${c.uuid.str} [${props.join(', ')}]';
              }).join('\n');

        debugPrint('[S11-GATT] Service ${service.uuid.str}\n$charSummary');
        onGattDiscovered?.call(
          'Service ${service.uuid.str}',
          charSummary,
        );
      }

      BluetoothService? primaryService;
      BluetoothCharacteristic? batteryChar;
      BluetoothCharacteristic? functionChar;
      for (final BluetoothService service in services) {
        if (service.uuid == S11BleService.primaryServiceUuid) {
          primaryService = service;
        }
        if (service.uuid == Guid('180a')) {
          for (final BluetoothCharacteristic c in service.characteristics) {
            if (c.uuid == Guid('2a28')) functionChar = c;
          }
        }
        if (service.uuid == S11BleService.batteryServiceUuid ||
            service.uuid == Guid('180f')) {
          for (final BluetoothCharacteristic c in service.characteristics) {
            if (c.uuid == S11BleService.batteryCharacteristicUuid ||
                c.uuid == Guid('2a19')) {
              batteryChar = c;
            }
          }
        }
      }

      if (primaryService == null) {
        throw StateError(
          'Service utama ${S11BleService.primaryServiceUuid.str128} tidak ditemukan pada perangkat ${device.remoteId.str}.',
        );
      }

      BluetoothCharacteristic? writeChar;
      BluetoothCharacteristic? notifyChar;
      for (final BluetoothCharacteristic c in primaryService.characteristics) {
        if (c.uuid == S11BleService.writeCharacteristicUuid) {
          writeChar = c;
        } else if (c.uuid == S11BleService.notifyCharacteristicUuid) {
          notifyChar = c;
        }
      }

      if (writeChar == null) {
        throw StateError(
          'Write Characteristic ${S11BleService.writeCharacteristicUuid.str128} tidak ditemukan.',
        );
      }

      _batteryCharacteristic = batteryChar;
      _functionCharacteristic = functionChar;
      _writeCharacteristic = writeChar;
      _notifyCharacteristic = notifyChar;
    } finally {
      _ongoingDiscovery = null;
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  Future<int?> readBatteryPercentage() async {
    final BluetoothCharacteristic? characteristic = _batteryCharacteristic;
    if (characteristic == null) return null;

    final List<int> data = await characteristic.read();
    if (data.isEmpty) return null;
    return (data[0] & 0xFF).clamp(0, 100);
  }

  @override
  Future<List<int>?> readDeviceFunction() async {
    final BluetoothCharacteristic? characteristic = _functionCharacteristic;
    if (characteristic == null) return null;
    return characteristic.read();
  }

  @override
  Future<bool> writeCommand(Uint8List packet) async {
    final BluetoothCharacteristic? characteristic = _writeCharacteristic;
    if (characteristic == null || _connectedDevice == null) {
      return false;
    }

    try {
      await _writeInChunks(characteristic, packet);
      return true;
    } catch (error) {
      if (error.toString().contains('GATT_INVALID_HANDLE') &&
          _connectedDevice != null) {
        await _discoverAndBindCharacteristics(_connectedDevice!);
        final BluetoothCharacteristic? refreshed = _writeCharacteristic;
        if (refreshed != null) {
          await _writeInChunks(refreshed, packet);
          return true;
        }
      }
      rethrow;
    }
  }

  Future<void> _writeInChunks(
    BluetoothCharacteristic characteristic,
    Uint8List packet,
  ) async {
    if (packet.length <= S11BleProtocol.maxBleMtuChunkBytes) {
      await _writeBytesWithFallback(characteristic, packet);
      return;
    }

    // Chipset BLE HryFine memproses stream UART 20-byte secara berurutan lewat Write Without Response
    final List<Uint8List> chunks = S11BleProtocol.splitIntoChunks(
      packet,
      chunkSize: S11BleProtocol.maxBleMtuChunkBytes,
    );
    for (int i = 0; i < chunks.length; i++) {
      await _writeBytesWithFallback(characteristic, chunks[i]);
      if (i < chunks.length - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  }

  Future<void> _writeBytesWithFallback(
    BluetoothCharacteristic characteristic,
    Uint8List bytes,
  ) async {
    final bool supportsWithoutResponse =
        characteristic.properties.writeWithoutResponse;
    final bool supportsWithResponse = characteristic.properties.write;

    if (supportsWithoutResponse) {
      try {
        await characteristic.write(bytes, withoutResponse: true);
        return;
      } catch (_) {
        if (!supportsWithResponse) rethrow;
      }
    }

    await characteristic.write(bytes, withoutResponse: false);
  }

  @override
  Future<void> disconnect() async {
    await _cancelScanSubscription();
    await _notifySubscription?.cancel();
    _notifySubscription = null;
    await _bondSubscription?.cancel();
    _bondSubscription = null;
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    final BluetoothDevice? device = _connectedDevice;
    _clearCharacteristics();
    if (device != null) {
      await device.disconnect();
    }
  }

  Future<void> _cancelScanSubscription() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
  }

  void _clearCharacteristics() {
    _connectedDevice = null;
    _writeCharacteristic = null;
    _functionCharacteristic = null;
    _notifyCharacteristic = null;
    _batteryCharacteristic = null;
  }
}

/// Service utama untuk manajemen koneksi BLE Smartwatch S11:
/// - Scan perangkat bernama `"S11"`
/// - Koneksi otomatis ke Nordic UART Service `6e400001-b5a3-f393-e0a9-e50e24dcca9f`
/// - Membaca level baterai dari Battery Service `0x180F` (`0x2A19`)
/// - Otomatis menjalankan sinkronisasi waktu (`cmd = 2, key = 1`) segera saat terhubung
class S11BleService {
  S11BleService({
    S11BleAdapter? adapter,
    DateTime Function()? clock,
    this.batteryPollInterval = const Duration(seconds: 30),
  })  : _adapter = adapter ?? FlutterBluePlusS11Adapter(),
        _clock = clock ?? DateTime.now {
    _batteryUpdatesSubscription = _adapter.batteryUpdates.listen(
      (int level) {
        _batteryLevel = level;
        _notifyStateChanged();
      },
    );
  }

  /// Selang polling baterai cadangan saat terhubung (`Duration.zero` = nonaktif).
  final Duration batteryPollInterval;
  StreamSubscription<int>? _batteryUpdatesSubscription;
  Timer? _batteryPollTimer;

  void _startBatteryPolling() {
    _batteryPollTimer?.cancel();
    _batteryPollTimer = null;
    if (batteryPollInterval <= Duration.zero) return;
    _batteryPollTimer = Timer.periodic(batteryPollInterval, (Timer _) {
      if (isConnected) unawaited(readBatteryLevel(silent: true));
    });
  }

  void _stopBatteryPolling() {
    _batteryPollTimer?.cancel();
    _batteryPollTimer = null;
  }

  /// Sakelar notifikasi yang dikirim ke jam (diatur dari halaman Pengingat pesan).
  NotifyToggles notifyToggles = const NotifyToggles();

  /// Dipanggil sekali per koneksi setelah handshake & sinkron awal selesai
  /// (mis. untuk mengirim pengaturan band yang tersimpan).
  Future<void> Function()? onSessionReady;

  /// Mengirim paket pengaturan dan mencatatnya di Inspector. `true` jika terkirim lewat BLE.
  ///
  /// Menunggu jawaban (ACK) jam sebentar. Bila jam diam saja, fitur itu kemungkinan
  /// tidak didukung jam. Dengan [waitForAck] `false` paket hanya dikirim.
  Future<BandSendResult> sendBandPacket(
    String title,
    Uint8List packet, {
    bool waitForAck = true,
  }) async {
    if (!isConnected) return BandSendResult.notConnected;
    // [packet] belum bercheksum: cmd di indeks 3, key di indeks 5.
    final int waiterKey = (packet[3] << 8) | packet[5];
    final DateTime startedAt = _clock();
    _lastBandSend[waiterKey] = startedAt;

    // Jam yang layarnya mati bisa membalas lambat: tunggu, kirim ulang sekali, tunggu lagi.
    Duration waiting = const Duration(milliseconds: 2500);

    Future<bool> attempt() async {
      final Completer<bool> waiter = Completer<bool>();
      _ackWaiters[waiterKey] = waiter;
      final bool sent = await _sendPacket(title: title, packet: packet);
      if (!sent) {
        _ackWaiters.remove(waiterKey);
        throw StateError('write gagal');
      }
      return waiter.future.timeout(
        waiting,
        onTimeout: () => false,
      );
    }

    if (!waitForAck) {
      final bool sent = await _sendPacket(title: title, packet: packet);
      return sent ? BandSendResult.acknowledged : BandSendResult.notConnected;
    }
    bool ok;
    try {
      ok = await attempt();
      if (!ok) {
        _event('Jam belum menjawab, mengirim ulang: $title');
        waiting = const Duration(seconds: 4);
        ok = await attempt();
      }
    } on StateError {
      _ackWaiters.remove(waiterKey);
      return BandSendResult.notConnected;
    }
    _ackWaiters.remove(waiterKey);
    if (!ok) _event('Jam tidak menjawab: $title');
    return ok ? BandSendResult.acknowledged : BandSendResult.noReply;
  }

  /// Meneruskan notifikasi aplikasi HP ke jam (`messagePush`, `key = 18`).
  Future<bool> sendAppNotification(
    ForwardedApp app,
    String title,
    String content,
  ) async {
    if (!isConnected) return false;
    final Uint8List packet = S11BleProtocol.buildForwardedMessagePacket(
      appType: app.appType,
      title: title,
      content: content,
    );
    return _sendPacket(
      title: 'Notifikasi ${app.label} (cmd=2, key=18, tipe=${app.appType})',
      packet: packet,
    );
  }

  /// Menerima catatan peristiwa koneksi (untuk riwayat koneksi di aplikasi).
  void Function(String event)? onConnectionEvent;

  void _event(String text) => onConnectionEvent?.call(text);

  /// Mencatat setiap frame masuk selama handshake agar penyebab kegagalan bind terlihat.
  bool _traceFrames = false;

  static String _hex2(int v) => (v & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase();

  S11UserProfile? _userProfile;

  /// Profil pengguna dari pendaftaran; dikirim ke jam lewat `setProfile`.
  S11UserProfile? get userProfile => _userProfile;

  /// Menyimpan profil dan, bila jam terhubung, langsung mengirimnya ke jam.
  Future<void> updateUserProfile(S11UserProfile profile) async {
    _userProfile = profile;
    if (isConnected) {
      await sendUserProfile();
    }
  }

  static const String targetDeviceName = 'S11';
  static const String _savedRemoteIdKey = 's11_saved_remote_id';
  static const String _userCodeKey = 's11_user_code';

  /// Batas tunggu balasan bind dari jam sebelum sisa handshake tetap dikirim.
  static const Duration bindTimeout = Duration(seconds: 2);

  /// Primary Communication Service (Nordic UART Service)
  static final Guid primaryServiceUuid =
      Guid('6e400001-b5a3-f393-e0a9-e50e24dcca9f');

  /// Write Characteristic (HP -> Jam)
  static final Guid writeCharacteristicUuid =
      Guid('6e400002-b5a3-f393-e0a9-e50e24dcca9f');

  /// Notify Characteristic (Jam -> HP)
  static final Guid notifyCharacteristicUuid =
      Guid('6e400003-b5a3-f393-e0a9-e50e24dcca9f');

  /// Battery Service (`0x180F`)
  static final Guid batteryServiceUuid =
      Guid('0000180f-0000-1000-8000-00805f9b34fb');

  /// Battery Level Characteristic (`0x2A19`)
  static final Guid batteryCharacteristicUuid =
      Guid('00002a19-0000-1000-8000-00805f9b34fb');

  final S11BleAdapter _adapter;
  final DateTime Function() _clock;

  S11ConnectionStatus _status = S11ConnectionStatus.disconnected;
  S11ConnectionStatus get status => _status;

  String? _savedDeviceId;
  String? get savedDeviceId => _savedDeviceId;

  String? _connectedDeviceId;
  String? get connectedDeviceId => _connectedDeviceId;

  String _connectedDeviceName = targetDeviceName;
  String get connectedDeviceName => _connectedDeviceName;

  int? _batteryLevel;
  int? get batteryLevel => _batteryLevel;

  DateTime? _lastTimeSync;
  DateTime? get lastTimeSync => _lastTimeSync;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  String? _lastWriteError;

  S11FrameAssembler _assembler = S11FrameAssembler();
  int _verificationCode = 0;
  Completer<bool>? _bindCompleter;
  bool _verificationAcked = false;
  final Map<int, Completer<bool>> _ackWaiters = <int, Completer<bool>>{};
  final Map<int, DateTime> _lastBandSend = <int, DateTime>{};
  Completer<bool>? _featureAckCompleter;
  bool _pendingHistorySync = false;
  String? _userCode;

  S11SensorSnapshot _sensorSnapshot = const S11SensorSnapshot();
  S11SensorSnapshot get sensorSnapshot => _sensorSnapshot;

  final List<S11PacketLog> _packetLogs = <S11PacketLog>[];
  List<S11PacketLog> get packetLogs => List<S11PacketLog>.unmodifiable(_packetLogs);

  final StreamController<void> _stateChanges =
      StreamController<void>.broadcast();
  Stream<void> get onStateChanged => _stateChanges.stream;

  bool get isConnected => _status == S11ConnectionStatus.connected;

  /// Memuat MAC Address (`remoteId`) S11 yang tersimpan di `SharedPreferences`.
  Future<void> loadSavedDevice() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? stored = prefs.getString(_savedRemoteIdKey);
      if (stored != null && stored.trim().isNotEmpty) {
        _savedDeviceId = stored.trim();
        _notifyStateChanged();
      }
    } catch (_) {
      // Abaikan jika SharedPreferences belum tersedia (mis. environment test tertentu)
    }
  }

  Future<void> _persistSavedDeviceId(String deviceId) async {
    _savedDeviceId = deviceId;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedRemoteIdKey, deviceId);
    } catch (_) {
      // Abaikan error penyimpanan lokal agar tidak mengganggu sesi BLE
    }
  }

  /// Menghapus MAC Address tersimpan jika ingin mengganti perangkat secara penuh.
  Future<void> clearSavedDevice() async {
    _savedDeviceId = null;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_savedRemoteIdKey);
    } catch (_) {
      // Abaikan
    }
    _notifyStateChanged();
  }

  /// Menghubungkan ke S11 (langsung via MAC tersimpan jika ada dan [forceScan] false,
  /// atau memindai iklan BLE perangkat bernama `"S11"` jika belum tersimpan / [forceScan] true).
  Future<void> scanAndConnect({
    Duration timeout = const Duration(seconds: 12),
    bool forceScan = false,
  }) async {
    if (_status == S11ConnectionStatus.scanning ||
        _status == S11ConnectionStatus.connecting) {
      return;
    }

    if (!forceScan && _savedDeviceId == null) {
      await loadSavedDevice();
    }

    final bool hasSavedMac =
        !forceScan && _savedDeviceId != null && _savedDeviceId!.isNotEmpty;

    _status = hasSavedMac
        ? S11ConnectionStatus.connecting
        : S11ConnectionStatus.scanning;
    _statusMessage = hasSavedMac
        ? 'Menyambungkan ke jam...'
        : 'Mencari jam di sekitar...';
    _event(hasSavedMac ? 'Mencoba menyambung ke jam tersimpan' : 'Mencari jam di sekitar');
    _notifyStateChanged();

    String? notifyWarning;
    try {
      await _adapter.scanAndConnect(
        targetName: targetDeviceName,
        timeout: timeout,
        savedDeviceId: _savedDeviceId,
        forceScan: forceScan,
        onDeviceConnected: (String deviceId, String deviceName) {
          _connectedDeviceId = deviceId;
          _connectedDeviceName = deviceName;
          _status = S11ConnectionStatus.connected;
          _statusMessage = 'Terhubung ke $deviceName. Menyiapkan jam...';
          _event('Tersambung ke $deviceName');
          unawaited(_persistSavedDeviceId(deviceId));
          _notifyStateChanged();
        },
        onNotificationReceived: _handleIncomingNotification,
        onDisconnected: () {
          _stopBatteryPolling();
          _status = S11ConnectionStatus.disconnected;
          _connectedDeviceId = null;
          _statusMessage = 'Koneksi ke jam terputus.';
          _event('Koneksi terputus');
          _notifyStateChanged();
        },
        onWarning: (String warning) {
          notifyWarning = warning;
          _statusMessage = warning;
          _notifyStateChanged();
        },
        onGattDiscovered: (String title, String details) {
          _appendLog(
            direction: 'GATT',
            title: title,
            packet: Uint8List(0),
            transmittedOverBle: true,
            customDetails: details,
          );
          _notifyStateChanged();
        },
      );

      // Urutan asli HryFine: verifikasi (0xF0) -> unlock (0xF1) -> info (0xF3)
      // -> bind (cmd=3), semuanya digerakkan balasan jam (lihat _processFrame).
      final bool bound = await _runAuthHandshake();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await syncTime();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await sendUserProfile();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await enableNotifySwitches();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await enableNewNotifySwitches();
      await _readDeviceFeatures();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await syncHealthData();
      unawaited(readBatteryLevel(silent: true));
      _startBatteryPolling();
      final Future<void> Function()? ready = onSessionReady;
      if (ready != null) {
        await ready();
      }
      _traceFrames = false;
      _event(bound
          ? 'Verifikasi jam berhasil'
          : (_verificationAcked
              ? 'Jam menerima perintah tanpa verifikasi (normal untuk S11)'
              : 'Jam belum menjawab sama sekali'));
      if (!bound && !_verificationAcked) {
        notifyWarning ??=
            'Jam belum merespons sepenuhnya. Jika ada fitur yang tidak jalan, coba hubungkan ulang.';
      }

      _statusMessage = notifyWarning == null
          ? 'Terhubung ke $_connectedDeviceName. Waktu dan data jam sudah disinkronkan.'
          : 'Terhubung ke $_connectedDeviceName. $notifyWarning';
      _event('Siap: data jam disinkronkan');
      _notifyStateChanged();
    } catch (error) {
      _status = S11ConnectionStatus.error;
      _statusMessage =
          'Tidak dapat terhubung ke jam. Pastikan Bluetooth aktif dan jam berada di dekat HP.';
      _event('Gagal menyambung: $error');
      _notifyStateChanged();
    }
  }

  /// Memutuskan koneksi BLE dari smartwatch S11.
  Future<void> disconnect() async {
    _stopBatteryPolling();
    await _adapter.disconnect();
    _status = S11ConnectionStatus.disconnected;
    _connectedDeviceId = null;
    _statusMessage = 'Koneksi diputus.';
    _event('Koneksi diputus oleh pengguna');
    _notifyStateChanged();
  }

  /// Membaca persentase baterai dari Service `0x180F` (`0x2A19` -> `data[0] & 0xFF`).
  Future<int?> readBatteryLevel({bool silent = false}) async {
    try {
      final int? level = await _adapter.readBatteryPercentage();
      if (level != null) {
        _batteryLevel = level;
        _notifyStateChanged();
      }
      return level;
    } catch (error) {
      if (!silent) {
        _statusMessage = 'Baterai jam belum bisa dibaca.';
        _notifyStateChanged();
      }
      return null;
    }
  }

  /// Mengirim paket Sinkronisasi Waktu (`cmd = 2, key = 1`).
  Future<Uint8List> syncTime({DateTime? dateTime}) async {
    final DateTime timestamp = dateTime ?? _clock();
    final Uint8List packet = S11BleProtocol.buildTimeSyncPacket(timestamp);
    final bool sent = await _sendPacket(
      title: 'Sync Waktu (cmd=2, key=1)',
      packet: packet,
    );
    _lastTimeSync = timestamp;
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Waktu jam sudah disamakan dengan HP.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim profil pengguna (`setProfile`, `cmd = 2, key = 4`), dikirim
  /// HryFine segera setelah koneksi dan notify aktif.
  Future<Uint8List> sendUserProfile() async {
    final S11UserProfile? profile = _userProfile;
    final Uint8List packet = profile == null
        ? S11BleProtocol.buildSetProfilePacket()
        : S11BleProtocol.buildSetProfilePacket(
            gender: profile.gender,
            age: profile.age,
            height: profile.heightCm,
            weight: profile.weightKg,
          );
    final bool sent = await _sendPacket(
      title: 'Set Profile (cmd=2, key=4)',
      packet: packet,
    );
    if (profile != null && profile.name.trim().isNotEmpty) {
      await _sendPacket(
        title: 'Nama Pengguna (cmd=2, key=36)',
        packet: S11BleProtocol.buildUserNamePacket(profile.name),
      );
    }
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Data diri dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim paket permintaan fitur perangkat (`cmd = 25, key = 0`).
  Future<Uint8List> requestDeviceFeatures() async {
    final Uint8List packet = S11BleProtocol.buildGetDeviceFeaturesPacket();
    final bool sent = await _sendPacket(
      title: 'Get Device Features (cmd=25, key=0)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Memeriksa fitur jam...',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim paket permintaan status koneksi Bluetooth (`cmd = 2, key = 60`).
  Future<Uint8List> requestBtConnectStatus() async {
    final Uint8List packet = S11BleProtocol.buildRequestBtConnectStatusPacket();
    final bool sent = await _sendPacket(
      title: 'Request BT Connect Status (cmd=2, key=60)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Memeriksa status Bluetooth jam...',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim paket status pairing aktif HryFine (`cmd = 31, key = 2`).
  Future<Uint8List> sendPairStatus({bool paired = true}) async {
    final Uint8List packet =
        S11BleProtocol.buildPairStatusPacket(paired: paired);
    final bool sent = await _sendPacket(
      title: 'Pair Status Active (cmd=31, key=2)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Status pairing dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim paket Pengaktif Sakelar Notifikasi (`cmd = 2, key = 7`) agar
  /// smartwatch S11 mengaktifkan penerimaan Call, SMS, dan WhatsApp.
  Future<Uint8List> enableNotifySwitches() async {
    final Uint8List packet = S11BleProtocol.buildEnableNotifySwitchesPacket(
      call: notifyToggles.call,
      sms: notifyToggles.sms,
      whatsapp: notifyToggles.whatsapp,
      telegram: notifyToggles.telegram,
    );
    final bool sent = await _sendPacket(
      title: 'Enable Notify Switch (cmd=2, key=7)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Pengaturan notifikasi dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Sakelar notifikasi versi baru (`cmd = 2, key = 34`) termasuk Telegram asli.
  Future<Uint8List> enableNewNotifySwitches() async {
    final Uint8List packet = S11BleProtocol.buildEnableNewNotifySwitchesPacket(
      call: notifyToggles.call,
      sms: notifyToggles.sms,
      whatsapp: notifyToggles.whatsapp,
      telegram: notifyToggles.telegram,
    );
    final bool sent = await _sendPacket(
      title: 'Enable Notify Switch Baru (cmd=2, key=34)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Pengaturan notifikasi dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim paket Cari Jam / Test Getar (`findBracelet`, `cmd = 2, key = 11`).
  Future<Uint8List> testFindBracelet() async {
    final Uint8List packet =
        S11BleProtocol.buildFindBraceletPacket(vibrate: true);
    final bool sent = await _sendPacket(
      title: 'Find Watch / Test Getar (cmd=2, key=11)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Jam seharusnya bergetar sekarang.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim Push Notifikasi Telegram (`cmd = 2, key = 18`, tipe aplikasi Telegram = `21`).
  Future<Uint8List> sendTelegramTestNotification({
    String title = 'Telegram - Andi',
    String content = 'Halo, ini tes pesan S11',
  }) async {
    final Uint8List packet = S11BleProtocol.buildTelegramNotificationPacket(
      title: title,
      content: content,
    );
    final bool sent = await _sendPacket(
      title: 'Push Telegram (cmd=2, key=18, tipe=21)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Pesan contoh dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  /// Mengirim Push Panggilan Masuk WhatsApp (`cmd = 2, key = 17`, status = `1` atau `0`).
  Future<Uint8List> sendWhatsAppCallTest({
    String callerName = 'WhatsApp - Budi Santoso',
    int status = S11BleProtocol.callStatusIncoming,
  }) async {
    final Uint8List packet = S11BleProtocol.buildIncomingCallPacket(
      callerName: callerName,
      status: status,
    );
    final String actionLabel =
        status == S11BleProtocol.callStatusIncoming ? 'Masuk' : 'Berakhir';
    final bool sent = await _sendPacket(
      title: 'Panggilan WhatsApp $actionLabel (cmd=2, key=17, status=$status)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Tes panggilan dikirim ke jam.',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  String _buildTxStatusMessage({
    required bool sent,
    required String successMessage,
    required String previewMessage,
  }) {
    if (sent) return successMessage;
    if (_lastWriteError != null) {
      return 'Gagal mengirim ke jam. Coba hubungkan ulang.';
    }
    return previewMessage;
  }

  Future<bool> _sendPacket({
    required String title,
    required Uint8List packet,
  }) async {
    // HryFine menyisipkan checksum (indeks 3) pada setiap frame berheader 0xDF.
    packet = S11BleProtocol.addSumCheck(packet);
    bool sentOverBle = false;
    _lastWriteError = null;

    if (isConnected) {
      try {
        sentOverBle = await _adapter.writeCommand(packet);
      } catch (error) {
        _lastWriteError = error.toString();
      }
    }

    _appendLog(
      direction: 'TX',
      title: _lastWriteError == null ? title : '$title [GAGAL]',
      packet: packet,
      transmittedOverBle: sentOverBle,
    );
    return sentOverBle;
  }

  void _handleIncomingNotification(List<int> rawData) {
    if (rawData.isEmpty) return;

    final Uint8List bytes = Uint8List.fromList(rawData);
    _appendLog(
      direction: 'RX',
      title: 'Notify 6e400003 (${bytes.length} byte)',
      packet: bytes,
      transmittedOverBle: true,
    );

    final Uint8List? frame = _assembler.feed(bytes);
    if (frame != null) {
      unawaited(_processFrame(frame));
    }
    _notifyStateChanged();
  }

  /// Meminta data kesehatan: aktifkan langkah real-time, lalu (setelah ACK jam)
  /// sinkron seluruh riwayat (detak jantung, langkah, tidur, dst.).
  Future<Uint8List> syncHealthData() async {
    _pendingHistorySync = true;
    final Uint8List packet = S11BleProtocol.buildRealTimeStepSwitchPacket();
    final bool sent = await _sendPacket(
      title: 'Langkah Real-time ON (cmd=5, key=6)',
      packet: packet,
    );
    _statusMessage = _buildTxStatusMessage(
      sent: sent,
      successMessage: 'Mengambil data kesehatan dari jam...',
      previewMessage: 'Jam belum terhubung. Hubungkan jam dulu, lalu coba lagi.',
    );
    _notifyStateChanged();
    return packet;
  }

  bool? _supportsBlePushCall;

  /// `true` jika jam menandai dukungan push panggilan lewat BLE (`0x2A28`, byte 14 bit 5).
  bool? get supportsBlePushCall => _supportsBlePushCall;

  /// Membaca `0x2A28` dan mencatat fitur jam (meniru `isBLE3` / `isPushCall` HryFine).
  Future<void> _readDeviceFeatures() async {
    try {
      // HryFine membaca 0x2A28 hanya setelah jam meng-ACK cmd=25 (Get Features).
      final Completer<bool> ackCompleter = Completer<bool>();
      _featureAckCompleter = ackCompleter;
      await requestDeviceFeatures();
      await ackCompleter.future
          .timeout(const Duration(seconds: 2), onTimeout: () => false);
      await Future<void>.delayed(const Duration(milliseconds: 150));

      final List<int>? data = await _adapter.readDeviceFunction();
      if (data == null || data.isEmpty) return;
      final Uint8List bytes = Uint8List.fromList(data);
      final bool isBle3 = bytes.length > 1 && (bytes[1] & 0x80) == 0x80;
      final bool pushCall = bytes.length >= 15 && (bytes[14] & 0x20) == 0x20;
      _supportsBlePushCall = !isBle3 || pushCall;
      _appendLog(
        direction: 'GATT',
        title: '[Fitur] 0x2A28 (${bytes.length} byte)',
        packet: bytes,
        transmittedOverBle: true,
        customDetails: '${S11BleProtocol.toHexString(bytes)}\n'
            'isBLE3=$isBle3 • isPushCall=$pushCall • '
            'push panggilan BLE: ${_supportsBlePushCall! ? "didukung" : "TIDAK didukung"}',
      );
      _notifyStateChanged();
    } catch (error) {
      _appendLog(
        direction: 'GATT',
        title: '[Fitur] gagal membaca 0x2A28',
        packet: Uint8List(0),
        transmittedOverBle: false,
        customDetails: error.toString(),
      );
    }
  }

  /// Mengirim paket verifikasi dan menunggu jam menyelesaikan rantai
  /// verifikasi -> unlock -> info -> bind. Mengembalikan `true` jika bind di-ACK.
  Future<bool> _runAuthHandshake() async {
    _assembler = S11FrameAssembler();
    final Random random = Random();
    final List<int> code = List<int>.generate(
      8,
      (_) => '0123456789abcdef'.codeUnitAt(random.nextInt(16)),
    );
    _verificationCode = S11BleProtocol.verificationCodeOf(code);
    _traceFrames = true;
    _verificationAcked = false;
    _event('Kirim verifikasi ke jam');
    final Completer<bool> completer = Completer<bool>();
    _bindCompleter = completer;

    await _sendPacket(
      title: 'Verifikasi (cmd=0xF0, key=0)',
      packet: S11BleProtocol.buildVerificationPacket(code),
    );
    return completer.future.timeout(bindTimeout, onTimeout: () => false);
  }

  Future<String> _ensureUserCode() async {
    final String? cached = _userCode;
    if (cached != null) return cached;
    String? code;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      code = prefs.getString(_userCodeKey);
      if (code == null || code.length != 8) {
        code = _randomHex8();
        await prefs.setString(_userCodeKey, code);
      }
    } catch (_) {
      code ??= _randomHex8();
    }
    _userCode = code;
    return code;
  }

  static String _randomHex8() {
    final Random random = Random();
    return List<String>.generate(
      8,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  /// Menangani frame lengkap dari jam, meniru `NotifyWriteUtils.dataHandle`/`handleAck`.
  Future<void> _processFrame(Uint8List frame) async {
    if (frame.isEmpty) return;

    if (_traceFrames && frame.length >= 9) {
      if (frame[0] == S11BleProtocol.ackResponseHeader) {
        _event('Jawaban jam: cmd=${_hex2(frame[4])} key=${frame[5]} status=${frame[8]}');
      } else if (frame[0] == S11BleProtocol.ackHeader) {
        _event('Jam mengirim: cmd=${_hex2(frame[4])} key=${frame[6]} (${frame.length} byte)');
      }
    }

    // ACK dari jam (0xFD): [FD,00,05,cs,cmd,key,paramHi,paramLo,status]
    if (frame[0] == S11BleProtocol.ackResponseHeader) {
      if (frame.length >= 9) {
        // Bangunkan pengirim pengaturan yang menunggu jawaban jam ini.
        final int ackKey = (frame[4] << 8) | frame[5];
        final Completer<bool>? waiter = _ackWaiters[ackKey];
        if (waiter != null && !waiter.isCompleted) {
          waiter.complete(frame[8] == 1);
          final DateTime? sentAt = _lastBandSend[ackKey];
          if (sentAt != null) {
            final Duration took = _clock().difference(sentAt);
            if (took > const Duration(seconds: 1)) {
              _event('Jam menjawab lambat (key ${frame[5]}, ${(took.inMilliseconds / 1000).toStringAsFixed(1)} dtk)');
            }
          }
        } else if (_lastBandSend[ackKey] != null &&
            _clock().difference(_lastBandSend[ackKey]!) < const Duration(seconds: 60)) {
          _event('Jawaban jam datang terlambat (key ${frame[5]})');
        }
        if (frame[4] == S11BleProtocol.cmdFirmwareQuery && frame[8] == 1) {
          _verificationAcked = true;
        }
      }
      if (frame.length >= 9 && frame[4] == S11BleProtocol.cmdSettingsAndNotification && frame[8] != 1) {
        _statusMessage =
            'Jam menolak salah satu pengaturan. Coba lagi dengan layar jam menyala.';
        _event('Jam menolak pengaturan (key ${frame[5]})');
      }
      if (frame.length >= 9 && frame[4] == S11BleProtocol.cmdDeviceInfo && frame[8] == 1) {
        final Completer<bool>? featureAck = _featureAckCompleter;
        if (featureAck != null && !featureAck.isCompleted) {
          featureAck.complete(true);
        }
      }
      if (frame.length >= 9 &&
          frame[4] == S11BleProtocol.cmdSportInfo &&
          frame[5] == S11BleProtocol.keyRealTimeStep &&
          frame[8] == 1 &&
          _pendingHistorySync) {
        _pendingHistorySync = false;
        await _sendPacket(
          title: 'Sinkron Semua Riwayat (cmd=5, key=1)',
          packet: S11BleProtocol.buildSyncAllHistoryPacket(),
        );
      }
      if (frame.length >= 9 &&
          frame[4] == S11BleProtocol.cmdBindDevice &&
          frame[8] == 1) {
        final Completer<bool>? completer = _bindCompleter;
        if (completer != null && !completer.isCompleted) {
          completer.complete(true);
        }
      }
      return;
    }

    if (frame[0] != S11BleProtocol.ackHeader || frame.length < 9) return;

    final int cmd = frame[4];
    final int key = frame[6];
    if (!S11FrameAssembler.hasValidChecksum(frame)) {
      await _sendPacket(
        title: 'ACK gagal checksum (cmd=$cmd)',
        packet: S11BleProtocol.buildAckPacket(
            cmd: cmd, key: key, param: 3, status: 0),
      );
      return;
    }

    await _sendPacket(
      title: 'ACK ke jam (cmd=$cmd, key=$key)',
      packet: S11BleProtocol.buildAckPacket(cmd: cmd, key: key),
    );

    if (cmd == S11BleProtocol.cmdSportInfo) {
      final S11SensorSnapshot? parsed =
          S11BleProtocol.parseIncomingSensorPacket(
        frame,
        current: _sensorSnapshot,
      );
      if (parsed != null) {
        _sensorSnapshot = parsed;
      }
    }

    switch (cmd) {
      case S11BleProtocol.cmdFirmwareQuery:
        if (frame.length > 10 && frame[10] == _verificationCode) {
          await _sendPacket(
            title: 'Unlock (cmd=0xF1, key=0)',
            packet: S11BleProtocol.buildUnlockPacket(),
          );
        } else {
          _statusMessage = 'Jam belum lolos verifikasi. Coba hubungkan ulang.';
          _event('Verifikasi jam tidak cocok (dapat ${frame.length > 10 ? frame[10] : -1}, harusnya $_verificationCode)');
        }
        break;
      case S11BleProtocol.cmdUnlock:
        await _sendPacket(
          title: 'Request Device Info (cmd=0xF3, key=0)',
          packet: S11BleProtocol.buildDeviceInfoQueryPacket(),
        );
        break;
      case S11BleProtocol.cmdDeviceInfoQuery:
        final String userCode = await _ensureUserCode();
        _event('Kirim bind ke jam');
        await _sendPacket(
          title: 'Bind Device (cmd=3, key=0)',
          packet: S11BleProtocol.buildBindDevicePacket(userCode),
        );
        break;
    }
    _notifyStateChanged();
  }

  void _appendLog({
    required String direction,
    required String title,
    required Uint8List packet,
    required bool transmittedOverBle,
    String? customDetails,
  }) {
    _packetLogs.insert(
      0,
      S11PacketLog(
        timestamp: _clock(),
        direction: direction,
        title: title,
        packet: packet,
        hexString: customDetails ?? S11BleProtocol.toHexString(packet),
        transmittedOverBle: transmittedOverBle,
      ),
    );
    if (_packetLogs.length > 40) {
      _packetLogs.removeLast();
    }
  }

  void clearLogs() {
    _packetLogs.clear();
    _notifyStateChanged();
  }

  void _notifyStateChanged() {
    if (!_stateChanges.isClosed) {
      _stateChanges.add(null);
    }
  }

  void dispose() {
    _stopBatteryPolling();
    _batteryUpdatesSubscription?.cancel();
    _stateChanges.close();
  }
}
