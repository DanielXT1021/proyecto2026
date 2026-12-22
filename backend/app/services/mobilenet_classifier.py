import io
import json
import logging
import os
import time
from dataclasses import dataclass, field
from typing import Optional

from PIL import Image

from app.core.config import settings

logger = logging.getLogger(__name__)

# Clases ordenadas alfabéticamente tal como fueron entrenadas por ImageFolder
# en AbrahamZapataHT/mobilenetv3-estres-hidrico-vivero
STRESS_CLASSES: list[str] = [
    "FM-ED", "FM-LD", "FM-MD", "FM-OM", "FM-SD",
    "HF-ED", "HF-LD", "HF-MD", "HF-OM", "HF-SD",
    "RJ-ED", "RJ-LD", "RJ-MD", "RJ-OM", "RJ-SD",
]

# Mapeo de códigos de nivel hídrico a severidad normalizada [0, 1] y etiqueta legible
STRESS_LEVEL_SEVERITY: dict[str, float] = {
    "OM": 0.06,  # Optimal Moisture (humedad óptima)
    "LD": 0.30,  # Light Drought (estrés leve)
    "MD": 0.55,  # Moderate Drought (estrés moderado)
    "SD": 0.80,  # Severe Drought (estrés severo)
    "ED": 0.96,  # Extreme Drought (estrés extremo)
}

STRESS_LEVEL_LABELS: dict[str, str] = {
    "OM": "Humedad óptima (sin estrés)",
    "LD": "Estrés hídrico leve",
    "MD": "Estrés hídrico moderado",
    "SD": "Estrés hídrico severo",
    "ED": "Estrés hídrico extremo",
}


@dataclass
class HydricStressPrediction:
    predicted_class: str
    cultivar: str
    stress_level: str
    stress_label: str
    confidence: float
    hydric_stress_probability: float
    level_probabilities: dict[str, float] = field(default_factory=dict)
    inference_ms: float = 0.0


@dataclass
class SpeciesPrediction:
    species_name: str
    confidence: float
    is_wheat: bool
    wheat_probability: float = 0.0
    top_predictions: list[dict] = field(default_factory=list)
    inference_ms: float = 0.0


@dataclass
class MobileNetCombinedResult:
    stress: Optional[HydricStressPrediction] = None
    species: Optional[SpeciesPrediction] = None
    device: str = "cpu"
    total_inference_ms: float = 0.0


def _resolve_backend_path(relative_or_abs: str) -> str:
    if os.path.isabs(relative_or_abs):
        return relative_or_abs
    backend_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    candidate = os.path.join(backend_root, relative_or_abs)
    if os.path.exists(candidate):
        return candidate
    return relative_or_abs


class MobileNetV3ClassifierService:
    """
    Servicio de inferencia PyTorch para los dos modelos MobileNetV3-Small entrenados en
    https://github.com/AbrahamZapataHT/mobilenetv3-estres-hidrico-vivero :
      1. Clasificador de estrés hídrico (15 clases: 3 cultivares x 5 niveles OM/LD/MD/SD/ED).
      2. Identificador de especies vegetales (48 clases en clases_especies.json).
    """

    def __init__(self) -> None:
        self._initialized = False
        self._torch_available = False
        self._device = None
        self._transform = None
        self._stress_model = None
        self._species_model = None
        self._species_classes: list[str] = []
        self._load_error: Optional[str] = None

    def _ensure_loaded(self) -> None:
        if self._initialized:
            return
        self._initialized = True

        if not settings.ENABLE_MOBILENET_MODELS:
            logger.info("Modelos MobileNetV3 deshabilitados por configuración.")
            return

        try:
            import torch
            import torch.nn as nn
            from torchvision import models, transforms

            self._torch_available = True

            if settings.AI_DEVICE == "auto":
                self._device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
            else:
                self._device = torch.device(settings.AI_DEVICE)

            # Transformación idéntica a evaluar_test_final.py / entrenar_identificador.py
            self._transform = transforms.Compose([
                transforms.Resize((224, 224)),
                transforms.ToTensor(),
                transforms.Normalize(mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225]),
            ])

            # 1. Cargar modelo de estrés hídrico (15 clases)
            stress_path = _resolve_backend_path(settings.MOBILENET_STRESS_MODEL_PATH)
            if os.path.exists(stress_path):
                stress_model = models.mobilenet_v3_small(weights=None)
                in_features = stress_model.classifier[3].in_features
                stress_model.classifier[3] = nn.Linear(in_features, len(STRESS_CLASSES))
                state_dict = torch.load(stress_path, map_location=self._device, weights_only=True)
                stress_model.load_state_dict(state_dict)
                stress_model.to(self._device)
                stress_model.eval()
                self._stress_model = stress_model
                logger.info(
                    "Modelo MobileNetV3-Small de estrés hídrico cargado desde %s (%s)",
                    stress_path,
                    self._device,
                )
            else:
                logger.warning("No se encontró el modelo de estrés hídrico en: %s", stress_path)

            # 2. Cargar modelo identificador de especies (48 clases)
            species_path = _resolve_backend_path(settings.MOBILENET_SPECIES_MODEL_PATH)
            classes_path = _resolve_backend_path(settings.MOBILENET_SPECIES_CLASSES_PATH)
            if os.path.exists(species_path) and os.path.exists(classes_path):
                with open(classes_path, "r", encoding="utf-8") as f:
                    self._species_classes = json.load(f)
                species_model = models.mobilenet_v3_small(weights=None)
                in_features = species_model.classifier[3].in_features
                species_model.classifier[3] = nn.Linear(in_features, len(self._species_classes))
                state_dict = torch.load(species_path, map_location=self._device, weights_only=True)
                species_model.load_state_dict(state_dict)
                species_model.to(self._device)
                species_model.eval()
                self._species_model = species_model
                logger.info(
                    "Modelo MobileNetV3-Small identificador de %d especies cargado desde %s (%s)",
                    len(self._species_classes),
                    species_path,
                    self._device,
                )
            else:
                logger.warning(
                    "No se encontró el modelo o catálogo de especies en: %s / %s",
                    species_path,
                    classes_path,
                )

        except Exception as exc:
            self._load_error = str(exc)
            logger.exception("Error cargando modelos MobileNetV3-Small: %s", exc)

    def get_status(self, ensure_loaded: bool = True) -> dict:
        if ensure_loaded:
            self._ensure_loaded()
        return {
            "enabled": settings.ENABLE_MOBILENET_MODELS,
            "torch_available": self._torch_available,
            "device": str(self._device) if self._device is not None else "unavailable",
            "stress_model_loaded": self._stress_model is not None,
            "stress_classes_count": len(STRESS_CLASSES) if self._stress_model is not None else 0,
            "species_model_loaded": self._species_model is not None,
            "species_classes_count": len(self._species_classes),
            "load_error": self._load_error,
        }

    def _prepare_tensor(self, image_bytes: bytes):
        self._ensure_loaded()
        if not self._torch_available:
            return None
        try:
            pil_img = Image.open(io.BytesIO(image_bytes)).convert("RGB")
            return self._transform(pil_img).unsqueeze(0).to(self._device)
        except Exception as exc:
            logger.warning("No se pudo preparar la imagen para MobileNetV3: %s", exc)
            return None

    def predict_species(
        self, image_bytes: bytes, top_k_species: int = 3
    ) -> Optional[SpeciesPrediction]:
        tensor = self._prepare_tensor(image_bytes)
        if tensor is None or self._species_model is None or not self._species_classes:
            return None

        import torch
        import torch.nn.functional as F

        with torch.no_grad():
            t0 = time.perf_counter()
            logits = self._species_model(tensor)
            probs = F.softmax(logits, dim=1)[0]
            t_species_ms = (time.perf_counter() - t0) * 1000.0

            k = min(top_k_species, len(self._species_classes))
            top_probs, top_idxs = torch.topk(probs, k=k)
            top_list = [
                {
                    "species": self._species_classes[int(i.item())],
                    "confidence": round(float(p.item()), 4),
                }
                for p, i in zip(top_probs, top_idxs)
            ]

            wheat_prob = 0.0
            for idx, cls_name in enumerate(self._species_classes):
                if "wheat" in cls_name.lower():
                    wheat_prob = float(probs[idx].item())
                    break

            best = top_list[0]
            return SpeciesPrediction(
                species_name=best["species"],
                confidence=best["confidence"],
                is_wheat=("wheat" in best["species"].lower()),
                wheat_probability=round(wheat_prob, 4),
                top_predictions=top_list,
                inference_ms=round(t_species_ms, 2),
            )

    def predict_stress(self, image_bytes: bytes) -> Optional[HydricStressPrediction]:
        tensor = self._prepare_tensor(image_bytes)
        if tensor is None or self._stress_model is None:
            return None

        import torch
        import torch.nn.functional as F

        with torch.no_grad():
            t0 = time.perf_counter()
            logits = self._stress_model(tensor)
            probs = F.softmax(logits, dim=1)[0]
            t_stress_ms = (time.perf_counter() - t0) * 1000.0

            idx = int(torch.argmax(probs).item())
            predicted_class = STRESS_CLASSES[idx]
            confidence = float(probs[idx].item())
            cultivar, stress_level = predicted_class.split("-", 1)

            level_probs: dict[str, float] = {lvl: 0.0 for lvl in STRESS_LEVEL_SEVERITY}
            for cls_idx, cls_name in enumerate(STRESS_CLASSES):
                _, lvl = cls_name.split("-", 1)
                level_probs[lvl] += float(probs[cls_idx].item())

            expected_stress = sum(
                level_probs[lvl] * STRESS_LEVEL_SEVERITY[lvl]
                for lvl in STRESS_LEVEL_SEVERITY
            )
            expected_stress = max(0.0, min(1.0, expected_stress))

            return HydricStressPrediction(
                predicted_class=predicted_class,
                cultivar=cultivar,
                stress_level=stress_level,
                stress_label=STRESS_LEVEL_LABELS.get(stress_level, stress_level),
                confidence=round(confidence, 4),
                hydric_stress_probability=round(expected_stress, 4),
                level_probabilities={k: round(v, 4) for k, v in level_probs.items()},
                inference_ms=round(t_stress_ms, 2),
            )

    def predict_all(self, image_bytes: bytes, top_k_species: int = 3) -> MobileNetCombinedResult:
        self._ensure_loaded()
        if not self._torch_available or (self._stress_model is None and self._species_model is None):
            return MobileNetCombinedResult()

        t_total_start = time.perf_counter()
        species_pred = self.predict_species(image_bytes, top_k_species=top_k_species)
        stress_pred = self.predict_stress(image_bytes)
        total_ms = (time.perf_counter() - t_total_start) * 1000.0
        return MobileNetCombinedResult(
            stress=stress_pred,
            species=species_pred,
            device=str(self._device),
            total_inference_ms=round(total_ms, 2),
        )


# Instancia singleton compartida por el backend FastAPI
mobilenet_classifier = MobileNetV3ClassifierService()
