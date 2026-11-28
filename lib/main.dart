import 'dart:async';

import 'package:flutter/material.dart';

import 'ui/core/app_controller.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/dashboard/view_models/s11_dashboard_view_model.dart';
import 'ui/features/dashboard/views/dashboard_shell.dart';
import 'ui/features/onboarding/views/onboarding_screen.dart';
import 'ui/features/onboarding/views/register_screen.dart';
import 'ui/features/onboarding/views/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Engine ini hidup di latar belakang (lihat S11Engine.kt). Karena itu koneksi jam
  // dimulai di sini, tidak menunggu UI, sehingga tetap tersambung walau Activity ditutup
  // dan langsung aktif lagi setelah proses dimulai ulang oleh layanan.
  final AppController app = AppController();
  await app.load();
  S11DashboardViewModel? viewModel;
  final profile = app.profile;
  if (profile != null) {
    viewModel = S11DashboardViewModel();
    unawaited(viewModel.start(profile));
  }
  runApp(S11CompanionApp(appController: app, viewModel: viewModel));
}

/// Akar aplikasi: splash -> onboarding -> pendaftaran data diri -> dashboard.
class S11CompanionApp extends StatefulWidget {
  const S11CompanionApp({
    super.key,
    this.viewModel,
    this.appController,
    this.splashDuration = const Duration(milliseconds: 1400),
  });

  final S11DashboardViewModel? viewModel;
  final AppController? appController;

  /// Lama minimum splash tampil (dipendekkan pada tes).
  final Duration splashDuration;

  @override
  State<S11CompanionApp> createState() => _S11CompanionAppState();
}

class _S11CompanionAppState extends State<S11CompanionApp> {
  late final AppController _app;
  S11DashboardViewModel? _viewModel;
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    _app = widget.appController ?? AppController();
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait<void>(<Future<void>>[
      _app.load(),
      Future<void>.delayed(widget.splashDuration),
    ]);
    if (mounted) setState(() => _splashDone = true);
  }

  @override
  void dispose() {
    if (widget.appController == null) _app.dispose();
    if (widget.viewModel == null) _viewModel?.dispose();
    super.dispose();
  }

  S11DashboardViewModel get _vm =>
      _viewModel ??= widget.viewModel ?? S11DashboardViewModel();

  Widget _screenFor(AppStage stage) {
    if (!_splashDone || stage == AppStage.loading) {
      return const SplashScreen(key: ValueKey<String>('splash'));
    }
    switch (stage) {
      case AppStage.onboarding:
        return OnboardingScreen(
          key: const ValueKey<String>('onboarding'),
          onFinished: _app.completeOnboarding,
        );
      case AppStage.register:
        return RegisterScreen(
          key: const ValueKey<String>('register'),
          onSubmit: _app.saveProfile,
        );
      case AppStage.home:
      case AppStage.loading:
        return DashboardShell(
          key: const ValueKey<String>('home'),
          viewModel: _vm,
          appController: _app,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'S11 Companion',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: ListenableBuilder(
        listenable: _app,
        builder: (BuildContext context, _) {
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: _screenFor(_app.stage),
          );
        },
      ),
    );
  }
}
