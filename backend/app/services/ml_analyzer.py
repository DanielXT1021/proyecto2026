import cv2
import numpy as np
from dataclasses import dataclass, field
from enum import Enum
from typing import Optional

from app.services.mobilenet_classifier import (
    mobilenet_classifier,
    MobileNetCombinedResult,
)


class HealthStatus(str, Enum):
    EXCELLENT = "excellent"
    GOOD = "good"
    MODERATE = "moderate"
    STRESSED = "stressed"
    CRITICAL = "critical"


class GrowthStage(str, Enum):
    SEEDLING = "seedling"
    GROWING = "growing"
    MATURE = "mature"
    DECLINING = "declining"


class ImageContentRejectedError(ValueError):
    """Se lanza cuando la imagen no contiene una planta/trigo válido para analizar."""


@dataclass
class PlantAnalysisResult:
    health_score: float
    health_status: HealthStatus
    growth_stage: GrowthStage
    green_coverage: float
    yellow_coverage: float
    brown_coverage: float
    estimated_leaf_count: int
    hydric_stress_probability: float
    vigor_index: float
    notes: list[str] = field(default_factory=list)
    annotated_image_bytes: Optional[bytes] = None
    segmentation_used: bool = False
    instances_count: int = 0
    detected_species: Optional[str] = None
    species_confidence: Optional[float] = None
    stress_class: Optional[str] = None
    stress_level: Optional[str] = None
    stress_confidence: Optional[float] = None
    model_version: str = "mobilenetv3-small"


def analyze_plant_image(image_bytes: bytes, species: str = "trigo") -> PlantAnalysisResult:
    """
    Analiza una imagen de planta usando exclusivamente los modelos MobileNetV3-Small
    entrenados (estrés hídrico + identificador de especies) y métricas foliares HSV.
    """
    nparr = np.frombuffer(image_bytes, np.uint8)
    img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

    if img is None:
        raise ValueError("No se pudo decodificar la imagen")

    img = cv2.resize(img, (640, 480))
    total_pixels = img.shape[0] * img.shape[1]

    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)

    # ── Gate 1: Verificación visual de contenido (luz, textura y follaje) ─────
    mean_luma = float(np.mean(gray))
    std_luma = float(np.std(gray))
    if mean_luma < 14.0:
        raise ImageContentRejectedError(
            "La imagen está demasiado oscura. Toma la foto con buena luz natural."
        )
    if mean_luma > 246.0:
        raise ImageContentRejectedError(
            "La imagen está sobreexpuesta o en blanco. Evita apuntar directamente a una luz intensa."
        )
    if std_luma < 9.0:
        raise ImageContentRejectedError(
            "No se distinguen detalles de planta en la imagen. Enfoca directamente el trigo."
        )

    # ── Métricas colorimétricas foliares en espacio HSV ───────────────────────
    green_mask_raw = cv2.inRange(hsv, (35, 30, 30), (85, 255, 255))
    yellow_mask_raw = cv2.inRange(hsv, (20, 50, 50), (35, 255, 255))
    brown_mask_raw = cv2.inRange(hsv, (8, 30, 20), (20, 200, 200))

    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    green_mask = cv2.morphologyEx(green_mask_raw, cv2.MORPH_OPEN, kernel)
    yellow_mask = cv2.morphologyEx(yellow_mask_raw, cv2.MORPH_OPEN, kernel)
    brown_mask = cv2.morphologyEx(brown_mask_raw, cv2.MORPH_OPEN, kernel)

    plant_mask = cv2.bitwise_or(green_mask, cv2.bitwise_or(yellow_mask, brown_mask))
    plant_pixels = int(np.count_nonzero(plant_mask))
    coverage_pct = (plant_pixels / total_pixels) * 100.0 if total_pixels > 0 else 0.0

    if coverage_pct < 6.0:
        raise ImageContentRejectedError(
            "No se detecta follaje ni cultivo de trigo en la imagen. Acerca la cámara y enfoca directamente la planta."
        )

    # ── Gate 2: Clasificador de especies ANTES del modelo de estrés hídrico ───
    species_pred = mobilenet_classifier.predict_species(image_bytes)
    if species_pred is not None and species.lower() in {"trigo", "wheat"}:
        passed_wheat_gate = (
            (species_pred.is_wheat and species_pred.confidence >= 0.20)
            or species_pred.wheat_probability >= 0.18
        )
        if not passed_wheat_gate:
            if species_pred.confidence >= 0.45:
                raise ImageContentRejectedError(
                    "La imagen parece corresponder a otra planta u objeto y no a trigo. "
                    "Por ahora el análisis solo está calibrado para trigo."
                )
            raise ImageContentRejectedError(
                "No se reconoció trigo en la imagen. Toma una foto más clara enfocando tallos, hojas o espigas de trigo."
            )

    # ── Gate 3: Clasificador de estrés hídrico (solo si aprobó Gates 1 y 2) ───
    stress_pred = mobilenet_classifier.predict_stress(image_bytes)
    mn_res = MobileNetCombinedResult(
        stress=stress_pred,
        species=species_pred,
    )

    green_pct = (np.count_nonzero(green_mask) / total_pixels) * 100.0
    yellow_pct = (np.count_nonzero(yellow_mask) / total_pixels) * 100.0
    brown_pct = (np.count_nonzero(brown_mask) / total_pixels) * 100.0

    # ── Textura y vigor foliar ────────────────────────────────────────────────
    plant_gray = cv2.bitwise_and(gray, gray, mask=plant_mask)
    if plant_pixels > 0:
        laplacian = cv2.Laplacian(plant_gray.astype(np.float64), cv2.CV_64F)
        texture_var = float(np.var(laplacian[plant_mask > 0]))
    else:
        texture_var = 0.0
    vigor_index = min(texture_var / 80.0, 100.0)

    # ── Conteo morfológico estimado de hojas ──────────────────────────────────
    edges = cv2.Canny(plant_gray, 25, 90)
    contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    min_area = total_pixels * 0.0015
    leaf_like = [c for c in contours if cv2.contourArea(c) > min_area]
    estimated_leaf_count = min(len(leaf_like), 200)

    # ── Cálculo de estrés hídrico y puntaje de salud (MobileNetV3-Small) ──────
    if plant_pixels > 0:
        green_ratio = (np.count_nonzero(green_mask) / plant_pixels) * 100.0
        yellow_ratio = (np.count_nonzero(yellow_mask) / plant_pixels) * 100.0
        brown_ratio = (np.count_nonzero(brown_mask) / plant_pixels) * 100.0
    else:
        green_ratio = yellow_ratio = brown_ratio = 0.0

    hsv_health_score = max(
        0.0,
        min(
            100.0,
            min(green_ratio * 0.60, 55.0)
            - (yellow_ratio * 0.45 + brown_ratio * 0.70)
            + vigor_index * 0.20
            + min(coverage_pct * 0.25, 20.0),
        ),
    )

    hsv_hydric_stress = min(
        1.0,
        yellow_pct * 0.035
        + brown_pct * 0.045
        + max(0.0, (25.0 - green_pct) * 0.015),
    )

    detected_species: Optional[str] = None
    species_confidence: Optional[float] = None
    stress_class: Optional[str] = None
    stress_level: Optional[str] = None
    stress_confidence: Optional[float] = None

    if mn_res.species is not None:
        detected_species = mn_res.species.species_name
        species_confidence = mn_res.species.confidence

    if mn_res.stress is not None:
        stress_class = mn_res.stress.predicted_class
        stress_level = mn_res.stress.stress_level
        stress_confidence = mn_res.stress.confidence

        # El modelo MobileNetV3-Small entrenado dirige el diagnóstico principal
        hydric_stress = max(
            0.0,
            min(1.0, 0.85 * mn_res.stress.hydric_stress_probability + 0.15 * hsv_hydric_stress),
        )
        nn_health = (1.0 - mn_res.stress.hydric_stress_probability) * 100.0
        health_score = max(0.0, min(100.0, 0.70 * nn_health + 0.30 * hsv_health_score))
        model_version = "mobilenetv3-small"
    else:
        hydric_stress = hsv_hydric_stress
        health_score = hsv_health_score
        model_version = "hsv-fallback"

    # ── Estadio de crecimiento ────────────────────────────────────────────────
    if coverage_pct < 10:
        growth_stage = GrowthStage.SEEDLING
    elif coverage_pct < 30:
        growth_stage = GrowthStage.GROWING
    elif health_score < 35:
        growth_stage = GrowthStage.DECLINING
    else:
        growth_stage = GrowthStage.MATURE

    # ── Estado de salud categórico ────────────────────────────────────────────
    if health_score >= 80:
        status = HealthStatus.EXCELLENT
    elif health_score >= 62:
        status = HealthStatus.GOOD
    elif health_score >= 42:
        status = HealthStatus.MODERATE
    elif health_score >= 22:
        status = HealthStatus.STRESSED
    else:
        status = HealthStatus.CRITICAL

    notes = _generate_notes(
        health_score=health_score,
        green_pct=green_pct,
        yellow_pct=yellow_pct,
        brown_pct=brown_pct,
        hydric_stress=hydric_stress,
        coverage=coverage_pct,
        growth_stage=growth_stage,
        mn_res=mn_res,
    )

    return PlantAnalysisResult(
        health_score=round(health_score, 1),
        health_status=status,
        growth_stage=growth_stage,
        green_coverage=round(green_pct, 1),
        yellow_coverage=round(yellow_pct, 1),
        brown_coverage=round(brown_pct, 1),
        estimated_leaf_count=estimated_leaf_count,
        hydric_stress_probability=round(hydric_stress, 3),
        vigor_index=round(vigor_index, 1),
        notes=notes,
        annotated_image_bytes=None,
        segmentation_used=False,
        instances_count=0,
        detected_species=detected_species,
        species_confidence=species_confidence,
        stress_class=stress_class,
        stress_level=stress_level,
        stress_confidence=stress_confidence,
        model_version=model_version,
    )


def _generate_notes(
    health_score: float,
    green_pct: float,
    yellow_pct: float,
    brown_pct: float,
    hydric_stress: float,
    coverage: float,
    growth_stage: GrowthStage,
    mn_res: Optional[MobileNetCombinedResult] = None,
) -> list[str]:
    """Genera observaciones agronómicas claras en lenguaje natural (sin nombres de modelos)."""
    notes: list[str] = []

    if mn_res is not None and mn_res.stress is not None:
        notes.append(f"Estado hídrico detectado: {mn_res.stress.stress_label}.")

    if health_score >= 80:
        notes.append("Planta en excelente estado general.")
    elif health_score >= 62:
        notes.append("Buena salud foliar general.")
    elif health_score >= 42:
        notes.append("Estado moderado; conviene monitorear la humedad del sustrato.")
    elif health_score >= 22:
        notes.append("Signos de estrés hídrico significativo; priorizar riego.")
    else:
        notes.append("Estado crítico: requiere riego y revisión inmediata.")

    if yellow_pct > 15:
        notes.append(f"Amarillamiento visible ({yellow_pct:.1f}%): posible déficit hídrico o clorosis.")
    if brown_pct > 10:
        notes.append(f"Zonas secas o pardas ({brown_pct:.1f}%): revisar hidratación y drenaje.")
    if green_pct < 10 and coverage > 5:
        notes.append("Baja proporción de follaje verde activo.")

    stage_labels = {
        GrowthStage.SEEDLING: "Etapa inicial de desarrollo.",
        GrowthStage.GROWING: "En fase de crecimiento activo.",
        GrowthStage.MATURE: "Desarrollo foliar maduro.",
        GrowthStage.DECLINING: "Signos de deterioro foliar.",
    }
    notes.append(stage_labels[growth_stage])

    return notes
