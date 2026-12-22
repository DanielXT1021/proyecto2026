from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session, joinedload

from app.core.database import get_db
from app.models.models import Plant, PlantImage
from app.schemas.schemas import PlantCreate, PlantImageOut, PlantOut, PlantSummaryOut, PlantUpdate
from app.services.farmos_client import farmos_service

router = APIRouter(prefix="/plants", tags=["plants"])


@router.get("/", response_model=list[PlantSummaryOut])
def list_plants(db: Session = Depends(get_db)):
    # Carga ansiosa (joinedload) para eliminar el problema N+1 y acelerar la respuesta móvil/PWA
    plants = (
        db.query(Plant)
        .options(joinedload(Plant.images).joinedload(PlantImage.analysis))
        .order_by(Plant.created_at.desc())
        .all()
    )
    result = []
    for plant in plants:
        latest_score = None
        latest_status = None
        images_sorted = sorted(plant.images, key=lambda i: i.captured_at, reverse=True)
        for img in images_sorted:
            if img.analysis:
                latest_score = img.analysis.health_score
                latest_status = img.analysis.health_status
                break
        result.append(
            PlantSummaryOut(
                id=plant.id,
                name=plant.name,
                species=plant.species,
                description=plant.description,
                location=plant.location,
                map_x=plant.map_x,
                map_y=plant.map_y,
                created_at=plant.created_at,
                latest_health_score=latest_score,
                latest_health_status=latest_status,
                image_count=len(plant.images),
            )
        )
    return result


@router.post("/", response_model=PlantOut, status_code=201)
def create_plant(data: PlantCreate, db: Session = Depends(get_db)):
    plant = Plant(**data.model_dump())
    db.add(plant)
    db.commit()
    db.refresh(plant)
    # Sincronizar automáticamente con FarmOS si hay sesión OAuth2 activa
    farmos_service.create_plant_asset(db, plant)
    db.refresh(plant)
    return plant


@router.get("/{plant_id}", response_model=PlantOut)
def get_plant(plant_id: int, db: Session = Depends(get_db)):
    plant = (
        db.query(Plant)
        .options(joinedload(Plant.images).joinedload(PlantImage.analysis))
        .filter(Plant.id == plant_id)
        .first()
    )
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")
    return plant


@router.get("/{plant_id}/images", response_model=list[PlantImageOut])
def get_plant_images(plant_id: int, limit: int = 50, db: Session = Depends(get_db)):
    """Devuelve el historial cronológico de imágenes de una planta con su análisis."""
    plant = db.query(Plant).filter(Plant.id == plant_id).first()
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")
    images = (
        db.query(PlantImage)
        .options(joinedload(PlantImage.analysis))
        .filter(PlantImage.plant_id == plant_id)
        .order_by(PlantImage.captured_at.desc())
        .limit(limit)
        .all()
    )
    return images


@router.put("/{plant_id}", response_model=PlantOut)
def update_plant(plant_id: int, data: PlantUpdate, db: Session = Depends(get_db)):
    plant = db.query(Plant).filter(Plant.id == plant_id).first()
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")
    for field, value in data.model_dump(exclude_none=True).items():
        setattr(plant, field, value)
    db.commit()
    db.refresh(plant)
    return plant


@router.delete("/{plant_id}", status_code=204)
def delete_plant(plant_id: int, db: Session = Depends(get_db)):
    plant = db.query(Plant).filter(Plant.id == plant_id).first()
    if not plant:
        raise HTTPException(status_code=404, detail="Planta no encontrada")
    farmos_id = plant.farmos_asset_id
    db.delete(plant)
    db.commit()
    if farmos_id:
        farmos_service.delete_plant_asset(db, farmos_id)
