import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../data/models/analysis_model.dart';
import '../sensors/tilt_sensor_bridge.dart';
import '../services/image_inclination_analyzer.dart';
import '../services/live_object_tracker.dart';
import '../services/web_video_sampler.dart';

class SmartCameraCapturePayload {
  final Uint8List imageBytes;
  final String fileName;
  final CameraCaptureAssessment assessment;

  const SmartCameraCapturePayload({
    required this.imageBytes,
    required this.fileName,
    required this.assessment,
  });
}

/// Visor de Cámara Inteligente en tiempo real integrado dentro de la propia app.
/// - Muestra la imagen en vivo de la cámara trasera/frontal (Android CameraX y PWA Web).
/// - Conserva la proporción del video y permite enfocar al tocar.
/// - Mantiene la guía y los controles fuera de la imagen.
class SmartLiveCameraView extends StatefulWidget {
  final String species;
  final Widget? topHeaderOverlay;
  final FutureOr<void> Function()? onPickFromGallery;
  final FutureOr<void> Function(SmartCameraCapturePayload) onCaptured;

  const SmartLiveCameraView({
    super.key,
    required this.species,
    required this.onCaptured,
    this.topHeaderOverlay,
    this.onPickFromGallery,
  });

  @override
  State<SmartLiveCameraView> createState() => _SmartLiveCameraViewState();
}

class _SmartLiveCameraViewState extends State<SmartLiveCameraView>
    with WidgetsBindingObserver {
  CameraController? _controller;
  Future<void> _cameraDisposal = Future.value();
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIdx = 0;
  FlashMode _flashMode = FlashMode.off;

  bool _initializing = true;
  bool _capturing = false;
  bool _opening = false;
  String? _cameraError;
  Offset? _lastTapFocusPoint;

  late final TiltSensorBridge _tiltBridge;
  StreamSubscription<DeviceTiltReading>? _tiltSub;
  DeviceTiltReading _deviceTilt = const DeviceTiltReading(
    pitchDegrees: 50,
    rollDegrees: 0,
    hasHardwareSensor: false,
  );

  final LiveObjectTracker _tracker = LiveObjectTracker();
  late LiveObjectFrameState _frameState;
  DateTime _lastFrameProcessed = DateTime.fromMillisecondsSinceEpoch(0);
  bool _processingFrame = false;

  WebVideoSampler? _webSampler;
  Timer? _webSampleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _frameState = LiveObjectFrameState.initial(widget.species);
    _tiltBridge = TiltSensorBridge.create();
    _tiltSub = _tiltBridge.readings.listen((reading) {
      _deviceTilt = reading;
    });
    _initCamera();
  }

  @override
  void didUpdateWidget(covariant SmartLiveCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.species != widget.species && !_frameState.hasObjectLock) {
      setState(() {
        _frameState = LiveObjectFrameState.initial(widget.species);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      // Permission dialogs may briefly deactivate the app during initialization.
      if (_controller?.value.isInitialized ?? false) {
        _disposeCameraController();
      }
    } else if (state == AppLifecycleState.resumed &&
        !_capturing &&
        _controller == null) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (!mounted || _opening) return;
    _opening = true;
    setState(() {
      _initializing = true;
      _cameraError = null;
    });

    try {
      _cameras = await availableCameras();
      if (!mounted) return;
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _initializing = false;
            _cameraError =
                'No se detectó cámara activa en este dispositivo. Puedes cargar una imagen desde Galería.';
          });
        }
        return;
      }

      // Priorizar cámara trasera (environment) para monitoreo de plantas
      final rearIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      if (rearIdx >= 0 && _selectedCameraIdx == 0) {
        _selectedCameraIdx = rearIdx;
      }

      await _startSelectedCamera(_cameras[_selectedCameraIdx]);
    } catch (e) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _cameraError =
              'No pudimos abrir la cámara. Revisa el permiso de cámara o selecciona una foto de tu galería.';
        });
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _startSelectedCamera(CameraDescription description) async {
    await _disposeCameraController();
    if (!mounted) return;

    final ctrl = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: kIsWeb ? null : ImageFormatGroup.yuv420,
    );
    _controller = ctrl;

    await ctrl.initialize();
    try {
      await ctrl.setFlashMode(_flashMode);
    } catch (_) {}

    if (!mounted || _controller != ctrl) return;
    setState(() => _initializing = false);

    if (kIsWeb) {
      _webSampler = WebVideoSampler.create();
      _webSampleTimer?.cancel();
      _webSampleTimer = Timer.periodic(const Duration(milliseconds: 165), (_) {
        if (!mounted || _capturing) return;
        final rgba = _webSampler?.sampleRgba64x48();
        if (rgba == null) return;
        final next = _tracker.processRgba64x48(
          rgba: rgba,
          species: widget.species,
          deviceTilt: _deviceTilt,
        );
        if (mounted) setState(() => _frameState = next);
      });
    } else {
      try {
        await ctrl.startImageStream((CameraImage img) {
          if (_processingFrame || _capturing || !mounted) return;
          final now = DateTime.now();
          if (now.difference(_lastFrameProcessed).inMilliseconds < 135) {
            return;
          }
          _processingFrame = true;
          _lastFrameProcessed = now;

          try {
            final next = _tracker.processCameraImage(
              image: img,
              sensorOrientation: description.sensorOrientation,
              isFrontCamera:
                  description.lensDirection == CameraLensDirection.front,
              species: widget.species,
              deviceTilt: _deviceTilt,
            );
            if (mounted) {
              setState(() => _frameState = next);
            }
          } finally {
            _processingFrame = false;
          }
        });
      } catch (_) {}
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializing || _capturing) return;
    _selectedCameraIdx = (_selectedCameraIdx + 1) % _cameras.length;
    setState(() => _initializing = true);
    try {
      await _startSelectedCamera(_cameras[_selectedCameraIdx]);
    } catch (_) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _cameraError = 'No pudimos cambiar de cámara. Inténtalo de nuevo.';
        });
      }
    }
  }

  Future<void> _toggleFlash() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || kIsWeb) return;
    final nextMode = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };
    try {
      await ctrl.setFlashMode(nextMode);
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (_) {}
  }

  Future<void> _onTapViewfinder(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final nx = (details.localPosition.dx / constraints.maxWidth).clamp(
      0.0,
      1.0,
    );
    final ny = (details.localPosition.dy / constraints.maxHeight).clamp(
      0.0,
      1.0,
    );
    final pt = Offset(nx, ny);
    setState(() => _lastTapFocusPoint = details.localPosition);

    try {
      await ctrl.setFocusPoint(pt);
      await ctrl.setExposurePoint(pt);
    } catch (_) {}

    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _lastTapFocusPoint == details.localPosition) {
        setState(() => _lastTapFocusPoint = null);
      }
    });
  }

  Future<void> _takeSmartPicture() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;

    setState(() => _capturing = true);
    try {
      final liveSnapshot = _frameState;
      final tiltSnapshot = _deviceTilt;

      if (!kIsWeb && ctrl.value.isStreamingImages) {
        try {
          await ctrl.stopImageStream();
        } catch (_) {}
      }

      final xfile = await ctrl.takePicture();
      final bytes = await xfile.readAsBytes();

      // Si había bloqueo en vivo del objeto, usamos esa telemetría exacta
      // referenciada al objeto; de respaldo complementamos con el analizador óptico.
      final assessment = liveSnapshot.hasObjectLock
          ? liveSnapshot.toCaptureAssessment(
              usedSensor: tiltSnapshot.hasHardwareSensor,
            )
          : await const ImageInclinationAnalyzer().evaluateImage(
              imageBytes: bytes,
              species: widget.species,
              sensorReading: tiltSnapshot,
            );

      if (!mounted) return;
      HapticFeedback.lightImpact();
      await _disposeCameraController();
      await widget.onCaptured(
        SmartCameraCapturePayload(
          imageBytes: bytes,
          fileName: xfile.name.isNotEmpty ? xfile.name : 'smart_capture.jpg',
          assessment: assessment,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al capturar foto: $e')),
        );
        // Reanudar stream si falló la toma
        await _startSelectedCamera(_cameras[_selectedCameraIdx]);
      }
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
        if (_controller == null) await _initCamera();
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_capturing || widget.onPickFromGallery == null) return;
    setState(() => _capturing = true);
    await _disposeCameraController();
    try {
      await widget.onPickFromGallery!();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No pudimos abrir esa foto. Inténtalo de nuevo.')));
      }
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
        await _initCamera();
      }
    }
  }

  Future<void> _disposeCameraController() {
    _webSampleTimer?.cancel();
    _webSampleTimer = null;
    _webSampler?.dispose();
    _webSampler = null;
    final ctrl = _controller;
    _controller = null;
    final previousDisposal = _cameraDisposal;
    // Reopening must wait for the native device to be fully released.
    return _cameraDisposal = () async {
      await previousDisposal;
      if (ctrl == null) return;
      if (!kIsWeb && ctrl.value.isInitialized && ctrl.value.isStreamingImages) {
        try {
          await ctrl.stopImageStream();
        } catch (_) {}
      }
      await ctrl.dispose();
    }();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tiltSub?.cancel();
    _tiltBridge.dispose();
    _disposeCameraController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing || _capturing) {
      return _statusView(Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(color: Color(0xFF8DD9B5)),
        const SizedBox(height: 20),
        Text(_capturing ? 'Preparando foto…' : 'Abriendo cámara…',
            style: const TextStyle(color: Colors.white70)),
      ]));
    }
    if (_cameraError != null ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return _statusView(Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.videocam_off_outlined,
            color: Colors.white70, size: 48),
        const SizedBox(height: 20),
        const Text('La cámara no está disponible',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Text(_cameraError ?? 'Vuelve a intentarlo o selecciona una foto.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, height: 1.5)),
        const SizedBox(height: 24),
        FilledButton.icon(
            onPressed: _initCamera,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reintentar cámara')),
        if (widget.onPickFromGallery != null)
          TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _pickFromGallery,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Abrir galería')),
      ]));
    }

    final statusColor = switch (_frameState.level) {
      LiveGuidanceLevel.optimal => const Color(0xFF6EE7A0),
      LiveGuidanceLevel.acceptable => const Color(0xFFFFB74D),
      LiveGuidanceLevel.needsAdjustment => const Color(0xFFE87A64),
      LiveGuidanceLevel.searchingObject => const Color(0xFF90CAF9),
    };

    final previewSize = _controller!.value.previewSize;

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Visor de cámara FULL-BLEED (sin bordes negros laterales)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                Widget camView;
                if (previewSize != null &&
                    previewSize.width > 0 &&
                    previewSize.height > 0) {
                  // En retrato los sensores suelen reportar width > height
                  final isPortrait =
                      constraints.maxHeight >= constraints.maxWidth;
                  final fittedW = isPortrait && !kIsWeb
                      ? previewSize.height
                      : previewSize.width;
                  final fittedH = isPortrait && !kIsWeb
                      ? previewSize.width
                      : previewSize.height;
                  camView = FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: fittedW,
                      height: fittedH,
                      child: CameraPreview(_controller!),
                    ),
                  );
                } else {
                  camView = CameraPreview(_controller!);
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _onTapViewfinder(details, constraints),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      camView,
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _ObjectReferencedOverlayPainter(
                            state: _frameState,
                            accentColor: statusColor,
                            tapFocusPoint: _lastTapFocusPoint,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // 2. Degradados sutiles arriba y abajo para legibilidad de controles
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 110,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.65),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 200,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.82),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Barra superior flotante (Selector de planta desplegable arriba + Ayuda)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child:
                          widget.topHeaderOverlay ??
                          const Text(
                            'Cámara IA',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: const Color(0xFF141A22).withValues(alpha: 0.78),
                      shape: CircleBorder(
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: IconButton(
                        tooltip: 'Consejos para la foto',
                        visualDensity: VisualDensity.compact,
                        onPressed: _showCaptureHelp,
                        icon: const Icon(
                          Icons.help_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 3b. Barra lateral vertical de inclinación (guía visual en vivo)
          Positioned(
            right: 12,
            top: 0,
            bottom: 120,
            child: Center(
              child: IgnorePointer(
                child: _LiveTiltGaugeBar(
                  currentPitch: _frameState.relativePitchDeg,
                  minPitch: _frameState.targetMinPitchDeg,
                  maxPitch: _frameState.targetMaxPitchDeg,
                  statusColor: statusColor,
                ),
              ),
            ),
          ),

          // 4. Guía interactiva completa + Barra inferior de disparo
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Tarjeta compacta de guía interactiva en vivo
                    Builder(
                      builder: (_) {
                        final rule = AppConfig.tiltRuleForSpecies(
                          widget.species,
                        );
                        final angleOk =
                            _frameState.relativePitchDeg >= rule.minPitchDeg &&
                            _frameState.relativePitchDeg <= rule.maxPitchDeg;
                        final frameOk =
                            _frameState.hasObjectLock &&
                            _frameState.objectCoveragePct >= 10 &&
                            _frameState.objectCoveragePct <= 84;
                        final lightOk =
                            _frameState.objectBrightnessScore >= 52;

                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF121820,
                            ).withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.72),
                              width: 1.3,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _frameState.level ==
                                            LiveGuidanceLevel.optimal
                                        ? Icons.check_circle_rounded
                                        : Icons.center_focus_strong_rounded,
                                    color: statusColor,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _frameState.primaryCoaching,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_frameState.secondaryCoaching.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  _frameState.secondaryCoaching,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _LiveStepCheck('Ángulo', angleOk),
                                  const SizedBox(width: 6),
                                  _LiveStepCheck('Encuadre', frameOk),
                                  const SizedBox(width: 6),
                                  _LiveStepCheck('Luz', lightOk),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // Controles de disparo simétricos
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Botón circular Galería
                        _GlassShutterSideBtn(
                          icon: Icons.photo_library_outlined,
                          label: 'Galería',
                          onTap: _capturing ? null : _pickFromGallery,
                        ),

                        // Obturador principal con aro luminoso por estado
                        Semantics(
                          button: true,
                          label: 'Tomar foto',
                          enabled: !_capturing,
                          child: GestureDetector(
                            onTap: _capturing ? null : _takeSmartPicture,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: 78,
                              height: 78,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: statusColor,
                                  width: 3.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: statusColor.withValues(alpha: 0.35),
                                    blurRadius: 16,
                                  ),
                                ],
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: _capturing
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.camera_alt_rounded,
                                          color: Color(0xFF141A22),
                                          size: 30,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Botón lateral derecho (Girar / Flash / Consejos)
                        if (_cameras.length > 1)
                          _GlassShutterSideBtn(
                            icon: Icons.cameraswitch_outlined,
                            label: 'Girar',
                            onTap: _capturing ? null : _switchCamera,
                          )
                        else if (!kIsWeb)
                          _GlassShutterSideBtn(
                            icon: _flashMode == FlashMode.off
                                ? Icons.flash_off_rounded
                                : _flashMode == FlashMode.auto
                                ? Icons.flash_auto_rounded
                                : Icons.highlight_rounded,
                            label: 'Flash',
                            onTap: _capturing ? null : _toggleFlash,
                          )
                        else
                          _GlassShutterSideBtn(
                            icon: Icons.tune_rounded,
                            label: 'Guía',
                            onTap: _showCaptureHelp,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusView(Widget content) => ColoredBox(
        color: const Color(0xFF101512),
        child: SafeArea(
            child: Column(children: [
          if (widget.topHeaderOverlay != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: IgnorePointer(
                  ignoring: _capturing, child: widget.topHeaderOverlay!),
            ),
          Expanded(
              child: Center(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28), child: content))),
        ])),
      );

  void _showCaptureHelp() {
    final rule = AppConfig.tiltRuleForSpecies(widget.species);
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar guía',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Material(
            color: const Color(0xFF1A1E28),
            borderRadius: BorderRadius.circular(24),
            elevation: 16,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF6EE7A0,
                          ).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          color: Color(0xFF6EE7A0),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Guía de captura',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '4 pasos para un análisis preciso',
                              style: TextStyle(
                                color: Color(0xFFA0A8B8),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _HelpStepRow(
                    icon: Icons.straighten_rounded,
                    color: const Color(0xFF6EE7A0),
                    title: 'Distancia ideal',
                    subtitle:
                        'Ubica la cámara a ${rule.recommendedDistanceCm} del trigo.',
                  ),
                  const SizedBox(height: 10),
                  _HelpStepRow(
                    icon: Icons.screen_rotation_alt_rounded,
                    color: const Color(0xFFB69DF8),
                    title: 'Ángulo diagonal (~${rule.optimalPitchDeg.toInt()}°)',
                    subtitle:
                        'Usa la barra lateral derecha hasta entrar en la zona verde.',
                  ),
                  const SizedBox(height: 10),
                  const _HelpStepRow(
                    icon: Icons.wb_sunny_outlined,
                    color: Color(0xFFFFB74D),
                    title: 'Luz pareja',
                    subtitle:
                        'Evita hacer sombra sobre las hojas o apuntar contra el sol.',
                  ),
                  const SizedBox(height: 10),
                  const _HelpStepRow(
                    icon: Icons.touch_app_rounded,
                    color: Color(0xFF64B5F6),
                    title: 'Enfoque rápido',
                    subtitle:
                        'Toca el trigo en pantalla para enfocar antes de disparar.',
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Entendido'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

class _HelpStepRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _HelpStepRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFFA0A8B8),
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveStepCheck extends StatelessWidget {
  final String label;
  final bool ok;

  const _LiveStepCheck(this.label, this.ok);

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF6EE7A0) : const Color(0xFFFFB74D);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              ok ? Icons.check_rounded : Icons.adjust_rounded,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveTiltGaugeBar extends StatelessWidget {
  final double currentPitch;
  final double minPitch;
  final double maxPitch;
  final Color statusColor;

  const _LiveTiltGaugeBar({
    required this.currentPitch,
    required this.minPitch,
    required this.maxPitch,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    const barH = 140.0;
    final normCurrent = (currentPitch / 90.0).clamp(0.0, 1.0);
    final normMin = (minPitch / 90.0).clamp(0.0, 1.0);
    final normMax = (maxPitch / 90.0).clamp(0.0, 1.0);

    return Container(
      width: 14,
      height: barH,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Zona verde objetivo
          Positioned(
            top: (1.0 - normMax) * barH,
            height: ((normMax - normMin) * barH).clamp(16.0, barH),
            left: 2,
            right: 2,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF6EE7A0).withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          // Punto en vivo del ángulo actual
          AnimatedPositioned(
            duration: const Duration(milliseconds: 140),
            top: ((1.0 - normCurrent) * (barH - 12)).clamp(2.0, barH - 12),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassShutterSideBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _GlassShutterSideBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: const Color(0xFF141A22).withValues(alpha: 0.78),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, color: Colors.white, size: 22),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _CameraCircleIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _CameraCircleIconBtn(
      {required this.icon, required this.onTap, required this.tooltip});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white, size: 24),
      );
}

class _ObjectReferencedOverlayPainter extends CustomPainter {
  final LiveObjectFrameState state;
  final Color accentColor;
  final Offset? tapFocusPoint;

  const _ObjectReferencedOverlayPainter({
    required this.state,
    required this.accentColor,
    this.tapFocusPoint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: size.width * .76,
        height: size.height * .65);
    _drawCornerBrackets(
        canvas,
        rect,
        state.hasObjectLock
            ? accentColor.withValues(alpha: .8)
            : Colors.white54,
        strokeWidth: 2);
    // Anillo temporal de enfoque manual al tocar pantalla
    if (tapFocusPoint != null) {
      canvas.drawCircle(
        tapFocusPoint!,
        26,
        Paint()
          ..color = Colors.amberAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  void _drawCornerBrackets(
    Canvas canvas,
    Rect r,
    Color color, {
    required double strokeWidth,
  }) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final len = math.min(26.0, math.min(r.width, r.height) * 0.25);

    // Arriba-izquierda
    canvas.drawLine(r.topLeft, r.topLeft + Offset(len, 0), p);
    canvas.drawLine(r.topLeft, r.topLeft + Offset(0, len), p);
    // Arriba-derecha
    canvas.drawLine(r.topRight, r.topRight + Offset(-len, 0), p);
    canvas.drawLine(r.topRight, r.topRight + Offset(0, len), p);
    // Abajo-izquierda
    canvas.drawLine(r.bottomLeft, r.bottomLeft + Offset(len, 0), p);
    canvas.drawLine(r.bottomLeft, r.bottomLeft + Offset(0, -len), p);
    // Abajo-derecha
    canvas.drawLine(r.bottomRight, r.bottomRight + Offset(-len, 0), p);
    canvas.drawLine(r.bottomRight, r.bottomRight + Offset(0, -len), p);
  }

  @override
  bool shouldRepaint(covariant _ObjectReferencedOverlayPainter old) =>
      old.state != state ||
      old.accentColor != accentColor ||
      old.tapFocusPoint != tapFocusPoint;
}
