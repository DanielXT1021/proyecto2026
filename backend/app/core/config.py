from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    APP_NAME: str = "Agh2info API"
    APP_VERSION: str = "2.0.0"
    DATABASE_URL: str = "sqlite:///./vivero_ia.db"
    UPLOADS_DIR: str = "uploads"
    MAX_IMAGE_SIZE_MB: int = 10
    API_HOST: str = "0.0.0.0"
    API_PORT: int = 8000
    DEBUG: bool = True
    CORS_ORIGINS: list[str] = ["*"]

    # Configuración de modelos IA (MobileNetV3-Small)
    ENABLE_MOBILENET_MODELS: bool = True
    AI_DEVICE: str = "auto"
    MOBILENET_STRESS_MODEL_PATH: str = "models/mejor_modelo_small_AdamW.pth"
    MOBILENET_SPECIES_MODEL_PATH: str = "models/modelo_identificador_especies.pth"
    MOBILENET_SPECIES_CLASSES_PATH: str = "models/clases_especies.json"

    # Integración FarmOS (OAuth2 + JSON:API para BD y almacenamiento)
    FARMOS_URL: str = ""
    FARMOS_CLIENT_ID: str = "farm"
    FARMOS_CLIENT_SECRET: str = ""
    FARMOS_USERNAME: str = ""
    FARMOS_PASSWORD: str = ""
    FARMOS_SCOPE: str = "farm_manager"

    model_config = {"env_file": ".env", "case_sensitive": True}


settings = Settings()
