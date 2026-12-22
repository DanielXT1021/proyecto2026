from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from contextlib import asynccontextmanager
import os
from sqlalchemy import text

from app.core.config import settings
from app.core.database import engine, Base, SessionLocal
from app.api.router import api_router
from app.services.mobilenet_classifier import mobilenet_classifier
from app.services.farmos_client import farmos_service

os.makedirs(settings.UPLOADS_DIR, exist_ok=True)


def _ensure_sqlite_analysis_columns() -> None:
    """Migración ligera para bases SQLite existentes al añadir columnas MobileNetV3 y FarmOS."""
    if not str(engine.url).startswith("sqlite"):
        return
    migrations = {
        "plants": {
            "farmos_asset_id": "VARCHAR(64)",
            "map_x": "FLOAT",
            "map_y": "FLOAT",
        },
        "plant_images": {
            "farmos_file_id": "VARCHAR(64)",
        },
        "analysis_results": {
            "detected_species": "VARCHAR(120)",
            "species_confidence": "FLOAT",
            "stress_class": "VARCHAR(30)",
            "stress_level": "VARCHAR(10)",
            "stress_confidence": "FLOAT",
            "farmos_log_id": "VARCHAR(64)",
        },
    }
    with engine.begin() as conn:
        for table_name, cols in migrations.items():
            rows = conn.execute(text(f"PRAGMA table_info({table_name})")).fetchall()
            existing = {row[1] for row in rows}
            for col_name, col_type in cols.items():
                if col_name not in existing:
                    conn.execute(
                        text(f"ALTER TABLE {table_name} ADD COLUMN {col_name} {col_type}")
                    )


@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    _ensure_sqlite_analysis_columns()
    os.makedirs(settings.UPLOADS_DIR, exist_ok=True)
    db = SessionLocal()
    try:
        farmos_service.ensure_env_autoconnect(db)
    finally:
        db.close()
    yield


app = FastAPI(
    title=settings.APP_NAME,
    description="Plataforma modular de análisis fitosanitario, telemetría óptica de inclinación y riego inteligente",
    version=settings.APP_VERSION,
    lifespan=lifespan,
)

# CORS abierto por configuración para permitir acceso fluido desde la PWA móvil y clientes nativos
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.mount("/uploads", StaticFiles(directory=settings.UPLOADS_DIR), name="uploads")
app.include_router(api_router, prefix="/api/v1")


_WEB_DIST_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "web_dist"
)


@app.get("/")
def root():
    index_path = os.path.join(_WEB_DIST_DIR, "index.html")
    if os.path.isfile(index_path):
        return FileResponse(index_path)
    return {
        "app": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "contract": "2.0-dto",
        "docs": "/docs",
    }


@app.get("/health")
def health():
    mn_status = mobilenet_classifier.get_status(ensure_loaded=False)
    return {
        "status": "healthy",
        "version": settings.APP_VERSION,
        "models": {
            "mobilenetv3_stress": mn_status["stress_model_loaded"],
            "mobilenetv3_species": mn_status["species_model_loaded"],
            "device": mn_status["device"],
        },
    }


# Servir la PWA compilada si existe carpeta web_dist/ junto al backend (producción unificada)
if os.path.isdir(_WEB_DIST_DIR):
    app.mount("/", StaticFiles(directory=_WEB_DIST_DIR, html=True), name="pwa")
