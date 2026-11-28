import 'package:flutter/material.dart';

import '../../../core/app_controller.dart';
import '../view_models/s11_dashboard_view_model.dart';
import 'control_tab.dart';
import 'home_tab.dart';
import 'log_tab.dart';
import 'profile_tab.dart';

/// Kerangka dashboard: navigasi bawah (Beranda, Kontrol, Log, Profil).
///
/// Saat dibuka, jam yang pernah terhubung disambung otomatis (tanpa scan ulang);
/// saat aplikasi kembali dari latar belakang, koneksi dicoba lagi bila terputus.
class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.viewModel,
    required this.appController,
  });

  final S11DashboardViewModel viewModel;
  final AppController appController;

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell>
    with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final profile = widget.appController.profile;
    if (profile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.viewModel.start(profile);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.viewModel.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.viewModel,
        widget.appController,
      ]),
      builder: (BuildContext context, _) {
        final List<Widget> tabs = <Widget>[
          HomeTab(
            viewModel: widget.viewModel,
            profile: widget.appController.profile,
          ),
          ControlTab(viewModel: widget.viewModel),
          LogTab(viewModel: widget.viewModel),
          ProfileTab(
            viewModel: widget.viewModel,
            appController: widget.appController,
          ),
        ];

        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: IndexedStack(index: _index, children: tabs),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (int i) => setState(() => _index = i),
            destinations: const <NavigationDestination>[
              NavigationDestination(
                key: Key('nav_home'),
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Beranda',
              ),
              NavigationDestination(
                key: Key('nav_control'),
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Kontrol',
              ),
              NavigationDestination(
                key: Key('nav_log'),
                icon: Icon(Icons.terminal_outlined),
                selectedIcon: Icon(Icons.terminal_rounded),
                label: 'Log',
              ),
              NavigationDestination(
                key: Key('nav_profile'),
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ],
          ),
        );
      },
    );
  }
}
