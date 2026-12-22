import os
import sys
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(__file__))

from app.main import app
from app.core.database import SessionLocal, Base, engine
from app.models.models import Plant, Species

client = TestClient(app)

def test_api():
    print("=== Probando Endpoint FastAPI con MobileNetV3-Small + YOLO-seg ===")
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()

    # Asegurar una planta de prueba
    plant = db.query(Plant).first()
    if not plant:
        plant = Plant(name="Monstera Test", species=Species.HORTALIZA, location="Invernadero 1")
        db.add(plant)
        db.commit()
        db.refresh(plant)
    plant_id = plant.id
    db.close()

    with TestClient(app) as test_client:
        # 1. Verificar estado de modelos
        status_resp = test_client.get("/api/v1/analysis/models/status")
        assert status_resp.status_code == 200, status_resp.text
        status_data = status_resp.json()
        print(f"Estado de modelos: {status_data}")
        assert status_data["mobilenetv3"]["stress_model_loaded"] is True
        assert status_data["mobilenetv3"]["species_model_loaded"] is True

        # 2. Enviar imagen para análisis completo
        image_path = os.path.join(os.path.dirname(__file__), "uploads", "test_plant.jpg")
        with open(image_path, "rb") as f:
            response = test_client.post(
                "/api/v1/analysis/analyze",
                data={"plant_id": plant_id, "source": "test_script"},
                files={"file": ("test_plant.jpg", f, "image/jpeg")},
            )

        print(f"Status code (/analyze): {response.status_code}")
        assert response.status_code == 201, f"Error en endpoint: {response.text}"
        data = response.json()
        analysis = data["analysis"]
        print("Respuesta recibida (/analyze):")
        print(f"  • Model Version: {data['model_version']}")
        print(f"  • Image ID: {data['image_id']}")
        print(f"  • Especie MobileNetV3: {analysis.get('detected_species')} ({analysis.get('species_confidence')})")
        print(f"  • Estrés MobileNetV3: {analysis.get('stress_class')} / {analysis.get('stress_level')} ({analysis.get('stress_confidence')})")
        print(f"  • Health Score: {analysis['health_score']} ({analysis['health_status']})")
        print(f"  • Hydric Stress Prob: {analysis['hydric_stress_probability']}")
        print(f"  • Green Coverage: {analysis['green_coverage']}%")
        print(f"  • Leaf count: {analysis['estimated_leaf_count']}")
        print(f"  • Notes: {analysis['notes']}")
        print(f"  • Recomendación de riego: {analysis['recommendation']['water_amount_ml']} ml cada {analysis['recommendation']['frequency_days']} días")
        assert analysis.get("detected_species") is not None
        assert analysis.get("stress_class") is not None

        # 3. Probar endpoint directo de identificación de especie + estrés
        with open(image_path, "rb") as f:
            id_resp = test_client.post(
                "/api/v1/analysis/identify-species",
                files={"file": ("test_plant.jpg", f, "image/jpeg")},
            )
        assert id_resp.status_code == 200, id_resp.text
        id_data = id_resp.json()
        print(f"Identificación directa (/identify-species): {id_data['detected_species']} | {id_data['stress_class']} ({id_data['inference_ms']} ms)")
        assert id_data["detected_species"] is not None
        assert len(id_data["top_species"]) == 3

    print("=== Endpoint FastAPI + MobileNetV3-Small validado con éxito ===")

if __name__ == "__main__":
    test_api()
