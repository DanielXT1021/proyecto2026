# Defensa de Agh2info · 20 minutos

Guion de ensayo para dos expositores. Las indicaciones de tiempo incluyen explicar las imágenes y los ejemplos con palabras propias. Las preguntas van después de los 20 minutos.

## 1. Apertura · Daniel · 00:00–01:00

Buenos días, integrantes de la comisión. Somos Daniel y Abraham. Imaginen que hoy reciben una fotografía de una planta con hojas caídas. ¿Cómo sabrían si empeoró desde la semana pasada? Esa pregunta motivó nuestro proyecto. Desarrollamos Agh2info para conservar las observaciones de cada ejemplar y analizar las imágenes. Hoy mostraremos cómo funciona, qué logramos medir en trigo y en qué casos todavía hace falta revisar el resultado antes de tomar una decisión de riego.

Hagan una pausa tras la pregunta. Presenten al profesor guía.

## 2. Problema · Daniel · 01:00–02:30

Señala los días 1, 8 y 15. Esta secuencia es una ilustración simulada. Imaginemos que esas fotos están mezcladas con cientos de imágenes de otros ejemplares. Para comparar dos fechas necesitamos saber si corresponden a la misma planta, cuándo las tomamos y qué observamos en cada ocasión. Incluso un cambio de ángulo podría dar la impresión de que la planta creció.

Dedica 30 segundos a comparar las fotos. Explica por qué la iluminación y el encuadre dificultan distinguir un cambio real. Cierra con la pregunta que guía el proyecto. ¿Cómo conservar esa información de forma que el encargado pueda recuperarla después?

## 3. Objetivos · Daniel · 02:30–04:00

Nuestro objetivo fue desarrollar un sistema de monitoreo visual para viveros y entornos de cultivo controlado. Lo dividimos en tres tareas que podemos evaluar por separado. Primero, conservar una fotografía y recuperarla después sin confundir ejemplares. Segundo, reconocer la categoría de la planta y, para el trigo, estimar la etapa de desarrollo y la condición hídrica. Tercero, presentar la información de manera que el encargado pueda revisarla.

Dedica unos 25 segundos a cada objetivo. Aclara que el análisis hídrico se estudió únicamente en trigo. Un vivero puede registrar una ornamental sin que eso valide el diagnóstico de estrés para esa especie.

## 4. Recorrido móvil · Daniel · 04:00–06:00

Usa cada pantalla durante 35 segundos. Primero registramos el ejemplar. La aplicación necesita distinguir dos plantas incluso cuando pertenecen a la misma especie. Luego seleccionamos la planta y abrimos la cámara. Las indicaciones de encuadre e inclinación ayudan a repetir la captura desde una posición parecida. Finalmente, podemos revisar las observaciones anteriores del ejemplar.

Señala en cada captura qué acción haría el usuario y qué información recuperaría. Retoma la pregunta inicial y explica cómo buscarías la foto anterior de una planta. Estas son capturas del prototipo. Las pruebas automatizadas que describiremos más adelante se hicieron sobre la API.

## 5. Arquitectura · Daniel · 06:00–08:00

Recorre el diagrama de izquierda a derecha. Durante 40 segundos sigue una foto desde Flutter hasta la API. El teléfono envía la imagen con el identificador del ejemplar. FastAPI verifica que exista antes de iniciar el procesamiento.

Dedica 40 segundos al análisis. El servidor prepara la imagen para los modelos de PyTorch y usa OpenCV para obtener indicadores de color. La ejecución remota requiere conexión.

En los últimos 40 segundos sigue el camino de vuelta. El servidor guarda la foto y el resultado y permite recuperarlos desde el historial. Si el usuario envía dos veces una misma foto, esperamos dos registros independientes. Esa propiedad se comprueba en las pruebas de integración.

## 6. Modelos · Daniel · 08:00–10:00

Presenta las dos tareas durante 40 segundos. El primer modelo distingue 47 categorías ornamentales y trigo. El segundo trabaja con trigo porque contamos con imágenes etiquetadas por etapa y condición hídrica. No extrapolamos esos resultados a especies ornamentales.

Durante 50 segundos recorre una fila de la tabla. Cada clase combina una de tres etapas con una de cinco condiciones. Una respuesta puede acertar la etapa y equivocarse en la severidad. Explica el ejemplo RJ–OM señalando su fila y columna.

En 30 segundos aclara que el filtro para activar al especialista se probó en una demostración y su integración en la aplicación sigue pendiente. Cede la palabra. Abraham explicará cómo evaluamos cada componente y qué ocurrió al probarlos juntos.

## 7. Evaluación · Abraham · 10:00–11:30

Gracias, Daniel. Primero distinguimos el rendimiento de los modelos del funcionamiento de la aplicación. Para el identificador reservamos el 20 % de las imágenes para validación. Para el especialista comparamos las versiones Small y Large con AdamW y SGD mediante cinco pliegues. En cada ronda una parte sirve para validar y las demás para entrenar. Evaluamos después la configuración seleccionada en 150 imágenes de prueba.

Dedica los últimos 30 segundos a explicar la prueba funcional. Enviamos dos veces una fotografía al primer ejemplar y mantuvimos un segundo ejemplar como control. La API devolvió dos observaciones para el primero y ninguna para el segundo. Esto comprueba que los historiales se mantienen separados.

## 8. Identificación de especies · Abraham · 11:30–13:00

La exactitud nos dice cuántas imágenes se clasificaron correctamente en el conjunto completo. Para evitar que las categorías más frecuentes dominen la lectura, también usamos el F1 macro. Este indicador da el mismo peso a cada categoría y combina precisión y sensibilidad.

Señala la barra naranja y la línea roja. En validación, las 60 fotos de trigo se reconocieron correctamente. Eso no implica que cualquier foto tomada desde un teléfono vaya a obtener el mismo resultado. Compara con Yucca, cuyo F1 fue 0,6667. Termina explicando que el segundo modelo tiene una tarea distinta, por lo que no corresponde comparar directamente las dos exactitudes.

## 9. Clasificación conjunta · Abraham · 13:00–15:00

Durante 40 segundos explica cómo leer la matriz. Comparamos la etiqueta real de cada foto con la predicción. La diagonal muestra coincidencias. Había diez imágenes por cada una de las quince clases.

Durante los siguientes 40 segundos explica el denominador. Para contar un acierto debían coincidir la etapa y la condición hídrica. Al sumar la diagonal obtuvimos 130 aciertos en 150 fotografías. Por eso informamos un 86,67 %.

Dedica 40 segundos a los errores. En las 20 imágenes restantes la etapa era correcta. En doce hubo una diferencia de un nivel de severidad y en ocho, de dos niveles. ¿Qué consecuencias tiene esto cuando una planta muestra el déficit más severo?

## 10. Estrés extremo · Abraham · 15:00–17:00

Ahora cambiamos el denominador. De las 150 fotos, 30 correspondían al nivel extremo. Solo 16 recibieron esa etiqueta. Esto equivale a una sensibilidad del 53,33 % para esa condición. No contradice la exactitud global porque ahora nos preguntamos qué ocurrió dentro de un subconjunto.

Recorre las tres etapas. En RJ acertamos nueve casos de diez. En HF fueron cuatro. En FM fueron tres y los otros siete pasaron a la categoría moderada. Dedica 40 segundos a explicar por qué subestimar la severidad podría afectar la prioridad de revisión. Cada etapa tiene apenas diez ejemplos extremos y debemos ampliar la prueba antes de generalizar.

Transición. Veamos ahora cómo una predicción incierta llegó al módulo de riego.

## 11. Recomendación de riego · Abraham · 17:00–18:30

Señala la pantalla como ejemplo de la interfaz. Los datos del caso provienen de una prueba local de la API. El ejemplar estaba registrado como trigo. El primer modelo propuso otra especie con confianza baja, pero el especialista procesó la misma imagen. Las reglas usaron la especie registrada y la API guardó una recomendación.

Lee los valores y explica qué demuestran. Confirmamos que el sistema puede generar y guardar una orientación. Para saber si ese volumen es adecuado hace falta observar la respuesta de la planta después del riego. Proponemos pedir otra foto cuando la identificación sea incierta y comprobar que el especialista solo se active para trigo.

## 12. Conclusiones · Abraham · 18:30–20:00

Volvamos a la primera foto. Ahora podemos buscar el ejemplar, recuperar sus observaciones y comparar qué se registró en distintas fechas. Ese historial es el aporte práctico que pudimos verificar en la API. También evaluamos dos modelos y localizamos una limitación concreta en la clasificación del estrés extremo.

Explica las prioridades en orden. Primero, verificar el recorrido completo en el teléfono e integrar el filtro de especie. Segundo, ampliar la evaluación de casos extremos. Tercero, contrastar las orientaciones con observaciones posteriores al riego en viveros.

Cierra mirando a la comisión. Nuestro aporte es que el encargado pueda revisar la evolución de la planta con sus fotografías y resultados, y reconocer cuándo la predicción requiere revisión. Muchas gracias. Quedamos atentos a sus preguntas.
