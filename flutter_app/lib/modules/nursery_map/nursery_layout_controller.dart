import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Tipos visuales de sector que el usuario puede agregar libremente a su terreno.
enum NurseryZoneType {
  invernadero,
  exterior,
  semillero,
  sombra,
  riego;

  String get label => switch (this) {
    NurseryZoneType.invernadero => 'Invernadero',
    NurseryZoneType.exterior => 'Exterior / Sol',
    NurseryZoneType.semillero => 'Semillero',
    NurseryZoneType.sombra => 'Malla Sombra',
    NurseryZoneType.riego => 'Sector Riego',
  };

  IconData get icon => switch (this) {
    NurseryZoneType.invernadero => Icons.house_siding_rounded,
    NurseryZoneType.exterior => Icons.wb_sunny_outlined,
    NurseryZoneType.semillero => Icons.spa_outlined,
    NurseryZoneType.sombra => Icons.park_outlined,
    NurseryZoneType.riego => Icons.water_drop_outlined,
  };

  Color get color => switch (this) {
    NurseryZoneType.invernadero => const Color(0xFF2E7D32),
    NurseryZoneType.exterior => const Color(0xFF7CB342),
    NurseryZoneType.semillero => const Color(0xFF5C6BC0),
    NurseryZoneType.sombra => const Color(0xFF00897B),
    NurseryZoneType.riego => const Color(0xFF0288D1),
  };
}

class CustomNurseryZone {
  final String id;
  final String name;
  final NurseryZoneType type;

  /// Posición y tamaño normalizados en el terreno [0.0 .. 1.0].
  final double x;
  final double y;
  final double width;
  final double height;

  const CustomNurseryZone({
    required this.id,
    required this.name,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  Rect get normalizedRect => Rect.fromLTWH(x, y, width, height);

  CustomNurseryZone copyWith({
    String? name,
    NurseryZoneType? type,
    double? x,
    double? y,
    double? width,
    double? height,
  }) => CustomNurseryZone(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  factory CustomNurseryZone.fromJson(Map<String, dynamic> json) =>
      CustomNurseryZone(
        id: json['id'] as String,
        name: json['name'] as String,
        type: NurseryZoneType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => NurseryZoneType.invernadero,
        ),
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
      );
}

/// Controlador persistente del terreno personalizable del usuario.
/// No impone ninguna distribución fija: el usuario crea, mueve, redimensiona
/// y nombra sus propios sectores como realmente es su vivero.
class NurseryLayoutController extends ChangeNotifier {
  static final NurseryLayoutController instance = NurseryLayoutController._();
  NurseryLayoutController._();

  static const _kZonesKey = 'nursery.custom_zones_v1';
  final _uuid = const Uuid();
  SharedPreferences? _prefs;
  final List<CustomNurseryZone> _zones = [];

  List<CustomNurseryZone> get zones => List.unmodifiable(_zones);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_kZonesKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        _zones
          ..clear()
          ..addAll(
            list.map(
              (e) => CustomNurseryZone.fromJson(e as Map<String, dynamic>),
            ),
          );
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _save() async {
    await _prefs?.setString(
      _kZonesKey,
      jsonEncode(_zones.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addZone({
    required String name,
    required NurseryZoneType type,
    double width = 0.36,
    double height = 0.32,
  }) async {
    // Ubicar la nueva zona en un punto visible ligeramente desplazado
    final idx = _zones.length;
    final x = (0.06 + (idx % 2) * 0.48).clamp(0.04, 0.96 - width);
    final y = (0.08 + ((idx ~/ 2) % 2) * 0.44).clamp(0.06, 0.94 - height);

    _zones.add(
      CustomNurseryZone(
        id: _uuid.v4(),
        name: name.trim(),
        type: type,
        x: x,
        y: y,
        width: width,
        height: height,
      ),
    );
    notifyListeners();
    await _save();
  }

  Future<void> updateZone(
    String id, {
    String? name,
    NurseryZoneType? type,
    double? x,
    double? y,
    double? width,
    double? height,
    bool persist = true,
  }) async {
    final idx = _zones.indexWhere((z) => z.id == id);
    if (idx == -1) return;
    final current = _zones[idx];
    final nextW = (width ?? current.width).clamp(0.18, 0.88);
    final nextH = (height ?? current.height).clamp(0.16, 0.84);
    final nextX = (x ?? current.x).clamp(0.02, 0.98 - nextW);
    final nextY = (y ?? current.y).clamp(0.02, 0.98 - nextH);

    _zones[idx] = current.copyWith(
      name: name,
      type: type,
      x: nextX,
      y: nextY,
      width: nextW,
      height: nextH,
    );
    notifyListeners();
    if (persist) await _save();
  }

  Future<void> persistNow() => _save();

  Future<void> removeZone(String id) async {
    _zones.removeWhere((z) => z.id == id);
    notifyListeners();
    await _save();
  }

  String zoneLabelFor(double nx, double ny) {
    final pt = Offset(nx.clamp(0.0, 1.0), ny.clamp(0.0, 1.0));
    for (final z in _zones.reversed) {
      if (z.normalizedRect.contains(pt)) {
        return z.name;
      }
    }
    return 'Mi Terreno';
  }
}
