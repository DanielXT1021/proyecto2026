# Modelos de Inteligencia Artificial (Backend AgroVision)

Este directorio contiene los pesos entrenados integrados desde el repositorio `AbrahamZapataHT/mobilenetv3-estres-hidrico-vivero`:

1. **`mejor_modelo_small_AdamW.pth`** (~6.0 MB)
   - Arquitectura: `MobileNetV3-Small` (`torchvision.models.mobilenet_v3_small`), capa clasificadora final de 15 clases.
   - Tarea: Clasificación de estrés hídrico en 3 cultivares (`FM`, `HF`, `RJ`) y 5 niveles de humedad/sequía:
     - `OM`: Humedad óptima (sin estrés)
     - `LD`: Estrés hídrico leve
     - `MD`: Estrés hídrico moderado
     - `SD`: Estrés hídrico severo
     - `ED`: Estrés hídrico extremo
   - Accuracy en test reportado: 86.67% (~4 ms por imagen en GPU).

2. **`modelo_identificador_especies.pth`** (~6.1 MB) + **`clases_especies.json`**
   - Arquitectura: `MobileNetV3-Small`, capa clasificadora final de 48 clases de especies vegetales (incluyendo `Wheat` y 47 especies ornamentales/vivero).
   - Accuracy en validación reportado: 89.12% (Macro F1: 0.8879).
