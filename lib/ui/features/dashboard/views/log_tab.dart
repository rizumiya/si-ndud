import 'package:flutter/material.dart';

import '../../../../domain/models/s11_models.dart';
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';
import '../../band/views/band_widgets.dart';
import '../../band/views/range_screen.dart';
import '../view_models/s11_dashboard_view_model.dart';

/// Alat pengembang (dibuka dari Profil): riwayat koneksi, eksperimen panggilan,
/// dan inspector paket BLE. Bukan menu utama.
class LogScreen extends StatelessWidget {
  const LogScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (BuildContext context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Log & eksperimen')),
          body: _content(context),
        );
      },
    );
  }

  Widget _content(BuildContext context) {
    final List<S11PacketLog> logs = viewModel.packetLogs;
    final List<String> history = viewModel.connectionHistory;
    final bool enabled = viewModel.isConnected;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Riwayat koneksi'),
              const SizedBox(height: 8),
              if (history.isEmpty)
                const Text(
                  'Belum ada catatan.',
                  style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                )
              else
                for (final String line in history.take(40))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      line,
                      key: const Key('connection_history_line'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SettingsGroup(
          title: 'Eksperimen',
          children: [
            NavRow(
              key: const Key('dev_hand_raise'),
              icon: Icons.front_hand_rounded,
              background: AppTheme.sun,
              foreground: AppTheme.sunDeep,
              title: 'Angkat tangan, layar menyala',
              subtitle: 'Ditahan: jam menerima perintah, tetapi layar belum menyala',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RangeScreen(
                    viewModel: viewModel,
                    kind: RangeKind.handRaise,
                  ),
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
              const SectionLabel('Eksperimen panggilan WhatsApp'),
              const SizedBox(height: 6),
              const Text(
                'Jam menerima paket panggilan (key 17) tetapi belum menampilkannya. Kemungkinan panggilan di S11 lewat Bluetooth klasik.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      key: const Key('test_whatsapp_call_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.mintDeep,
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: enabled
                          ? () async {
                              await viewModel.testWhatsAppIncomingCall();
                              if (context.mounted) {
                                showActionSnackBar(
                                  context,
                                  viewModel.statusMessage ??
                                      'Tes panggilan WhatsApp dikirim.',
                                );
                              }
                            }
                          : null,
                      icon: const Icon(Icons.ring_volume_rounded, size: 18),
                      label: const Text('Tes panggilan'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      key: const Key('end_whatsapp_call_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.roseDeep,
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: enabled
                          ? () async {
                              await viewModel.testWhatsAppEndCall();
                              if (context.mounted) {
                                showActionSnackBar(
                                  context,
                                  viewModel.statusMessage ??
                                      'Stop dering dikirim.',
                                );
                              }
                            }
                          : null,
                      icon: const Icon(Icons.call_end_rounded, size: 18),
                      label: const Text('Stop'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel(
                'Inspector paket BLE (header 0xDF)',
                trailing: logs.isEmpty
                    ? null
                    : TextButton(
                        key: const Key('clear_logs_button'),
                        onPressed: viewModel.clearPacketLogs,
                        child: const Text('Bersihkan'),
                      ),
              ),
              const SizedBox(height: 10),
              if (logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Belum ada paket. Hubungkan jam atau jalankan aksi di tab Kontrol.',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                  ),
                )
              else
                ...logs.take(25).map(_LogEntry.new),
            ],
          ),
        ),
      ],
    );
  }
}

class _LogEntry extends StatelessWidget {
  const _LogEntry(this.entry);

  final S11PacketLog entry;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (entry.direction) {
      'RX' => (AppTheme.mint, AppTheme.mintDeep),
      'GATT' => (AppTheme.sun, AppTheme.sunDeep),
      _ => (AppTheme.skyPale, AppTheme.skyDeep),
    };
    final String meta = entry.direction == 'GATT'
        ? 'GATT Table'
        : '${entry.packet.length}B • ${entry.direction == 'RX' ? "Notify RX" : (entry.transmittedOverBle ? "GATT TX" : "Preview")}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '[${entry.direction}] ${entry.title}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                meta,
                style: const TextStyle(fontSize: 10, color: AppTheme.inkMuted),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SelectableText(
            entry.hexString,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: AppTheme.ink,
            ),
          ),
        ],
      ),
    );
  }
}
