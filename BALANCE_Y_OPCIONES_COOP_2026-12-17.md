# Pase inicial de dificultad y opciones de cooperativo

Fecha: 2026-12-17
Rama: `fix/procedural-generation-guards`

## Alcance

Este es un ajuste estático para 1–2 jugadores, basado en daño por impacto, número máximo simultáneo de enemigos y duración objetivo de jefes. No es un balance validado en partida: antes de darlo por definitivo hace falta jugar las cinco fases y comparar muertes, daño recibido, duración de jefes y diferencias entre Melee/Ranged.

## Ajustes aplicados

### Densidad máxima de oleada (1 jugador)

| Fase | Antes | Ahora |
|---|---:|---:|
| 1 | 5 → 9 | 4 → 7 |
| 2 | 6 → 10 | 5 → 8 |
| 3 | 6 → 10 | 5 → 8 |
| 4 | 6 → 10 | 5 → 8 |
| 5 | 5 → 9 | 4 → 7 |

En cooperativo actual el límite general sigue escalando un 50 % para dos jugadores. La Fase 5 limita además las Abejas a dos activas a la vez, para evitar explosiones simultáneas difíciles de leer.

### Daño recibido de enemigos

| Fase | Ataques ajustados | Antes → ahora |
|---|---|---:|
| 1 | Carta de Luis | 100 → 80 |
| 1 | Cada tajo de Adrian (dos por combo) | 75 → 60 (combo 150 → 120) |
| 1 | Proyectil del Sentinel | 150 → 120 |
| 2 | Rail slug | 100 → 85 |
| 2 | Cyber Lancer, estocada y arco | 65/75 → 55/65 |
| 2 | Orbe del Aegis Drone; vida del escudo | 80 → 70; 75 → 60 |
| 3 | Tajo, flecha y disparo volador | 140/90/70 → 120/75/60 |
| 5 | Dash Ninja, láser Lizard, explosión Bee | 160/220/200 → 140/180/165 |

La Fase 4 conserva el daño de sus enemigos: sus ataques individuales ya están en el rango 65–95 y tienen patrones de control de espacio. Se redujeron los impactos más fuertes de Iron Colossus y Apex a 150–160.

### Duración objetivo de jefes

| Jefe | Antes | Ahora |
|---|---:|---:|
| Overseer | 50 s | 45 s |
| Inferno Rider | 60 s | 52 s |
| Omega-X | 62 s | 55 s |
| Iron Colossus | 65 s | 58 s |
| Apex | 90 s | 75 s |

El HP continúa calculándose con la fórmula existente, que estima el DPS del jugador y una ventana efectiva de ataque del 35 %. Estos tiempos reducen la vida teórica del jefe en la misma proporción; no se cambiaron resistencias ni multiplicadores de daño recibido.

## Escalado de dificultad por número de jugadores

El proyecto solo soporta actualmente 1–2 jugadores, así que las cifras para 3–4 son una propuesta de diseño y todavía no están implementadas.

| Jugadores | HP de jefe | Límite de enemigos | Vida de enemigos | Suministro de power-ups |
|---:|---:|---:|---:|---|
| 1 | ×1,00 | ×1,00 | ×1,00 | intervalo actual; máximo 3 |
| 2 | ×1,75 | ×1,50 | ×1,00 | intervalo actual; máximo 3 |
| 3 (propuesta) | ×2,50 | ×1,80 | ×1,30 | intervalo ×0,90; máximo 4 |
| 4 (propuesta) | ×3,25 | ×2,00 | ×1,45 | intervalo ×0,80; máximo 5 |

El escalado de jefes se basa en `Players.hp_scale()` actual y mantiene la ventaja moderada que ya recibe el equipo al añadir jugadores. Para 3–4, recomiendo que la cantidad de enemigos crezca con rendimiento decreciente: si creciera linealmente, cuatro jugadores podrían llevar una oleada de 7 enemigos a 18 antes de contar enemigos extra por spawner. La vida adicional de enemigos compensa el daño en grupo sin llenar demasiado la pantalla; el intervalo algo menor y el límite de power-ups más alto mantienen recursos disponibles para más personas.

Para mantener el control de picos, los límites por tipo deberían crecer como máximo +1 con 2 jugadores, +1 con 3 y +2 con 4; evitaría sumar uno por cada compañero a todos los tipos. Estos valores son objetivos iniciales, no cifras validadas: después de implementar 3–4 jugadores habría que medir tiempo de oleada, daño recibido por persona, duración de jefes y frecuencia con que cada jugador consigue un power-up.

## Opciones para cuatro jugadores y cámara

El juego actual solo crea hasta dos jugadores. No he ampliado ese límite aún: hay que decidir la presentación de cámara primero, porque afecta HUD, controles, revivir, escala de enemigos y vida de jefes.

1. **Una cámara compartida con zoom dinámico.** La cámara existente encuadra a todos y se aleja cuando se separan. Es la opción más sencilla y mantiene la acción en un solo espacio; con cuatro jugadores puede alejar demasiado el juego.
2. **Pantalla dividida fija en cuatro cuadrantes.** Cada jugador tiene cámara y HUD propios. Mantiene buena escala y permite separarse, pero reduce el espacio visible por persona y exige adaptar UI, menús y efectos.
3. **Dos cámaras por parejas dinámicas.** Se agrupan jugadores cercanos y se muestran dos vistas. Se parece a la idea de separar a los más alejados, pero necesita decidir cuándo reagrupar y dónde poner la división para evitar saltos visuales.
4. **Modo híbrido.** Una cámara compartida mientras todos caben; al superar un umbral sostenido, se divide en dos vistas y se vuelve a unir cuando los grupos se acercan. Es la recomendación inicial para probar en este juego, con histéresis para evitar que la pantalla parpadee entre modos.

En las opciones 2–4 habría que definir también si los cuatro pueden usar mando, teclado compartido o ambos, y si un jugador muerto conserva cámara propia o sigue al grupo.

## Mejoras separadas para decidir después

- **Mecánicas:** reproducir el caso de enemigos melee que caen cuando existe una ruta de salto; comparar la ruta de la cuadrícula con la trayectoria física.
- **Combate:** medir DPS real y duración de cada jefe por forma, incluyendo buffs, parries, rewind y daño de área.
- **Lectura visual:** comprobar en ejecución los telegráficos de Lizard, Ninja, Bee, Inferno Rider y Apex; ajustar tiempos solo si el aviso no da una respuesta legible.
- **Animaciones:** revisar saltos y caídas del jugador, el salto del Iron Colossus y la sincronía de disparo/impacto de los enemigos de Fase 4.
- **Cooperativo:** cuando se elija la cámara, extender controles, HUD, revive, generación de enemigos y multiplicadores de jefe para 3–4 jugadores como una tarea propia.

## Verificación pendiente

No se ejecutó el juego ni se midió telemetría después de este pase. La comprobación de archivos y `git diff --check` puede confirmar formato, pero no sustituye un playtest de las cinco fases en solo y cooperativo.
