from typing import Optional
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.services.farmos_client import farmos_service

router = APIRouter(prefix="/farmos", tags=["farmos"])


class FarmOSConnectRequest(BaseModel):
    base_url: str = Field(..., min_length=4, description="URL base de la instancia farmOS")
    client_id: str = Field("farm", min_length=1)
    client_secret: Optional[str] = None
    username: str = Field(..., min_length=1)
    password: str = Field(..., min_length=1)
    scope: str = "farm_manager"


class FarmOSAuthCodeRequest(BaseModel):
    base_url: str = Field(..., min_length=4)
    client_id: str = Field("farm", min_length=1)
    client_secret: Optional[str] = None
    code: str = Field(..., min_length=1)
    redirect_uri: str = Field(..., min_length=4)
    scope: str = "farm_manager"


@router.get("/status")
def farmos_status(db: Session = Depends(get_db)):
    return farmos_service.get_status(db)


@router.post("/connect")
def farmos_connect(payload: FarmOSConnectRequest, db: Session = Depends(get_db)):
    try:
        farmos_service.connect_password_grant(
            db=db,
            base_url=payload.base_url,
            client_id=payload.client_id,
            username=payload.username,
            password=payload.password,
            client_secret=payload.client_secret,
            scope=payload.scope,
        )
        return farmos_service.get_status(db)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    except Exception as exc:
        raise HTTPException(
            status_code=502,
            detail=f"No se pudo conectar con FarmOS ({payload.base_url}): {exc}",
        )


@router.post("/connect-code")
def farmos_connect_code(payload: FarmOSAuthCodeRequest, db: Session = Depends(get_db)):
    try:
        farmos_service.connect_authorization_code(
            db=db,
            base_url=payload.base_url,
            client_id=payload.client_id,
            code=payload.code,
            redirect_uri=payload.redirect_uri,
            client_secret=payload.client_secret,
            scope=payload.scope,
        )
        return farmos_service.get_status(db)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Error OAuth2 con FarmOS: {exc}")


@router.post("/disconnect")
def farmos_disconnect(db: Session = Depends(get_db)):
    farmos_service.disconnect(db)
    return farmos_service.get_status(db)


@router.post("/sync")
def farmos_sync(db: Session = Depends(get_db)):
    try:
        result = farmos_service.sync_bidirectional(db)
        return {
            "ok": True,
            **result,
            "status": farmos_service.get_status(db),
        }
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
