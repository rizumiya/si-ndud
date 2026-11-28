import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';
import '../view_models/s11_dashboard_view_model.dart';

/// Aksi cepat ke jam: cari jam, sinkron waktu/kesehatan, uji notifikasi Telegram.
class ControlTab extends StatelessWidget {
  const ControlTab({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String fallback,
  ) async {
    await action();
    if (context.mounted) {
      showActionSnackBar(context, viewModel.statusMessage ?? fallback);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = viewModel.isConnected;
    final DateTime? lastSync = viewModel.lastTimeSync;
    String two(int n) => n.toString().padLeft(2, '0');
    final String lastSyncLabel = lastSync == null
        ? 'Belum disinkronkan'
        : '${lastSync.year}-${two(lastSync.month)}-${two(lastSync.day)} '
            '${two(lastSync.hour)}:${two(lastSync.minute)}:${two(lastSync.second)}';

    final List<Widget> tiles = <Widget>[
      _ActionTile(
        tileKey: const Key('test_find_bracelet_button'),
        icon: Icons.vibration_rounded,
        background: AppTheme.peach,
        foreground: AppTheme.peachDeep,
        title: 'Cari jam',
        subtitle: 'Jam bergetar',
        enabled: enabled,
        onTap: () => _run(
          context,
          viewModel.testFindBracelet,
          'Perintah cari jam dikirim.',
        ),
      ),
      _ActionTile(
        tileKey: const Key('manual_sync_time_button'),
        icon: Icons.access_time_filled_rounded,
        background: AppTheme.skySoft,
        foreground: AppTheme.skyDeep,
        title: 'Sinkron waktu',
        subtitle: 'Samakan dengan HP',
        enabled: enabled,
        onTap: () => _run(
          context,
          viewModel.syncTimeManual,
          'Sinkron waktu dikirim.',
        ),
      ),
      _ActionTile(
        tileKey: const Key('control_sync_health_button'),
        icon: Icons.monitor_heart_rounded,
        background: AppTheme.rose,
        foreground: AppTheme.roseDeep,
        title: 'Sinkron kesehatan',
        subtitle: 'Detak jantung & langkah',
        enabled: enabled,
        onTap: () => _run(
          context,
          viewModel.syncHealthData,
          'Permintaan data kesehatan dikirim.',
        ),
      ),
      _ActionTile(
        tileKey: const Key('test_telegram_notification_button'),
        icon: Icons.send_rounded,
        background: AppTheme.lavender,
        foreground: AppTheme.lavenderDeep,
        title: 'Tes Telegram',
        subtitle: 'Kirim pesan contoh',
        enabled: enabled,
        onTap: () => _run(
          context,
          viewModel.testTelegramNotification,
          'Notifikasi Telegram contoh dikirim.',
        ),
      ),
    ];

    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        const Text(
          'Kontrol jam',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          enabled
              ? 'Pilih aksi untuk dikirim ke jam.'
              : 'Hubungkan jam di Beranda untuk memakai aksi ini.',
          style: const TextStyle(fontSize: 13.5, color: AppTheme.inkMuted),
        ),
        const SizedBox(height: 18),
        for (int row = 0; row < tiles.length; row += 2) ...[
          if (row > 0) const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: AspectRatio(aspectRatio: 1.0, child: tiles[row])),
              const SizedBox(width: 14),
              Expanded(
                child: row + 1 < tiles.length
                    ? AspectRatio(aspectRatio: 1.0, child: tiles[row + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        SoftCard(
          child: Row(
            children: [
              const IconBadge(
                icon: Icons.history_rounded,
                background: AppTheme.skyPale,
                foreground: AppTheme.skyDeep,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sinkron waktu terakhir',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lastSyncLabel,
                      key: const Key('last_sync_time_text'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.tileKey,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: SoftCard(
        key: tileKey,
        onTap: enabled ? onTap : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconBadge(
              icon: icon,
              background: background,
              foreground: foreground,
              size: 46,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.inkMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
