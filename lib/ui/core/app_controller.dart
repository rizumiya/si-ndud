import 'package:flutter/foundation.dart';

import '../../data/services/app_storage.dart';
import '../../domain/models/user_profile.dart';

/// Tahap alur aplikasi: splash -> onboarding -> pendaftaran -> dashboard.
enum AppStage { loading, onboarding, register, home }

/// Mengatur alur awal aplikasi dan profil pengguna (disimpan lokal).
class AppController extends ChangeNotifier {
  AppController({AppStorage? storage}) : _storage = storage ?? AppStorage();

  final AppStorage _storage;

  AppStage _stage = AppStage.loading;
  AppStage get stage => _stage;

  S11UserProfile? _profile;
  S11UserProfile? get profile => _profile;

  bool _onboardingDone = false;

  /// Memuat status tersimpan lalu menentukan tahap awal.
  Future<void> load() async {
    _profile = await _storage.loadProfile();
    _onboardingDone = await _storage.loadOnboardingDone();
    if (_profile != null) {
      _stage = AppStage.home;
    } else if (_onboardingDone) {
      _stage = AppStage.register;
    } else {
      _stage = AppStage.onboarding;
    }
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _onboardingDone = true;
    await _storage.saveOnboardingDone();
    _stage = _profile != null ? AppStage.home : AppStage.register;
    notifyListeners();
  }

  /// Menyimpan data diri (pendaftaran pertama atau ubah profil).
  Future<void> saveProfile(S11UserProfile profile) async {
    _profile = profile;
    await _storage.saveProfile(profile);
    _stage = AppStage.home;
    notifyListeners();
  }
}
