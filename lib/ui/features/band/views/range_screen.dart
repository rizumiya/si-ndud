import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../../domain/models/s11_models.dart' show BandSendResult;
import '../../../core/app_theme.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

enum RangeKind { dnd, handRaise, sleep }

/// Sakelar dengan rentang waktu: jangan ganggu, angkat tangan, pemantauan tidur.
class RangeScreen extends StatelessWidget {
  const RangeScreen({super.key, required this.viewModel, required this.kind});

  final S11DashboardViewModel viewModel;
  final RangeKind kind;

  String get _title => switch (kind) {
        RangeKind.dnd => 'Mode jangan ganggu',
        RangeKind.handRaise => 'Angkat tangan, layar menyala',
        RangeKind.sleep => 'Pemantauan tidur',
      };

  String get _keyPrefix => switch (kind) {
        RangeKind.dnd => 'dnd',
        RangeKind.handRaise => 'hand_raise',
        RangeKind.sleep => 'sleep',
      };

  String get _hint => switch (kind) {
        RangeKind.dnd => 'Jam tidak bergetar atau menyala pada rentang waktu ini.',
        RangeKind.handRaise => 'Layar jam menyala otomatis saat tangan diangkat pada rentang waktu ini.',
        RangeKind.sleep => 'Jam merekam kualitas tidur pada rentang waktu ini.',
      };

  RangeSetting _current() {
    final BandSettings s = viewModel.band.settings;
    return switch (kind) {
      RangeKind.dnd => s.dnd ?? const RangeSetting(),
      RangeKind.handRaise => s.handRaise ??
          const RangeSetting(startMinutes: 6 * 60, endMinutes: 22 * 60, allDay: true),
      RangeKind.sleep => s.sleep ?? const RangeSetting(startMinutes: 21 * 60, endMinutes: 8 * 60),
    };
  }

  Future<void> _save(BuildContext context, RangeSetting next) async {
    final BandSendResult sent = switch (kind) {
      RangeKind.dnd => await viewModel.band.setDnd(next),
      RangeKind.handRaise => await viewModel.band.setHandRaise(next),
      RangeKind.sleep => await viewModel.band.setSleep(next),
    };
    if (context.mounted) reportSend(context, sent);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[viewModel, viewModel.band]),
      builder: (BuildContext context, _) {
        final RangeSetting r = _current();
        return Scaffold(
          appBar: AppBar(title: Text(_title)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              OfflineNotice(connected: viewModel.isConnected),
              SettingsGroup(
                children: [
                  SwitchRow(
                    key: Key('${_keyPrefix}_enabled'),
                    icon: Icons.power_settings_new_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Aktifkan',
                    subtitle: _hint,
                    value: r.enabled,
                    onChanged: (bool v) => _save(context, r.copyWith(enabled: v)),
                  ),
                ],
              ),
              if (kind == RangeKind.handRaise) ...[
                const SizedBox(height: 20),
                SettingsGroup(
                  children: [
                    SwitchRow(
                      key: const Key('hand_raise_allday'),
                      icon: Icons.all_inclusive_rounded,
                      background: AppTheme.mint,
                      foreground: AppTheme.mintDeep,
                      title: 'Sepanjang hari',
                      subtitle: 'Layar menyala kapan saja tangan diangkat',
                      value: r.allDay,
                      onChanged: (bool v) => _save(context, r.copyWith(allDay: v)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  NavRow(
                    key: Key('${_keyPrefix}_start'),
                    enabled: !(kind == RangeKind.handRaise && r.allDay),
                    icon: Icons.wb_sunny_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'Waktu mulai',
                    value: formatMinutes(r.startMinutes),
                    onTap: () async {
                      final int? v = await pickTimeMinutes(context, r.startMinutes);
                      if (v != null && context.mounted) {
                        await _save(context, r.copyWith(startMinutes: v));
                      }
                    },
                  ),
                  NavRow(
                    key: Key('${_keyPrefix}_end'),
                    enabled: !(kind == RangeKind.handRaise && r.allDay),
                    icon: Icons.nights_stay_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Waktu selesai',
                    value: formatMinutes(r.endMinutes),
                    onTap: () async {
                      final int? v = await pickTimeMinutes(context, r.endMinutes);
                      if (v != null && context.mounted) {
                        await _save(context, r.copyWith(endMinutes: v));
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
