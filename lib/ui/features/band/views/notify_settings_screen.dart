import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

/// Pengingat pesan: sakelar per aplikasi + izin akses notifikasi Android.
class NotifySettingsScreen extends StatefulWidget {
  const NotifySettingsScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  State<NotifySettingsScreen> createState() => _NotifySettingsScreenState();
}

class _NotifySettingsScreenState extends State<NotifySettingsScreen>
    with WidgetsBindingObserver {
  bool? _accessEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAccess();
  }

  Future<void> _refreshAccess() async {
    final bool enabled = await widget.viewModel.bridge.isNotificationAccessEnabled();
    if (mounted) setState(() => _accessEnabled = enabled);
  }

  @override
  Widget build(BuildContext context) {
    final S11DashboardViewModel vm = widget.viewModel;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[vm, vm.band]),
      builder: (BuildContext context, _) {
        final NotifyToggles t = vm.band.settings.notify;
        Future<void> change(NotifyToggles next) async =>
            reportSendResult(context, vm.band.setNotify(next));

        return Scaffold(
          appBar: AppBar(title: const Text('Pengingat pesan')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              OfflineNotice(connected: vm.isConnected),
              SoftCard(
                color: _accessEnabled == true ? AppTheme.mint : AppTheme.sun,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _accessEnabled == true
                              ? Icons.check_circle_rounded
                              : Icons.warning_amber_rounded,
                          color: _accessEnabled == true
                              ? AppTheme.mintDeep
                              : AppTheme.sunDeep,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _accessEnabled == true
                                ? 'Akses notifikasi aktif'
                                : 'Akses notifikasi belum diberikan',
                            key: const Key('notification_access_status'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _accessEnabled == true
                          ? 'Pesan baru dari aplikasi di bawah diteruskan ke jam otomatis, juga saat aplikasi ditutup.'
                          : 'Agar pesan Telegram, WhatsApp, dan SMS muncul di jam, izinkan S11 Companion membaca notifikasi.',
                      style: const TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                    if (_accessEnabled != true) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('open_notification_access_button'),
                        onPressed: vm.bridge.openNotificationAccessSettings,
                        child: const Text('Buka pengaturan akses notifikasi'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                title: 'Teruskan ke jam',
                children: [
                  SwitchRow(
                    key: const Key('notify_call'),
                    icon: Icons.call_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Pengingat panggilan',
                    subtitle: 'Panggilan di S11 berjalan lewat Bluetooth klasik, bukan lewat aplikasi ini',
                    value: t.call,
                    onChanged: (bool v) => change(t.copyWith(call: v)),
                  ),
                  SwitchRow(
                    key: const Key('notify_sms'),
                    icon: Icons.sms_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'SMS',
                    value: t.sms,
                    onChanged: (bool v) => change(t.copyWith(sms: v)),
                  ),
                  SwitchRow(
                    key: const Key('notify_whatsapp'),
                    icon: Icons.chat_rounded,
                    background: AppTheme.mint,
                    foreground: AppTheme.mintDeep,
                    title: 'WhatsApp',
                    value: t.whatsapp,
                    onChanged: (bool v) => change(t.copyWith(whatsapp: v)),
                  ),
                  SwitchRow(
                    key: const Key('notify_telegram'),
                    icon: Icons.send_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Telegram',
                    value: t.telegram,
                    onChanged: (bool v) => change(t.copyWith(telegram: v)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  NavRow(
                    key: const Key('notify_send_test'),
                    icon: Icons.mark_chat_unread_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Kirim pesan contoh',
                    subtitle: 'Uji tampilan Telegram di jam',
                    value: '${vm.forwardedNotificationCount} terkirim',
                    enabled: vm.isConnected,
                    showChevron: false,
                    onTap: () async {
                      await vm.testTelegramNotification();
                      if (context.mounted) {
                        showActionSnackBar(
                          context,
                          vm.statusMessage ?? 'Pesan contoh dikirim.',
                        );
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
