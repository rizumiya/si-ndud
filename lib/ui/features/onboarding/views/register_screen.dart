import 'package:flutter/material.dart';

import '../../../../domain/models/user_profile.dart';
import '../../../core/app_theme.dart';
import '../../profile/views/profile_form.dart';

/// Pendaftaran lokal: data diri disimpan di HP dan dikirim ke jam (tanpa server).
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key, required this.onSubmit});

  final Future<void> Function(S11UserProfile profile) onSubmit;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.skySoft,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(
                  Icons.waving_hand_rounded,
                  size: 32,
                  color: AppTheme.skyDeep,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Kenalan dulu, yuk',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Data ini hanya disimpan di HP-mu dan dikirim ke jam supaya perhitungan kalori dan langkah lebih akurat.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 28),
              ProfileForm(
                submitLabel: 'Daftar & Mulai',
                onSubmit: onSubmit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
