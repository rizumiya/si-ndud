import 'package:flutter/material.dart';

import '../../../../domain/models/user_profile.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';
import '../../band/views/background_screen.dart';
import '../../band/views/band_settings_screen.dart';
import '../../profile/views/profile_form.dart';
import '../../band/views/band_widgets.dart';
import 'log_tab.dart';
import '../view_models/s11_dashboard_view_model.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.viewModel,
    required this.appController,
  });

  final S11DashboardViewModel viewModel;
  final AppController appController;

  Future<void> _editProfile(BuildContext context, S11UserProfile profile) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            24 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ubah data diri',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                ProfileForm(
                  initial: profile,
                  showStepGoal: true,
                  submitLabel: 'Simpan',
                  onSubmit: (S11UserProfile updated) async {
                    await appController.saveProfile(updated);
                    await viewModel.updateProfile(updated);
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final S11UserProfile? profile = appController.profile;
    final String initial = (profile?.name.trim().isNotEmpty ?? false)
        ? profile!.name.trim()[0].toUpperCase()
        : '?';
    final double? bmi = profile?.bmi;

    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        const Text(
          'Profil',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 18),
        SoftCard(
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[AppTheme.sky, AppTheme.skyDeep],
                      ),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile?.name ?? '-',
                          key: const Key('profile_name_text'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profile == null
                              ? ''
                              : '${profile.isMale ? "Laki-laki" : "Perempuan"} • ${profile.age} tahun',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (profile != null) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    _Metric(label: 'Tinggi', value: '${profile.heightCm} cm'),
                    _Metric(label: 'Berat', value: '${profile.weightKg} kg'),
                    _Metric(
                      label: 'BMI',
                      value: bmi == null ? '--' : bmi.toStringAsFixed(1),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('edit_profile_button'),
                    onPressed: () => _editProfile(context, profile),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Ubah data diri'),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SettingsGroup(
          children: [
            NavRow(
              key: const Key('open_band_settings'),
              icon: Icons.tune_rounded,
              background: AppTheme.skySoft,
              foreground: AppTheme.skyDeep,
              title: 'Pengaturan band',
              subtitle: 'Alarm, pengingat, notifikasi, jangan ganggu',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BandSettingsScreen(viewModel: viewModel),
                ),
              ),
            ),
            NavRow(
              key: const Key('open_background_settings'),
              icon: Icons.shield_rounded,
              background: AppTheme.mint,
              foreground: AppTheme.mintDeep,
              title: 'Latar belakang & izin',
              subtitle: 'Jaga koneksi saat aplikasi ditutup',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BackgroundScreen(viewModel: viewModel),
                ),
              ),
            ),
            NavRow(
              key: const Key('open_dev_tools'),
              icon: Icons.terminal_rounded,
              background: AppTheme.lavender,
              foreground: AppTheme.lavenderDeep,
              title: 'Log & eksperimen',
              subtitle: 'Riwayat koneksi dan paket Bluetooth, untuk pengembang',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LogScreen(viewModel: viewModel),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Perangkat'),
              const SizedBox(height: 12),
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.watch_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          viewModel.deviceName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          viewModel.deviceId != null
                              ? 'MAC: ${viewModel.deviceId}'
                              : (viewModel.savedDeviceId != null
                                  ? 'MAC tersimpan: ${viewModel.savedDeviceId}'
                                  : 'Belum ada jam tersimpan'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConnectionPill(status: viewModel.status),
                ],
              ),
              if (viewModel.isConnected) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('disconnect_button'),
                    onPressed: viewModel.disconnect,
                    icon: const Icon(Icons.bluetooth_disabled_rounded, size: 18),
                    label: const Text('Putuskan koneksi'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.skyPale,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
