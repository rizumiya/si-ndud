import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/protocol/s11_ble_protocol.dart';
import '../../../../data/services/app_storage.dart';
import '../../../../data/services/s11_ble_service.dart';
import '../../../../domain/models/s11_models.dart';
import '../../../../domain/models/user_profile.dart';

class S11DashboardViewModel extends ChangeNotifier {
  S11DashboardViewModel({S11BleService? bleService, AppStorage? storage})
      : _bleService = bleService ?? S11BleService(),
        _storage = storage ?? AppStorage() {
    _subscription = _bleService.onStateChanged.listen((_) {
      _recordTodaySteps();
      notifyListeners();
    });
    unawaited(_bleService.loadSavedDevice());
  }

  final S11BleService _bleService;
  final AppStorage _storage;
  StreamSubscription<void>? _subscription;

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
    await _bleService.updateUserProfile(profile);
    _dailySteps = await _storage.loadDailySteps();
    await _bleService.loadSavedDevice();
    notifyListeners();
    await autoConnectIfPossible();
  }

  /// Menyambung ulang ke jam yang sudah dikenal tanpa scan dari awal.
  Future<void> autoConnectIfPossible() async {
    if (savedDeviceId == null || isConnected || isBusy) return;
    await _bleService.scanAndConnect();
  }

  /// Dipanggil saat aplikasi kembali dari latar belakang.
  Future<void> onAppResumed() => autoConnectIfPossible();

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

  Future<void> scanAndConnect() => _bleService.scanAndConnect();

  Future<void> rescanDevices() => _bleService.scanAndConnect(forceScan: true);

  Future<void> disconnect() => _bleService.disconnect();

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

  void clearPacketLogs() => _bleService.clearLogs();

  @override
  void dispose() {
    _subscription?.cancel();
    _bleService.dispose();
    super.dispose();
  }
}
