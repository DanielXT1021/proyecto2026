import 'package:flutter/material.dart';

import '../../../data/models/analysis_model.dart';

/// Resumen limpio y amigable de la calidad de captura (sin jerga técnica).
class CaptureAssessmentCard extends StatelessWidget {
  final CameraCaptureAssessment assessment;
  final bool compact;

  const CaptureAssessmentCard({
    super.key,
    required this.assessment,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final good = assessment.qualityScore >= 75;
    final ok = assessment.qualityScore >= 55;
    final badgeColor = good
        ? const Color(0xFF6EE7A0)
        : ok
        ? const Color(0xFFFFB74D)
        : const Color(0xFFE87A64);

    final title = good
        ? 'Excelente captura'
        : ok
        ? 'Foto lista para analizar'
        : 'Puedes mejorar el encuadre';

    final angleOk = assessment.tiltStatus != 'needs_adjustment';
    final sharpOk = assessment.sharpnessScore >= 55;
    final lightOk = assessment.brightnessScore >= 52;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  good
                      ? Icons.check_circle_rounded
                      : Icons.photo_camera_outlined,
                  color: badgeColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${assessment.qualityScore.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _CheckPill('Ángulo', angleOk),
                _CheckPill('Enfoque', sharpOk),
                _CheckPill('Luz', lightOk),
              ],
            ),
            if (!compact && assessment.recommendations.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                assessment.recommendations.first,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckPill extends StatelessWidget {
  final String label;
  final bool ok;

  const _CheckPill(this.label, this.ok);

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF6EE7A0) : const Color(0xFFFFB74D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_rounded : Icons.info_outline_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
