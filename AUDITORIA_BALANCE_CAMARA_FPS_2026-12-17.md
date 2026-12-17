# Auditoría de cámara, rendimiento y dificultad

## Cambios locales de esta revisión

- La cámara puede reducir su zoom por debajo de `0.6` cuando el tamaño del mapa no cabe en la ventana. El mapa generado mide 40 × 22 celdas de 64 px (2560 × 1408 px); en una ventana 960 × 540, el zoom de encuadre completo es aproximadamente `0.375`.
- El menú inicial ofrece `NORMAL` y `TRYHARD`, y guarda la elección con el número de jugadores.
- En Normal, la vida calculada de los jefes se reduce al 72 % de la actual; el daño recibido por el jugador baja al 85 %, y la vida de los enemigos al 90 %.
- En Tryhard, la vida de los jefes baja al 80 % de la actual, el daño recibido sube al 130 % y la vida de los enemigos al 115 %.
- Estas escalas de dificultad se aplican además del escalado existente por número de jugadores. La vida de jefes también escala después del mínimo configurado, para que Normal sí reduzca los jefes que usan ese mínimo.
- Las animaciones de carrera `Melee_Run` y `Ranged_Run` pasan de 10 a 12 fps de reproducción. Esto suaviza el movimiento visual, pero no aumenta los FPS reales del juego.
- La probabilidad base de curación pasa a un mínimo de 50 % en Normal y 30 % en Tryhard. Tras dos o cuatro resultados seguidos sin cura, respectivamente, el siguiente lanzamiento de power-up garantiza una cura. El contador mide lanzamientos generados, no objetos recogidos.

## Hallazgos

### Rendimiento

No encontré un límite declarado de FPS ni cambios de `Engine.time_scale` en el código revisado. Ejecuté un benchmark gráfico temporal en Godot 4.7.2 con una ventana de 60 Hz y VSync desactivado: con el juego y la oleada de fase 1 dio 32 FPS de mediana, 30 FPS en el percentil 10, 1,75 ms de física y 36 draw calls. Al retirar la escena del juego, el benchmark vacío siguió en 37 FPS de mediana y 30 FPS en el percentil 10, con 0,15 ms de física y 0 draw calls. La escena del juego solo reduce unos 5 FPS; la limitación principal persiste sin ella, fuera de la simulación del juego.

La medición no apunta a pathfinding ni a física como causa. No identifica aún qué componente externo limita el bucle gráfico del proceso (por ejemplo, el compositor/controlador de pantalla o el entorno del editor), pero demuestra que optimizar enemigos no resolvería por sí solo el suelo de ~30 FPS. No se encontró un tope de FPS del proyecto y el benchmark confirmó `Engine.max_fps = 0`.

Hay candidatos que podrían añadir coste durante una oleada concurrida: varios enemigos recorren el grupo completo de enemigos para separación y colisiones entre aliados, y algunos actores/dibujos personalizados llaman a `queue_redraw()` cada frame. En la prueba base no dominaron el resultado frente al benchmark vacío. Una comparación con una oleada densa sigue siendo necesaria para medir su coste incremental.

### Jefes, curación y dificultad

La vida de los jefes se calcula con el DPS teórico de las animaciones del jugador y una fracción de actividad de ataque. Ese cálculo no incluye fallos de golpes, desplazamiento, fases de invulnerabilidad ni tiempo de aprendizaje; puede sobreestimar el daño real y alargar los combates. Ambos modos reducen vida de jefes; Tryhard aumenta la presión con enemigos más resistentes y golpes más dañinos, sin hacer jefes más esponjosos.

La curación antes era aleatoria al 30 % en el juego normal y no tenía garantía por racha. Esto permitía varias recogidas seguidas sin recuperar vida; ahora hay mayor probabilidad y un límite a la racha de resultados sin cura.

Los valores de Normal/Tryhard son un primer ajuste estático, todavía sin prueba de juego ni medición de duración real. Con un jugador y los valores base de ataque actuales, la estimación resultante en Tryhard es: Overseer 2100, Rider 2450, Omega X 2600, Colossus 2750 y Apex 3550 HP. A cuatro jugadores, Apex sube a unos 11550 HP por el escalado cooperativo. Conviene revisar especialmente Apex y las fases con 3–4 jugadores.

### Cámara y menús

La causa del encuadre limitado era el mínimo de zoom `0.6`; para mostrar el mapa entero en una ventana 960 × 540 se necesita aproximadamente `0.375`. El nuevo límite solo permite bajar de `0.6` cuando el viewport y el mapa requieren más campo de visión.

El menú inicial ya tiene selección de jugadores, nombres y dispositivos, y ahora incluye dificultad. El estilo de los menús de inicio, pausa y victoria aún se construye por separado; recomiendo hacer una pasada visual conjunta después de confirmar el diseño que queréis.

### Pathfinding de melee

El enemigo melee común usa una gráfica de navegación por celdas, campos de coste cacheados por objetivo y validación de saltos con trayectoria despejada. En la lectura estática no aparece un fallo único que explique que se caiga siempre; el síntoma requiere reproducir una semilla y plataforma concreta en ejecución. Si vuelve a ocurrir, interesa guardar la posición del jugador, celda del enemigo y destino del salto para distinguir un camino inexistente de una trayectoria física corta.

## Comprobación

`git diff --check` no detectó errores de whitespace. No se pudo hacer comprobación de parseo/ejecución: el workflow del editor indicó que no encontró el binario de Godot.
