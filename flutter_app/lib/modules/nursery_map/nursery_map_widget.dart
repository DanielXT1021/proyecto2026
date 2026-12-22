import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/plant_model.dart';
import 'nursery_layout_controller.dart';

/// Mapa interactivo de vivero de nivel nativo:
/// - Soporta modo pantalla completa (`fullBleed: true`) y modo selector (`pickerMode: true`).
/// - Fondo aéreo botánico oscuro con cuadrícula de puntos.
/// - Zonas personalizables por el usuario (arrastrar, redimensionar, editar y eliminar).
/// - Pines en forma de gota (teardrop) con hoja blanca, etiqueta inferior y alerta `!`.
class NurseryMapWidget extends StatefulWidget {
  final List<PlantSummary> plants;
  final bool pickerMode;
  final bool fullBleed;
  final bool? externalEditMode;
  final int? selectedPlantId;
  final Offset? selectedPoint;
  final ValueChanged<PlantSummary>? onPlantTap;
  final void Function(double x, double y, String zoneLabel)? onSpotSelected;
  final double height;

  const NurseryMapWidget({
    super.key,
    this.plants = const [],
    this.pickerMode = false,
    this.fullBleed = false,
    this.externalEditMode,
    this.selectedPlantId,
    this.selectedPoint,
    this.onPlantTap,
    this.onSpotSelected,
    this.height = 380,
  });

  @override
  State<NurseryMapWidget> createState() => NurseryMapWidgetState();
}

class NurseryMapWidgetState extends State<NurseryMapWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  final TransformationController _transformCtrl = TransformationController();
  final _layout = NurseryLayoutController.instance;

  bool _internalEditMode = false;
  int _dropCounter = 0;

  bool get _isEditing => widget.externalEditMode ?? _internalEditMode;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _transformCtrl.dispose();
    super.dispose();
  }

  void resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  Future<void> openAddZoneDialog({CustomNurseryZone? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    NurseryZoneType selectedType =
        existing?.type ?? NurseryZoneType.invernadero;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Agregar zona' : 'Editar zona'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del sector',
                    hintText: 'Ej: Lavanda, Invernadero 1, Patio',
                    prefixIcon: Icon(Icons.edit_location_alt_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tipo de zona',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: NurseryZoneType.values.map((t) {
                    final active = selectedType == t;
                    return ChoiceChip(
                      avatar: Icon(t.icon, size: 16, color: t.color),
                      label: Text(t.label),
                      selected: active,
                      selectedColor: t.color.withValues(alpha: 0.25),
                      onSelected: (_) => setDialogState(() => selectedType = t),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  _layout.removeZone(existing.id);
                  Navigator.pop(dialogCtx);
                },
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('Eliminar'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                if (cleanName.isEmpty) return;
                if (existing == null) {
                  _layout.addZone(name: cleanName, type: selectedType);
                  if (widget.externalEditMode == null) {
                    setState(() => _internalEditMode = true);
                  }
                } else {
                  _layout.updateZone(
                    existing.id,
                    name: cleanName,
                    type: selectedType,
                  );
                }
                Navigator.pop(dialogCtx);
              },
              child: Text(existing == null ? 'Agregar' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
  }

  Offset _positionForPlant(PlantSummary plant) {
    if (plant.mapX != null && plant.mapY != null) {
      return Offset(
        plant.mapX!.clamp(0.0, 1.0),
        plant.mapY!.clamp(0.0, 1.0),
      );
    }
    final hash = (plant.id * 41 + plant.name.hashCode).abs();
    final rx = ((hash % 64) + 18) / 100.0;
    final ry = (((hash ~/ 11) % 36) + 26) / 100.0;
    return Offset(rx, ry);
  }

  Color _pinColor(String? status) => switch (status) {
        'critical' => const Color(0xFFE0634F),
        'stressed' => const Color(0xFFE88B4D),
        'moderate' => const Color(0xFFE6B84C),
        _ => const Color(0xFF62C370),
      };

  void _handleTapUp(TapUpDetails details, Size mapSize) {
    if (_isEditing || widget.onSpotSelected == null) return;
    final nx = (details.localPosition.dx / mapSize.width).clamp(0.06, 0.94);
    final ny = (details.localPosition.dy / mapSize.height).clamp(0.10, 0.90);
    final zone = _layout.zoneLabelFor(nx, ny);
    setState(() => _dropCounter++);
    widget.onSpotSelected!(nx, ny, zone);
  }

  Widget _buildMapCanvas(BuildContext context, List<CustomNurseryZone> zones) {
    final cs = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final mapSize = widget.fullBleed
            ? Size(constraints.maxWidth, constraints.maxHeight)
            : Size(
                math.min(constraints.maxWidth, constraints.maxHeight * .85),
                math.min(constraints.maxWidth, constraints.maxHeight * .85) /
                    .85,
              );

        return Center(
            child: SizedBox(
                width: mapSize.width,
                height: mapSize.height,
                child: InteractiveViewer(
                  transformationController: _transformCtrl,
                  panEnabled: !_isEditing && !widget.pickerMode,
                  scaleEnabled: !_isEditing && !widget.pickerMode,
                  minScale: 1.0,
                  maxScale: 2.8,
                  boundaryMargin: const EdgeInsets.all(24),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => _handleTapUp(d, mapSize),
                    child: SizedBox(
                      width: mapSize.width,
                      height: mapSize.height,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // 1. Textura aérea botánica oscura
                          Positioned.fill(
                            child: Image.asset(
                              'assets/images/nursery_terrain_bg.jpg',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF101B17),
                                      Color(0xFF1A2821)
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // 2. Viñeta y cuadrícula de puntos sutil
                          Positioned.fill(
                            child:
                                CustomPaint(painter: _DotGridOverlayPainter()),
                          ),

                          // 3. Zonas personalizadas por el usuario
                          ...zones.map((z) {
                            final left = z.x * mapSize.width;
                            final top = z.y * mapSize.height;
                            final width = z.width * mapSize.width;
                            final height = z.height * mapSize.height;

                            return Positioned(
                              left: left,
                              top: top,
                              width: width,
                              height: height,
                              child: GestureDetector(
                                onPanUpdate: _isEditing
                                    ? (details) {
                                        final dx =
                                            details.delta.dx / mapSize.width;
                                        final dy =
                                            details.delta.dy / mapSize.height;
                                        _layout.updateZone(
                                          z.id,
                                          x: z.x + dx,
                                          y: z.y + dy,
                                          persist: false,
                                        );
                                      }
                                    : null,
                                onPanEnd: _isEditing
                                    ? (_) => _layout.persistNow()
                                    : null,
                                onTap: _isEditing
                                    ? () => openAddZoneDialog(existing: z)
                                    : null,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  decoration: BoxDecoration(
                                    color: z.type.color.withValues(alpha: 0.13),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: z.type.color.withValues(
                                        alpha: _isEditing ? 0.92 : 0.52,
                                      ),
                                      width: _isEditing ? 2.0 : 1.25,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Stack(
                                      children: [
                                        // Surcos de cultivo sutiles dentro de la zona
                                        Positioned.fill(
                                          child: CustomPaint(
                                            painter: _CropRowsPainter(
                                              color: z.type.color,
                                            ),
                                          ),
                                        ),

                                        // Nombre de la zona (píldora compacta)
                                        Positioned(
                                          left: 8,
                                          top: 8,
                                          right: _isEditing ? 32 : 8,
                                          child: Align(
                                            alignment: Alignment.topLeft,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(
                                                  0xFF0E1A13,
                                                ).withValues(alpha: 0.88),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: z.type.color
                                                      .withValues(alpha: 0.45),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    z.type.icon,
                                                    size: 12,
                                                    color: z.type.color,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      z.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),

                                        if (_isEditing)
                                          Positioned(
                                            right: 4,
                                            top: 4,
                                            child: InkWell(
                                              onTap: () => openAddZoneDialog(
                                                  existing: z),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.all(5),
                                                decoration: BoxDecoration(
                                                  color: z.type.color,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.edit,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),

                                        if (_isEditing)
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: GestureDetector(
                                              onPanUpdate: (details) {
                                                final dw = details.delta.dx /
                                                    mapSize.width;
                                                final dh = details.delta.dy /
                                                    mapSize.height;
                                                _layout.updateZone(
                                                  z.id,
                                                  width: z.width + dw,
                                                  height: z.height + dh,
                                                  persist: false,
                                                );
                                              },
                                              onPanEnd: (_) =>
                                                  _layout.persistNow(),
                                              child: Container(
                                                width: 26,
                                                height: 26,
                                                decoration: BoxDecoration(
                                                  color: z.type.color,
                                                  borderRadius:
                                                      const BorderRadius.only(
                                                    topLeft:
                                                        Radius.circular(10),
                                                    bottomRight:
                                                        Radius.circular(14),
                                                  ),
                                                ),
                                                child: const Icon(
                                                  Icons.open_in_full,
                                                  size: 13,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),

                          // 4. Pines en forma de gota (teardrop) de cada planta
                          if (!_isEditing)
                            ...widget.plants.map((plant) {
                              final pos = _positionForPlant(plant);
                              final x = pos.dx * mapSize.width;
                              final y = pos.dy * mapSize.height;
                              final color = _pinColor(plant.latestHealthStatus);
                              final isCritical =
                                  plant.latestHealthStatus == 'critical' ||
                                      plant.latestHealthStatus == 'stressed';
                              final isSelected =
                                  widget.selectedPlantId == plant.id;

                              return Positioned(
                                left: x - 44,
                                top: y - 44,
                                width: 88,
                                child: Opacity(
                                  opacity: widget.pickerMode ? 0.65 : 1.0,
                                  child: _TeardropPlantPin(
                                    label: plant.name,
                                    color: color,
                                    isCritical: isCritical,
                                    isSelected: isSelected,
                                    compact: widget.pickerMode,
                                    pulse: _pulseCtrl,
                                    onTap: widget.pickerMode
                                        ? null
                                        : () => widget.onPlantTap?.call(plant),
                                  ),
                                ),
                              );
                            }),

                          // 5. Pin de nueva ubicación con rebote elástico
                          if (!_isEditing && widget.selectedPoint != null)
                            Positioned(
                              left:
                                  widget.selectedPoint!.dx * mapSize.width - 22,
                              top: widget.selectedPoint!.dy * mapSize.height -
                                  44,
                              child: IgnorePointer(
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey('drop_$_dropCounter'),
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 520),
                                  curve: Curves.elasticOut,
                                  builder: (_, value, child) =>
                                      Transform.translate(
                                    offset: Offset(0, -18 * (1 - value)),
                                    child: Transform.scale(
                                      scale: 0.4 + 0.6 * value,
                                      child: child,
                                    ),
                                  ),
                                  child: SizedBox(
                                    width: 44,
                                    height: 48,
                                    child: CustomPaint(
                                      painter: _TeardropPinPainter(
                                        color: cs.primary,
                                        strokeColor: Colors.white,
                                      ),
                                      child: const Padding(
                                        padding: EdgeInsets.only(bottom: 10),
                                        child: Center(
                                          child: Icon(
                                            Icons.add_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                )));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: _layout,
      builder: (context, _) {
        final zones = _layout.zones;

        // Modo full-bleed (HomeScreen): ocupa toda la pantalla sin bordes ni barras extra
        if (widget.fullBleed) {
          return _buildMapCanvas(context, zones);
        }

        // Modo selector dentro de PlantFormScreen
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => openAddZoneDialog(),
                    icon: const Icon(Icons.add_box_outlined, size: 17),
                    label: const Text('Agregar zona'),
                  ),
                  if (zones.isNotEmpty)
                    FilterChip(
                      avatar: Icon(
                        _isEditing
                            ? Icons.check_rounded
                            : Icons.open_with_rounded,
                        size: 16,
                      ),
                      label: Text(_isEditing ? 'Listo' : 'Editar terreno'),
                      selected: _isEditing,
                      onSelected: (v) {
                        setState(() => _internalEditMode = v);
                        if (v) resetZoom();
                      },
                    ),
                ],
              ),
            ),
            Container(
              height: widget.height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _isEditing
                      ? cs.primary
                      : cs.outlineVariant.withValues(alpha: 0.6),
                  width: _isEditing ? 2 : 1.2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: _buildMapCanvas(context, zones),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TeardropPlantPin extends StatelessWidget {
  final String label;
  final Color color;
  final bool isCritical;
  final bool isSelected;
  final bool compact;
  final Animation<double> pulse;
  final VoidCallback? onTap;

  const _TeardropPlantPin({
    required this.label,
    required this.color,
    required this.isCritical,
    required this.isSelected,
    required this.compact,
    required this.pulse,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pinSize = compact ? 30.0 : (isSelected ? 44.0 : 38.0);

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: isSelected ? 1.12 : 1.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (isCritical || isSelected)
                  AnimatedBuilder(
                    animation: pulse,
                    builder: (_, __) => Transform.scale(
                      scale: 0.9 + pulse.value * 0.55,
                      child: Container(
                        width: pinSize,
                        height: pinSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.withValues(
                            alpha: (1 - pulse.value) * 0.35,
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: pinSize,
                  height: pinSize * 1.14,
                  child: CustomPaint(
                    painter: _TeardropPinPainter(
                      color: color,
                      strokeColor: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.85),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: pinSize * 0.20),
                      child: Center(
                        child: Icon(
                          Icons.eco_rounded,
                          color: Colors.white,
                          size: pinSize * 0.46,
                        ),
                      ),
                    ),
                  ),
                ),
                if (isCritical && !compact)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0634F),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.6),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!compact)
            Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF141A21).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: color.withValues(alpha: isSelected ? 0.95 : 0.65),
                  width: isSelected ? 1.4 : 1.0,
                ),
              ),
              child: Text(
                label.length > 13 ? '${label.substring(0, 12)}…' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TeardropPinPainter extends CustomPainter {
  final Color color;
  final Color strokeColor;

  _TeardropPinPainter({required this.color, required this.strokeColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * 0.44;
    final cx = w / 2;
    final cy = r + 1.5;

    final path = Path()
      ..moveTo(cx, h - 1)
      ..quadraticBezierTo(cx - r * 1.05, cy + r * 0.65, cx - r, cy)
      ..arcToPoint(
        Offset(cx + r, cy),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..quadraticBezierTo(cx + r * 1.05, cy + r * 0.65, cx, h - 1)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.55), 5, true);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _TeardropPinPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeColor != strokeColor;
}

class _DotGridOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Capa sutil de contraste para que los pines y zonas brillen con claridad
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0D1418).withValues(alpha: 0.34),
    );

    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;

    const spacing = 22.0;
    for (double x = spacing / 2; x < size.width; x += spacing) {
      for (double y = spacing / 2; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CropRowsPainter extends CustomPainter {
  final Color color;
  _CropRowsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rowPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (double y = 32; y < size.height - 10; y += 14) {
      canvas.drawLine(Offset(10, y), Offset(size.width - 10, y), rowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CropRowsPainter oldDelegate) =>
      oldDelegate.color != color;
}
