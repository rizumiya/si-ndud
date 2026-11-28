import 'dart:async';

import 'package:flutter/services.dart';

/// Notifikasi Android yang diteruskan dari `S11NotificationListener`.
class AppNotification {
  const AppNotification({
    required this.package,
    required this.title,
    required this.text,
    this.category,
    this.key,
    this.postTime,
  });

  final String package;
  final String title;
  final String text;
  final String? category;
  final String? key;
  final int? postTime;

  static AppNotification? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? pkg = raw['package'];
    if (pkg is! String) return null;
    return AppNotification(
      package: pkg,
      title: (raw['title'] as String?) ?? '',
      text: (raw['text'] as String?) ?? '',
      category: raw['category'] as String?,
      key: raw['key'] as String?,
      postTime: raw['postTime'] as int?,
    );
  }
}

/// Jembatan ke kode native Android (layanan latar belakang, izin, notifikasi).
/// Semua pemanggilan aman: di lingkungan tanpa native (tes) hasilnya `null`/`false`.
class NativeBridge {
  NativeBridge() {
    _notificationChannel.setMethodCallHandler(_onNotificationCall);
  }

  static const MethodChannel _appChannel = MethodChannel('s11/app');
  static const MethodChannel _notificationChannel =
      MethodChannel('s11/notifications');

  final StreamController<AppNotification> _notifications =
      StreamController<AppNotification>.broadcast();

  /// Aliran notifikasi aplikasi lain (Telegram, WhatsApp, SMS, dst.).
  Stream<AppNotification> get notifications => _notifications.stream;

  Future<dynamic> _onNotificationCall(MethodCall call) async {
    if (call.method == 'onNotification') {
      final AppNotification? n = AppNotification.fromMap(call.arguments);
      if (n != null && !_notifications.isClosed) _notifications.add(n);
    }
    return null;
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _appChannel.invokeMethod<T>(method, arguments);
    } catch (_) {
      return null;
    }
  }

  /// Menyalakan/memperbarui layanan foreground "S11 terhubung".
  Future<bool> startService(String text) async =>
      (await _invoke<bool>('startService', <String, Object>{'text': text})) ??
      false;

  Future<void> stopService() => _invoke<bool>('stopService');

  Future<bool> isNotificationAccessEnabled() async =>
      (await _invoke<bool>('isNotificationAccessEnabled')) ?? false;

  Future<void> openNotificationAccessSettings() =>
      _invoke<bool>('openNotificationAccessSettings');

  Future<bool> isIgnoringBatteryOptimizations() async =>
      (await _invoke<bool>('isIgnoringBatteryOptimizations')) ?? false;

  Future<void> requestIgnoreBatteryOptimizations() =>
      _invoke<bool>('requestIgnoreBatteryOptimizations');

  Future<void> openAppSettings() => _invoke<bool>('openAppSettings');

  void dispose() {
    _notifications.close();
  }
}
