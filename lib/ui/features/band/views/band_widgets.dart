import 'package:flutter/material.dart';

import '../../../../domain/models/s11_models.dart' show BandSendResult;
import '../../../core/app_theme.dart';
import '../../../core/ui_helpers.dart';
import '../../../core/widgets.dart';

const List<String> _dayNames = <String>['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

/// Teks ringkas untuk mask hari ("Setiap hari", "Hari kerja", "Sen, Rab", "Sekali").
String describeRepeat(int mask) {
  if (mask == 0) return 'Sekali';
  if (mask == 127) return 'Setiap hari';
  if (mask == 31) return 'Hari kerja';
  return <String>[
    for (int i = 0; i < 7; i++)
      if (mask & (1 << i) != 0) _dayNames[i],
  ].join(', ');
}

String formatMinutes(int minutes) {
  final int m = minutes % (24 * 60);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

String formatHour(int hour) => '${hour.toString().padLeft(2, '0')}:00';

String describeInterval(int minutes) {
  if (minutes < 60) return '$minutes menit';
  final int h = minutes ~/ 60;
  final int m = minutes % 60;
  return m == 0 ? '$h jam' : '$h jam $m menit';
}

/// Kartu berisi beberapa baris pengaturan dengan pemisah tipis.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: SectionLabel(title!),
          ),
        SoftCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 66, endIndent: 16),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RowScaffold extends StatelessWidget {
  const _RowScaffold({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    this.subtitle,
    required this.trailing,
    this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconBadge(
                icon: icon,
                background: background,
                foreground: foreground,
                size: 38,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppTheme.inkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris dengan sakelar.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _RowScaffold(
      icon: icon,
      background: background,
      foreground: foreground,
      title: title,
      subtitle: subtitle,
      enabled: enabled,
      onTap: () => onChanged(!value),
      trailing: Switch(
        value: value,
        onChanged: enabled ? onChanged : null,
        activeThumbColor: Colors.white,
        activeTrackColor: AppTheme.sky,
      ),
    );
  }
}

/// Baris yang dapat diketuk (membuka halaman/pemilih) dengan nilai di kanan.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    this.subtitle,
    this.value,
    required this.onTap,
    this.enabled = true,
    this.showChevron = true,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback onTap;
  final bool enabled;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return _RowScaffold(
      icon: icon,
      background: background,
      foreground: foreground,
      title: title,
      subtitle: subtitle,
      enabled: enabled,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.inkMuted,
                ),
              ),
            ),
          if (showChevron) ...[
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.inkMuted),
          ],
        ],
      ),
    );
  }
}

/// Pita info di atas halaman bila jam belum terhubung.
class OfflineNotice extends StatelessWidget {
  const OfflineNotice({super.key, required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    if (connected) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.sun,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_rounded, color: AppTheme.sunDeep),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Jam belum terhubung. Perubahan disimpan dan dikirim otomatis saat jam tersambung.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Menunggu hasil pengiriman lalu memberi umpan balik (aman terhadap context yang sudah lepas).
Future<void> reportSendResult(
  BuildContext context,
  Future<BandSendResult> pending,
) async {
  final BandSendResult result = await pending;
  if (!context.mounted) return;
  reportSend(context, result);
}

/// Memberi umpan balik setelah mengirim pengaturan ke jam.
void reportSend(BuildContext context, BandSendResult result) {
  if (!context.mounted) return;
  showActionSnackBar(
    context,
    switch (result) {
      BandSendResult.acknowledged => 'Pengaturan disimpan.',
      BandSendResult.notConnected =>
        'Pengaturan disimpan. Jam akan diperbarui saat tersambung.',
      BandSendResult.noReply =>
        'Pengaturan disimpan di HP, tetapi jam belum mengonfirmasi. Nyalakan layar jam lalu coba lagi.',
    },
  );
}

/// Pemilih satu nilai dari daftar lewat bottom sheet.
Future<int?> pickChoice(
  BuildContext context, {
  required String title,
  required List<int> values,
  required int current,
  required String Function(int) label,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppTheme.background,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (BuildContext sheet) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheet).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final int v in values)
                      ListTile(
                        title: Text(label(v)),
                        trailing: v == current
                            ? const Icon(Icons.check_rounded, color: AppTheme.skyDeep)
                            : null,
                        onTap: () => Navigator.of(sheet).pop(v),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Pemilih jam dan menit (24 jam) -> menit sejak tengah malam.
Future<int?> pickTimeMinutes(BuildContext context, int initialMinutes) async {
  final TimeOfDay? picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: (initialMinutes ~/ 60) % 24,
      minute: initialMinutes % 60,
    ),
    builder: (BuildContext context, Widget? child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      );
    },
  );
  if (picked == null) return null;
  return picked.hour * 60 + picked.minute;
}

/// Pemilih hari pengulangan -> mask 7 bit (bit 0 = Senin).
Future<int?> pickRepeatMask(BuildContext context, int current) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppTheme.background,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (BuildContext sheet) {
      int mask = current;
      return StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ulangi',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int i = 0; i < 7; i++)
                        FilterChip(
                          key: Key('repeat_day_$i'),
                          label: Text(_dayNames[i]),
                          selected: mask & (1 << i) != 0,
                          selectedColor: AppTheme.skySoft,
                          checkmarkColor: AppTheme.skyDeep,
                          onSelected: (bool on) => setState(() {
                            mask = on ? (mask | (1 << i)) : (mask & ~(1 << i));
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(() => mask = 127),
                        child: const Text('Setiap hari'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => mask = 31),
                        child: const Text('Hari kerja'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => mask = 0),
                        child: const Text('Sekali'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('repeat_confirm_button'),
                      onPressed: () => Navigator.of(sheet).pop(mask),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Dialog konfirmasi untuk aksi yang tidak dapat dibatalkan.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialog) => AlertDialog(
      title: Text(title),
      content: Text(message),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: const Text('Batal'),
        ),
        TextButton(
          key: const Key('confirm_dialog_button'),
          style: TextButton.styleFrom(foregroundColor: AppTheme.roseDeep),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}
