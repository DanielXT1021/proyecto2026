import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vivero_ia/core/offline/offline_sync_service.dart';
import 'package:vivero_ia/core/theme/app_theme.dart';
import 'package:vivero_ia/data/models/plant_model.dart';
import 'package:vivero_ia/data/repositories/plant_repository.dart';
import 'package:vivero_ia/modules/nursery_map/nursery_layout_controller.dart';
import 'package:vivero_ia/modules/nursery_map/nursery_map_widget.dart';
import 'package:vivero_ia/modules/recommendations/screens/recommendations_screen.dart';
import 'package:vivero_ia/presentation/screens/home/cubit/home_cubit.dart';
import 'package:vivero_ia/presentation/screens/home/home_screen.dart';
import 'package:vivero_ia/presentation/widgets/health_gauge_widget.dart';

final _boundary = GlobalKey();
const _date = '2026-12-11T10:00:00';
Plant fixturePlant({int id = 1, bool analyzed = true}) => Plant.fromJson({
      'id': id,
      'name': id == 1 ? 'Trigo Sector A' : 'Trigo Sector B',
      'species': 'trigo',
      'location': 'Invernadero',
      'created_at': _date,
      'map_x': .3,
      'map_y': id == 1 ? .35 : .65,
      'images': analyzed
          ? [
              {
                'id': id,
                'image_filename': 'test.jpg',
                'captured_at': _date,
                'analysis': {
                  'id': id,
                  'health_score': 58,
                  'health_status': 'moderate',
                  'stress_level': 'LD',
                  'analyzed_at': _date,
                  'recommendation': {
                    'id': id,
                    'water_amount_ml': 420,
                    'frequency_days': 1.7,
                    'next_watering': '2026-12-13T09:00:00',
                    'urgency': 'normal',
                    'created_at': _date,
                    'actions': [
                      'Revisa el color de las hojas y la humedad del suelo antes de regar.'
                    ],
                    'care_tips': []
                  },
                },
              }
            ]
          : [],
    });

class FixtureRepository extends PlantRepository {
  final List<PlantSummary> plants;
  FixtureRepository(this.plants);
  @override
  List<PlantSummary> getCachedPlants() => plants;
  @override
  Future<List<PlantSummary>> getPlants({bool refreshDetails = true}) async =>
      plants;
}

Widget frame(Widget child, {bool dark = true, double scale = 1}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: (dark ? AppTheme.dark : AppTheme.light).copyWith(
        filledButtonTheme: FilledButtonThemeData(
            style: (dark ? AppTheme.dark : AppTheme.light)
                .filledButtonTheme
                .style
                ?.copyWith(
                    textStyle: const WidgetStatePropertyAll(TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 14,
                        fontWeight: FontWeight.w600)))),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: (dark ? AppTheme.dark : AppTheme.light)
                .outlinedButtonTheme
                .style
                ?.copyWith(
                    textStyle: const WidgetStatePropertyAll(TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 14,
                        fontWeight: FontWeight.w600)))),
      ),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: RepaintBoundary(key: _boundary, child: Scaffold(body: child)),
    );

Future<void> preview(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('WRITE_DESIGN_PREVIEWS')) return;
  await tester.pump(const Duration(seconds: 1));
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/design-previews');
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    const fontPath = String.fromEnvironment('PREVIEW_FONT_PATH');
    if (fontPath.isNotEmpty) {
      final font = FontLoader('Roboto')
        ..addFont(File(fontPath)
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)));
      await font.load();
      final fallback = FontLoader('Ahem')
        ..addFont(File(fontPath)
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)));
      await fallback.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
            File('${File(fontPath).parent.path}/materialicons-regular.otf')
                .readAsBytes()
                .then((bytes) => ByteData.sublistView(bytes)));
      await icons.load();
    }
    SharedPreferences.setMockInitialValues({});
    await NurseryLayoutController.instance.init();
    await NurseryLayoutController.instance.addZone(
        name: 'Invernadero',
        type: NurseryZoneType.invernadero,
        width: .7,
        height: .76);
  });

  for (final dark in [true, false]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('dashboard and map fit 360px, dark=$dark, text=$scale',
          (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final cubit = HomeCubit(FixtureRepository([
          fixturePlant().toSummary(),
          fixturePlant(id: 2, analyzed: false).toSummary()
        ]));
        await cubit.loadPlants();
        await tester.pumpWidget(frame(
            BlocProvider.value(value: cubit, child: const HomeScreen()),
            dark: dark,
            scale: scale));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Tu vivero necesita cuidados'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (scale == 1) {
          await preview(tester, dark ? 'plants-dark' : 'plants-light');
        }
        await tester.tap(find.text('Ver mapa'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Mapa del vivero'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final viewer = tester.getSize(find.byType(InteractiveViewer));
        expect(viewer.width / viewer.height, closeTo(.85, .001));
        if (scale == 1 && dark) await preview(tester, 'map-dark');
        await tester.tap(find.byTooltip('Volver al resumen'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('TU VIVERO HOY'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await cubit.close();
      });
    }
  }

  testWidgets('unassessed plants do not show a fabricated health score',
      (tester) async {
    final cubit = HomeCubit(
        FixtureRepository([fixturePlant(analyzed: false).toSummary()]));
    await cubit.loadPlants();
    await tester.pumpWidget(
        frame(BlocProvider.value(value: cubit, child: const HomeScreen())));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Conoce cómo están tus plantas'), findsOneWidget);
    expect(find.byType(HealthGaugeWidget), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await cubit.close();
  });

  testWidgets('care filters, complete and undo work on a narrow screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await OfflineSyncService.instance.savePlantDetailCache(fixturePlant());
    await tester.pumpWidget(frame(const RecommendationsScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await preview(tester, 'care-dark');
    await tester.ensureVisible(find.text('Registrar riego'));
    await tester.tap(find.text('Registrar riego'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar riego'), findsNothing);
    expect(find.text('Sin resultados en este filtro'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar riego'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
        frame(const RecommendationsScreen(), dark: false, scale: 1.5));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('map geometry is stable across viewport sizes', (tester) async {
    for (final size in [const Size(320, 700), const Size(700, 320)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(frame(NurseryMapWidget(
          fullBleed: true, plants: [fixturePlant().toSummary()])));
      await tester.pump();
      final viewer = tester.getSize(find.byType(InteractiveViewer));
      expect(viewer.width / viewer.height, closeTo(.85, .001));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
