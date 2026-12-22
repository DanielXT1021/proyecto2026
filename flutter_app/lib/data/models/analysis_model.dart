// Modelos de dominio y serialización completa (JSON + copia inmutable)
// para análisis fitosanitarios, evaluación de inclinación/captura y riego.

class CameraCaptureAssessment {
  /// Ángulo vertical estimado o medido (0° frontal, 90° cenital).
  final double pitchDegrees;

  /// Inclinación lateral del horizonte en grados (ideal: cercano a 0°).
  final double rollDegrees;

  /// Ángulo óptimo recomendado según la especie.
  final double optimalPitchDegrees;

  /// Puntaje global de idoneidad de la captura (0-100).
  final double qualityScore;

  /// Nitidez estimada (0-100).
  final double sharpnessScore;

  /// Exposición lumínica estimada (0-100, donde ~60-85 es ideal).
  final double brightnessScore;

  /// Porcentaje estimado de vegetación en el encuadre (0-100).
  final double foliageFramingPct;

  /// Estado resumido de inclinación: `optimal`, `acceptable`, `needs_adjustment`.
  final String tiltStatus;

  /// Indica si el ángulo vino de sensores físicos en tiempo real o inferencia geométrica.
  final bool usedHardwareSensor;

  /// Recomendaciones específicas sobre cómo inclinar y encuadrar la cámara.
  final List<String> recommendations;

  const CameraCaptureAssessment({
    required this.pitchDegrees,
    required this.rollDegrees,
    required this.optimalPitchDegrees,
    required this.qualityScore,
    required this.sharpnessScore,
    required this.brightnessScore,
    required this.foliageFramingPct,
    required this.tiltStatus,
    this.usedHardwareSensor = false,
    this.recommendations = const [],
  });

  bool get isOptimal => tiltStatus == 'optimal' && qualityScore >= 72;

  Map<String, dynamic> toJson() => {
    'pitch_degrees': pitchDegrees,
    'roll_degrees': rollDegrees,
    'optimal_pitch_degrees': optimalPitchDegrees,
    'quality_score': qualityScore,
    'sharpness_score': sharpnessScore,
    'brightness_score': brightnessScore,
    'foliage_framing_pct': foliageFramingPct,
    'tilt_status': tiltStatus,
    'used_hardware_sensor': usedHardwareSensor,
    'recommendations': recommendations,
  };

  factory CameraCaptureAssessment.fromJson(Map<String, dynamic> json) =>
      CameraCaptureAssessment(
        pitchDegrees: (json['pitch_degrees'] as num?)?.toDouble() ?? 45.0,
        rollDegrees: (json['roll_degrees'] as num?)?.toDouble() ?? 0.0,
        optimalPitchDegrees:
            (json['optimal_pitch_degrees'] as num?)?.toDouble() ?? 50.0,
        qualityScore: (json['quality_score'] as num?)?.toDouble() ?? 80.0,
        sharpnessScore: (json['sharpness_score'] as num?)?.toDouble() ?? 80.0,
        brightnessScore: (json['brightness_score'] as num?)?.toDouble() ?? 75.0,
        foliageFramingPct:
            (json['foliage_framing_pct'] as num?)?.toDouble() ?? 35.0,
        tiltStatus: json['tilt_status'] as String? ?? 'acceptable',
        usedHardwareSensor: json['used_hardware_sensor'] as bool? ?? false,
        recommendations: json['recommendations'] != null
            ? List<String>.from(json['recommendations'] as List)
            : const [],
      );
}

class WateringRecommendation {
  final int id;
  final int waterAmountMl;
  final double frequencyDays;
  final DateTime nextWatering;
  final String urgency;
  final List<String> actions;
  final List<String> careTips;
  final DateTime createdAt;
  final bool isCompleted;
  final DateTime? completedAt;

  const WateringRecommendation({
    required this.id,
    required this.waterAmountMl,
    required this.frequencyDays,
    required this.nextWatering,
    required this.urgency,
    required this.actions,
    required this.careTips,
    required this.createdAt,
    this.isCompleted = false,
    this.completedAt,
  });

  WateringRecommendation copyWith({
    bool? isCompleted,
    DateTime? completedAt,
  }) => WateringRecommendation(
    id: id,
    waterAmountMl: waterAmountMl,
    frequencyDays: frequencyDays,
    nextWatering: nextWatering,
    urgency: urgency,
    actions: actions,
    careTips: careTips,
    createdAt: createdAt,
    isCompleted: isCompleted ?? this.isCompleted,
    completedAt: completedAt ?? this.completedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'water_amount_ml': waterAmountMl,
    'frequency_days': frequencyDays,
    'next_watering': nextWatering.toIso8601String(),
    'urgency': urgency,
    'actions': actions,
    'care_tips': careTips,
    'created_at': createdAt.toIso8601String(),
    'is_completed': isCompleted,
    if (completedAt != null) 'completed_at': completedAt!.toIso8601String(),
  };

  factory WateringRecommendation.fromJson(Map<String, dynamic> json) =>
      WateringRecommendation(
        id: (json['id'] as num?)?.toInt() ?? 0,
        waterAmountMl: (json['water_amount_ml'] as num?)?.toInt() ?? 250,
        frequencyDays: (json['frequency_days'] as num?)?.toDouble() ?? 2.0,
        nextWatering: json['next_watering'] != null
            ? DateTime.parse(json['next_watering'] as String)
            : DateTime.now().add(const Duration(days: 2)),
        urgency: json['urgency'] as String? ?? 'normal',
        actions: json['actions'] != null
            ? List<String>.from(json['actions'] as List)
            : const [],
        careTips: json['care_tips'] != null
            ? List<String>.from(json['care_tips'] as List)
            : const [],
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : DateTime.now(),
        isCompleted: json['is_completed'] as bool? ?? false,
        completedAt: json['completed_at'] != null
            ? DateTime.tryParse(json['completed_at'] as String)
            : null,
      );
}

class PlantAnalysis {
  final int id;
  final int imageId;
  final double healthScore;
  final String healthStatus;
  final String growthStage;
  final double greenCoverage;
  final double yellowCoverage;
  final double brownCoverage;
  final int estimatedLeafCount;
  final double hydricStressProbability;
  final double vigorIndex;
  final List<String> notes;
  final DateTime analyzedAt;
  final WateringRecommendation? recommendation;

  // Resultados de clasificación neuronal MobileNetV3-Small (estrés hídrico + especie)
  final String? detectedSpecies;
  final double? speciesConfidence;
  final String? stressClass;
  final String? stressLevel;
  final double? stressConfidence;
  final String? farmosLogId;

  // Metadatos modulares de transferencia e inferencia offline/online
  final String modelSource;
  final bool isPendingSync;
  final CameraCaptureAssessment? captureAssessment;
  final int? plantId;
  final String? plantName;
  final String? species;

  const PlantAnalysis({
    required this.id,
    required this.imageId,
    required this.healthScore,
    required this.healthStatus,
    required this.growthStage,
    required this.greenCoverage,
    required this.yellowCoverage,
    required this.brownCoverage,
    required this.estimatedLeafCount,
    required this.hydricStressProbability,
    required this.vigorIndex,
    required this.notes,
    required this.analyzedAt,
    this.recommendation,
    this.detectedSpecies,
    this.speciesConfidence,
    this.stressClass,
    this.stressLevel,
    this.stressConfidence,
    this.farmosLogId,
    this.modelSource = 'mobilenetv3-small+yolov8n-seg',
    this.isPendingSync = false,
    this.captureAssessment,
    this.plantId,
    this.plantName,
    this.species,
  });

  PlantAnalysis copyWith({
    WateringRecommendation? recommendation,
    String? detectedSpecies,
    double? speciesConfidence,
    String? stressClass,
    String? stressLevel,
    double? stressConfidence,
    String? farmosLogId,
    String? modelSource,
    bool? isPendingSync,
    CameraCaptureAssessment? captureAssessment,
    int? plantId,
    String? plantName,
    String? species,
  }) => PlantAnalysis(
    id: id,
    imageId: imageId,
    healthScore: healthScore,
    healthStatus: healthStatus,
    growthStage: growthStage,
    greenCoverage: greenCoverage,
    yellowCoverage: yellowCoverage,
    brownCoverage: brownCoverage,
    estimatedLeafCount: estimatedLeafCount,
    hydricStressProbability: hydricStressProbability,
    vigorIndex: vigorIndex,
    notes: notes,
    analyzedAt: analyzedAt,
    recommendation: recommendation ?? this.recommendation,
    detectedSpecies: detectedSpecies ?? this.detectedSpecies,
    speciesConfidence: speciesConfidence ?? this.speciesConfidence,
    stressClass: stressClass ?? this.stressClass,
    stressLevel: stressLevel ?? this.stressLevel,
    stressConfidence: stressConfidence ?? this.stressConfidence,
    farmosLogId: farmosLogId ?? this.farmosLogId,
    modelSource: modelSource ?? this.modelSource,
    isPendingSync: isPendingSync ?? this.isPendingSync,
    captureAssessment: captureAssessment ?? this.captureAssessment,
    plantId: plantId ?? this.plantId,
    plantName: plantName ?? this.plantName,
    species: species ?? this.species,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'image_id': imageId,
    'health_score': healthScore,
    'health_status': healthStatus,
    'growth_stage': growthStage,
    'green_coverage': greenCoverage,
    'yellow_coverage': yellowCoverage,
    'brown_coverage': brownCoverage,
    'estimated_leaf_count': estimatedLeafCount,
    'hydric_stress_probability': hydricStressProbability,
    'vigor_index': vigorIndex,
    'notes': notes,
    'analyzed_at': analyzedAt.toIso8601String(),
    if (recommendation != null) 'recommendation': recommendation!.toJson(),
    if (detectedSpecies != null) 'detected_species': detectedSpecies,
    if (speciesConfidence != null) 'species_confidence': speciesConfidence,
    if (stressClass != null) 'stress_class': stressClass,
    if (stressLevel != null) 'stress_level': stressLevel,
    if (stressConfidence != null) 'stress_confidence': stressConfidence,
    if (farmosLogId != null) 'farmos_log_id': farmosLogId,
    'model_source': modelSource,
    'is_pending_sync': isPendingSync,
    if (captureAssessment != null)
      'capture_assessment': captureAssessment!.toJson(),
    if (plantId != null) 'plant_id': plantId,
    if (plantName != null) 'plant_name': plantName,
    if (species != null) 'species': species,
  };

  factory PlantAnalysis.fromJson(Map<String, dynamic> json) => PlantAnalysis(
    id: (json['id'] as num?)?.toInt() ?? 0,
    imageId: (json['image_id'] as num?)?.toInt() ?? 0,
    healthScore: (json['health_score'] as num?)?.toDouble() ?? 0.0,
    healthStatus: json['health_status'] as String? ?? 'moderate',
    growthStage: json['growth_stage'] as String? ?? 'growing',
    greenCoverage: (json['green_coverage'] as num?)?.toDouble() ?? 0.0,
    yellowCoverage: (json['yellow_coverage'] as num?)?.toDouble() ?? 0.0,
    brownCoverage: (json['brown_coverage'] as num?)?.toDouble() ?? 0.0,
    estimatedLeafCount: (json['estimated_leaf_count'] as num?)?.toInt() ?? 0,
    hydricStressProbability:
        (json['hydric_stress_probability'] as num?)?.toDouble() ?? 0.0,
    vigorIndex: (json['vigor_index'] as num?)?.toDouble() ?? 0.0,
    notes: json['notes'] != null
        ? List<String>.from(json['notes'] as List)
        : const [],
    analyzedAt: json['analyzed_at'] != null
        ? DateTime.parse(json['analyzed_at'] as String)
        : DateTime.now(),
    recommendation: json['recommendation'] != null
        ? WateringRecommendation.fromJson(
            json['recommendation'] as Map<String, dynamic>,
          )
        : null,
    detectedSpecies: json['detected_species'] as String?,
    speciesConfidence: (json['species_confidence'] as num?)?.toDouble(),
    stressClass: json['stress_class'] as String?,
    stressLevel: json['stress_level'] as String?,
    stressConfidence: (json['stress_confidence'] as num?)?.toDouble(),
    farmosLogId: json['farmos_log_id'] as String?,
    modelSource: json['model_source'] as String? ?? 'mobilenetv3-small+yolov8n-seg',
    isPendingSync: json['is_pending_sync'] as bool? ?? false,
    captureAssessment: json['capture_assessment'] != null
        ? CameraCaptureAssessment.fromJson(
            json['capture_assessment'] as Map<String, dynamic>,
          )
        : null,
    plantId: (json['plant_id'] as num?)?.toInt(),
    plantName: json['plant_name'] as String?,
    species: json['species'] as String?,
  );
}
