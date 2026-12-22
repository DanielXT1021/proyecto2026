import logging
from datetime import datetime, timedelta
from typing import Optional

import httpx
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.models import AnalysisResult, FarmOSConnection, Plant, PlantImage, Species

logger = logging.getLogger(__name__)


def _normalize_url(url: str) -> str:
    cleaned = url.strip()
    while cleaned.endswith("/"):
        cleaned = cleaned[:-1]
    return cleaned


class FarmOSService:
    """
    Cliente OAuth2 + JSON:API para usar farmOS (v2/v3) como base de datos
    y almacenamiento de plantas (asset--plant), fotos (file--file) y
    observaciones/análisis de riego (log--observation).
    """

    def _get_active_connection(self, db: Session) -> Optional[FarmOSConnection]:
        return (
            db.query(FarmOSConnection)
            .filter(FarmOSConnection.is_active.is_(True))
            .order_by(FarmOSConnection.id.desc())
            .first()
        )

    def _request_oauth_token(self, base_url: str, form_data: dict) -> dict:
        token_url = f"{_normalize_url(base_url)}/oauth/token"
        with httpx.Client(timeout=15.0) as client:
            resp = client.post(
                token_url,
                data=form_data,
                headers={"Accept": "application/json"},
            )
            if resp.status_code >= 400:
                detail = resp.text[:300]
                raise ValueError(
                    f"FarmOS OAuth2 rechazó las credenciales ({resp.status_code}): {detail}"
                )
            return resp.json()

    def connect_password_grant(
        self,
        db: Session,
        base_url: str,
        client_id: str,
        username: str,
        password: str,
        client_secret: Optional[str] = None,
        scope: str = "farm_manager",
    ) -> FarmOSConnection:
        clean_url = _normalize_url(base_url)
        form_data = {
            "grant_type": "password",
            "client_id": client_id.strip() or "farm",
            "username": username.strip(),
            "password": password,
            "scope": scope.strip() or "farm_manager",
        }
        if client_secret and client_secret.strip():
            form_data["client_secret"] = client_secret.strip()

        token_payload = self._request_oauth_token(clean_url, form_data)
        return self._save_token_session(
            db=db,
            base_url=clean_url,
            client_id=form_data["client_id"],
            client_secret=client_secret.strip() if client_secret else None,
            scope=form_data["scope"],
            username=username.strip(),
            token_payload=token_payload,
        )

    def connect_authorization_code(
        self,
        db: Session,
        base_url: str,
        client_id: str,
        code: str,
        redirect_uri: str,
        client_secret: Optional[str] = None,
        scope: str = "farm_manager",
    ) -> FarmOSConnection:
        clean_url = _normalize_url(base_url)
        form_data = {
            "grant_type": "authorization_code",
            "client_id": client_id.strip() or "farm",
            "code": code.strip(),
            "redirect_uri": redirect_uri.strip(),
        }
        if client_secret and client_secret.strip():
            form_data["client_secret"] = client_secret.strip()

        token_payload = self._request_oauth_token(clean_url, form_data)
        return self._save_token_session(
            db=db,
            base_url=clean_url,
            client_id=form_data["client_id"],
            client_secret=client_secret.strip() if client_secret else None,
            scope=scope,
            username="oauth_user",
            token_payload=token_payload,
        )

    def _save_token_session(
        self,
        db: Session,
        base_url: str,
        client_id: str,
        client_secret: Optional[str],
        scope: str,
        username: Optional[str],
        token_payload: dict,
    ) -> FarmOSConnection:
        # Desactivar sesiones anteriores
        db.query(FarmOSConnection).update({FarmOSConnection.is_active: False})

        expires_in = int(token_payload.get("expires_in", 3600))
        expires_at = datetime.utcnow() + timedelta(seconds=expires_in)

        conn = FarmOSConnection(
            base_url=base_url,
            client_id=client_id,
            client_secret=client_secret,
            scope=scope,
            username=username,
            access_token=token_payload.get("access_token"),
            refresh_token=token_payload.get("refresh_token"),
            expires_at=expires_at,
            is_active=True,
            updated_at=datetime.utcnow(),
        )
        db.add(conn)
        db.commit()
        db.refresh(conn)
        return conn

    def disconnect(self, db: Session) -> None:
        db.query(FarmOSConnection).update(
            {
                FarmOSConnection.is_active: False,
                FarmOSConnection.access_token: None,
                FarmOSConnection.refresh_token: None,
            }
        )
        db.commit()

    def ensure_env_autoconnect(self, db: Session) -> None:
        """Si hay credenciales FARMOS_* en .env y no existe sesión activa, conecta automáticamente."""
        if self._get_active_connection(db) is not None:
            return
        if settings.FARMOS_URL and settings.FARMOS_USERNAME and settings.FARMOS_PASSWORD:
            try:
                self.connect_password_grant(
                    db=db,
                    base_url=settings.FARMOS_URL,
                    client_id=settings.FARMOS_CLIENT_ID,
                    username=settings.FARMOS_USERNAME,
                    password=settings.FARMOS_PASSWORD,
                    client_secret=settings.FARMOS_CLIENT_SECRET or None,
                    scope=settings.FARMOS_SCOPE,
                )
                logger.info("Conectado automáticamente a farmOS vía OAuth2 (%s)", settings.FARMOS_URL)
            except Exception as exc:
                logger.warning("No se pudo autoconectar a farmOS desde .env: %s", exc)

    def _get_valid_session(self, db: Session) -> Optional[FarmOSConnection]:
        conn = self._get_active_connection(db)
        if not conn or not conn.access_token:
            return None

        # Refrescar token automáticamente si vence en menos de 60 segundos
        if conn.expires_at and conn.expires_at <= datetime.utcnow() + timedelta(seconds=60):
            if not conn.refresh_token:
                return None
            try:
                form_data = {
                    "grant_type": "refresh_token",
                    "refresh_token": conn.refresh_token,
                    "client_id": conn.client_id,
                }
                if conn.client_secret:
                    form_data["client_secret"] = conn.client_secret
                payload = self._request_oauth_token(conn.base_url, form_data)
                conn.access_token = payload.get("access_token", conn.access_token)
                if payload.get("refresh_token"):
                    conn.refresh_token = payload["refresh_token"]
                expires_in = int(payload.get("expires_in", 3600))
                conn.expires_at = datetime.utcnow() + timedelta(seconds=expires_in)
                conn.updated_at = datetime.utcnow()
                db.commit()
            except Exception as exc:
                logger.warning("Error renovando token OAuth2 de farmOS: %s", exc)
                return None
        return conn

    def get_status(self, db: Session) -> dict:
        conn = self._get_active_connection(db)
        plants_synced = db.query(Plant).filter(Plant.farmos_asset_id.isnot(None)).count()
        logs_synced = (
            db.query(AnalysisResult)
            .filter(AnalysisResult.farmos_log_id.isnot(None))
            .count()
        )
        if not conn or not conn.access_token:
            return {
                "connected": False,
                "base_url": settings.FARMOS_URL or "",
                "username": settings.FARMOS_USERNAME or "",
                "client_id": settings.FARMOS_CLIENT_ID or "farm",
                "expires_at": None,
                "plants_synced": plants_synced,
                "logs_synced": logs_synced,
            }
        return {
            "connected": True,
            "base_url": conn.base_url,
            "username": conn.username or "",
            "client_id": conn.client_id,
            "expires_at": conn.expires_at.isoformat() if conn.expires_at else None,
            "plants_synced": plants_synced,
            "logs_synced": logs_synced,
        }

    # ── Operaciones JSON:API (BD y almacenamiento de fotos en farmOS) ──────────

    def _ensure_plant_type(self, conn: FarmOSConnection, species_name: str) -> Optional[str]:
        """Busca o crea el término de taxonomía plant_type requerido por FarmOS 3.x."""
        label = species_name.strip().capitalize() or "Trigo"
        headers = {
            "Authorization": f"Bearer {conn.access_token}",
            "Content-Type": "application/vnd.api+json",
            "Accept": "application/vnd.api+json",
        }
        try:
            with httpx.Client(timeout=12.0) as client:
                get_resp = client.get(
                    f"{conn.base_url}/api/taxonomy_term/plant_type",
                    params={"filter[name]": label},
                    headers=headers,
                )
                if get_resp.status_code == 200:
                    items = get_resp.json().get("data", [])
                    if items:
                        return items[0].get("id")

                create_resp = client.post(
                    f"{conn.base_url}/api/taxonomy_term/plant_type",
                    json={
                        "data": {
                            "type": "taxonomy_term--plant_type",
                            "attributes": {"name": label},
                        }
                    },
                    headers=headers,
                )
                if create_resp.status_code in (200, 201):
                    return create_resp.json().get("data", {}).get("id")
        except Exception as exc:
            logger.warning("No se pudo obtener/crear plant_type en farmOS: %s", exc)
        return None

    def create_plant_asset(self, db: Session, plant: Plant) -> Optional[str]:
        conn = self._get_valid_session(db)
        if not conn:
            return None

        plant_type_id = self._ensure_plant_type(conn, plant.species.value)

        notes_lines = [f"Especie: {plant.species.value}"]
        if plant.location:
            notes_lines.append(f"Ubicación: {plant.location}")
        if plant.description:
            notes_lines.append(plant.description)

        data_payload: dict = {
            "type": "asset--plant",
            "attributes": {
                "name": plant.name,
                "status": "active",
                "notes": {
                    "value": "\n".join(notes_lines),
                    "format": "default",
                },
            },
        }
        if plant_type_id:
            data_payload["relationships"] = {
                "plant_type": {
                    "data": [
                        {
                            "type": "taxonomy_term--plant_type",
                            "id": plant_type_id,
                        }
                    ]
                }
            }
        body = {"data": data_payload}
        try:
            with httpx.Client(timeout=15.0) as client:
                resp = client.post(
                    f"{conn.base_url}/api/asset/plant",
                    json=body,
                    headers={
                        "Authorization": f"Bearer {conn.access_token}",
                        "Content-Type": "application/vnd.api+json",
                        "Accept": "application/vnd.api+json",
                    },
                )
                if resp.status_code in (200, 201):
                    uuid = resp.json().get("data", {}).get("id")
                    if uuid:
                        plant.farmos_asset_id = uuid
                        db.commit()
                        return uuid
                logger.warning("farmOS create_plant_asset (%s): %s", resp.status_code, resp.text[:200])
        except Exception as exc:
            logger.warning("No se pudo guardar planta en farmOS: %s", exc)
        return None

    def delete_plant_asset(self, db: Session, farmos_asset_id: Optional[str]) -> bool:
        if not farmos_asset_id:
            return False
        conn = self._get_valid_session(db)
        if not conn:
            return False
        try:
            with httpx.Client(timeout=12.0) as client:
                resp = client.delete(
                    f"{conn.base_url}/api/asset/plant/{farmos_asset_id}",
                    headers={"Authorization": f"Bearer {conn.access_token}"},
                )
                return resp.status_code in (200, 204)
        except Exception as exc:
            logger.warning("No se pudo eliminar planta en farmOS: %s", exc)
            return False

    def upload_observation_image(
        self,
        db: Session,
        image_bytes: bytes,
        filename: str,
    ) -> Optional[str]:
        conn = self._get_valid_session(db)
        if not conn:
            return None
        safe_name = filename or "agrovision_capture.jpg"
        try:
            with httpx.Client(timeout=25.0) as client:
                resp = client.post(
                    f"{conn.base_url}/api/log/observation/image",
                    content=image_bytes,
                    headers={
                        "Authorization": f"Bearer {conn.access_token}",
                        "Content-Type": "application/octet-stream",
                        "Content-Disposition": f'file; filename="{safe_name}"',
                        "Accept": "application/vnd.api+json",
                    },
                )
                if resp.status_code in (200, 201):
                    return resp.json().get("data", {}).get("id")
                logger.warning("farmOS upload_image (%s): %s", resp.status_code, resp.text[:200])
        except Exception as exc:
            logger.warning("No se pudo subir foto a farmOS: %s", exc)
        return None

    def create_observation_log(
        self,
        db: Session,
        plant: Plant,
        plant_image: PlantImage,
        analysis: AnalysisResult,
        image_bytes: Optional[bytes] = None,
        water_ml: Optional[int] = None,
        freq_days: Optional[float] = None,
    ) -> Optional[str]:
        conn = self._get_valid_session(db)
        if not conn:
            return None

        # Asegurar que la planta exista como asset en farmOS
        if not plant.farmos_asset_id:
            self.create_plant_asset(db, plant)

        file_uuid = plant_image.farmos_file_id
        if not file_uuid and image_bytes:
            file_uuid = self.upload_observation_image(db, image_bytes, plant_image.image_filename)
            if file_uuid:
                plant_image.farmos_file_id = file_uuid
                db.commit()

        summary_lines = [
            f"Salud: {analysis.health_score:.0f}/100 ({analysis.health_status})",
            f"Estrés hídrico: {analysis.hydric_stress_probability * 100:.0f}%",
        ]
        if analysis.detected_species:
            summary_lines.append(f"Especie IA: {analysis.detected_species}")
        if analysis.stress_level:
            summary_lines.append(f"Nivel hídrico IA: {analysis.stress_level}")
        if water_ml and freq_days:
            summary_lines.append(f"Riego sugerido: {water_ml} ml cada {freq_days:.1f} días")

        relationships: dict = {}
        if plant.farmos_asset_id:
            relationships["asset"] = {
                "data": [{"type": "asset--plant", "id": plant.farmos_asset_id}]
            }
        if file_uuid:
            relationships["image"] = {
                "data": [{"type": "file--file", "id": file_uuid}]
            }

        body = {
            "data": {
                "type": "log--observation",
                "attributes": {
                    "name": f"Revisión {plant.name}",
                    "timestamp": int(analysis.analyzed_at.timestamp()),
                    "status": "done",
                    "notes": {
                        "value": "\n".join(summary_lines),
                        "format": "default",
                    },
                },
                "relationships": relationships,
            }
        }
        try:
            with httpx.Client(timeout=20.0) as client:
                resp = client.post(
                    f"{conn.base_url}/api/log/observation",
                    json=body,
                    headers={
                        "Authorization": f"Bearer {conn.access_token}",
                        "Content-Type": "application/vnd.api+json",
                        "Accept": "application/vnd.api+json",
                    },
                )
                if resp.status_code in (200, 201):
                    log_uuid = resp.json().get("data", {}).get("id")
                    if log_uuid:
                        analysis.farmos_log_id = log_uuid
                        db.commit()
                        return log_uuid
                logger.warning("farmOS create_observation_log (%s): %s", resp.status_code, resp.text[:200])
        except Exception as exc:
            logger.warning("No se pudo guardar observación en farmOS: %s", exc)
        return None

    def sync_bidirectional(self, db: Session) -> dict:
        conn = self._get_valid_session(db)
        if not conn:
            raise ValueError("FarmOS no está conectado. Inicia sesión con OAuth2 primero.")

        pulled_plants = 0
        pushed_plants = 0
        pushed_logs = 0

        # 1. Traer plantas existentes desde farmOS
        try:
            with httpx.Client(timeout=20.0) as client:
                resp = client.get(
                    f"{conn.base_url}/api/asset/plant",
                    headers={
                        "Authorization": f"Bearer {conn.access_token}",
                        "Accept": "application/vnd.api+json",
                    },
                )
                if resp.status_code == 200:
                    for item in resp.json().get("data", []):
                        asset_id = item.get("id")
                        attrs = item.get("attributes", {})
                        name = attrs.get("name") or "Planta FarmOS"
                        exists = (
                            db.query(Plant)
                            .filter(Plant.farmos_asset_id == asset_id)
                            .first()
                        )
                        if not exists:
                            notes_val = ""
                            if isinstance(attrs.get("notes"), dict):
                                notes_val = attrs["notes"].get("value") or ""
                            new_plant = Plant(
                                name=name[:100],
                                species=Species.TRIGO,
                                description=notes_val[:500] if notes_val else "Importada desde FarmOS",
                                farmos_asset_id=asset_id,
                            )
                            db.add(new_plant)
                            pulled_plants += 1
                    db.commit()
        except Exception as exc:
            logger.warning("Error trayendo plantas desde farmOS: %s", exc)

        # 2. Subir plantas locales sin sincronizar
        unsynced_plants = db.query(Plant).filter(Plant.farmos_asset_id.is_(None)).all()
        for p in unsynced_plants:
            if self.create_plant_asset(db, p):
                pushed_plants += 1

        # 3. Subir análisis locales sin sincronizar
        unsynced_analyses = (
            db.query(AnalysisResult)
            .filter(AnalysisResult.farmos_log_id.is_(None))
            .all()
        )
        for a in unsynced_analyses:
            img = a.image
            if not img or not img.plant:
                continue
            rec = a.recommendation
            if self.create_observation_log(
                db=db,
                plant=img.plant,
                plant_image=img,
                analysis=a,
                water_ml=rec.water_amount_ml if rec else None,
                freq_days=rec.frequency_days if rec else None,
            ):
                pushed_logs += 1

        return {
            "pulled_plants": pulled_plants,
            "pushed_plants": pushed_plants,
            "pushed_logs": pushed_logs,
        }


farmos_service = FarmOSService()
