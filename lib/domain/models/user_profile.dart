/// Data diri pengguna yang disimpan lokal di HP (tanpa server) dan dikirim ke
/// jam lewat `setProfile` (`cmd = 2, key = 4`) agar perhitungan kalori/langkah akurat.
class S11UserProfile {
  const S11UserProfile({
    required this.name,
    required this.gender,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    this.stepGoal = defaultStepGoal,
  });

  static const int defaultStepGoal = 8000;

  /// Nama panggilan yang ditampilkan di dashboard.
  final String name;

  /// `1` = laki-laki, `0` = perempuan (sesuai `UserInfoBean.getSex()` HryFine).
  final int gender;
  final int age;
  final int heightCm;

  /// Berat dalam kg utuh (HryFine mengirim nilai ini apa adanya ke jam).
  final int weightKg;
  final int stepGoal;

  bool get isMale => gender == 1;

  String get firstName {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) return 'Teman';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  /// Indeks massa tubuh (kg / m^2), `null` jika data tidak valid.
  double? get bmi {
    if (heightCm <= 0 || weightKg <= 0) return null;
    final double m = heightCm / 100;
    return weightKg / (m * m);
  }

  S11UserProfile copyWith({
    String? name,
    int? gender,
    int? age,
    int? heightCm,
    int? weightKg,
    int? stepGoal,
  }) {
    return S11UserProfile(
      name: name ?? this.name,
      gender: gender ?? this.gender,
      age: age ?? this.age,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      stepGoal: stepGoal ?? this.stepGoal,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'name': name,
        'gender': gender,
        'age': age,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'stepGoal': stepGoal,
      };

  static S11UserProfile? fromJson(Map<String, dynamic> json) {
    final Object? name = json['name'];
    final Object? gender = json['gender'];
    final Object? age = json['age'];
    final Object? height = json['heightCm'];
    final Object? weight = json['weightKg'];
    if (name is! String ||
        gender is! int ||
        age is! int ||
        height is! int ||
        weight is! int) {
      return null;
    }
    final Object? goal = json['stepGoal'];
    return S11UserProfile(
      name: name,
      gender: gender,
      age: age,
      heightCm: height,
      weightKg: weight,
      stepGoal: goal is int ? goal : defaultStepGoal,
    );
  }
}
