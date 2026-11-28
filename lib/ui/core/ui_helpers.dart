import 'package:flutter/material.dart';

import '../../domain/models/s11_models.dart';
import 'app_theme.dart';

void showActionSnackBar(BuildContext context, String message) {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(milliseconds: 1600),
    ),
  );
}

/// Salam sesuai jam: pagi, siang, sore, malam.
String greetingForHour(int hour) {
  if (hour < 11) return 'Selamat pagi';
  if (hour < 15) return 'Selamat siang';
  if (hour < 18) return 'Selamat sore';
  return 'Selamat malam';
}

/// Format angka ribuan dengan titik (8240 -> 8.240).
String formatThousands(int value) {
  final String s = value.toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return out.toString();
}

/// Lencana status koneksi (latar pastel + titik berwarna).
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({super.key, required this.status});

  final S11ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      S11ConnectionStatus.connected => (AppTheme.mint, AppTheme.mintDeep),
      S11ConnectionStatus.scanning ||
      S11ConnectionStatus.connecting =>
        (AppTheme.sun, AppTheme.sunDeep),
      S11ConnectionStatus.error => (AppTheme.rose, AppTheme.roseDeep),
      S11ConnectionStatus.disconnected => (
          AppTheme.skyPale,
          AppTheme.inkMuted,
        ),
    };

    return Container(
      key: const Key('connection_status_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
