import 'analysis_model.dart';

class PlantImage {
  final int id;
  final String imageFilename;
  final String? imageUrl;
  final DateTime capturedAt;
  final String source;
  final PlantAnalysis? analysis;
  final String? localImageKey;
  final bool isPendingSync;

  const PlantImage({
    required this.id,
    required this.imageFilename,
    this.imageUrl,
    required this.capturedAt,
    required this.source,
    this.analysis,
    this.localImageKey,
    this.isPendingSync = false,
  });

  /// Ruta relativa del servidor para cargar la imagen (`/uploads/...`).
  String get resolvedImagePath {
    if (imageUrl != null && imageUrl!.isNotEmpty) return imageUrl!;
    if (imageFilename.isEmpty) return '';
    return '/uploads/$imageFilename';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'image_filename': imageFilename,
    if (imageUrl != null) 'image_url': imageUrl,
    'captured_at': capturedAt.toIso8601String(),
    'source': source,
    if (analysis != null) 'analysis': analysis!.toJson(),
    if (localImageKey != null) 'local_image_key': localImageKey,
    'is_pending_sync': isPendingSync,
  };

  factory PlantImage.fromJson(Map<String, dynamic> json) => PlantImage(
    id: (json['id'] as num?)?.toInt() ?? 0,
    imageFilename: json['image_filename'] as String? ?? '',
    imageUrl: json['image_url'] as String?,
    capturedAt: json['captured_at'] != null
        ? DateTime.parse(json['captured_at'] as String)
        : DateTime.now(),
    source: json['source'] as String? ?? 'mobile',
    analysis: json['analysis'] != null
        ? PlantAnalysis.fromJson(json['analysis'] as Map<String, dynamic>)
        : null,
    localImageKey: json['local_image_key'] as String?,
    isPendingSync: json['is_pending_sync'] as bool? ?? false,
  );
}

class Plant {
  /// ID numérico positivo para plantas sincronizadas; negativo para plantas creadas sin conexión.
  final int id;
  final String name;
  final String species;
  final String? description;
  final String? location;
  final double? mapX;
  final double? mapY;
  final DateTime createdAt;
  final List<PlantImage> images;
  final bool isPendingSync;
  final String? localTempId;

  const Plant({
    required this.id,
    required this.name,
    required this.species,
    this.description,
    this.location,
    this.mapX,
    this.mapY,
    required this.createdAt,
    this.images = const [],
    this.isPendingSync = false,
    this.localTempId,
  });

  Plant copyWith({
    int? id,
    String? name,
    String? species,
    String? description,
    String? location,
    double? mapX,
    double? mapY,
    List<PlantImage>? images,
    bool? isPendingSync,
    String? localTempId,
  }) => Plant(
    id: id ?? this.id,
    name: name ?? this.name,
    species: species ?? this.species,
    description: description ?? this.description,
    location: location ?? this.location,
    mapX: mapX ?? this.mapX,
    mapY: mapY ?? this.mapY,
    createdAt: createdAt,
    images: images ?? this.images,
    isPendingSync: isPendingSync ?? this.isPendingSync,
    localTempId: localTempId ?? this.localTempId,
  );

  PlantSummary toSummary() {
    double? latestScore;
    String? latestStatus;
    int pendingCount = isPendingSync ? 1 : 0;

    final sorted = [...images]
      ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    for (final img in sorted) {
      if (img.isPendingSync) pendingCount++;
      if (latestScore == null && img.analysis != null) {
        latestScore = img.analysis!.healthScore;
        latestStatus = img.analysis!.healthStatus;
      }
    }

    return PlantSummary(
      id: id,
      name: name,
      species: species,
      description: description,
      location: location,
      mapX: mapX,
      mapY: mapY,
      createdAt: createdAt,
      latestHealthScore: latestScore,
      latestHealthStatus: latestStatus,
      imageCount: images.length,
      isPendingSync: isPendingSync || pendingCount > 0,
      pendingOperationsCount: pendingCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'species': species,
    'description': description,
    'location': location,
    if (mapX != null) 'map_x': mapX,
    if (mapY != null) 'map_y': mapY,
    'created_at': createdAt.toIso8601String(),
    'images': images.map((e) => e.toJson()).toList(),
    'is_pending_sync': isPendingSync,
    if (localTempId != null) 'local_temp_id': localTempId,
  };

  factory Plant.fromJson(Map<String, dynamic> json) => Plant(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String,
    species: json['species'] as String,
    description: json['description'] as String?,
    location: json['location'] as String?,
    mapX: (json['map_x'] as num?)?.toDouble(),
    mapY: (json['map_y'] as num?)?.toDouble(),
    createdAt: DateTime.parse(json['created_at'] as String),
    images: (json['images'] as List? ?? [])
        .map((e) => PlantImage.fromJson(e as Map<String, dynamic>))
        .toList(),
    isPendingSync: json['is_pending_sync'] as bool? ?? false,
    localTempId: json['local_temp_id'] as String?,
  );
}

class PlantSummary {
  final int id;
  final String name;
  final String species;
  final String? description;
  final String? location;
  final double? mapX;
  final double? mapY;
  final DateTime createdAt;
  final double? latestHealthScore;
  final String? latestHealthStatus;
  final int imageCount;
  final bool isPendingSync;
  final int pendingOperationsCount;

  const PlantSummary({
    required this.id,
    required this.name,
    required this.species,
    this.description,
    this.location,
    this.mapX,
    this.mapY,
    required this.createdAt,
    this.latestHealthScore,
    this.latestHealthStatus,
    required this.imageCount,
    this.isPendingSync = false,
    this.pendingOperationsCount = 0,
  });

  PlantSummary copyWith({
    int? id,
    double? latestHealthScore,
    String? latestHealthStatus,
    int? imageCount,
    bool? isPendingSync,
    int? pendingOperationsCount,
  }) => PlantSummary(
    id: id ?? this.id,
    name: name,
    species: species,
    description: description,
    location: location,
    mapX: mapX,
    mapY: mapY,
    createdAt: createdAt,
    latestHealthScore: latestHealthScore ?? this.latestHealthScore,
    latestHealthStatus: latestHealthStatus ?? this.latestHealthStatus,
    imageCount: imageCount ?? this.imageCount,
    isPendingSync: isPendingSync ?? this.isPendingSync,
    pendingOperationsCount:
        pendingOperationsCount ?? this.pendingOperationsCount,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'species': species,
    'description': description,
    'location': location,
    if (mapX != null) 'map_x': mapX,
    if (mapY != null) 'map_y': mapY,
    'created_at': createdAt.toIso8601String(),
    'latest_health_score': latestHealthScore,
    'latest_health_status': latestHealthStatus,
    'image_count': imageCount,
    'is_pending_sync': isPendingSync,
    'pending_operations_count': pendingOperationsCount,
  };

  factory PlantSummary.fromJson(Map<String, dynamic> json) => PlantSummary(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String,
    species: json['species'] as String,
    description: json['description'] as String?,
    location: json['location'] as String?,
    mapX: (json['map_x'] as num?)?.toDouble(),
    mapY: (json['map_y'] as num?)?.toDouble(),
    createdAt: DateTime.parse(json['created_at'] as String),
    latestHealthScore: json['latest_health_score'] != null
        ? (json['latest_health_score'] as num).toDouble()
        : null,
    latestHealthStatus: json['latest_health_status'] as String?,
    imageCount: json['image_count'] as int? ?? 0,
    isPendingSync: json['is_pending_sync'] as bool? ?? false,
    pendingOperationsCount: json['pending_operations_count'] as int? ?? 0,
  );
}
