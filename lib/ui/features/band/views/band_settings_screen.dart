import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'alarm_screen.dart';
import 'band_widgets.dart';
import 'heart_auto_screen.dart';
import 'notify_settings_screen.dart';
import 'range_screen.dart';
import 'reminder_screen.dart';

/// Daftar pengaturan band seperti di HryFine ("Saya > Pengaturan Band").
class BandSettingsScreen extends StatelessWidget {
  const BandSettingsScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[viewModel, viewModel.band]),
      builder: (BuildContext context, _) {
        final BandSettings s = viewModel.band.settings;
        final bool connected = viewModel.isConnected;
        final int enabledAlarms = s.alarms.where((AlarmEntry a) => a.enabled).length;

        return Scaffold(
          appBar: AppBar(title: const Text('Pengaturan band')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              OfflineNotice(connected: connected),
              SettingsGroup(
                children: [
                  NavRow(
                    key: const Key('band_find_device'),
                    icon: Icons.vibration_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Temukan perangkat',
                    subtitle: 'Setelah diketuk, jam bergetar',
                    enabled: connected,
                    showChevron: false,
                    onTap: () async {
                      await viewModel.testFindBracelet();
                      if (context.mounted) {
                        showActionSnackBar(
                          context,
                          viewModel.statusMessage ?? 'Perintah cari jam dikirim.',
                        );
                      }
                    },
                  ),
                  NavRow(
                    key: const Key('band_notify'),
                    icon: Icons.notifications_active_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Pengingat pesan',
                    subtitle: 'Panggilan, SMS, WhatsApp, Telegram',
                    onTap: () => _open(context, NotifySettingsScreen(viewModel: viewModel)),
                  ),
                  NavRow(
                    key: const Key('band_alarm'),
                    icon: Icons.alarm_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'Pengingat alarm',
                    value: enabledAlarms == 0 ? 'Mati' : '$enabledAlarms aktif',
                    onTap: () => _open(context, AlarmScreen(viewModel: viewModel)),
                  ),
                  NavRow(
                    key: const Key('band_drink'),
                    icon: Icons.local_drink_rounded,
                    background: AppTheme.skyPale,
                    foreground: AppTheme.skyDeep,
                    title: 'Pengingat air minum',
                    value: (s.drink?.enabled ?? false) ? 'Aktif' : 'Mati',
                    onTap: () => _open(
                      context,
                      ReminderScreen(viewModel: viewModel, kind: ReminderKind.drink),
                    ),
                  ),
                  NavRow(
                    key: const Key('band_sedentary'),
                    icon: Icons.accessibility_new_rounded,
                    background: AppTheme.peach,
                    foreground: AppTheme.peachDeep,
                    title: 'Pengingat menetap',
                    subtitle: 'Ingatkan bila terlalu lama duduk',
                    value: (s.sedentary?.enabled ?? false) ? 'Aktif' : 'Mati',
                    onTap: () => _open(
                      context,
                      ReminderScreen(viewModel: viewModel, kind: ReminderKind.sedentary),
                    ),
                  ),
                  NavRow(
                    key: const Key('band_sleep'),
                    icon: Icons.bedtime_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Pemantauan tidur',
                    value: (s.sleep?.enabled ?? false) ? 'Aktif' : 'Mati',
                    onTap: () => _open(
                      context,
                      RangeScreen(viewModel: viewModel, kind: RangeKind.sleep),
                    ),
                  ),
                  NavRow(
                    key: const Key('band_heart_auto'),
                    icon: Icons.favorite_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Pengukuran HR otomatis',
                    value: (s.heartAuto?.enabled ?? false) ? 'Aktif' : 'Mati',
                    onTap: () => _open(context, HeartAutoScreen(viewModel: viewModel)),
                  ),
                  NavRow(
                    key: const Key('band_dnd'),
                    icon: Icons.do_not_disturb_on_rounded,
                    background: AppTheme.mint,
                    foreground: AppTheme.mintDeep,
                    title: 'Mode jangan ganggu',
                    value: (s.dnd?.enabled ?? false) ? 'Aktif' : 'Mati',
                    onTap: () => _open(
                      context,
                      RangeScreen(viewModel: viewModel, kind: RangeKind.dnd),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  SwitchRow(
                    key: const Key('band_24h'),
                    icon: Icons.schedule_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Format 24 jam',
                    value: s.is24Hour ?? true,
                    onChanged: (bool v) async =>
                        reportSendResult(context, viewModel.band.setIs24Hour(v)),
                  ),
                  SwitchRow(
                    key: const Key('band_power_save'),
                    icon: Icons.battery_saver_rounded,
                    background: AppTheme.mint,
                    foreground: AppTheme.mintDeep,
                    title: 'Mode hemat daya',
                    value: s.powerSave ?? false,
                    onChanged: (bool v) async =>
                        reportSendResult(context, viewModel.band.setPowerSave(v)),
                  ),
                  NavRow(
                    key: const Key('band_wearing'),
                    icon: Icons.watch_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Metode pemakaian',
                    value: (s.leftHand ?? true) ? 'Tangan kiri' : 'Tangan kanan',
                    showChevron: false,
                    onTap: () async {
                      final int? choice = await pickChoice(
                        context,
                        title: 'Metode pemakaian',
                        values: const <int>[1, 2],
                        current: (s.leftHand ?? true) ? 1 : 2,
                        label: (int v) => v == 1 ? 'Tangan kiri' : 'Tangan kanan',
                      );
                      if (choice != null && context.mounted) {
                        reportSendResult(context, viewModel.band.setLeftHand(choice == 1),
                        );
                      }
                    },
                  ),
                  NavRow(
                    key: const Key('band_sync_time'),
                    icon: Icons.sync_rounded,
                    background: AppTheme.skyPale,
                    foreground: AppTheme.skyDeep,
                    title: 'Waktu sistem sinkronisasi',
                    subtitle: 'Samakan jam dengan waktu HP',
                    enabled: connected,
                    showChevron: false,
                    onTap: () async {
                      await viewModel.syncTimeManual();
                      if (context.mounted) {
                        showActionSnackBar(
                          context,
                          viewModel.statusMessage ?? 'Sinkron waktu dikirim.',
                        );
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  NavRow(
                    key: const Key('band_restore_factory'),
                    icon: Icons.restore_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Kembalikan pabrik',
                    subtitle: 'Hapus pengaturan di jam, data kesehatan tidak hilang',
                    enabled: connected,
                    showChevron: false,
                    onTap: () async {
                      final bool ok = await confirmAction(
                        context,
                        title: 'Kembalikan pabrik?',
                        message:
                            'Pengaturan di jam akan direset ke bawaan pabrik. Tindakan ini tidak dapat dibatalkan.',
                        confirmLabel: 'Reset',
                      );
                      if (ok && context.mounted) {
                        reportSendResult(context, viewModel.restoreFactory());
                      }
                    },
                  ),
                  NavRow(
                    key: const Key('band_unbind'),
                    icon: Icons.link_off_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Lepaskan perangkat',
                    subtitle: 'Putuskan dan lupakan jam ini di aplikasi',
                    enabled: connected,
                    showChevron: false,
                    onTap: () async {
                      final bool ok = await confirmAction(
                        context,
                        title: 'Lepaskan perangkat?',
                        message:
                            'Jam akan diputus dan dilupakan. Untuk memakainya lagi, hubungkan ulang dari Beranda.',
                        confirmLabel: 'Lepaskan',
                      );
                      if (ok && context.mounted) {
                        await viewModel.unbindDevice();
                        if (context.mounted) Navigator.of(context).pop();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
