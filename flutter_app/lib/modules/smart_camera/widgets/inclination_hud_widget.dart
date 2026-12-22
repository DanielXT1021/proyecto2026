import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../sensors/tilt_sensor_bridge.dart';

/// Visor HUD interactivo de inclinación y nivelación de cámara.
/// Envuelto en [RepaintBoundary] para mantener 60/120 FPS sin reconstruir el árbol padre.
class InclinationHudWidget extends StatelessWidget {
  final String species;
  final DeviceTiltReading reading;
  final ValueChanged<DeviceTiltReading>? onManualSimulate;

  const InclinationHudWidget({
    super.key,
    required this.species,
    required this.reading,
    this.onManualSimulate,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rule = AppConfig.tiltRuleForSpecies(species);
    final pitch = reading.pitchDegrees;
    final roll = reading.rollDegrees;

    final pitchOk = pitch >= rule.minPitchDeg && pitch <= rule.maxPitchDeg;
    final rollOk = roll.abs() <= AppConfig.maxAllowedRollDegrees;
    final allGood = pitchOk && rollOk;

    final statusColor = allGood
        ? const Color(0xFF2E7D32)
        : (pitch < rule.minPitchDeg - 12 ||
              pitch > rule.maxPitchDeg + 12 ||
              roll.abs() > 14)
        ? const Color(0xFFE65100)
        : const Color(0xFFF57F17);

    String liveAdvice;
    if (!rollOk) {
      liveAdvice = roll > 0
          ? 'Nivela el teléfono girándolo levemente a la izquierda (${roll.abs().toStringAsFixed(0)}°)'
          : 'Nivela el teléfono girándolo levemente a la derecha (${roll.abs().toStringAsFixed(0)}°)';
    } else if (pitch < rule.minPitchDeg) {
      liveAdvice =
          'Sube e inclina la cámara hacia abajo (+${(rule.optimalPitchDeg - pitch).round()}° hacia el rango ${rule.minPitchDeg.toInt()}°-${rule.maxPitchDeg.toInt()}°)';
    } else if (pitch > rule.maxPitchDeg) {
      liveAdvice =
          'Baja un poco la toma (-${(pitch - rule.optimalPitchDeg).round()}° hacia ${rule.optimalPitchDeg.toInt()}°) para no aplanar el follaje';
    } else {
      liveAdvice =
          '¡Ángulo ideal para ${AppConfig.speciesLabels[species] ?? species}! Mantén distancia de ${rule.recommendedDistanceCm}.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.explore_outlined, color: statusColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Asistente de Inclinación Inteligente',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        reading.hasHardwareSensor
                            ? 'Sensor físico en vivo activo'
                            : 'Guía interactiva de ángulo (sin giroscopio detectado)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    allGood ? 'ÓPTIMO' : 'AJUSTAR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Visor gráfico nivelador de alto rendimiento
            RepaintBoundary(
              child: Container(
                height: 152,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF101D15), Color(0xFF1A2F23)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: CustomPaint(
                  painter: _HorizonSpiritPainter(
                    pitch: pitch,
                    roll: roll,
                    minPitch: rule.minPitchDeg,
                    optimalPitch: rule.optimalPitchDeg,
                    maxPitch: rule.maxPitchDeg,
                    statusColor: statusColor,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _HudMetricPill(
                              label: 'Inclinación',
                              value: '${pitch.toStringAsFixed(0)}°',
                              sub:
                                  'Meta ${rule.minPitchDeg.toInt()}°-${rule.maxPitchDeg.toInt()}°',
                            ),
                            _HudMetricPill(
                              label: 'Horizonte',
                              value: '${roll.toStringAsFixed(1)}°',
                              sub: 'Meta 0° ±8°',
                            ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Distancia: ${rule.recommendedDistanceCm}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              rule.guidanceTitle,
                              style: const TextStyle(
                                color: Color(0xFFA5D6A7),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Mensaje de recomendación dinámica
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: statusColor.withValues(alpha: 0.30)),
              ),
              child: Row(
                children: [
                  Icon(
                    allGood
                        ? Icons.check_circle_rounded
                        : Icons.screen_rotation_alt_rounded,
                    color: statusColor,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      liveAdvice,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Si el dispositivo no expone acelerómetro (ej. prueba PWA en escritorio),
            // permite previsualizar y calibrar el ángulo objetivo interactivamente.
            if (!reading.hasHardwareSensor && onManualSimulate != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Calibrar ángulo (${pitch.toStringAsFixed(0)}°):',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  Expanded(
                    child: Slider(
                      value: pitch.clamp(0.0, 90.0),
                      min: 0,
                      max: 90,
                      divisions: 18,
                      label: '${pitch.round()}°',
                      onChanged: (val) => onManualSimulate!(
                        DeviceTiltReading(
                          pitchDegrees: val,
                          rollDegrees: reading.rollDegrees,
                          hasHardwareSensor: false,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HudMetricPill extends StatelessWidget {
  final String label;
  final String value;
  final String sub;

  const _HudMetricPill({
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.40),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: $value',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _HorizonSpiritPainter extends CustomPainter {
  final double pitch;
  final double roll;
  final double minPitch;
  final double optimalPitch;
  final double maxPitch;
  final Color statusColor;

  const _HorizonSpiritPainter({
    required this.pitch,
    required this.roll,
    required this.minPitch,
    required this.optimalPitch,
    required this.maxPitch,
    required this.statusColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 4);
    final guidePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Retícula central de encuadre
    canvas.drawCircle(center, 34, guidePaint);
    canvas.drawLine(
      Offset(center.dx - 55, center.dy),
      Offset(center.dx + 55, center.dy),
      guidePaint,
    );

    // Banda verde de rango óptimo vertical
    const scaleY = 0.72;
    final topBand = center.dy - (maxPitch - optimalPitch) * scaleY;
    final bottomBand = center.dy + (optimalPitch - minPitch) * scaleY;
    final zoneRect = Rect.fromLTRB(
      center.dx - 44,
      topBand,
      center.dx + 44,
      bottomBand,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(zoneRect, const Radius.circular(8)),
      Paint()..color = const Color(0xFF4CAF50).withValues(alpha: 0.16),
    );

    // Línea de horizonte rotada según Roll y desplazada según diferencia de Pitch
    final dy = ((optimalPitch - pitch) * scaleY).clamp(-42.0, 42.0);
    final bubbleCenter = Offset(center.dx, center.dy + dy);

    canvas.save();
    canvas.translate(bubbleCenter.dx, bubbleCenter.dy);
    canvas.rotate(roll * math.pi / 180.0);

    final horizonPaint = Paint()
      ..color = statusColor
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(const Offset(-46, 0), const Offset(-12, 0), horizonPaint);
    canvas.drawLine(const Offset(12, 0), const Offset(46, 0), horizonPaint);
    canvas.drawCircle(
      Offset.zero,
      8,
      Paint()..color = statusColor.withValues(alpha: 0.90),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HorizonSpiritPainter old) =>
      old.pitch != pitch ||
      old.roll != roll ||
      old.optimalPitch != optimalPitch ||
      old.statusColor != statusColor;
}
