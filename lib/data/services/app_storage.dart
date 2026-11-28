import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/band_settings.dart';
import '../../domain/models/user_profile.dart';

/// Penyimpanan lokal (SharedPreferences) untuk profil, status onboarding,
/// dan riwayat langkah harian. Semua operasi aman bila penyimpanan gagal.
class AppStorage {
  static const String _profileKey = 'app_user_profile';
  static const String _onboardingKey = 'app_onboarding_done';
  static const String _stepsKey = 'app_daily_steps';
  static const String _bandKey = 'app_band_settings';
  static const String _historyKey = 'app_connection_history';

  Future<S11UserProfile?> loadProfile() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_profileKey);
      if (raw == null || raw.isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return S11UserProfile.fromJson(decoded);
      }
    } catch (_) {
      // Abaikan data rusak
    }
    return null;
  }

  Future<void> saveProfile(S11UserProfile profile) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, jsonEncode(profile.toJson()));
    } catch (_) {
      // Abaikan error penyimpanan
    }
  }

  Future<bool> loadOnboardingDone() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_onboardingKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveOnboardingDone() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_onboardingKey, true);
    } catch (_) {
      // Abaikan
    }
  }

  Future<BandSettings> loadBandSettings() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_bandKey);
      if (raw == null || raw.isEmpty) return const BandSettings();
      return BandSettings.fromJson(jsonDecode(raw));
    } catch (_) {
      return const BandSettings();
    }
  }

  Future<void> saveBandSettings(BandSettings settings) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_bandKey, jsonEncode(settings.toJson()));
    } catch (_) {
      // Abaikan error penyimpanan
    }
  }

  /// Riwayat peristiwa koneksi (terbaru di awal); bertahan walau aplikasi dimulai ulang.
  Future<List<String>> loadConnectionHistory() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_historyKey) ?? <String>[];
    } catch (_) {
      return <String>[];
    }
  }

  Future<void> saveConnectionHistory(List<String> history) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, history);
    } catch (_) {
      // Abaikan
    }
  }

  /// Riwayat langkah: kunci `yyyy-MM-dd`, nilai langkah terbesar hari itu.
  Future<Map<String, int>> loadDailySteps() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_stepsKey);
      if (raw == null || raw.isEmpty) return <String, int>{};
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return <String, int>{
          for (final MapEntry<String, dynamic> e in decoded.entries)
            if (e.value is int) e.key: e.value as int,
        };
      }
    } catch (_) {
      // Abaikan
    }
    return <String, int>{};
  }

  Future<void> saveDailySteps(Map<String, int> steps) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      // Simpan 30 hari terakhir saja.
      final List<String> keys = steps.keys.toList()..sort();
      final Map<String, int> trimmed = <String, int>{
        for (final String k in keys.length > 30 ? keys.sublist(keys.length - 30) : keys)
          k: steps[k]!,
      };
      await prefs.setString(_stepsKey, jsonEncode(trimmed));
    } catch (_) {
      // Abaikan
    }
  }
}
