import 'package:flutter/material.dart';

import '../../../../domain/models/band_settings.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets.dart';
import '../../dashboard/view_models/s11_dashboard_view_model.dart';
import 'band_widgets.dart';

/// Alarm jam: hingga lima alarm, masing-masing dengan waktu, hari ulang, dan sakelar.
class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key, required this.viewModel});

  final S11DashboardViewModel viewModel;

  int _freeId(List<AlarmEntry> alarms) {
    final Set<int> used = alarms.map((AlarmEntry a) => a.id).toSet();
    for (int i = 0; i < 8; i++) {
      if (!used.contains(i)) return i;
    }
    return 0;
  }

  Future<void> _add(BuildContext context, List<AlarmEntry> alarms) async {
    final int? minutes = await pickTimeMinutes(context, 7 * 60);
    if (minutes == null || !context.mounted) return;
    final AlarmEntry entry = AlarmEntry(
      id: _freeId(alarms),
      hour: minutes ~/ 60,
      minute: minutes % 60,
    );
    reportSendResult(context, viewModel.band.setAlarms(<AlarmEntry>[...alarms, entry]));
  }

  Future<void> _edit(
    BuildContext context,
    List<AlarmEntry> alarms,
    AlarmEntry alarm,
  ) async {
    final int? minutes = await pickTimeMinutes(context, alarm.hour * 60 + alarm.minute);
    if (minutes == null || !context.mounted) return;
    final AlarmEntry updated = alarm.copyWith(hour: minutes ~/ 60, minute: minutes % 60);
    reportSendResult(context, viewModel.band.setAlarms(<AlarmEntry>[
        for (final AlarmEntry a in alarms) a.id == alarm.id ? updated : a,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[viewModel, viewModel.band]),
      builder: (BuildContext context, _) {
        final List<AlarmEntry> alarms = viewModel.band.settings.alarms;
        final bool canAdd = alarms.length < BandSettings.maxAlarms;

        return Scaffold(
          appBar: AppBar(title: const Text('Pengingat alarm')),
          floatingActionButton: canAdd
              ? FloatingActionButton.extended(
                  key: const Key('alarm_add_button'),
                  backgroundColor: AppTheme.skyDeep,
                  foregroundColor: Colors.white,
                  onPressed: () => _add(context, alarms),
                  icon: const Icon(Icons.add_alarm_rounded),
                  label: const Text('Tambah alarm'),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
            children: [
              OfflineNotice(connected: viewModel.isConnected),
              if (alarms.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      IconBadge(
                        icon: Icons.alarm_off_rounded,
                        background: AppTheme.skyPale,
                        foreground: AppTheme.skyDeep,
                        size: 64,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Belum ada alarm',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Maksimal ${BandSettings.maxAlarms} alarm. Alarm bergetar di jam.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: AppTheme.inkMuted),
                      ),
                    ],
                  ),
                ),
              for (final AlarmEntry alarm in alarms) ...[
                Dismissible(
                  key: ValueKey<int>(alarm.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    decoration: BoxDecoration(
                      color: AppTheme.rose,
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                    ),
                    child: const Icon(Icons.delete_rounded, color: AppTheme.roseDeep),
                  ),
                  onDismissed: (_) async => reportSendResult(context, viewModel.band.setAlarms(<AlarmEntry>[
                      for (final AlarmEntry a in alarms)
                        if (a.id != alarm.id) a,
                    ]),
                  ),
                  child: SoftCard(
                    key: Key('alarm_card_${alarm.id}'),
                    onTap: () => _edit(context, alarms, alarm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatMinutes(alarm.hour * 60 + alarm.minute),
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  color: alarm.enabled
                                      ? AppTheme.ink
                                      : AppTheme.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              InkWell(
                                key: Key('alarm_repeat_${alarm.id}'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  final int? mask =
                                      await pickRepeatMask(context, alarm.repeatMask);
                                  if (mask == null || !context.mounted) return;
                                  reportSendResult(context, viewModel.band.setAlarms(<AlarmEntry>[
                                      for (final AlarmEntry a in alarms)
                                        a.id == alarm.id
                                            ? alarm.copyWith(repeatMask: mask)
                                            : a,
                                    ]),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Text(
                                    describeRepeat(alarm.repeatMask),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.skyDeep,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          key: Key('alarm_switch_${alarm.id}'),
                          value: alarm.enabled,
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppTheme.sky,
                          onChanged: (bool on) async => reportSendResult(context, viewModel.band.setAlarms(<AlarmEntry>[
                              for (final AlarmEntry a in alarms)
                                a.id == alarm.id ? alarm.copyWith(enabled: on) : a,
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (alarms.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Ketuk waktu untuk mengubah, geser ke kiri untuk menghapus.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppTheme.inkMuted),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
