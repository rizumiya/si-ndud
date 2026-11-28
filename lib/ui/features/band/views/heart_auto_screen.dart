import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../../domain/models/s11_models.dart' show BandSendResult;
import '../../../core/app_theme.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

/// Pengukuran detak jantung otomatis: sakelar, selang, dan rentang waktu.
class HeartAutoScreen extends StatelessWidget {
  const HeartAutoScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  Future<void> _save(BuildContext context, HeartAutoSetting next) async {
    final BandSendResult sent = await viewModel.band.setHeartAuto(next);
    if (context.mounted) reportSend(context, sent);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[viewModel, viewModel.band]),
      builder: (BuildContext context, _) {
        final HeartAutoSetting h =
            viewModel.band.settings.heartAuto ?? const HeartAutoSetting();
        return Scaffold(
          appBar: AppBar(title: const Text('Pengukuran HR otomatis')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              OfflineNotice(connected: viewModel.isConnected),
              SettingsGroup(
                children: [
                  SwitchRow(
                    key: const Key('heart_auto_enabled'),
                    icon: Icons.favorite_rounded,
                    background: AppTheme.rose,
                    foreground: AppTheme.roseDeep,
                    title: 'Ukur detak jantung otomatis',
                    subtitle: 'Jam mengukur sendiri dan hasilnya muncul di Beranda setelah sinkron',
                    value: h.enabled,
                    onChanged: (bool v) => _save(context, h.copyWith(enabled: v)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  NavRow(
                    key: const Key('heart_auto_interval'),
                    icon: Icons.timer_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'Selang pengukuran',
                    value: describeInterval(h.intervalMinutes),
                    onTap: () async {
                      final int? v = await pickChoice(
                        context,
                        title: 'Selang pengukuran',
                        values: const <int>[5, 10, 15, 30, 60, 120],
                        current: h.intervalMinutes,
                        label: describeInterval,
                      );
                      if (v != null && context.mounted) {
                        await _save(context, h.copyWith(intervalMinutes: v));
                      }
                    },
                  ),
                  NavRow(
                    key: const Key('heart_auto_start'),
                    icon: Icons.wb_sunny_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'Waktu mulai',
                    value: formatMinutes(h.startMinutes),
                    onTap: () async {
                      final int? v = await pickTimeMinutes(context, h.startMinutes);
                      if (v != null && context.mounted) {
                        await _save(context, h.copyWith(startMinutes: v));
                      }
                    },
                  ),
                  NavRow(
                    key: const Key('heart_auto_end'),
                    icon: Icons.nights_stay_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Waktu selesai',
                    value: formatMinutes(h.endMinutes),
                    onTap: () async {
                      final int? v = await pickTimeMinutes(context, h.endMinutes);
                      if (v != null && context.mounted) {
                        await _save(context, h.copyWith(endMinutes: v));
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
