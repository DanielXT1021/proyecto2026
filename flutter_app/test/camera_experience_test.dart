import 'dart:async';
import 'dart:math';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vivero_ia/core/theme/app_theme.dart';
import 'package:vivero_ia/modules/smart_camera/widgets/smart_live_camera_view.dart';

class FakeCamera extends CameraPlatform {
  int opened = 0;
  int closed = 0;
  Point<double>? focus;
  bool denied = false;
  Completer<void>? disposalGate;
  Completer<void>? initializationGate;
  @override
  Future<List<CameraDescription>> availableCameras() async {
    if (denied) throw CameraException('CameraAccessDenied', 'Denied');
    return [
      const CameraDescription(
          name: 'back',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90)
    ];
  }

  @override
  Future<int> createCameraWithSettings(
          CameraDescription description, MediaSettings settings) async =>
      ++opened;
  @override
  Future<void> initializeCamera(int cameraId,
      {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {
    await initializationGate?.future;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(CameraInitializedEvent(
          cameraId, 1280, 720, ExposureMode.auto, true, FocusMode.auto, true));
  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();
  @override
  Stream<CameraImageData> onStreamedFrameAvailable(int cameraId,
          {CameraImageStreamOptions? options}) =>
      const Stream.empty();
  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {}
  @override
  Future<void> setFocusPoint(int cameraId, Point<double>? point) async {
    focus = point;
  }

  @override
  Future<void> setExposurePoint(int cameraId, Point<double>? point) async {}
  @override
  Future<void> dispose(int cameraId) async {
    closed++;
    await disposalGate?.future;
  }

  @override
  Widget buildPreview(int cameraId) => const ColoredBox(
      key: ValueKey('native-preview'), color: Color(0xFF435F38));
}

Widget cameraApp({Future<void> Function()? gallery}) => MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(
        body: SmartLiveCameraView(
      species: 'trigo',
      onCaptured: (_) {},
      onPickFromGallery: gallery,
      topHeaderOverlay:
          const Text('Trigo Sector A', style: TextStyle(color: Colors.white)),
    )));

void main() {
  late FakeCamera fake;
  late CameraPlatform original;
  setUp(() {
    original = CameraPlatform.instance;
    fake = FakeCamera();
    CameraPlatform.instance = fake;
  });
  tearDown(() {
    CameraPlatform.instance = original;
  });

  testWidgets('camera keeps aspect ratio, focuses and reopens after background',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(cameraApp());
    await tester.pumpAndSettle();
    expect(fake.opened, 1);
    final preview = find.byKey(const ValueKey('native-preview'));
    final size = tester.getSize(preview);
    expect(size.width / size.height, closeTo(720 / 1280, .001));
    await tester.tapAt(tester.getCenter(preview));
    await tester.pump();
    expect(fake.focus!.x, closeTo(.5, .01));
    expect(fake.focus!.y, closeTo(.5, .01));
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(fake.closed, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(fake.opened, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(fake.closed, 2);
  });

  testWidgets(
      'permission dialog during initialization does not strand the camera',
      (tester) async {
    fake.initializationGate = Completer<void>();
    await tester.pumpWidget(cameraApp());
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    fake.initializationGate!.complete();
    await tester.pumpAndSettle();
    expect(fake.opened, 1);
    expect(fake.closed, 0);
    expect(find.byKey(const ValueKey('native-preview')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('gallery releases the camera and reopens on return',
      (tester) async {
    final gallery = Completer<void>();
    await tester.pumpWidget(cameraApp(gallery: () => gallery.future));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Abrir galería'));
    await tester.pump();
    expect(fake.closed, 1);
    expect(fake.opened, 1);
    gallery.complete();
    await tester.pumpAndSettle();
    expect(fake.opened, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('denied permission retains plant header and gallery recovery',
      (tester) async {
    fake.denied = true;
    var picked = false;
    await tester.pumpWidget(cameraApp(gallery: () async {
      picked = true;
    }));
    await tester.pumpAndSettle();
    expect(find.text('Trigo Sector A'), findsOneWidget);
    expect(find.text('La cámara no está disponible'), findsOneWidget);
    await tester.tap(find.text('Abrir galería'));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
    expect(tester.takeException(), isNull);
  });
}
