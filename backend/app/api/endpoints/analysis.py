import json
import os
from typing import Optional
import aiofiles
from fastapi import APIRouter, Depends, UploadFile, File, Form, HTTPException
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from app.models.models import Plant, PlantImage, AnalysisResult, WateringRecommendation
from app.schemas.schemas import (
    AnalysisResultOut,
    AnalysisResponse,
    SpeciesCandidateOut,
    SpeciesIdentificationOut,
)
from app.services.image_processor import (
    save_validated_bytes,
    validate_image_bytes,
)
from app.services.ml_analyzer import (
    ImageContentRejectedError,
    analyze_plant_image,
)
from app.services.mobilenet_classifier import mobilenet_classifier
from app.services.recommendation_engine import generate_recommendation
from app.services.farmos_client import farmos_service

router = APIRouter(prefix="/analysis", tags=["analysis"])


@router.post("/analyze", response_model=AnalysisResponse, status_code=201)
async def analyze_image(
    file: UploadFile = File(...),
    plant_id: int = Form(...),
    source: str = Form("mobile"),
    camera_telemetry: Optional[str] = Form(None),
    transfer_metadata: Optional[str] = Form(None),
    db: Session = Depends(get_db),
):
    plant = db.query(Plant).filter(Plant.id == plant_id).first()
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")

    image_bytes = await file.read()
    validated = validate_image_bytes(
        image_bytes,
        filename=file.filename,
        content_type=file.content_type,
    )

    # Analizar y validar contenido/especie ANTES de guardar en disco o BD
    try:
        result = analyze_plant_image(image_bytes, species=plant.species.value)
    except ImageContentRejectedError as exc:
        raise HTTPException(status_code=422, detail=str(exc))

    filename = await save_validated_bytes(image_bytes, validated)

    plant_image = PlantImage(plant_id=plant_id, image_filename=filename, source=source)
    db.add(plant_image)
    db.flush()

    # Integrar telemetría de inclinación del módulo de Cámara Inteligente si fue enviada en el DTO
    if camera_telemetry:
        try:
            telemetry = json.loads(camera_telemetry)
            pitch = telemetry.get("pitch_degrees")
            quality = telemetry.get("quality_score")
            if pitch is not None and quality is not None:
                result.notes.append(
                    f"📐 Telemetría óptica registrada: inclinación {pitch:.0f}° · calidad de captura {quality:.0f}%."
                )
        except Exception:
            pass

    analysis_row = AnalysisResult(
        image_id=plant_image.id,
        health_score=result.health_score,
        health_status=result.health_status.value,
        growth_stage=result.growth_stage.value,
        green_coverage=result.green_coverage,
        yellow_coverage=result.yellow_coverage,
        brown_coverage=result.brown_coverage,
        estimated_leaf_count=result.estimated_leaf_count,
        hydric_stress_probability=result.hydric_stress_probability,
        vigor_index=result.vigor_index,
        detected_species=result.detected_species,
        species_confidence=result.species_confidence,
        stress_class=result.stress_class,
        stress_level=result.stress_level,
        stress_confidence=result.stress_confidence,
        notes=result.notes,
    )
    db.add(analysis_row)
    db.flush()

    rec = generate_recommendation(plant.species.value, result)
    rec_row = WateringRecommendation(
        analysis_id=analysis_row.id,
        water_amount_ml=rec.water_amount_ml,
        frequency_days=rec.frequency_days,
        next_watering=rec.next_watering,
        urgency=rec.urgency,
        actions=rec.actions,
        care_tips=rec.care_tips,
    )
    db.add(rec_row)
    db.commit()
    db.refresh(analysis_row)

    # Subir foto y registrar observación en FarmOS si hay sesión OAuth2 activa
    farmos_service.create_observation_log(
        db=db,
        plant=plant,
        plant_image=plant_image,
        analysis=analysis_row,
        image_bytes=image_bytes,
        water_ml=rec.water_amount_ml,
        freq_days=rec.frequency_days,
    )
    db.refresh(analysis_row)

    return AnalysisResponse(
        plant_id=plant_id,
        image_id=plant_image.id,
        model_version=result.model_version,
        analysis=AnalysisResultOut.model_validate(analysis_row),
    )


@router.post("/identify-species", response_model=SpeciesIdentificationOut)
async def identify_species(file: UploadFile = File(...)):
    """
    Identifica la especie vegetal (48 clases) y estima el nivel de estrés hídrico
    (15 clases MobileNetV3-Small) directamente desde una imagen, sin requerir plant_id.
    """
    image_bytes = await file.read()
    validate_image_bytes(
        image_bytes,
        filename=file.filename,
        content_type=file.content_type,
    )

    mn_res = mobilenet_classifier.predict_all(image_bytes, top_k_species=3)
    return SpeciesIdentificationOut(
        detected_species=mn_res.species.species_name if mn_res.species else None,
        species_confidence=mn_res.species.confidence if mn_res.species else None,
        is_wheat=mn_res.species.is_wheat if mn_res.species else False,
        top_species=[
            SpeciesCandidateOut(species=c["species"], confidence=c["confidence"])
            for c in (mn_res.species.top_predictions if mn_res.species else [])
        ],
        stress_class=mn_res.stress.predicted_class if mn_res.stress else None,
        stress_level=mn_res.stress.stress_level if mn_res.stress else None,
        stress_label=mn_res.stress.stress_label if mn_res.stress else None,
        stress_confidence=mn_res.stress.confidence if mn_res.stress else None,
        hydric_stress_probability=(
            mn_res.stress.hydric_stress_probability if mn_res.stress else None
        ),
        device=mn_res.device,
        inference_ms=mn_res.total_inference_ms,
    )


@router.get("/models/status")
def get_models_status():
    """Devuelve el estado de carga de los modelos MobileNetV3-Small (uso interno/desarrollador)."""
    return {
        "mobilenetv3": mobilenet_classifier.get_status(),
    }


@router.get("/plant/{plant_id}", response_model=list[AnalysisResultOut])
def get_plant_history(plant_id: int, limit: int = 20, db: Session = Depends(get_db)):
    plant = db.query(Plant).filter(Plant.id == plant_id).first()
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")

    results = (
        db.query(AnalysisResult)
        .join(PlantImage)
        .filter(PlantImage.plant_id == plant_id)
        .order_by(AnalysisResult.analyzed_at.desc())
        .limit(limit)
        .all()
    )
    return results


@router.get("/{analysis_id}", response_model=AnalysisResultOut)
def get_analysis(analysis_id: int, db: Session = Depends(get_db)):
    analysis = db.query(AnalysisResult).filter(AnalysisResult.id == analysis_id).first()
    if not analysis:
        raise HTTPException(status_code=404, detail="Análisis no encontrado")
    return analysis
