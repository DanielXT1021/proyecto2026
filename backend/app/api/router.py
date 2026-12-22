from fastapi import APIRouter
from app.api.endpoints import plants, analysis, farmos

api_router = APIRouter()
api_router.include_router(plants.router)
api_router.include_router(analysis.router)
api_router.include_router(farmos.router)
