import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../domain/models/s11_models.dart';
import '../../../../domain/models/user_profile.dart';
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';
import '../view_models/s11_dashboard_view_model.dart';

/// Target kalori harian untuk cincin aktivitas (kkal).
const int _calorieGoal = 500;

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.viewModel, required this.profile});

  final S11DashboardViewModel viewModel;
  final S11UserProfile? profile;

  @override
  Widget build(BuildContext context) {
    final String name = profile?.firstName ?? 'Teman';
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    greetingForHour(DateTime.now().hour),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTheme.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    name,
                    key: const Key('home_greeting_name'),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            ConnectionPill(status: viewModel.status),
          ],
        ),
        const SizedBox(height: 20),
        _DeviceCard(viewModel: viewModel),
        const SizedBox(height: 16),
        _ActivityCard(viewModel: viewModel),
        const SizedBox(height: 16),
        _StatsRow(viewModel: viewModel),
        const SizedBox(height: 16),
        _WeeklyCard(viewModel: viewModel),
      ],
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final bool connected = viewModel.isConnected;
    final String? message = viewModel.statusMessage;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        gradient: const LinearGradient(
          colors: <Color>[AppTheme.sky, AppTheme.skyDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.watch_rounded, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      viewModel.deviceName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      connected
                          ? 'Terhubung • data diperbarui otomatis'
                          : (viewModel.savedDeviceId != null
                              ? 'Jam tersimpan, siap disambung'
                              : 'Belum ada jam terhubung'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (message != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                message,
                key: const Key('status_message_text'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ],
          if (!connected) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('scan_connect_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.skyDeep,
                    ),
                    onPressed:
                        viewModel.isBusy ? null : viewModel.scanAndConnect,
                    icon: Icon(
                      viewModel.isBusy
                          ? Icons.radar_rounded
                          : Icons.bluetooth_searching_rounded,
                      size: 20,
                    ),
                    label: Text(
                      viewModel.isBusy
                          ? 'Menghubungkan...'
                          : (viewModel.savedDeviceId != null
                              ? 'Hubungkan jam'
                              : 'Cari & hubungkan jam'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  key: const Key('rescan_button'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: viewModel.isBusy ? null : viewModel.rescanDevices,
                  child: const Text('Cari ulang'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final S11SensorSnapshot snap = viewModel.sensorSnapshot;
    final int goal = viewModel.stepGoal;
    final int? steps = snap.steps;
    final int? kcal = snap.calories;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
            'Aktivitas hari ini',
            trailing: TextButton.icon(
              key: const Key('sync_health_button'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: viewModel.isConnected
                  ? () async {
                      await viewModel.syncHealthData();
                      if (context.mounted) {
                        showActionSnackBar(
                          context,
                          viewModel.statusMessage ??
                              'Permintaan data kesehatan dikirim.',
                        );
                      }
                    }
                  : null,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: const Text('Sinkron'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              ProgressRing(
                progress: steps == null ? 0 : steps / goal,
                colors: const <Color>[AppTheme.sky, AppTheme.skyDeep],
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      steps == null ? '--' : formatThousands(steps),
                      key: const Key('health_steps_text'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'dari ${formatThousands(goal)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              ProgressRing(
                progress: kcal == null ? 0 : kcal / _calorieGoal,
                colors: <Color>[
                  AppTheme.lavenderDeep.withValues(alpha: 0.55),
                  AppTheme.lavenderDeep,
                ],
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      kcal == null ? '--' : '$kcal',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'kkal terbakar',
                      style: TextStyle(fontSize: 11, color: AppTheme.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final S11SensorSnapshot snap = viewModel.sensorSnapshot;
    final int? meters = snap.distanceMeters;
    final int? battery = viewModel.batteryLevel;

    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.favorite_rounded,
            background: AppTheme.rose,
            foreground: AppTheme.roseDeep,
            label: 'Detak jantung',
            value: snap.heartRateBpm == null ? '--' : '${snap.heartRateBpm}',
            unit: 'bpm',
            valueKey: const Key('health_heart_rate_text'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: Icons.route_rounded,
            background: AppTheme.mint,
            foreground: AppTheme.mintDeep,
            label: 'Jarak',
            value: meters == null ? '--' : (meters / 1000).toStringAsFixed(1),
            unit: 'km',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: (battery ?? 100) > 20
                ? Icons.battery_full_rounded
                : Icons.battery_alert_rounded,
            background: AppTheme.sun,
            foreground: AppTheme.sunDeep,
            label: 'Baterai jam',
            value: battery == null ? '--' : '$battery',
            unit: '%',
            valueKey: const Key('battery_percentage_text'),
            combineUnit: true,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.label,
    required this.value,
    required this.unit,
    this.valueKey,
    this.combineUnit = false,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String label;
  final String value;
  final String unit;
  final Key? valueKey;

  /// Gabungkan nilai dan satuan dalam satu teks ("82%"), mis. untuk baterai.
  final bool combineUnit;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, background: background, foreground: foreground, size: 36),
          const SizedBox(height: 14),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: AppTheme.inkMuted),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: combineUnit
                ? Text(
                    value == '--' ? '--%' : '$value$unit',
                    key: valueKey,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        value,
                        key: valueKey,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        unit,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyCard extends StatelessWidget {
  const _WeeklyCard({required this.viewModel});

  final S11DashboardViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final List<int> values = viewModel.weeklySteps;
    final int avg = viewModel.averageWeeklySteps;
    final int top = values.fold<int>(0, (int a, int b) => math.max(a, b));

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Langkah mingguan'),
          const SizedBox(height: 4),
          Text(
            avg == 0
                ? 'Belum ada data. Riwayat terisi saat jam tersinkron.'
                : 'Rata-rata ${formatThousands(avg)} langkah/hari',
            style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
          ),
          const SizedBox(height: 16),
          MiniBarChart(
            values: values,
            labels: viewModel.weeklyLabels,
            highlightIndex: values.length - 1,
            maxValue: math.max(viewModel.stepGoal, top),
          ),
        ],
      ),
    );
  }
}
