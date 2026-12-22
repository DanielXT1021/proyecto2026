import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Resultado estructurado de la validación de un archivo de imagen en cliente.
class ImageValidationResult {
  final bool isValid;
  final String? errorMessage;
  final String? detectedFormat;
  final int? width;
  final int? height;
  final int sizeBytes;

  const ImageValidationResult._({
    required this.isValid,
    required this.sizeBytes,
    this.errorMessage,
    this.detectedFormat,
    this.width,
    this.height,
  });

  factory ImageValidationResult.ok({
    required String format,
    required int width,
    required int height,
    required int sizeBytes,
  }) => ImageValidationResult._(
    isValid: true,
    detectedFormat: format,
    width: width,
    height: height,
    sizeBytes: sizeBytes,
  );

  factory ImageValidationResult.fail(String message, {int sizeBytes = 0}) =>
      ImageValidationResult._(
        isValid: false,
        errorMessage: message,
        sizeBytes: sizeBytes,
      );
}

/// Validador cliente de archivos de imagen (Android / iOS / Web):
/// verifica que los bytes no estén vacíos, no superen el tamaño máximo,
/// tengan firma binaria (magic bytes) real de JPG/PNG/WEBP y decodifiquen
/// correctamente en un frame con dimensiones válidas.
class ImageFileValidator {
  ImageFileValidator._();

  static const int maxBytes = 10 * 1024 * 1024; // 10 MB
  static const int minDimension = 64;
  static const int maxDimension = 8000;
  static const Set<String> allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  static String? detectMagicFormat(Uint8List bytes) {
    if (bytes.length < 12) return null;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'JPEG';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'PNG';
    }
    // WEBP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'WEBP';
    }
    return null;
  }

  static Future<ImageValidationResult> validate(
    Uint8List bytes, {
    String? fileName,
  }) async {
    if (bytes.isEmpty) {
      return ImageValidationResult.fail(
        'El archivo seleccionado está vacío. Elige una foto válida.',
      );
    }

    if (bytes.length > maxBytes) {
      final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      return ImageValidationResult.fail(
        'La imagen pesa $mb MB y supera el máximo permitido (10 MB).',
        sizeBytes: bytes.length,
      );
    }

    if (fileName != null && fileName.contains('.')) {
      final ext = fileName.split('.').last.toLowerCase().trim();
      if (ext.isNotEmpty && !allowedExtensions.contains(ext)) {
        return ImageValidationResult.fail(
          'Formato ".$ext" no soportado. Usa una imagen JPG, PNG o WEBP.',
          sizeBytes: bytes.length,
        );
      }
    }

    final format = detectMagicFormat(bytes);
    if (format == null) {
      return ImageValidationResult.fail(
        'El archivo no es una imagen válida (JPG, PNG o WEBP) o está dañado.',
        sizeBytes: bytes.length,
      );
    }

    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;

      if (width < minDimension || height < minDimension) {
        return ImageValidationResult.fail(
          'La imagen es demasiado pequeña (${width}x$height px). Usa una foto más clara.',
          sizeBytes: bytes.length,
        );
      }
      if (width > maxDimension || height > maxDimension) {
        return ImageValidationResult.fail(
          'La resolución (${width}x$height px) supera el máximo permitido.',
          sizeBytes: bytes.length,
        );
      }

      return ImageValidationResult.ok(
        format: format,
        width: width,
        height: height,
        sizeBytes: bytes.length,
      );
    } catch (_) {
      return ImageValidationResult.fail(
        'La imagen está corrupta o incompleta y no se pudo abrir.',
        sizeBytes: bytes.length,
      );
    } finally {
      frame?.image.dispose();
      codec?.dispose();
    }
  }

  /// Validación integral en cliente: integridad de archivo + pre-análisis visual
  /// de luz, textura y presencia de vegetación/trigo (verde o dorado/seco) para
  /// evitar enviar fotos en blanco, paredes u objetos sin planta.
  static Future<ImageValidationResult> validateForPlantAnalysis(
    Uint8List bytes, {
    String? fileName,
  }) async {
    final base = await validate(bytes, fileName: fileName);
    if (!base.isValid) return base;

    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        targetHeight: 120,
      );
      frame = await codec.getNextFrame();
      final img = frame.image;
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) return base;

      final buf = bd.buffer.asUint8List();
      final total = img.width * img.height;
      if (total <= 0) return base;

      double sumLuma = 0;
      double sumLumaSq = 0;
      int plantPixels = 0;

      for (int i = 0; i + 3 < buf.length; i += 4) {
        final r = buf[i] / 255.0;
        final g = buf[i + 1] / 255.0;
        final b = buf[i + 2] / 255.0;

        final luma = (0.299 * r + 0.587 * g + 0.114 * b) * 255.0;
        sumLuma += luma;
        sumLumaSq += luma * luma;

        final maxC = math.max(r, math.max(g, b));
        final minC = math.min(r, math.min(g, b));
        final delta = maxC - minC;
        final sat = maxC == 0 ? 0.0 : delta / maxC;
        final val = maxC;

        if (delta > 0.02 && val >= 0.10) {
          double hue = 0;
          if (maxC == r) {
            hue = 60.0 * (((g - b) / delta) % 6.0);
          } else if (maxC == g) {
            hue = 60.0 * (((b - r) / delta) + 2.0);
          } else {
            hue = 60.0 * (((r - g) / delta) + 4.0);
          }
          if (hue < 0) hue += 360.0;

          // Follaje verde (65°..170°) o trigo dorado/seco (16°..65°)
          final isGreen = hue >= 65 && hue <= 170 && sat >= 0.12 && val >= 0.12;
          final isWheatGold =
              hue >= 16 && hue < 65 && sat >= 0.14 && val >= 0.14;
          if (isGreen || isWheatGold) {
            plantPixels++;
          }
        }
      }

      final meanLuma = sumLuma / total;
      final variance = math.max(0.0, (sumLumaSq / total) - (meanLuma * meanLuma));
      final stdLuma = math.sqrt(variance);
      final plantPct = (plantPixels / total) * 100.0;

      if (meanLuma < 14.0) {
        return ImageValidationResult.fail(
          'La imagen está demasiado oscura. Toma la foto con mejor luz natural.',
          sizeBytes: bytes.length,
        );
      }
      if (meanLuma > 246.0) {
        return ImageValidationResult.fail(
          'La imagen está en blanco o sobreexpuesta. Evita apuntar a una luz directa.',
          sizeBytes: bytes.length,
        );
      }
      if (stdLuma < 9.0) {
        return ImageValidationResult.fail(
          'No se distinguen detalles de planta en la imagen. Enfoca directamente el trigo.',
          sizeBytes: bytes.length,
        );
      }
      if (plantPct < 5.0) {
        return ImageValidationResult.fail(
          'No se detecta follaje ni cultivo de trigo en la imagen. Acerca la cámara a la planta.',
          sizeBytes: bytes.length,
        );
      }

      return base;
    } catch (_) {
      return base;
    } finally {
      frame?.image.dispose();
      codec?.dispose();
    }
  }
}
