import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../core/config/app_config.dart';
import '../../../data/models/analysis_model.dart';
import '../sensors/tilt_sensor_bridge.dart';

/// Servicio inteligente de diagnóstico óptico, encuadre e inclinación de imagen.
/// Combina la telemetría física del acelerómetro/giroscopio (si estuvo disponible
/// al disparar) con análisis geométrico de visión computacional (perspectiva
/// trapezoidal del follaje, asimetría lateral, enfoque Laplaciano/Sobel y luz).
class ImageInclinationAnalyzer {
  const ImageInclinationAnalyzer();

  Future<CameraCaptureAssessment> evaluateImage({
    required Uint8List imageBytes,
    required String species,
    DeviceTiltReading? sensorReading,
  }) async {
    final rule = AppConfig.tiltRuleForSpecies(species);
    final optical = await _computeOpticalGeometry(imageBytes);

    final usedSensor = sensorReading != null && sensorReading.hasHardwareSensor;
    final pitch = usedSensor
        ? (sensorReading.pitchDegrees * 0.75 + optical.estimatedPitchDeg * 0.25)
        : optical.estimatedPitchDeg;
    final roll = usedSensor
        ? sensorReading.rollDegrees
        : optical.estimatedRollDeg;

    final recommendations = <String>[];

    // 1. Evaluación de inclinación vertical (Pitch)
    String tiltStatus = 'optimal';
    double tiltScore = 100.0;

    if (pitch < rule.minPitchDeg) {
      final delta = (rule.optimalPitchDeg - pitch).round();
      tiltStatus = (rule.minPitchDeg - pitch) > 14
          ? 'needs_adjustment'
          : 'acceptable';
      tiltScore -= (rule.minPitchDeg - pitch) * 1.9;
      recommendations.add(
        '📐 Ángulo muy frontal (${pitch.toStringAsFixed(0)}°): inclina el móvil ~$delta° más desde arriba (ideal ${rule.optimalPitchDeg.toStringAsFixed(0)}°) para captar toda la copa foliar.',
      );
    } else if (pitch > rule.maxPitchDeg) {
      final delta = (pitch - rule.optimalPitchDeg).round();
      tiltStatus = (pitch - rule.maxPitchDeg) > 14
          ? 'needs_adjustment'
          : 'acceptable';
      tiltScore -= (pitch - rule.maxPitchDeg) * 1.9;
      recommendations.add(
        '📐 Toma demasiado cenital (${pitch.toStringAsFixed(0)}°): levanta y apunta ~$delta° más en diagonal (${rule.optimalPitchDeg.toStringAsFixed(0)}°) para apreciar el porte vertical y tallos.',
      );
    }

    // 2. Evaluación de inclinación lateral / horizonte (Roll)
    final absRoll = roll.abs();
    if (absRoll > AppConfig.maxAllowedRollDegrees) {
      final side = roll > 0 ? 'izquierda' : 'derecha';
      if (absRoll > 15) tiltStatus = 'needs_adjustment';
      tiltScore -= (absRoll - AppConfig.maxAllowedRollDegrees) * 2.2;
      recommendations.add(
        '⚖️ Horizonte inclinado ${absRoll.toStringAsFixed(1)}°: gira levemente el dispositivo hacia la $side para nivelar la imagen.',
      );
    }

    // 3. Evaluación de encuadre y proporción de vegetación
    if (optical.foliagePct < 12) {
      recommendations.add(
        '🔍 Planta muy lejana o poca vegetación visible (${optical.foliagePct.toStringAsFixed(0)}%): acércate a ${rule.recommendedDistanceCm} centrando el follaje.',
      );
    } else if (optical.foliagePct > 84) {
      recommendations.add(
        '↔️ Toma demasiado cerrada (${optical.foliagePct.toStringAsFixed(0)}%): aléjate ~15 cm para no recortar hojas periféricas.',
      );
    } else if (optical.edgeClippingRatio > 0.42) {
      recommendations.add(
        '🎯 Parte del follaje toca los bordes: centra la planta dentro de la guía antes de capturar.',
      );
    }

    // 4. Evaluación de nitidez y enfoque
    if (optical.sharpnessScore < 42) {
      recommendations.add(
        '💧 Ligero desenfoque detectado: estabiliza el pulso y toca sobre las hojas en pantalla para enfocar.',
      );
    }

    // 5. Evaluación de iluminación / contraluz
    if (optical.avgLuminance < 55) {
      recommendations.add(
        '💡 Imagen subexpuesta (oscura): procura luz natural difusa evitando proyectar tu sombra sobre la planta.',
      );
    } else if (optical.overexposedRatio > 0.22) {
      recommendations.add(
        '☀️ Contraluz o reflejo intenso detectado: cambia ligeramente de posición para que el sol quede detrás de ti.',
      );
    }

    if (recommendations.isEmpty) {
      recommendations.add(
        '✅ Inclinación (${pitch.toStringAsFixed(0)}°), nivelación e iluminación óptimas para lectura precisa por IA.',
      );
    }

    final framingScore = optical.foliagePct < 8
        ? 42.0
        : optical.foliagePct > 88
            ? 68.0
            : 94.0 - (optical.edgeClippingRatio * 25.0);

    final quality = (tiltScore.clamp(25.0, 100.0) * 0.38 +
            optical.sharpnessScore * 0.24 +
            optical.exposureScore * 0.18 +
            framingScore.clamp(30.0, 100.0) * 0.20)
        .clamp(15.0, 99.0);

    return CameraCaptureAssessment(
      pitchDegrees: double.parse(pitch.toStringAsFixed(1)),
      rollDegrees: double.parse(roll.toStringAsFixed(1)),
      optimalPitchDegrees: rule.optimalPitchDeg,
      qualityScore: double.parse(quality.toStringAsFixed(1)),
      sharpnessScore: double.parse(optical.sharpnessScore.toStringAsFixed(1)),
      brightnessScore: double.parse(optical.exposureScore.toStringAsFixed(1)),
      foliageFramingPct: double.parse(optical.foliagePct.toStringAsFixed(1)),
      tiltStatus: tiltStatus,
      usedHardwareSensor: usedSensor,
      recommendations: recommendations,
    );
  }

  Future<_OpticalGeometryMetrics> _computeOpticalGeometry(
    Uint8List bytes,
  ) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        targetHeight: 120,
      );
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width;
      final h = img.height;
      img.dispose();

      if (bd == null || w < 8 || h < 8) {
        return const _OpticalGeometryMetrics();
      }

      final buf = bd.buffer.asUint8List();
      final total = w * h;

      int foliageCount = 0;
      int borderFoliage = 0;
      int upperFoliage = 0;
      int lowerFoliage = 0;
      double leftWeightedY = 0, rightWeightedY = 0;
      int leftCount = 0, rightCount = 0;

      double lumSum = 0;
      int overexposed = 0;
      double edgeEnergy = 0;
      int edgeSamples = 0;

      for (int y = 0; y < h; y++) {
        final isBorderY = y < 6 || y >= h - 6;
        for (int x = 0; x < w; x++) {
          final idx = (y * w + x) * 4;
          final r = buf[idx];
          final g = buf[idx + 1];
          final b = buf[idx + 2];

          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          lumSum += lum;
          if (lum > 242) overexposed++;

          // Detección rápida de vegetación (exceso de verde + tonos foliares cálidos)
          final exG = 2 * g - r - b;
          final isVeg =
              (exG > 18 && g > 35) || (g > r * 0.85 && r > b * 1.25 && g > 45);

          if (isVeg) {
            foliageCount++;
            if (isBorderY || x < 6 || x >= w - 6) borderFoliage++;
            if (y < h ~/ 2) {
              upperFoliage++;
            } else {
              lowerFoliage++;
            }
            if (x < w ~/ 2) {
              leftWeightedY += y;
              leftCount++;
            } else {
              rightWeightedY += y;
              rightCount++;
            }
          }

          // Energía de enfoque Sobel en región central (donde está la planta)
          if (x > w ~/ 6 &&
              x < (w * 5) ~/ 6 &&
              y > h ~/ 6 &&
              y < (h * 5) ~/ 6) {
            final idxRight = (y * w + (x + 1)) * 4;
            final idxDown = ((y + 1) * w + x) * 4;
            final lumR =
                0.299 * buf[idxRight] +
                0.587 * buf[idxRight + 1] +
                0.114 * buf[idxRight + 2];
            final lumD =
                0.299 * buf[idxDown] +
                0.587 * buf[idxDown + 1] +
                0.114 * buf[idxDown + 2];
            final gx = lumR - lum;
            final gy = lumD - lum;
            edgeEnergy += math.sqrt(gx * gx + gy * gy);
            edgeSamples++;
          }
        }
      }

      final foliagePct = (foliageCount / total) * 100.0;
      final avgLum = lumSum / total;
      final overRatio = overexposed / total;
      final meanEdge = edgeSamples > 0 ? edgeEnergy / edgeSamples : 14.0;
      final sharpness = (meanEdge * 4.4).clamp(18.0, 98.0);

      // Puntaje de exposición ideal entre 85 y 175 de luminancia media
      final lumDist = (avgLum - 128.0).abs();
      final exposureScore = (100.0 - lumDist * 0.55 - overRatio * 90.0).clamp(
        20.0,
        98.0,
      );

      // Estimación geométrica de Pitch cuando no hay acelerómetro activo:
      // En tomas cenitales el follaje se reparte simétricamente arriba/abajo;
      // en tomas frontales bajas predomina cielo/fondo arriba y maceta/base abajo.
      double estPitch = 50.0;
      if (foliageCount > 80) {
        final symmetry =
            math.min(upperFoliage, lowerFoliage) /
            math.max(1, math.max(upperFoliage, lowerFoliage));
        estPitch = (26.0 + symmetry * 46.0).clamp(18.0, 78.0);
      }

      // Estimación de inclinación lateral (Roll) por desbalance de centroide izquierdo/derecho
      double estRoll = 0.0;
      if (leftCount > 30 && rightCount > 30) {
        final leftCy = leftWeightedY / leftCount;
        final rightCy = rightWeightedY / rightCount;
        estRoll = (math.atan2(rightCy - leftCy, w * 0.5) * 180.0 / math.pi)
            .clamp(-25.0, 25.0);
      }

      final borderPixelsTotal = (w * 12) + ((h - 12) * 12);
      final edgeClip = borderPixelsTotal > 0
          ? (borderFoliage / math.max(1, foliageCount)).clamp(0.0, 1.0)
          : 0.0;

      return _OpticalGeometryMetrics(
        foliagePct: foliagePct,
        sharpnessScore: sharpness,
        exposureScore: exposureScore,
        avgLuminance: avgLum,
        overexposedRatio: overRatio,
        estimatedPitchDeg: estPitch,
        estimatedRollDeg: estRoll,
        edgeClippingRatio: edgeClip,
      );
    } catch (_) {
      return const _OpticalGeometryMetrics();
    }
  }
}

class _OpticalGeometryMetrics {
  final double foliagePct;
  final double sharpnessScore;
  final double exposureScore;
  final double avgLuminance;
  final double overexposedRatio;
  final double estimatedPitchDeg;
  final double estimatedRollDeg;
  final double edgeClippingRatio;

  const _OpticalGeometryMetrics({
    this.foliagePct = 36.0,
    this.sharpnessScore = 78.0,
    this.exposureScore = 82.0,
    this.avgLuminance = 125.0,
    this.overexposedRatio = 0.02,
    this.estimatedPitchDeg = 50.0,
    this.estimatedRollDeg = 0.0,
    this.edgeClippingRatio = 0.12,
  });
}
