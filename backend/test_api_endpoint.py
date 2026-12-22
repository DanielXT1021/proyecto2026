"""
Pruebas de integración funcionales con FastAPI TestClient (Agh2info).
Valida:
  1. Carga de los modelos MobileNetV3-Small (estrés hídrico + identificador de especies).
  2. Registro de 2 ejemplares de trigo (Ejemplar A + Ejemplar B de control).
  3. Envío de la misma fotografía de trigo 2 veces al Ejemplar A (almacenamiento independiente).
  4. Orden cronológico del historial de imágenes y aislamiento del ejemplar de control (0 registros).
  5. Recuperación HTTP de las fotografías almacenadas en /uploads/.
  6. Manejo de errores: archivo no admitido (400), imagen corrupta (400),
     imagen que no es trigo (422) e identificador de planta inexistente (404).
  7. Batería comparativa sobre múltiples fotografías reales de trigo (humedad óptima vs estrés).
"""

import hashlib
import os
import sys
import time
from datetime import datetime
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(__file__))

from app.main import app
from app.core.database import Base, engine
from app.core.config import settings
from app.services.mobilenet_classifier import mobilenet_classifier


def _collect_unique_wheat_images() -> list[tuple[str, bytes]]:
    uploads_dir = os.path.join(os.path.dirname(__file__), "uploads")
    candidates = sorted(
        f
        for f in os.listdir(uploads_dir)
        if f.lower().endswith((".jpg", ".jpeg", ".png"))
        and not f.endswith("_segmented.jpg")
        and not f.startswith("seg_")
    )
    seen_hashes: set[str] = set()
    wheat_images: list[tuple[str, bytes]] = []
    for name in candidates:
        path = os.path.join(uploads_dir, name)
        data = open(path, "rb").read()
        digest = hashlib.md5(data).hexdigest()
        if digest in seen_hashes:
            continue
        sp = mobilenet_classifier.predict_species(data)
        if sp and (sp.is_wheat or sp.wheat_probability >= 0.18):
            seen_hashes.add(digest)
            wheat_images.append((name, data))
    if not wheat_images:
        raise FileNotFoundError(
            "No se encontraron fotografías reales de trigo en backend/uploads/."
        )
    return wheat_images


def _find_non_wheat_image() -> bytes:
    candidate = os.path.abspath(
        os.path.join(
            os.path.dirname(__file__),
            "..",
            "flutter_app",
            "assets",
            "images",
            "plants",
            "hortaliza.jpg",
        )
    )
    if os.path.isfile(candidate):
        return open(candidate, "rb").read()
    raise FileNotFoundError("No se encontró imagen no-trigo de muestra.")


def run_integration_tests() -> None:
    report_lines: list[str] = []

    def log(msg: str) -> None:
        print(msg)
        report_lines.append(msg)

    log("=================================================================")
    log("  PRUEBAS DE INTEGRACION FUNCIONALES - FASTAPI TESTCLIENT")
    log(f"  Fecha de ejecucion: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    log("=================================================================")
    Base.metadata.create_all(bind=engine)

    wheat_images = _collect_unique_wheat_images()
    primary_name, wheat_bytes = wheat_images[0]
    non_wheat_bytes = _find_non_wheat_image()

    created_plant_ids: list[int] = []
    created_upload_files: list[str] = []

    try:
        with TestClient(app) as client:
            # 1. Salud del servidor y estado de modelos MobileNetV3-Small
            health_resp = client.get("/health")
            assert health_resp.status_code == 200, health_resp.text

            status_resp = client.get("/api/v1/analysis/models/status")
            assert status_resp.status_code == 200, status_resp.text
            mn = status_resp.json()["mobilenetv3"]
            assert mn["stress_model_loaded"] is True
            assert mn["species_model_loaded"] is True
            log(
                f"[PASS] 1. Modelos IA cargados: estres={mn['stress_classes_count']} clases, "
                f"especies={mn['species_classes_count']} clases ({mn['device']})"
            )

            # 2. Registrar 2 ejemplares: Ejemplar A (prueba) y Ejemplar B (control)
            r_a = client.post(
                "/api/v1/plants/",
                json={
                    "name": "Trigo Prueba A",
                    "species": "trigo",
                    "location": "Sector Prueba",
                },
            )
            r_b = client.post(
                "/api/v1/plants/",
                json={
                    "name": "Trigo Control B",
                    "species": "trigo",
                    "location": "Sector Control",
                },
            )
            assert r_a.status_code == 201, r_a.text
            assert r_b.status_code == 201, r_b.text
            plant_a_id = r_a.json()["id"]
            plant_b_id = r_b.json()["id"]
            created_plant_ids.extend([plant_a_id, plant_b_id])
            log(
                f"[PASS] 2. Dos ejemplares registrados: Ejemplar A (id={plant_a_id}) "
                f"y Ejemplar B de control (id={plant_b_id})"
            )

            # 3. Enviar la MISMA foto de trigo 2 veces al Ejemplar A
            obs_results = []
            for idx in (1, 2):
                resp = client.post(
                    "/api/v1/analysis/analyze",
                    data={"plant_id": str(plant_a_id), "source": "test_client"},
                    files={"file": (f"trigo_envio_{idx}.jpg", wheat_bytes, "image/jpeg")},
                )
                assert resp.status_code == 201, f"Envio {idx} fallo: {resp.text}"
                obs_results.append(resp.json())
                if idx == 1:
                    time.sleep(0.15)

            obs1, obs2 = obs_results
            assert obs1["image_id"] != obs2["image_id"]
            assert obs1["analysis"]["id"] != obs2["analysis"]["id"]
            a1 = obs1["analysis"]
            rec1 = a1["recommendation"]
            log(
                f"[PASS] 3. Dos envios de la misma foto ({primary_name}) almacenados de forma independiente "
                f"(image_id={obs1['image_id']} y {obs2['image_id']})"
            )
            log(
                f"          Diagnostico: especie={a1['detected_species']} "
                f"({a1['species_confidence']*100:.1f}%), clase={a1['stress_class']}, "
                f"salud={a1['health_score']} ({a1['health_status']}), "
                f"estres={a1['hydric_stress_probability']*100:.1f}%"
            )
            log(
                f"          Recomendacion de riego: {rec1['water_amount_ml']} ml | "
                f"cada {rec1['frequency_days']} dias | urgencia={rec1['urgency']}"
            )

            # 4. Verificar historial de imagenes, orden cronologico y aislamiento del control
            imgs_a = client.get(f"/api/v1/plants/{plant_a_id}/images").json()
            imgs_b = client.get(f"/api/v1/plants/{plant_b_id}/images").json()
            assert len(imgs_a) == 2
            assert len(imgs_b) == 0
            assert imgs_a[0]["captured_at"] >= imgs_a[1]["captured_at"]
            for item in imgs_a:
                created_upload_files.append(item["image_filename"])
            log(
                f"[PASS] 4. Aislamiento y orden cronologico verificados: "
                f"Ejemplar A={len(imgs_a)} fotos (mas reciente primero), Control B={len(imgs_b)} fotos"
            )

            # 5. Recuperacion HTTP de las fotografias almacenadas (/uploads/<archivo>)
            for item in imgs_a:
                dl = client.get(item["image_url"])
                assert dl.status_code == 200
                assert len(dl.content) == len(wheat_bytes)
            log(
                f"[PASS] 5. Recuperacion de fotografias verificada "
                f"({imgs_a[0]['image_url']} y {imgs_a[1]['image_url']})"
            )

            # 6a. Archivo no admitido -> 400
            bad_ext_resp = client.post(
                "/api/v1/analysis/analyze",
                data={"plant_id": str(plant_a_id)},
                files={"file": ("documento.txt", b"esto no es una imagen", "text/plain")},
            )
            assert bad_ext_resp.status_code == 400
            log(
                f"[PASS] 6a. Archivo no admitido rechazado -> HTTP {bad_ext_resp.status_code}: "
                f"{bad_ext_resp.json()['detail']}"
            )

            # 6b. Archivo corrupto/truncado -> 400
            corrupt_resp = client.post(
                "/api/v1/analysis/analyze",
                data={"plant_id": str(plant_a_id)},
                files={"file": ("corrupta.jpg", wheat_bytes[:40], "image/jpeg")},
            )
            assert corrupt_resp.status_code == 400
            log(
                f"[PASS] 6b. Imagen corrupta rechazada -> HTTP {corrupt_resp.status_code}: "
                f"{corrupt_resp.json()['detail']}"
            )

            # 6c. Imagen valida no-trigo -> 422 (sin guardarse en historial)
            not_wheat_resp = client.post(
                "/api/v1/analysis/analyze",
                data={"plant_id": str(plant_a_id)},
                files={"file": ("otra_planta.jpg", non_wheat_bytes, "image/jpeg")},
            )
            assert not_wheat_resp.status_code == 422
            imgs_a_after = client.get(f"/api/v1/plants/{plant_a_id}/images").json()
            assert len(imgs_a_after) == 2
            log(
                f"[PASS] 6c. Imagen no-trigo rechazada sin guardar -> HTTP {not_wheat_resp.status_code}: "
                f"{not_wheat_resp.json()['detail']}"
            )

            # 6d. Identificador de planta inexistente -> 404
            missing_plant_resp = client.post(
                "/api/v1/analysis/analyze",
                data={"plant_id": "999999"},
                files={"file": ("trigo.jpg", wheat_bytes, "image/jpeg")},
            )
            assert missing_plant_resp.status_code == 404
            log(
                f"[PASS] 6d. Planta inexistente rechazada -> HTTP {missing_plant_resp.status_code}: "
                f"{missing_plant_resp.json()['detail']}"
            )

            # 7. Bateria comparativa sobre multiples fotografias reales de trigo
            r_batch = client.post(
                "/api/v1/plants/",
                json={
                    "name": "Trigo Bateria Comparativa",
                    "species": "trigo",
                    "location": "Sector Comparativo",
                },
            )
            assert r_batch.status_code == 201
            batch_pid = r_batch.json()["id"]
            created_plant_ids.append(batch_pid)

            log(
                f"[PASS] 7. Bateria sobre {len(wheat_images)} fotos reales unicas de trigo:"
            )
            for idx, (fname, data) in enumerate(wheat_images, 1):
                resp = client.post(
                    "/api/v1/analysis/analyze",
                    data={"plant_id": str(batch_pid), "source": "wheat_batch_test"},
                    files={"file": (fname, data, "image/jpeg")},
                )
                assert resp.status_code == 201, f"Fallo foto trigo {fname}: {resp.text}"
                a = resp.json()["analysis"]
                rec = a["recommendation"]
                assert "wheat" in (a["detected_species"] or "").lower()
                log(
                    f"          [{idx}] {fname} -> {a['detected_species']} "
                    f"({a['species_confidence']*100:.1f}%) | clase={a['stress_class']} | "
                    f"salud={a['health_score']} ({a['health_status']}) | "
                    f"estres={a['hydric_stress_probability']*100:.1f}% | "
                    f"riego={rec['water_amount_ml']} ml cada {rec['frequency_days']} d ({rec['urgency']})"
                )

            for item in client.get(f"/api/v1/plants/{batch_pid}/images").json():
                created_upload_files.append(item["image_filename"])

            # Limpieza de ejemplares de prueba
            for pid in created_plant_ids:
                client.delete(f"/api/v1/plants/{pid}")
    finally:
        for fn in created_upload_files:
            p = os.path.join(os.path.dirname(__file__), settings.UPLOADS_DIR, fn)
            if os.path.isfile(p):
                try:
                    os.remove(p)
                except OSError:
                    pass

    log("=================================================================")
    log(
        f"  RESULTADO FINAL: TODAS LAS PRUEBAS PASARON "
        f"(10/10 BLOQUES OK | {len(wheat_images)} FOTOS DE TRIGO VALIDADAS)"
    )
    log("=================================================================")

    report_path = os.path.join(os.path.dirname(__file__), "reporte_pruebas_api.txt")
    with open(report_path, "w", encoding="utf-8") as rf:
        rf.write("\n".join(report_lines) + "\n")
    print(f"Reporte guardado en: {report_path}")


if __name__ == "__main__":
    run_integration_tests()
