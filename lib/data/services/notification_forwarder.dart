import 'dart:async';

import '../../domain/models/band_settings.dart';
import '../protocol/s11_ble_protocol.dart';
import 'native_bridge.dart';

/// Jenis aplikasi yang diteruskan ke jam.
enum ForwardedApp {
  telegram('Telegram', S11BleProtocol.appTypeTelegram),
  whatsapp('WhatsApp', S11BleProtocol.appTypeWhatsApp),
  sms('SMS', S11BleProtocol.appTypeSms);

  const ForwardedApp(this.label, this.appType);

  final String label;
  final int appType;
}

/// Meneruskan notifikasi Telegram, WhatsApp, dan SMS dari HP ke jam sesuai sakelar
/// pengguna. Berjalan di engine latar belakang sehingga tetap bekerja saat UI ditutup.
class NotificationForwarder {
  NotificationForwarder({
    required Stream<AppNotification> source,
    required this._toggles,
    required this._send,
    DateTime Function()? clock,
    this.dedupeWindow = const Duration(seconds: 4),
  }) : _clock = clock ?? DateTime.now {
    _subscription = source.listen(_onNotification);
  }

  static const Set<String> telegramPackages = <String>{
    'org.telegram.messenger',
    'org.telegram.messenger.web',
    'org.telegram.plus',
    'org.thunderdog.challegram',
  };

  static const Set<String> whatsappPackages = <String>{
    'com.whatsapp',
    'com.whatsapp.w4b',
  };

  static const Set<String> smsPackages = <String>{
    'com.google.android.apps.messaging',
    'com.android.mms',
    'com.android.messaging',
    'com.samsung.android.messaging',
    'com.oneplus.mms',
    'com.miui.mms',
  };

  final NotifyToggles Function() _toggles;
  final Future<bool> Function(ForwardedApp app, String title, String content) _send;
  final DateTime Function() _clock;

  /// Notifikasi identik dalam rentang ini dianggap duplikat (aplikasi sering mengulang).
  final Duration dedupeWindow;

  final Map<String, DateTime> _recent = <String, DateTime>{};
  StreamSubscription<AppNotification>? _subscription;

  /// Jumlah notifikasi yang berhasil diteruskan (untuk tampilan/diagnostik).
  int forwardedCount = 0;

  /// Pemetaan paket Android -> jenis aplikasi, atau `null` bila tidak diteruskan.
  static ForwardedApp? appFor(AppNotification n) {
    if (telegramPackages.contains(n.package)) return ForwardedApp.telegram;
    if (whatsappPackages.contains(n.package)) return ForwardedApp.whatsapp;
    if (smsPackages.contains(n.package)) return ForwardedApp.sms;
    return null;
  }

  bool _enabled(ForwardedApp app) => switch (app) {
        ForwardedApp.telegram => _toggles().telegram,
        ForwardedApp.whatsapp => _toggles().whatsapp,
        ForwardedApp.sms => _toggles().sms,
      };

  Future<void> _onNotification(AppNotification n) async {
    final ForwardedApp? app = appFor(n);
    if (app == null || !_enabled(app)) return;
    // Panggilan WhatsApp tidak didukung lewat BLE di S11; abaikan.
    if (n.category == 'call') return;

    final DateTime now = _clock();
    _recent.removeWhere(
      (String _, DateTime at) => now.difference(at) > dedupeWindow,
    );
    final String signature = '${n.package}|${n.title}|${n.text}';
    if (_recent.containsKey(signature)) return;
    _recent[signature] = now;

    final bool sent = await _send(app, n.title, n.text);
    if (sent) forwardedCount++;
  }

  void dispose() {
    _subscription?.cancel();
  }
}
