import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';

import '../../../core/config/app_config.dart';
import '../../../data/models/analysis_model.dart';
import '../sensors/tilt_sensor_bridge.dart';

enum LiveGuidanceLevel { searchingObject, needsAdjustment, acceptable, optimal }

/// Estado instantáneo calculado en tiempo real dentro de la cámara con
/// referencia directa al objeto (planta) detectado en el visor.
class LiveObjectFrameState {
  /// `true` cuando el rastreador fijó un objeto vegetal en el visor.
  final bool hasObjectLock;

  /// Caja delimitadora normalizada (0.0 .. 1.0) del objeto en coordenadas del visor.
  final Rect objectBox;

  /// Centroide geométrico normalizado (0.0 .. 1.0) del objeto detectado.
  final Offset objectCentroid;

  /// Porcentaje del visor cubierto por el objeto detectado.
  final double objectCoveragePct;

  /// Inclinación del eje principal del propio objeto en grados (-45° a +45°).
  final double objectAxisLeanDeg;

  /// Ángulo vertical efectivo de la cámara RESPECTO AL OBJETO (0° frontal al objeto, 90° cenital sobre el objeto).
  final double relativePitchDeg;

  /// Desviación lateral de la cámara RESPECTO AL EJE DEL OBJETO en grados.
  final double relativeRollDeg;

  /// Rango óptimo objetivo para la especie seleccionada.
  final double targetOptimalPitchDeg;
  final double targetMinPitchDeg;
  final double targetMaxPitchDeg;

  /// Métricas ópticas medidas exclusivamente sobre la región del objeto (ROI).
  final double objectBrightnessScore;
  final double objectSharpnessScore;
  final double overallQualityScore;

  final LiveGuidanceLevel level;

  /// Instrucción principal en vivo que el usuario lee MIENTRAS apunta al objeto.
  final String primaryCoaching;

  /// Sub-instrucción secundaria (distancia, centrado o luz respecto al objeto).
  final String secondaryCoaching;

  /// Lista completa de recomendaciones generadas al instante del disparo.
  final List<String> activeRecommendations;

  const LiveObjectFrameState({
    required this.hasObjectLock,
    required this.objectBox,
    required this.objectCentroid,
    required this.objectCoveragePct,
    required this.objectAxisLeanDeg,
    required this.relativePitchDeg,
    required this.relativeRollDeg,
    required this.targetOptimalPitchDeg,
    required this.targetMinPitchDeg,
    required this.targetMaxPitchDeg,
    required this.objectBrightnessScore,
    required this.objectSharpnessScore,
    required this.overallQualityScore,
    required this.level,
    required this.primaryCoaching,
    required this.secondaryCoaching,
    required this.activeRecommendations,
  });

  factory LiveObjectFrameState.initial(String species) {
    final rule = AppConfig.tiltRuleForSpecies(species);
    return LiveObjectFrameState(
      hasObjectLock: false,
      objectBox: const Rect.fromLTWH(0.22, 0.24, 0.56, 0.52),
      objectCentroid: const Offset(0.5, 0.5),
      objectCoveragePct: 0,
      objectAxisLeanDeg: 0,
      relativePitchDeg: rule.optimalPitchDeg,
      relativeRollDeg: 0,
      targetOptimalPitchDeg: rule.optimalPitchDeg,
      targetMinPitchDeg: rule.minPitchDeg,
      targetMaxPitchDeg: rule.maxPitchDeg,
      objectBrightnessScore: 80,
      objectSharpnessScore: 80,
      overallQualityScore: 45,
      level: LiveGuidanceLevel.searchingObject,
      primaryCoaching: 'Apunta a la planta para fijar referencia al objeto',
      secondaryCoaching:
          'Meta ${rule.optimalPitchDeg.toInt()}° (${rule.minPitchDeg.toInt()}°-${rule.maxPitchDeg.toInt()}°) · ${rule.recommendedDistanceCm}',
      activeRecommendations: const [
        'Encuadra la planta dentro del visor para activar la guía relativa al objeto.',
      ],
    );
  }

  CameraCaptureAssessment toCaptureAssessment({required bool usedSensor}) {
    final statusStr = switch (level) {
      LiveGuidanceLevel.optimal => 'optimal',
      LiveGuidanceLevel.acceptable => 'acceptable',
      _ => 'needs_adjustment',
    };

    return CameraCaptureAssessment(
      pitchDegrees: double.parse(relativePitchDeg.toStringAsFixed(1)),
      rollDegrees: double.parse(relativeRollDeg.toStringAsFixed(1)),
      optimalPitchDegrees: targetOptimalPitchDeg,
      qualityScore: double.parse(overallQualityScore.toStringAsFixed(1)),
      sharpnessScore: double.parse(objectSharpnessScore.toStringAsFixed(1)),
      brightnessScore: double.parse(objectBrightnessScore.toStringAsFixed(1)),
      foliageFramingPct: double.parse(objectCoveragePct.toStringAsFixed(1)),
      tiltStatus: statusStr,
      usedHardwareSensor: usedSensor,
      recommendations: activeRecommendations,
    );
  }
}

/// Rastreador visual ligero de alta velocidad (~0.3 ms por cuadro en grilla 64x48)
/// que localiza la planta en vivo y calcula las recomendaciones de inclinación,
/// centrado y distancia **con referencia directa al objeto detectado**.
class LiveObjectTracker {
  static const int _gridW = 64;
  static const int _gridH = 48;
  static const double _cameraVerticalFovDeg = 52.0;

  Rect? _smoothBox;
  Offset? _smoothCentroid;
  double _smoothAxisLean = 0.0;
  double _smoothRelPitch = 50.0;
  double _smoothRelRoll = 0.0;

  /// Procesa un cuadro YUV420/NV21 nativo de `CameraController.startImageStream`.
  LiveObjectFrameState processCameraImage({
    required CameraImage image,
    required int sensorOrientation,
    required bool isFrontCamera,
    required String species,
    required DeviceTiltReading deviceTilt,
  }) {
    final mask = Uint8List(_gridW * _gridH);
    final lumGrid = Uint8List(_gridW * _gridH);

    final srcW = image.width;
    final srcH = image.height;
    final planes = image.planes;

    if (planes.isEmpty || srcW < 16 || srcH < 16) {
      return LiveObjectFrameState.initial(species);
    }

    final yPlane = planes[0];
    final yBytes = yPlane.bytes;
    final yRowStride = yPlane.bytesPerRow;

    final hasChroma = planes.length >= 3;
    final uBytes = hasChroma ? planes[1].bytes : null;
    final vBytes = hasChroma ? planes[2].bytes : null;
    final uvRowStride = hasChroma ? planes[1].bytesPerRow : 0;
    final uvPixelStride = hasChroma ? (planes[1].bytesPerPixel ?? 1) : 1;

    for (int gy = 0; gy < _gridH; gy++) {
      final sy = (gy + 0.5) / _gridH;
      for (int gx = 0; gx < _gridW; gx++) {
        var sx = (gx + 0.5) / _gridW;
        if (isFrontCamera) sx = 1.0 - sx;

        // Transformación inversa desde coordenadas de pantalla retrato (sx, sy)
        // hacia coordenadas del sensor físico (u, v) según orientación del hardware.
        double u, v;
        switch (sensorOrientation) {
          case 90:
            u = sy;
            v = 1.0 - sx;
          case 270:
            u = 1.0 - sy;
            v = sx;
          case 180:
            u = 1.0 - sx;
            v = 1.0 - sy;
          default:
            u = sx;
            v = sy;
        }

        final px = (u * (srcW - 1)).toInt().clamp(0, srcW - 1);
        final py = (v * (srcH - 1)).toInt().clamp(0, srcH - 1);

        final yIdx = py * yRowStride + px;
        if (yIdx >= yBytes.length) continue;
        final yVal = yBytes[yIdx];

        int r = yVal, g = yVal, b = yVal;
        if (hasChroma && uBytes != null && vBytes != null) {
          final uvX = px >> 1;
          final uvY = py >> 1;
          final uvIdx = uvY * uvRowStride + uvX * uvPixelStride;
          if (uvIdx < uBytes.length && uvIdx < vBytes.length) {
            final uVal = uBytes[uvIdx] - 128;
            final vVal = vBytes[uvIdx] - 128;
            r = (yVal + ((359 * vVal) >> 8)).clamp(0, 255);
            g = (yVal - ((88 * uVal + 183 * vVal) >> 8)).clamp(0, 255);
            b = (yVal + ((454 * uVal) >> 8)).clamp(0, 255);
          }
        }

        final outIdx = gy * _gridW + gx;
        lumGrid[outIdx] = yVal;
        if (_isPlantPixel(r, g, b)) {
          mask[outIdx] = 1;
        }
      }
    }

    return _computeGuidanceFromGrid(
      mask: mask,
      lumGrid: lumGrid,
      species: species,
      deviceTilt: deviceTilt,
    );
  }

  /// Procesa un cuadro RGBA 64x48 muestreado desde `<video>` en PWA Web.
  LiveObjectFrameState processRgba64x48({
    required Uint8List rgba,
    required String species,
    required DeviceTiltReading deviceTilt,
  }) {
    final mask = Uint8List(_gridW * _gridH);
    final lumGrid = Uint8List(_gridW * _gridH);

    final count = math.min(_gridW * _gridH, rgba.length ~/ 4);
    for (int i = 0; i < count; i++) {
      final r = rgba[i * 4];
      final g = rgba[i * 4 + 1];
      final b = rgba[i * 4 + 2];
      lumGrid[i] = ((77 * r + 150 * g + 29 * b) >> 8).clamp(0, 255);
      if (_isPlantPixel(r, g, b)) {
        mask[i] = 1;
      }
    }

    return _computeGuidanceFromGrid(
      mask: mask,
      lumGrid: lumGrid,
      species: species,
      deviceTilt: deviceTilt,
    );
  }

  bool _isPlantPixel(int r, int g, int b) {
    final exG = (g << 1) - r - b;
    // Follaje verde sano o verde-azulado (ej. lavanda/quillay)
    if (exG >= 16 && g >= 34 && g >= (r * 0.86) && g >= (b * 1.08)) {
      return true;
    }
    // Follaje amarillento/clorótico o tallo pardo-verdoso
    if (g >= 45 &&
        r >= 45 &&
        b < (g * 0.76) &&
        (r - g).abs() <= 42 &&
        exG >= 4) {
      return true;
    }
    return false;
  }

  LiveObjectFrameState _computeGuidanceFromGrid({
    required Uint8List mask,
    required Uint8List lumGrid,
    required String species,
    required DeviceTiltReading deviceTilt,
  }) {
    final rule = AppConfig.tiltRuleForSpecies(species);
    const totalCells = _gridW * _gridH;

    // Filtrar ruido aislado: conservar solo celdas con al menos 2 vecinos vegetales en ventana 3x3
    final cleanMask = Uint8List(totalCells);
    int cleanCount = 0;
    double sumX = 0, sumY = 0;

    for (int y = 1; y < _gridH - 1; y++) {
      for (int x = 1; x < _gridW - 1; x++) {
        final idx = y * _gridW + x;
        if (mask[idx] == 0) continue;
        final neighbors =
            mask[idx - 1] +
            mask[idx + 1] +
            mask[idx - _gridW] +
            mask[idx + _gridW] +
            mask[idx - _gridW - 1] +
            mask[idx - _gridW + 1] +
            mask[idx + _gridW - 1] +
            mask[idx + _gridW + 1];
        if (neighbors >= 2) {
          cleanMask[idx] = 1;
          cleanCount++;
          sumX += x;
          sumY += y;
        }
      }
    }

    final foliagePct = (cleanCount / totalCells) * 100.0;

    // Si hay menos de 2.2% de objeto vegetal en el visor, informar que apunte al objeto
    if (cleanCount < 68) {
      _smoothBox = null;
      return LiveObjectFrameState(
        hasObjectLock: false,
        objectBox: const Rect.fromLTWH(0.20, 0.23, 0.60, 0.54),
        objectCentroid: const Offset(0.5, 0.5),
        objectCoveragePct: foliagePct,
        objectAxisLeanDeg: 0,
        relativePitchDeg: deviceTilt.pitchDegrees,
        relativeRollDeg: deviceTilt.rollDegrees,
        targetOptimalPitchDeg: rule.optimalPitchDeg,
        targetMinPitchDeg: rule.minPitchDeg,
        targetMaxPitchDeg: rule.maxPitchDeg,
        objectBrightnessScore: 70,
        objectSharpnessScore: 70,
        overallQualityScore: 30,
        level: LiveGuidanceLevel.searchingObject,
        primaryCoaching: '🎯 Apunta hacia la planta para fijar el objeto',
        secondaryCoaching:
            'Ubica las hojas dentro del visor para medir inclinación respecto a la planta',
        activeRecommendations: [
          'No se detecta suficiente follaje frente al lente (${foliagePct.toStringAsFixed(0)}%). Acércate y centra la planta.',
        ],
      );
    }

    final meanX = sumX / cleanCount;
    final meanY = sumY / cleanCount;

    // Recortar outliers lejanos (> 2.3 desviaciones) para fijar la caja al objeto principal
    double varX = 0, varY = 0;
    for (int y = 1; y < _gridH - 1; y++) {
      for (int x = 1; x < _gridW - 1; x++) {
        if (cleanMask[y * _gridW + x] == 1) {
          varX += (x - meanX) * (x - meanX);
          varY += (y - meanY) * (y - meanY);
        }
      }
    }
    final stdX = math.max(4.0, math.sqrt(varX / cleanCount));
    final stdY = math.max(4.0, math.sqrt(varY / cleanCount));

    int minX = _gridW, maxX = 0, minY = _gridH, maxY = 0;
    double mu20 = 0, mu02 = 0, mu11 = 0;
    int coreCount = 0;
    int topHalfPixels = 0, bottomHalfPixels = 0;
    double roiLumSum = 0;
    double roiEdgeSum = 0;
    int roiOverexposed = 0;

    for (int y = 1; y < _gridH - 1; y++) {
      for (int x = 1; x < _gridW - 1; x++) {
        final idx = y * _gridW + x;
        if (cleanMask[idx] == 0) continue;
        if ((x - meanX).abs() > stdX * 2.35 ||
            (y - meanY).abs() > stdY * 2.35) {
          continue;
        }

        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;

        final dx = x - meanX;
        final dy = y - meanY;
        mu20 += dx * dx;
        mu02 += dy * dy;
        mu11 += dx * dy;
        coreCount++;

        if (y < meanY) {
          topHalfPixels++;
        } else {
          bottomHalfPixels++;
        }

        final lum = lumGrid[idx];
        roiLumSum += lum;
        if (lum > 240) roiOverexposed++;
        final gx = (lumGrid[idx + 1] - lum).abs();
        final gy = (lumGrid[idx + _gridW] - lum).abs();
        roiEdgeSum += gx + gy;
      }
    }

    if (coreCount < 25 || maxX <= minX || maxY <= minY) {
      return LiveObjectFrameState.initial(species);
    }

    // Caja normalizada con pequeño margen visual alrededor de la planta
    final rawBox = Rect.fromLTRB(
      ((minX - 2) / _gridW).clamp(0.03, 0.92),
      ((minY - 2) / _gridH).clamp(0.04, 0.90),
      ((maxX + 3) / _gridW).clamp(0.08, 0.97),
      ((maxY + 3) / _gridH).clamp(0.10, 0.96),
    );
    final rawCentroid = Offset(
      (meanX / _gridW).clamp(0.05, 0.95),
      (meanY / _gridH).clamp(0.05, 0.95),
    );

    // Suavizado exponencial (EMA) para movimiento sedoso en el visor a 60 FPS
    _smoothBox = _smoothBox == null
        ? rawBox
        : Rect.lerp(_smoothBox, rawBox, 0.38)!;
    _smoothCentroid = _smoothCentroid == null
        ? rawCentroid
        : Offset.lerp(_smoothCentroid, rawCentroid, 0.38)!;

    // Eje principal de inclinación del propio objeto mediante momentos centrales de 2º orden
    double rawAxisLean = 0.0;
    if ((mu20 - mu02).abs() > 1.0 || mu11.abs() > 1.0) {
      // Ángulo respecto al eje vertical (0° = planta erguida verticalmente en imagen)
      final thetaRad = 0.5 * math.atan2(2 * mu11, mu02 - mu20);
      rawAxisLean = (thetaRad * 180.0 / math.pi).clamp(-35.0, 35.0);
    }
    _smoothAxisLean = _smoothAxisLean * 0.72 + rawAxisLean * 0.28;

    // ── CÁLCULO DE INCLINACIÓN CON REFERENCIA AL OBJETO ──────────────────────
    // 1. Corrección del rayo óptico hacia el centroide vertical real del objeto:
    //    Si la planta está abajo en el visor (cy > 0.5), la línea de visión hacia el objeto
    //    es más inclinada hacia abajo que el plano central del teléfono; si está arriba, es más frontal.
    final opticalPitchOffset =
        (_smoothCentroid!.dy - 0.5) * _cameraVerticalFovDeg;

    // 2. Estimación óptica de escorzo sobre el propio objeto (simetría superior/inferior del dosel)
    final canopySymmetry =
        math.min(topHalfPixels, bottomHalfPixels) /
        math.max(1, math.max(topHalfPixels, bottomHalfPixels));
    final opticalObjectPitch = (24.0 + canopySymmetry * 48.0).clamp(15.0, 82.0);

    final rawRelativePitch = deviceTilt.hasHardwareSensor
        ? ((deviceTilt.pitchDegrees + opticalPitchOffset) * 0.80 +
              opticalObjectPitch * 0.20)
        : (opticalObjectPitch + opticalPitchOffset * 0.5);

    // Roll relativo entre el horizonte de la cámara y la inclinación lateral del objeto
    final rawRelativeRoll = deviceTilt.hasHardwareSensor
        ? (deviceTilt.rollDegrees - _smoothAxisLean * 0.35)
        : -_smoothAxisLean;

    _smoothRelPitch = (_smoothRelPitch * 0.70 + rawRelativePitch * 0.30).clamp(
      0.0,
      90.0,
    );
    _smoothRelRoll = (_smoothRelRoll * 0.70 + rawRelativeRoll * 0.30).clamp(
      -60.0,
      60.0,
    );

    // Métricas ópticas sobre el objeto (ROI)
    final avgLum = roiLumSum / coreCount;
    final overRatio = roiOverexposed / coreCount;
    final brightnessScore =
        (100.0 - (avgLum - 126.0).abs() * 0.55 - overRatio * 85.0).clamp(
          22.0,
          98.0,
        );
    final meanEdge = roiEdgeSum / coreCount;
    final sharpnessScore = (meanEdge * 3.9).clamp(24.0, 98.0);

    final boxAreaPct = (_smoothBox!.width * _smoothBox!.height) * 100.0;
    final effectiveObjectPct = math.max(foliagePct, boxAreaPct * 0.65);

    // ── RECOMENDACIONES EN VIVO REFERENCIADAS AL OBJETO ─────────────────────
    final recs = <String>[];
    String primary = '';
    String secondary = '';
    LiveGuidanceLevel level = LiveGuidanceLevel.optimal;

    final offsetDx = _smoothCentroid!.dx - 0.5;
    final offsetDy = _smoothCentroid!.dy - 0.5;
    final isOffCenter = offsetDx.abs() > 0.21 || offsetDy.abs() > 0.22;

    final pitchLow = _smoothRelPitch < rule.minPitchDeg;
    final pitchHigh = _smoothRelPitch > rule.maxPitchDeg;
    final rollBad = _smoothRelRoll.abs() > AppConfig.maxAllowedRollDegrees;

    // Prioridad 1: Distancia y encuadre del trigo
    if (effectiveObjectPct < 10.0) {
      level = LiveGuidanceLevel.needsAdjustment;
      primary = 'Acércate un poco más al trigo';
      secondary = 'Aproxima la cámara (${rule.recommendedDistanceCm}) para ver bien hojas y espigas';
      recs.add('Acércate a ${rule.recommendedDistanceCm} para captar el follaje del trigo.');
    } else if (effectiveObjectPct > 84.0) {
      level = LiveGuidanceLevel.acceptable;
      primary = 'Aléjate un paso del trigo';
      secondary = 'Encuadra la planta completa para evaluar estrés en hojas bajas';
      recs.add('Aléjate ligeramente para abarcar toda la planta de trigo.');
    }

    // Prioridad 2: Centrado del trigo
    if (isOffCenter) {
      final horiz = offsetDx > 0.21
          ? 'a la derecha'
          : offsetDx < -0.21
          ? 'a la izquierda'
          : '';
      final vert = offsetDy > 0.22
          ? 'abajo'
          : offsetDy < -0.22
          ? 'arriba'
          : '';
      final dir = [horiz, vert].where((s) => s.isNotEmpty).join(' y ');
      if (primary.isEmpty) {
        level = LiveGuidanceLevel.acceptable;
        primary = 'Centra el trigo moviendo $dir';
        secondary = 'Ubica las hojas y espigas en el centro del visor';
      }
      recs.add('Centra el trigo moviendo la cámara $dir.');
    }

    // Prioridad 3: Inclinación vertical respecto al trigo
    if (pitchLow) {
      final severe = (rule.minPitchDeg - _smoothRelPitch) > 12;
      if (severe) level = LiveGuidanceLevel.needsAdjustment;
      if (!severe && level == LiveGuidanceLevel.optimal) {
        level = LiveGuidanceLevel.acceptable;
      }
      if (primary.isEmpty) {
        primary = 'Inclina un poco hacia abajo';
        secondary = 'Un ángulo diagonal (~45°) muestra mejor las hojas bajas del trigo';
      }
      recs.add('Inclina suavemente hacia abajo (~45°) para ver el dosel del trigo.');
    } else if (pitchHigh) {
      final severe = (_smoothRelPitch - rule.maxPitchDeg) > 12;
      if (severe) level = LiveGuidanceLevel.needsAdjustment;
      if (!severe && level == LiveGuidanceLevel.optimal) {
        level = LiveGuidanceLevel.acceptable;
      }
      if (primary.isEmpty) {
        primary = 'Apunta más de frente al trigo';
        secondary = 'Evita tomarla desde arriba para apreciar tallos y hojas completas';
      }
      recs.add('Baja un poco el ángulo para evitar una toma demasiado cenital.');
    }

    // Prioridad 4: Nivelación lateral
    if (rollBad) {
      if (_smoothRelRoll.abs() > 14) level = LiveGuidanceLevel.needsAdjustment;
      if (level == LiveGuidanceLevel.optimal) {
        level = LiveGuidanceLevel.acceptable;
      }
      if (primary.isEmpty) {
        primary = 'Endereza un poco el teléfono';
        secondary = 'Mantén el horizonte estable para mejorar la lectura del color';
      }
      recs.add('Mantén el dispositivo nivelado al tomar la foto.');
    }

    // Prioridad 5: Iluminación sobre las hojas
    if (avgLum < 52) {
      recs.add('Falta luz natural sobre el trigo: evita taparlo con tu sombra.');
      if (secondary.isEmpty) {
        secondary = 'Busca luz natural pareja y evita hacer sombra sobre las hojas';
      }
    } else if (overRatio > 0.25) {
      recs.add('Evita el reflejo directo del sol sobre las hojas de trigo.');
      if (secondary.isEmpty) {
        secondary = 'Evita contraluz directo para leer bien el color del follaje';
      }
    }

    if (primary.isEmpty) {
      primary = '¡Encuadre ideal del trigo! Toca para analizar';
      secondary = 'Hojas claras, ángulo correcto y buena iluminación';
      recs.add('Captura lista en ángulo óptimo para análisis de estrés hídrico en trigo.');
    }

    double tiltPenalty = 0;
    if (pitchLow) tiltPenalty += (rule.minPitchDeg - _smoothRelPitch) * 1.9;
    if (pitchHigh) tiltPenalty += (_smoothRelPitch - rule.maxPitchDeg) * 1.9;
    if (rollBad) {
      tiltPenalty += (_smoothRelRoll.abs() - AppConfig.maxAllowedRollDegrees) * 2.0;
    }
    if (isOffCenter) tiltPenalty += 12.0;

    final tiltScore = (100.0 - tiltPenalty).clamp(25.0, 100.0);
    final quality =
        (tiltScore * 0.44 + sharpnessScore * 0.28 + brightnessScore * 0.28)
            .clamp(20.0, 99.0);

    return LiveObjectFrameState(
      hasObjectLock: true,
      objectBox: _smoothBox!,
      objectCentroid: _smoothCentroid!,
      objectCoveragePct: effectiveObjectPct,
      objectAxisLeanDeg: _smoothAxisLean,
      relativePitchDeg: _smoothRelPitch,
      relativeRollDeg: _smoothRelRoll,
      targetOptimalPitchDeg: rule.optimalPitchDeg,
      targetMinPitchDeg: rule.minPitchDeg,
      targetMaxPitchDeg: rule.maxPitchDeg,
      objectBrightnessScore: brightnessScore,
      objectSharpnessScore: sharpnessScore,
      overallQualityScore: quality,
      level: level,
      primaryCoaching: primary,
      secondaryCoaching: secondary,
      activeRecommendations: recs,
    );
  }
}
