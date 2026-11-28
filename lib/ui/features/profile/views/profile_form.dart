import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/models/user_profile.dart';
import '../../../core/app_theme.dart';

/// Formulir data diri (nama, jenis kelamin, usia, tinggi, berat).
/// Dipakai untuk pendaftaran pertama maupun ubah profil.
class ProfileForm extends StatefulWidget {
  const ProfileForm({
    super.key,
    required this.onSubmit,
    required this.submitLabel,
    this.initial,
    this.showStepGoal = false,
  });

  final S11UserProfile? initial;
  final String submitLabel;
  final bool showStepGoal;
  final Future<void> Function(S11UserProfile profile) onSubmit;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _age;
  late final TextEditingController _height;
  late final TextEditingController _weight;
  late final TextEditingController _goal;
  late int _gender;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final S11UserProfile? p = widget.initial;
    _name = TextEditingController(text: p?.name ?? '');
    _age = TextEditingController(text: p != null ? '${p.age}' : '');
    _height = TextEditingController(text: p != null ? '${p.heightCm}' : '');
    _weight = TextEditingController(text: p != null ? '${p.weightKg}' : '');
    _goal = TextEditingController(
      text: '${p?.stepGoal ?? S11UserProfile.defaultStepGoal}',
    );
    _gender = p?.gender ?? 1;
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    _goal.dispose();
    super.dispose();
  }

  String? _range(String? value, int min, int max, String label) {
    final int? n = int.tryParse((value ?? '').trim());
    if (n == null) return 'Isi $label';
    if (n < min || n > max) return '$label harus $min–$max';
    return null;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final S11UserProfile profile = S11UserProfile(
      name: _name.text.trim(),
      gender: _gender,
      age: int.parse(_age.text.trim()),
      heightCm: int.parse(_height.text.trim()),
      weightKg: int.parse(_weight.text.trim()),
      stepGoal: widget.showStepGoal
          ? int.parse(_goal.text.trim())
          : (widget.initial?.stepGoal ?? S11UserProfile.defaultStepGoal),
    );
    try {
      await widget.onSubmit(profile);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<TextInputFormatter> digits = <TextInputFormatter>[
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(5),
    ];

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            key: const Key('register_name_field'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nama panggilan',
              prefixIcon: Icon(Icons.person_rounded),
            ),
            validator: (String? v) =>
                (v == null || v.trim().isEmpty) ? 'Isi nama dulu ya' : null,
          ),
          const SizedBox(height: 16),
          const Text(
            'Jenis kelamin',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkMuted,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _GenderChip(
                  key: const Key('register_gender_male'),
                  label: 'Laki-laki',
                  icon: Icons.male_rounded,
                  selected: _gender == 1,
                  onTap: () => setState(() => _gender = 1),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GenderChip(
                  key: const Key('register_gender_female'),
                  label: 'Perempuan',
                  icon: Icons.female_rounded,
                  selected: _gender == 0,
                  onTap: () => setState(() => _gender = 0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('register_age_field'),
                  controller: _age,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Usia',
                    suffixText: 'th',
                  ),
                  validator: (String? v) => _range(v, 5, 100, 'Usia'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  key: const Key('register_height_field'),
                  controller: _height,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Tinggi',
                    suffixText: 'cm',
                  ),
                  validator: (String? v) => _range(v, 100, 230, 'Tinggi'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  key: const Key('register_weight_field'),
                  controller: _weight,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  textInputAction: widget.showStepGoal
                      ? TextInputAction.next
                      : TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Berat',
                    suffixText: 'kg',
                  ),
                  validator: (String? v) => _range(v, 20, 250, 'Berat'),
                ),
              ),
            ],
          ),
          if (widget.showStepGoal) ...[
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('profile_step_goal_field'),
              controller: _goal,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: const InputDecoration(
                labelText: 'Target langkah harian',
                prefixIcon: Icon(Icons.directions_walk_rounded),
              ),
              validator: (String? v) => _range(v, 1000, 50000, 'Target'),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('register_submit_button'),
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.submitLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  const _GenderChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.skySoft : AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppTheme.sky : AppTheme.outline,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppTheme.skyDeep : AppTheme.inkMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? AppTheme.skyDeep : AppTheme.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
