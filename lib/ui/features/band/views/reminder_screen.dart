import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../../domain/models/s11_models.dart' show BandSendResult;
import '../../../core/app_theme.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

enum ReminderKind { drink, sedentary }

/// Pengingat air minum atau duduk lama: sakelar, selang, rentang jam, hari ulang.
class ReminderScreen extends StatelessWidget {
  const ReminderScreen({super.key, required this.viewModel, required this.kind});

  final S11DashboardViewModel viewModel;
  final ReminderKind kind;

  bool get _isDrink => kind == ReminderKind.drink;

  ReminderSettings _current() {
    final BandSettings s = viewModel.band.settings;
    if (_isDrink) {
      return s.drink ?? const ReminderSettings(intervalMinutes: 60);
    }
    return s.sedentary ??
        const ReminderSettings(intervalMinutes: 45, startHour: 9, endHour: 18);
  }

  Future<void> _save(BuildContext context, ReminderSettings next) async {
    final BandSendResult sent = _isDrink
        ? await viewModel.band.setDrink(next)
        : await viewModel.band.setSedentary(next);
    if (context.mounted) reportSend(context, sent);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[viewModel, viewModel.band]),
      builder: (BuildContext context, _) {
        final ReminderSettings r = _current();
        final List<int> intervals = _isDrink
            ? <int>[for (int m = 15; m <= 180; m += 15) m]
            : <int>[for (int m = 30; m <= 180; m += 15) m];
        final String prefix = _isDrink ? 'drink' : 'sedentary';

        return Scaffold(
          appBar: AppBar(
            title: Text(_isDrink ? 'Pengingat air minum' : 'Pengingat menetap'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              OfflineNotice(connected: viewModel.isConnected),
              SettingsGroup(
                children: [
                  SwitchRow(
                    key: Key('${prefix}_enabled'),
                    icon: _isDrink
                        ? Icons.local_drink_rounded
                        : Icons.accessibility_new_rounded,
                    background: _isDrink ? AppTheme.skyPale : AppTheme.peach,
                    foreground: _isDrink ? AppTheme.skyDeep : AppTheme.peachDeep,
                    title: _isDrink ? 'Sakelar air minum' : 'Sakelar pengingat menetap',
                    value: r.enabled,
                    onChanged: (bool v) => _save(context, r.copyWith(enabled: v)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  NavRow(
                    key: Key('${prefix}_interval'),
                    icon: Icons.timer_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: _isDrink ? 'Waktu minum air' : 'Waktu menetap',
                    value: describeInterval(r.intervalMinutes),
                    onTap: () async {
                      final int? v = await pickChoice(
                        context,
                        title: _isDrink ? 'Waktu minum air' : 'Waktu menetap',
                        values: intervals,
                        current: r.intervalMinutes,
                        label: describeInterval,
                      );
                      if (v != null && context.mounted) {
                        await _save(context, r.copyWith(intervalMinutes: v));
                      }
                    },
                  ),
                  if (!_isDrink)
                    NavRow(
                      key: const Key('sedentary_threshold'),
                      icon: Icons.directions_walk_rounded,
                      background: AppTheme.mint,
                      foreground: AppTheme.mintDeep,
                      title: 'Ambang langkah',
                      subtitle: 'Dianggap bergerak bila langkah melebihi ini',
                      value: '${r.stepThreshold} langkah',
                      onTap: () async {
                        final int? v = await pickChoice(
                          context,
                          title: 'Ambang langkah',
                          values: const <int>[10, 15, 20, 30, 50, 100],
                          current: r.stepThreshold,
                          label: (int n) => '$n langkah',
                        );
                        if (v != null && context.mounted) {
                          await _save(context, r.copyWith(stepThreshold: v));
                        }
                      },
                    ),
                  NavRow(
                    key: Key('${prefix}_start'),
                    icon: Icons.wb_sunny_rounded,
                    background: AppTheme.sun,
                    foreground: AppTheme.sunDeep,
                    title: 'Waktu mulai',
                    value: formatHour(r.startHour),
                    onTap: () async {
                      final int? v = await pickChoice(
                        context,
                        title: 'Waktu mulai',
                        values: <int>[for (int h = 0; h < 24; h++) h],
                        current: r.startHour,
                        label: formatHour,
                      );
                      if (v != null && context.mounted) {
                        await _save(context, r.copyWith(startHour: v));
                      }
                    },
                  ),
                  NavRow(
                    key: Key('${prefix}_end'),
                    icon: Icons.nights_stay_rounded,
                    background: AppTheme.lavender,
                    foreground: AppTheme.lavenderDeep,
                    title: 'Akhir waktu',
                    value: formatHour(r.endHour),
                    onTap: () async {
                      final int? v = await pickChoice(
                        context,
                        title: 'Akhir waktu',
                        values: <int>[for (int h = 0; h < 24; h++) h],
                        current: r.endHour,
                        label: formatHour,
                      );
                      if (v != null && context.mounted) {
                        await _save(context, r.copyWith(endHour: v));
                      }
                    },
                  ),
                  NavRow(
                    key: Key('${prefix}_repeat'),
                    icon: Icons.repeat_rounded,
                    background: AppTheme.skySoft,
                    foreground: AppTheme.skyDeep,
                    title: 'Ulangi siklus',
                    value: describeRepeat(r.repeatMask),
                    onTap: () async {
                      final int? mask = await pickRepeatMask(context, r.repeatMask);
                      if (mask != null && context.mounted) {
                        await _save(context, r.copyWith(repeatMask: mask));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SettingsGroup(
                children: [
                  SwitchRow(
                    key: Key('${prefix}_skip_lunch'),
                    icon: Icons.restaurant_rounded,
                    background: AppTheme.peach,
                    foreground: AppTheme.peachDeep,
                    title: 'Istirahat makan siang',
                    subtitle: 'Jangan ingatkan antara 12:00–14:00',
                    value: r.skipLunch,
                    onChanged: (bool v) => _save(context, r.copyWith(skipLunch: v)),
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
