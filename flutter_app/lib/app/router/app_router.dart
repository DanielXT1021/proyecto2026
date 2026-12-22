import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../modules/smart_camera/widgets/smart_live_camera_view.dart';
import '../../presentation/screens/analysis/analysis_screen.dart';
import '../../presentation/screens/plant_detail/plant_detail_screen.dart';
import '../../presentation/screens/plant_form/plant_form_screen.dart';
import '../../presentation/screens/shell/mobile_shell_screen.dart';

MaterialPage<T> _smoothPage<T>({
  required LocalKey key,
  required Widget child,
}) =>
    MaterialPage<T>(key: key, child: child);

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => const MobileShellScreen(),
    ),
    GoRoute(
      path: '/add-plant',
      pageBuilder: (_, state) {
        final extra = state.extra;
        double? mapX;
        double? mapY;
        String? location;
        if (extra is Map) {
          mapX = (extra['map_x'] as num?)?.toDouble();
          mapY = (extra['map_y'] as num?)?.toDouble();
          location = extra['location'] as String?;
        }
        return _smoothPage(
          key: state.pageKey,
          child: PlantFormScreen(
            initialMapX: mapX,
            initialMapY: mapY,
            initialLocation: location,
          ),
        );
      },
    ),
    GoRoute(
      path: '/plant/:id',
      pageBuilder: (_, state) {
        final id = int.parse(state.pathParameters['id']!);
        return _smoothPage(
          key: state.pageKey,
          child: PlantDetailScreen(plantId: id),
        );
      },
      routes: [
        GoRoute(
          path: 'analyze',
          pageBuilder: (context, state) {
            final id = int.parse(state.pathParameters['id']!);
            String name = 'Planta';
            String species = 'trigo';
            SmartCameraCapturePayload? initialCapture;

            final extra = state.extra;
            if (extra is String) {
              name = extra;
            } else if (extra is Map) {
              name = (extra['name'] as String?) ?? 'Planta';
              species = (extra['species'] as String?) ?? 'trigo';
              initialCapture = extra['capture'] as SmartCameraCapturePayload?;
            }

            return _smoothPage(
              key: state.pageKey,
              child: AnalysisScreen(
                plantId: id,
                plantName: name,
                species: species,
                initialCapture: initialCapture,
              ),
            );
          },
        ),
      ],
    ),
  ],
);
