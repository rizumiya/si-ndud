import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/widgets.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

/// Panduan agar koneksi jam tetap hidup di latar belakang (setara "Latar belakang
/// perlindungan" di HryFine): akses notifikasi, abaikan optimasi baterai, info aplikasi.
class BackgroundScreen extends StatefulWidget {
  const BackgroundScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  State<BackgroundScreen> createState() => _BackgroundScreenState();
}

class _BackgroundScreenState extends State<BackgroundScreen>
    with WidgetsBindingObserver {
  bool? _notificationAccess;
  bool? _batteryUnrestricted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final bridge = widget.viewModel.bridge;
    final bool access = await bridge.isNotificationAccessEnabled();
    final bool battery = await bridge.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() {
      _notificationAccess = access;
      _batteryUnrestricted = battery;
    });
  }

  @override
  Widget build(BuildContext context) {
    final S11DashboardViewModel vm = widget.viewModel;
    return ListenableBuilder(
      listenable: vm,
      builder: (BuildContext context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Latar belakang & izin')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              SoftCard(
                color: vm.isConnected ? AppTheme.mint : AppTheme.skyPale,
                child: Row(
                  children: [
                    Icon(
                      vm.isConnected
                          ? Icons.bluetooth_connected_rounded
                          : Icons.bluetooth_disabled_rounded,
                      color: vm.isConnected ? AppTheme.mintDeep : AppTheme.inkMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        vm.isConnected
                            ? 'Jam tetap tersambung walau aplikasi ditutup dari recent apps. Notifikasi kecil "S11 Companion" di status bar menjaga koneksi ini.'
                            : 'Jam belum tersambung. Setelah tersambung, koneksi dijaga di latar belakang.',
                        style: const TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                title: 'Izin yang disarankan',
                children: [
                  NavRow(
                    key: const Key('bg_notification_access'),
                    icon: Icons.notifications_active_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Akses notifikasi',
                    subtitle: 'Agar pesan Telegram, WhatsApp, dan SMS diteruskan ke jam',
                    value: _notificationAccess == null
                        ? '...'
                        : (_notificationAccess! ? 'Aktif' : 'Belum'),
                    onTap: vm.bridge.openNotificationAccessSettings,
                  ),
                  NavRow(
                    key: const Key('bg_battery'),
                    icon: Icons.battery_charging_full_rounded,
                    background: AppTheme.mint,
                    foreground: AppTheme.mintDeep,
                    title: 'Tanpa batasan baterai',
                    subtitle: 'Mencegah sistem mematikan koneksi jam saat layar mati',
                    value: _batteryUnrestricted == null
                        ? '...'
                        : (_batteryUnrestricted! ? 'Aktif' : 'Dibatasi'),
                    onTap: vm.bridge.requestIgnoreBatteryOptimizations,
                  ),
                  NavRow(
                    key: const Key('bg_app_info'),
                    icon: Icons.settings_applications_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Info aplikasi',
                    subtitle: 'Buka pengaturan sistem untuk aplikasi ini',
                    onTap: vm.bridge.openAppSettings,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel('Tips untuk HP Xiaomi / HyperOS'),
                    SizedBox(height: 10),
                    Text(
                      '1. Info aplikasi: aktifkan "Mulai otomatis".\n'
                      '2. Hemat baterai: pilih "Tanpa batasan".\n'
                      '3. Di layar recent apps, kunci aplikasi (ketuk lama kartu lalu pilih ikon gembok).\n'
                      '4. Setelah itu tutup aplikasi dan pastikan notifikasi "S11 Companion" tetap ada.',
                      style: TextStyle(fontSize: 13, height: 1.6, color: AppTheme.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
