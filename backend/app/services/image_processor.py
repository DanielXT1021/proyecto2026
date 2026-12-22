from dataclasses import dataclass
import io
import os
import uuid
import aiofiles
import cv2
import numpy as np
from fastapi import HTTPException, UploadFile
from PIL import Image, UnidentifiedImageError

from app.core.config import settings

# Protección contra decompression bombs (imágenes maliciosas gigantes en memoria)
Image.MAX_IMAGE_PIXELS = 40_000_000

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
MIN_IMAGE_DIMENSION = 64
MAX_IMAGE_DIMENSION = 8000

_FORMAT_CANONICAL = {
    "JPEG": (".jpg", "image/jpeg"),
    "PNG": (".png", "image/png"),
    "WEBP": (".webp", "image/webp"),
}


@dataclass(frozen=True)
class ValidatedImage:
    format_name: str
    extension: str
    mime_type: str
    width: int
    height: int
    size_bytes: int


def _detect_magic_format(contents: bytes) -> str | None:
    """Detecta el formato real inspeccionando los magic bytes del archivo."""
    if len(contents) < 12:
        return None
    if contents.startswith(b"\xff\xd8\xff"):
        return "JPEG"
    if contents.startswith(b"\x89PNG\r\n\x1a\n"):
        return "PNG"
    if contents[:4] == b"RIFF" and contents[8:12] == b"WEBP":
        return "WEBP"
    return None


def validate_image_bytes(
    contents: bytes,
    filename: str | None = None,
    content_type: str | None = None,
) -> ValidatedImage:
    """
    Valida de forma estricta que los bytes recibidos sean una imagen real e íntegra:
      1. Archivo no vacío y dentro del límite de tamaño configurado.
      2. Extensión y Content-Type coherentes (si fueron enviados).
      3. Firma binaria (magic bytes) real de JPEG, PNG o WEBP.
      4. Integridad estructural y decodificación completa con Pillow + OpenCV.
      5. Dimensiones dentro de rangos válidos (64x64 a 8000x8000 px).
    """
    if not contents:
        raise HTTPException(
            status_code=400,
            detail="El archivo está vacío. Selecciona una imagen válida.",
        )

    size_bytes = len(contents)
    max_bytes = int(settings.MAX_IMAGE_SIZE_MB * 1024 * 1024)
    if size_bytes > max_bytes:
        raise HTTPException(
            status_code=413,
            detail=f"La imagen supera el tamaño máximo permitido ({settings.MAX_IMAGE_SIZE_MB} MB).",
        )

    if filename:
        ext = os.path.splitext(filename)[1].lower()
        if ext and ext not in ALLOWED_EXTENSIONS:
            raise HTTPException(
                status_code=400,
                detail="Formato de archivo no soportado. Usa una imagen JPG, PNG o WEBP.",
            )

    if content_type:
        ct = content_type.split(";")[0].strip().lower()
        if ct and ct != "application/octet-stream" and not ct.startswith("image/"):
            raise HTTPException(
                status_code=400,
                detail="El archivo enviado no es una imagen válida.",
            )

    magic_format = _detect_magic_format(contents)
    if magic_format is None:
        raise HTTPException(
            status_code=400,
            detail="El archivo no corresponde a una imagen real (JPG, PNG o WEBP) o está dañado.",
        )

    # Verificación estructural y decodificación completa con Pillow
    try:
        with Image.open(io.BytesIO(contents)) as probe:
            pil_format = (probe.format or "").upper()
            probe.verify()

        with Image.open(io.BytesIO(contents)) as decoded:
            decoded.load()
            width, height = decoded.size
            decoded.convert("RGB")
    except Image.DecompressionBombError:
        raise HTTPException(
            status_code=400,
            detail="La imagen tiene una resolución excesiva y fue rechazada por seguridad.",
        )
    except (UnidentifiedImageError, OSError, SyntaxError, ValueError):
        raise HTTPException(
            status_code=400,
            detail="La imagen está corrupta o incompleta y no se puede procesar.",
        )

    if pil_format not in _FORMAT_CANONICAL:
        raise HTTPException(
            status_code=400,
            detail="Formato de imagen no soportado. Usa JPG, PNG o WEBP.",
        )

    if width < MIN_IMAGE_DIMENSION or height < MIN_IMAGE_DIMENSION:
        raise HTTPException(
            status_code=400,
            detail=(
                f"La imagen es demasiado pequeña ({width}x{height} px). "
                f"Se requiere al menos {MIN_IMAGE_DIMENSION}x{MIN_IMAGE_DIMENSION} px."
            ),
        )

    if width > MAX_IMAGE_DIMENSION or height > MAX_IMAGE_DIMENSION:
        raise HTTPException(
            status_code=400,
            detail=(
                f"Las dimensiones de la imagen ({width}x{height} px) "
                f"exceden el máximo permitido ({MAX_IMAGE_DIMENSION}x{MAX_IMAGE_DIMENSION} px)."
            ),
        )

    # Verificación final con OpenCV para asegurar compatibilidad con el analizador
    np_buf = np.frombuffer(contents, dtype=np.uint8)
    cv_img = cv2.imdecode(np_buf, cv2.IMREAD_COLOR)
    if cv_img is None or cv_img.size == 0:
        raise HTTPException(
            status_code=400,
            detail="No se pudo decodificar la imagen correctamente. Intenta con otra foto.",
        )

    canonical_ext, canonical_mime = _FORMAT_CANONICAL[pil_format]
    return ValidatedImage(
        format_name=pil_format,
        extension=canonical_ext,
        mime_type=canonical_mime,
        width=width,
        height=height,
        size_bytes=size_bytes,
    )


async def save_validated_bytes(contents: bytes, validated: ValidatedImage) -> str:
    """Persiste bytes ya validados en disco usando su extensión canónica verificada."""
    filename = f"{uuid.uuid4().hex}{validated.extension}"
    os.makedirs(settings.UPLOADS_DIR, exist_ok=True)
    dest = os.path.join(settings.UPLOADS_DIR, filename)

    async with aiofiles.open(dest, "wb") as f:
        await f.write(contents)

    return filename


async def save_upload(file: UploadFile) -> tuple[str, bytes]:
    """Valida la integridad de la imagen, la guarda en disco y retorna (filename, bytes)."""
    contents = await file.read()
    validated = validate_image_bytes(
        contents,
        filename=file.filename,
        content_type=file.content_type,
    )
    filename = await save_validated_bytes(contents, validated)
    return filename, contents
