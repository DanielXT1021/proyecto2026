from datetime import datetime
from typing import Optional
from pydantic import BaseModel, Field, computed_field

from app.models.models import Species


class PlantCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=100)
    species: Species
    description: Optional[str] = None
    location: Optional[str] = None
    map_x: Optional[float] = Field(None, ge=0.0, le=1.0)
    map_y: Optional[float] = Field(None, ge=0.0, le=1.0)


class PlantUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=100)
    description: Optional[str] = None
    location: Optional[str] = None
    map_x: Optional[float] = Field(None, ge=0.0, le=1.0)
    map_y: Optional[float] = Field(None, ge=0.0, le=1.0)


class WateringRecommendationOut(BaseModel):
    id: int
    water_amount_ml: int
    frequency_days: float
    next_watering: datetime
    urgency: str
    actions: list[str]
    care_tips: list[str]
    created_at: datetime

    model_config = {"from_attributes": True}


class AnalysisResultOut(BaseModel):
    id: int
    image_id: int
    health_score: float
    health_status: str
    growth_stage: str
    green_coverage: float
    yellow_coverage: float
    brown_coverage: float
    estimated_leaf_count: int
    hydric_stress_probability: float
    vigor_index: float
    detected_species: Optional[str] = None
    species_confidence: Optional[float] = None
    stress_class: Optional[str] = None
    stress_level: Optional[str] = None
    stress_confidence: Optional[float] = None
    farmos_log_id: Optional[str] = None
    notes: list[str]
    analyzed_at: datetime
    recommendation: Optional[WateringRecommendationOut] = None

    model_config = {"from_attributes": True}


class PlantImageOut(BaseModel):
    id: int
    image_filename: str
    captured_at: datetime
    source: str
    analysis: Optional[AnalysisResultOut] = None

    @computed_field
    @property
    def image_url(self) -> str:
        return f"/uploads/{self.image_filename}" if self.image_filename else ""

    model_config = {"from_attributes": True}


class PlantOut(BaseModel):
    id: int
    name: str
    species: Species
    description: Optional[str]
    location: Optional[str]
    map_x: Optional[float] = None
    map_y: Optional[float] = None
    created_at: datetime
    images: list[PlantImageOut] = []

    model_config = {"from_attributes": True}


class PlantSummaryOut(BaseModel):
    id: int
    name: str
    species: Species
    description: Optional[str]
    location: Optional[str]
    map_x: Optional[float] = None
    map_y: Optional[float] = None
    created_at: datetime
    latest_health_score: Optional[float] = None
    latest_health_status: Optional[str] = None
    image_count: int = 0

    model_config = {"from_attributes": True}


class AnalysisResponse(BaseModel):
    plant_id: int
    image_id: int
    model_version: str = "mobilenetv3-small"
    analysis: AnalysisResultOut

    model_config = {"protected_namespaces": ()}


class SpeciesCandidateOut(BaseModel):
    species: str
    confidence: float


class SpeciesIdentificationOut(BaseModel):
    detected_species: Optional[str] = None
    species_confidence: Optional[float] = None
    is_wheat: bool = False
    top_species: list[SpeciesCandidateOut] = []
    stress_class: Optional[str] = None
    stress_level: Optional[str] = None
    stress_label: Optional[str] = None
    stress_confidence: Optional[float] = None
    hydric_stress_probability: Optional[float] = None
    device: str = "cpu"
    inference_ms: float = 0.0
