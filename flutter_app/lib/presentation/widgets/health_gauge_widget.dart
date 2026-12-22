import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class HealthGaugeWidget extends StatelessWidget {
  final double score;
  final String status;
  final double size;

  const HealthGaugeWidget({
    super.key,
    required this.score,
    required this.status,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.healthColor(status);
    final clamped = score.clamp(0.0, 100.0);

    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: clamped),
        duration: const Duration(milliseconds: 780),
        curve: Curves.easeOutCubic,
        builder: (context, animatedScore, _) {
          return SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: (animatedScore / 100).clamp(0.0, 1.0),
                    strokeWidth: size * 0.095,
                    backgroundColor: color.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      animatedScore.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: size * 0.27,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    Text(
                      '%',
                      style: TextStyle(
                        fontSize: size * 0.13,
                        color: color.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
