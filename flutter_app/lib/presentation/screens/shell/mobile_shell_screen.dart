import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_settings_controller.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../data/repositories/plant_repository.dart';
import '../../../modules/recommendations/screens/recommendations_screen.dart';
import '../../../modules/smart_camera/screens/smart_camera_hub_screen.dart';
import '../home/cubit/home_cubit.dart';
import '../home/home_screen.dart';
import '../settings/settings_screen.dart';

/// Contenedor principal de Agh2info:
/// 0: Plantas (Mapa interactivo full-bleed) · 1: Cámara IA · 2: Recomendaciones · 3: Ajustes
class MobileShellScreen extends StatefulWidget {
  const MobileShellScreen({super.key});

  @override
  State<MobileShellScreen> createState() => _MobileShellScreenState();
}

class _MobileShellScreenState extends State<MobileShellScreen> {
  int _currentIndex = 0;
  late final HomeCubit _homeCubit;

  @override
  void initState() {
    super.initState();
    _homeCubit = HomeCubit(PlantRepository())..loadPlants();
  }

  @override
  void dispose() {
    _homeCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = OfflineSyncService.instance;
    final settings = AppSettingsController.instance;
    final cs = Theme.of(context).colorScheme;

    return BlocProvider.value(
      value: _homeCubit,
      child: ListenableBuilder(
        listenable: Listenable.merge([sync, settings]),
        builder: (context, _) {
          final urgentRecs = sync
              .getAllActivePlantAnalysesWithRecommendations()
              .where(
                (a) =>
                    !(a.recommendation?.isCompleted ?? false) &&
                    (a.recommendation?.urgency == 'immediate' ||
                        a.recommendation?.urgency == 'soon'),
              )
              .length;

          final titles = [
            settings.brandName,
            'Cámara IA',
            'Recomendaciones',
            'Ajustes',
          ];

          return PopScope(
            canPop: _currentIndex == 0,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop) setState(() => _currentIndex = 0);
            },
            child: Scaffold(
              appBar: _currentIndex == 0 || _currentIndex == 1
                  ? null
                  : AppBar(title: Text(titles[_currentIndex])),
              body: IndexedStack(
                index: _currentIndex,
                children: [
                  const HomeScreen(),
                  SmartCameraHubScreen(isActive: _currentIndex == 1),
                  const RecommendationsScreen(),
                  const SettingsScreen(),
                ],
              ),
              bottomNavigationBar: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                      top: BorderSide(
                          color: cs.outlineVariant.withValues(alpha: .4))),
                ),
                child: NavigationBar(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (index) {
                    if (index == _currentIndex) return;
                    HapticFeedback.selectionClick();
                    setState(() => _currentIndex = index);
                  },
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.eco_outlined),
                      selectedIcon: Icon(Icons.eco_rounded),
                      label: 'Plantas',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.photo_camera_outlined),
                      selectedIcon: Icon(Icons.photo_camera_rounded),
                      label: 'Cámara',
                    ),
                    NavigationDestination(
                      icon: Badge(
                          isLabelVisible: urgentRecs > 0,
                          label: Text('$urgentRecs'),
                          child: const Icon(Icons.water_drop_outlined)),
                      selectedIcon: Badge(
                          isLabelVisible: urgentRecs > 0,
                          label: Text('$urgentRecs'),
                          child: const Icon(Icons.water_drop_rounded)),
                      label: 'Cuidados',
                      tooltip: 'Recomendaciones de riego y cuidado',
                    ),
                    NavigationDestination(
                      icon: Badge(
                          isLabelVisible: sync.pendingCount > 0,
                          child: const Icon(Icons.tune_rounded)),
                      label: 'Ajustes',
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
