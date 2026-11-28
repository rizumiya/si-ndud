import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/protocol/s11_ble_protocol.dart';
import '../../../../data/services/app_storage.dart';
import '../../../../data/services/band_controller.dart';
import '../../../../data/services/notification_forwarder.dart';
import '../../../../data/services/native_bridge.dart';
import '../../../../data/services/s11_ble_service.dart';
import '../../../../domain/models/s11_models.dart';
import '../../../../domain/models/user_profile.dart';

class S11DashboardViewModel extends ChangeNotifier {
  S11DashboardViewModel({
    S11BleService? bleService,
    AppStorage? storage,
    NativeBridge? bridge,
    this.autoReconnectInterval = const Duration(seconds: 20),
  })  : _bleService = bleService ?? S11BleService(),
        _storage = storage ?? AppStorage(),
        _bridge = bridge ?? NativeBridge() {
    _bleService.onConnectionEvent = _recordEvent;
    _band = BandController(service: _bleService, storage: _storage);
    _bleService.onSessionReady = _band.applyAll;
    _forwarder = NotificationForwarder(
      source: _bridge.notifications,
      toggles: () => _band.settings.notify,
      send: _bleService.sendAppNotification,
    );
    _subscription = _bleService.onStateChanged.listen((_) {
      _recordTodaySteps();
      _syncForegroundService();
      notifyListeners();
    });
    unawaited(_bleService.loadSavedDevice());
  }

  final S11BleService _bleService;
  final AppStorage _storage;
  final NativeBridge _bridge;
  StreamSubscription<void>? _subscription;

  /// Selang pengecekan sambung-ulang otomatis (`Duration.zero` = nonaktif).
  final Duration autoReconnectInterval;
  Timer? _reconnectTimer;
  Timer? _quickRetryTimer;

  /// `true` bila pengguna sengaja memutus koneksi: jangan sambung ulang otomatis.
  bool _userDisconnected = false;
  String? _lastServiceText;

  NativeBridge get bridge => _bridge;

  late final BandController _band;

  List<String> _connectionHistory = <String>[];

  /// Riwayat koneksi terbaru (maks. 30), termasuk saat aplikasi sempat tertutup.
  List<String> get connectionHistory => List<String>.unmodifiable(_connectionHistory);

  void _recordEvent(String text) {
    final DateTime t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final String stamp = '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    _connectionHistory = <String>['$stamp  $text', ..._connectionHistory].take(60).toList();
    unawaited(_storage.saveConnectionHistory(_connectionHistory));
    notifyListeners();
  }
  late final NotificationForwarder _forwarder;

  /// Pengaturan band (alarm, pengingat, jangan ganggu, dst.) dan kirimnya ke jam.
  BandController get band => _band;

  /// Jumlah notifikasi HP yang sudah diteruskan ke jam sesi ini.
  int get forwardedNotificationCount => _forwarder.forwardedCount;

  S11UserProfile? _profile;
  S11UserProfile? get profile => _profile;

  Map<String, int> _dailySteps = <String, int>{};
  bool _started = false;

  S11ConnectionStatus get status => _bleService.status;
  bool get isConnected => _bleService.isConnected;
  bool get isBusy =>
      status == S11ConnectionStatus.scanning ||
      status == S11ConnectionStatus.connecting;

  String get deviceName => _bleService.connectedDeviceName;
  String? get deviceId => _bleService.connectedDeviceId;
  String? get savedDeviceId => _bleService.savedDeviceId;
  int? get batteryLevel => _bleService.batteryLevel;
  DateTime? get lastTimeSync => _bleService.lastTimeSync;
  String? get statusMessage => _bleService.statusMessage;
  S11SensorSnapshot get sensorSnapshot => _bleService.sensorSnapshot;
  List<S11PacketLog> get packetLogs => _bleService.packetLogs;

  int get stepGoal => _profile?.stepGoal ?? S11UserProfile.defaultStepGoal;

  /// Dipanggil sekali setelah pengguna terdaftar: memuat riwayat langkah, mengirim
  /// profil ke jam, lalu **tersambung otomatis** bila jam pernah terhubung sebelumnya.
  Future<void> start(S11UserProfile profile) async {
    if (_started) return;
    _started = true;
    _profile = profile;
    _connectionHistory = await _storage.loadConnectionHistory();
    _recordEvent('Aplikasi dimulai');
    await _bleService.updateUserProfile(profile);
    _dailySteps = await _storage.loadDailySteps();
    await _band.load();
    await _bleService.loadSavedDevice();
    notifyListeners();
    _startReconnectLoop();
    await autoConnectIfPossible();
  }

  /// Memeriksa berkala: jika jam terputus tanpa sengaja (mis. keluar jangkauan),
  /// sambungkan ulang sendiri selama jam sudah pernah tersimpan.
  void _startReconnectLoop() {
    _reconnectTimer?.cancel();
    if (autoReconnectInterval <= Duration.zero) return;
    _reconnectTimer = Timer.periodic(autoReconnectInterval, (Timer _) {
      unawaited(autoConnectIfPossible());
    });
    // Percobaan ulang cepat bila sambungan pertama gagal (mis. Bluetooth baru siap).
    _quickRetryTimer?.cancel();
    _quickRetryTimer = Timer(const Duration(seconds: 6), () {
      unawaited(autoConnectIfPossible());
    });
  }

  /// Menjaga layanan foreground tetap hidup selama terhubung dan menampilkan
  /// status/baterai di notifikasinya; mati bila pengguna memutus koneksi.
  void _syncForegroundService() {
    if (!isConnected) return;
    final int? battery = batteryLevel;
    final String text =
        battery == null ? 'Terhubung ke jam' : 'Terhubung • baterai $battery%';
    if (text == _lastServiceText) return;
    _lastServiceText = text;
    unawaited(_bridge.startService(text));
  }

  /// Menyambung ulang ke jam yang sudah dikenal tanpa scan dari awal.
  Future<void> autoConnectIfPossible() async {
    if (_userDisconnected || savedDeviceId == null || isConnected || isBusy) {
      return;
    }
    _recordEvent('Sambung otomatis dimulai');
    await _bleService.scanAndConnect();
  }

  /// Dipanggil saat aplikasi kembali dari latar belakang.
  Future<void> onAppResumed() {
    if (!isConnected) _recordEvent('Aplikasi dibuka kembali, jam belum tersambung');
    return autoConnectIfPossible();
  }

  /// Menyimpan perubahan profil dan mengirimnya ke jam bila sedang terhubung.
  Future<void> updateProfile(S11UserProfile profile) async {
    _profile = profile;
    await _bleService.updateUserProfile(profile);
    notifyListeners();
  }

  String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _recordTodaySteps() {
    final int? steps = sensorSnapshot.steps;
    if (steps == null || !_started) return;
    final String key = _dateKey(DateTime.now());
    if ((_dailySteps[key] ?? -1) >= steps) return;
    _dailySteps[key] = steps;
    unawaited(_storage.saveDailySteps(Map<String, int>.from(_dailySteps)));
  }

  /// Langkah 7 hari terakhir (indeks 6 = hari ini) dan huruf hari untuk grafik.
  List<int> get weeklySteps {
    final DateTime today = DateTime.now();
    return <int>[
      for (int i = 6; i >= 0; i--)
        _dailySteps[_dateKey(today.subtract(Duration(days: i)))] ?? 0,
    ];
  }

  List<String> get weeklyLabels {
    const List<String> letters = <String>['S', 'S', 'R', 'K', 'J', 'S', 'M'];
    final DateTime today = DateTime.now();
    return <String>[
      for (int i = 6; i >= 0; i--)
        letters[today.subtract(Duration(days: i)).weekday - 1],
    ];
  }

  int get averageWeeklySteps {
    final List<int> days = weeklySteps.where((int s) => s > 0).toList();
    if (days.isEmpty) return 0;
    return days.fold<int>(0, (int a, int b) => a + b) ~/ days.length;
  }

  Future<void> scanAndConnect() {
    _userDisconnected = false;
    return _bleService.scanAndConnect();
  }

  Future<void> rescanDevices() {
    _userDisconnected = false;
    return _bleService.scanAndConnect(forceScan: true);
  }

  /// Pemutusan sengaja oleh pengguna: hentikan sambung-ulang dan layanan latar belakang.
  Future<void> disconnect() async {
    _userDisconnected = true;
    _lastServiceText = null;
    unawaited(_bridge.stopService());
    await _bleService.disconnect();
  }

  Future<void> refreshBattery() => _bleService.readBatteryLevel();

  Future<void> syncTimeManual() => _bleService.syncTime();

  Future<void> syncHealthData() => _bleService.syncHealthData();

  Future<void> testTelegramNotification() =>
      _bleService.sendTelegramTestNotification();

  Future<void> testWhatsAppIncomingCall() =>
      _bleService.sendWhatsAppCallTest(
        status: S11BleProtocol.callStatusIncoming,
      );

  Future<void> testWhatsAppEndCall() => _bleService.sendWhatsAppCallTest(
        status: S11BleProtocol.callStatusEnded,
      );

  Future<void> testFindBracelet() => _bleService.testFindBracelet();

  /// Kembalikan jam ke pengaturan pabrik (hapus pengaturan di jam).
  Future<BandSendResult> restoreFactory() => _band.restoreFactory();

  /// Lepaskan jam: perintah unbind ke jam, lupakan jam ini, hentikan layanan latar belakang.
  Future<void> unbindDevice() async {
    await _band.sendUnbind();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _userDisconnected = true;
    _lastServiceText = null;
    unawaited(_bridge.stopService());
    await _bleService.clearSavedDevice();
    await _bleService.disconnect();
  }

  void clearPacketLogs() => _bleService.clearLogs();

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _quickRetryTimer?.cancel();
    _forwarder.dispose();
    _band.dispose();
    _subscription?.cancel();
    _bleService.dispose();
    super.dispose();
  }
}
