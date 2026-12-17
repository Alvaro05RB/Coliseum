# Auditoría de mecánicas, balance y animaciones

Fecha: 2026-12-17
Proyecto: `GameJamPractice`, Godot 4.7.2
Fuente: scripts, escenas y recursos actuales de `Phases/`, `Scenes/`, `Scripts/` y `Sprites/`. No usé las auditorías de diseño/balance antiguas como evidencia.
Alcance: evaluar la estructura de combate y progresión, señalar desequilibrios probables y revisar si las animaciones declaradas acompañan los estados. Tras autorizarse cambios locales, esta rama incorpora las correcciones de navegación, generación decorativa, validación de ajustes y bucle de carrera descritas abajo.

## Lectura general

El juego tiene roles reconocibles y telegráficos: melee cercano, proyectiles que se pueden leer, ataques con carga, evasiones y jefes con pausas vulnerables. El mayor riesgo de balance parece estar en la acumulación de amenazas cuando aumenta el número de enemigos, sobre todo Fase 5, y en cuánto varía el daño que recibe un jefe según forma, buff y apertura. No afirmo que sean fallos de partida: requieren playtest con jugadores.

La evolución de fase mantiene `60 s` de oleada antes de iniciar limpieza y jefe. Los máximos de enemigos cambian poco (`5–9` en Fase 1, `6–10` en Fases 2–4 y `5–9` en Fase 5); la dificultad crece principalmente con la composición, velocidad de aparición, daño y ataques especiales. Esto puede producir un salto más brusco al entrar en Fase 5 que lo que sugieren los límites de oleada.

## Jugador: referencia de daño y supervivencia

- Vida: `1000` por jugador. Daño base: `50` en Melee y `50` en Ranged.
- Ataque Melee: 8 frames a 21.6 fps (`0.37 s` de animación; ~`135` DPS teóricos si el jugador encadena ataques sin pausa). Ataque Ranged: 8 frames a 32.4 fps (`0.25 s`; ~`203` DPS teóricos). Son tasas de animación, no DPS real medido: dependen de input, acierto, distancia, impactos y recuperación.
- Dash: `900 px/s` durante `0.18 s`, `25` de daño si Melee y ventana invulnerable más una gracia de `0.15 s`. El dash añade movilidad/defensa además del daño, así que su valor real no está capturado por la fórmula de DPS.
- Rewind: vuelve hasta `2 s`, radio de explosión `190 px`, `100` de daño y gracia de `0.5 s`, con `10 s` de cooldown. Es una herramienta defensiva fuerte que puede evitar más daño del que refleja el balance de HP.
- Buffs que alteran mucho la economía: Blood Hunt cura `0.75` por punto de daño y aumenta velocidad de ataque a `1.5×`; Explosive añade daño de área (`50 %` del daño base, radio `110 px`). El cálculo de HP del boss no modela estos buffs, el rewind, los impactos de área ni los aciertos parciales.
- Co-op escala vida de bosses a `1.75×` con 2 jugadores, frente a una capacidad ofensiva potencial cercana a `2×`. Es una elección razonable si se busca pelea algo más corta en pareja, pero hay que medir tiempo real y supervivencia: el flujo de enemigos también escala.

## Amenazas por fase

| Fase | Enemigos y rol | Daño principal observado | Lectura de balance |
|---|---|---:|---|
| 1 | EnemyLuis (carta guiada, mantiene distancia), Adrian (dos tajos cuerpo a cuerpo), Sentinel orbital (proyectiles desde el aire) | Carta `100`; Adrian `2 × 75`; Sentinel `150` | Buen contraste entre perseguir, mantener distancia y mirar al aire. Adrian puede aplicar ambos tajos en una sola entrada de ataque si el jugador permanece en su hitbox. Conviene probar cuánto castiga el segundo tajo frente al tiempo de animación total (`8f / 12fps`). |
| 2 | Rail Sniper (disparo cargado), Cyber Lancer (estocada + arco), Aegis Drone (escudo de aliados + orbe) | Slug `100`; Lancer `65 + 75`; orbe `80`; escudo `75` de absorción por aliado, hasta `6 s` | Es la fase con más sinergia de roles: un atacante puede proteger al otro y alargar la pelea. Revisar si el dron crea prioridades interesantes o si el escudo convierte enemigos ya presentes en esponjas de daño, especialmente cuando aparecen varios. |
| 3 | Melee Knight, arqueros, dron aéreo | Tajo `140`; flecha `90`; disparo aéreo `70` | Hay salto de daño respecto a Fases 1–2. Los enemigos terrestres comparten un patrón base con adaptación de alcance; probar que sus ventanas de impacto se distingan suficientemente entre sí. |
| 4 | Escudero con rush/onda, francotirador con láser y dron, interceptor con disparo de hélice | Rush `80`; onda `95`; bala `80`; dron `130`; orbes `65` cada uno | El daño bruto es moderado frente a Fase 3, pero hay control de espacio, rebote de balas y amenazas cruzadas. El escudero cambia de ritmo entre rush, salto, pulso y recuperación; el francotirador tiene evasión y dron de zona; el interceptor obliga a moverse en vertical. Medir legibilidad cuando coinciden las tres amenazas. |
| 5 | Ninja (dash), Lizard (láser largo), Bee (bomba suicida) | Ninja `160`; Lizard `220`; Bee `200` en radio `110 px` | **Riesgo alto de pico de daño**: 5 impactos de Lizard/Bee o 7 de Ninja vacían `1000 HP` si no se recupera vida. Los tres pueden amenazar en ventanas superpuestas; evaluar el peor caso con `9` enemigos activos y una oleada final, no solo cada unidad aislada. El Lizard cruza el mapa con rayo; la Bee muere al detonar; el Ninja avisa `0.28 s` y alcanza `1150 px/s`. |

## Jefes

| Jefe | Estructura actual | Apertura/defensa y observación |
|---|---|---|
| The Overseer | Vuelo, ráfagas/proyectiles, rayo y estado de sobrecalentamiento. HP calculado por combate esperado; base `50 s`, mínimo `1500`. | Sirve de tutor de telegráficos aéreos. Contrastar el contacto (`80`) y orbes (`100`) con el daño de proyectiles (`120`) para que no se acumulen dos fuentes de daño por una misma lectura fallida. Overheat dura `3 s` y multiplica daño recibido `1.5×`. |
| Inferno Rider | Tres fases (`70 %` y `30 %`), conducción/embestida, fireballs, minigun y portales; base `60 s`, mínimo `2000`. | La velocidad de carga (`880 px/s`) y la movilidad por portal pueden volverlo difícil de seguir si el objetivo no dispone de tiempo para reaccionar. Revisar si los avisos de portal y el final de cada ride son consistentes entre fases. |
| Omega-X | Dos fases, campo expansivo con anillo de proyectiles, puñetazo de carga y saltos; base `62 s`, mínimo `2100`. | Las recuperaciones (`0.55 s`) son relativamente cortas frente al patrón de zona; probar si el jugador tiene ventanas de castigo claras al esquivar el campo, no solo tiempo para reposicionarse. |
| Iron Colossus | Tres etapas: transición a `75 %` y `40 %`; approach, torbellino, imán/onda melee, martillo y sobreheat. Base `65 s`, mínimo `2200`. | La interacción Melee para cortar ondas y el imán para acercar ofrecen contrajuego visible. Los ataques de martillo encadenan slam y, según fase, tienen probabilidad alta de continuar con melee (`55 %`/`85 %`). Medir cuánto descanso queda después de la cadena. Vulnerabilidad Melee `1.25×`, overheat `1.75×` (ambos pueden combinarse a `2.19×`). |
| The Apex | Tres actos (`66 %`, `33 %`), enrage a `15 %`; blade, sniper y swarm; base `90 s`, mínimo `3000`. | El daño de Melee recibe `1.6×` y en apertura el multiplicador general `1.5×`; juntos alcanzan `2.4×`. Esto crea una diferenciación grande frente a Ranged y puede reducir mucho la vida efectiva con buffs ofensivos. A la vez, la mayor movilidad de Apex puede bajar el tiempo de contacto. Confirmar con tiempos medidos por forma/buff, no solo HP inicial. |

La fórmula común estima HP como promedio de DPS de ambas formas × `0.35` de uptime × objetivo de duración y escala de jugadores. Esta fórmula es fácil de mantener, pero promedia dos modos que pueden tener precisión, riesgo, buffs, oportunidad de pegar y ventanas de boss muy distintas. Recomiendo registrar tiempo de combate real por boss con Melee, Ranged y co-op antes de ajustar los mínimos.

## Animaciones y su relación con el gameplay

### Hallazgos claros de configuración

1. **Locomoción del jugador:** `Melee_Run` y `Ranged_Run` son clips de 8 frames a 10 fps. `Ranged_Run` estaba configurada como no-loop aunque el controlador la usa como estado continuo; ahora queda en loop igual que Melee. Falta comparar el movimiento visual de ambas formas tras el cambio.
2. **Salto/caída del jugador:** `Melee_Jump`, `Ranged_Jump`, `Melee_Fall` y `Ranged_Fall` tienen un frame. En la práctica el personaje no comunica visualmente ascenso/descenso con esas animaciones; parte del movimiento se entiende solo por posición. Prioridad visual media, especialmente en plataformas y ataques aéreos.
3. **Telegráfico del Escudero:** `deflect` tiene un único frame, reproducido durante `0.12 s`. El efecto se entiende como flash, pero no como secuencia de impacto; revisar si el destello se distingue a la escala normal del juego.
4. **Movimiento del Iron Colossus:** `thor_leap` y `thor_return` son animaciones de 2 frames en loop. El código las usa durante fases con movimiento físico notable; la animación tiene poca variación frente a la amplitud del salto/retorno.
5. **Animaciones con timing ajustado por código:** el aim de Phase4 Enemy2 escala `aim_shoot` (2 frames) para ocupar el tracking de `0.65 s`, y luego usa `shoot_fire` (2 frames). La sincronización está prevista, pero conviene comprobar en ejecución que el fogonazo acompaña al instante del proyectil y no aparece después.

### Señales y tiempos que conviene validar en pantalla

- Adrian golpea en frames `2` y `5` de una animación de 8 frames a 12 fps: dos impactos en una sola acción.
- Lizard prepara el láser durante `0.9 s`; el frame de disparo llega dentro de la animación `attack` a 5 fps. El aviso visual puede abarcar casi un segundo antes del rayo.
- Ninja anuncia el dash `0.28 s`; su `dash_windup` son 2 frames a 8 fps (~`0.25 s`). Bien alineado sobre el papel.
- Bee carga `0.5 s`; `charge` son 2 frames a 5 fps (~`0.4 s`). Puede quedarse en su último cuadro durante la última décima, lo cual quizá sea una pose de tensión útil; verificarlo.
- Fase 4 Enemy3 mantiene windup `0.4 s` mientras el clip tiene 4 frames a 13 fps (~`0.31 s`), así que el último cuadro persiste brevemente antes del disparo.

### Flujo de animación por grupo

- Enemy base elige `jump/fall/run/idle` por física y deja que `attack/hit/death` terminen. Es un flujo sencillo de mantener; los enemigos con scripts de estado propio implementan sus propias transiciones, por lo que las señales y nombres pueden divergir.
- Phase4 Enemy1/2/3 tienen animaciones de estados específicos y sus scripts las usan de forma explícita. El escudero reproduce también `deflect`; esa animación sí está conectada en el código actual.
- Los efectos visuales de telegráfico no dependen solo de sprites: líneas, halos, ondas, anillos y afterimages añaden lectura al ataque. La auditoría de archivos no permite determinar contraste real sobre cada tema/fondo; eso pide capturas de gameplay.

## Pathfinder / navegación de enemigos

- El mapa crea una grilla de celdas transitables desde las que el jugador puede saltar; Dijkstra calcula el coste estimado hasta el objetivo, y los enemigos eligen el siguiente movimiento de menor coste.
- Los enemigos pueden usar saltos largos de hasta cinco celdas, además de caminata y caída. Esta separación entre navegación lógica y física es una zona importante de game feel: el grafo considera celdas y headroom simplificado, mientras el cuerpo real puede chocar por ancho, aceleración o momento de salto.
- Revisión estática: no vi una señal suficiente para reportar un fallo universal. Para afinarlo, registrar en playtest los casos reproducibles de enemigos que saltan repetidamente, se quedan bajo una plataforma, caen por un borde al perseguir o no alcanzan la celda que el grafo indicó.

### Revisión detallada del caso «podría saltar, pero cae»

- **Causa identificada y corregida en la rama:** el BFS anterior cobraba lo mismo por caminar, caer y saltar varias celdas. Ahora Dijkstra aplica costes distintos: caminar cuesta `1.0`, saltar tiene un coste por distancia/altura y caer parte de `1.8` más la profundidad. Esto hace que un salto viable gane a una caída en rutas equivalentes sin quitar las caídas cuando son el único camino razonable.
- **Respaldo sin ruta corregido:** si el enemigo y el jugador están en la misma celda, el enemigo se acerca para atacar; si están separados y no hay ruta, se orienta hacia el jugador y espera en vez de avanzar horizontalmente a ciegas hacia un borde.
- **Desfase modelo/física:** la grilla valida saltos mediante una trayectoria simplificada; al ejecutarlo, `jump()` calcula el impulso y `steer_in_air()` corrige horizontalmente cada frame. La ruta puede ser válida en el modelo y fallar con el cuerpo real, o puede no reflejar claramente por qué se eligió una caída. Ver `Scripts/coliseum_generator.gd:491` y `Scripts/enemy_base.gd:368`, `:396`.
- **Límite restante:** el grafo sigue usando una trayectoria de salto simplificada frente a la física real, así que puede sugerir un salto que el cuerpo no ejecute exactamente. No he reproducido la caída reportada en una seed concreta y no afirmo que el nuevo peso la resuelva en todos los mapas; requiere una pasada de runtime con telemetría.

### Sesión conjunta propuesta

1. Abrir la escena principal con debug del mapa visible y anotar seed, plataforma de origen y posición del jugador.
2. Dejar que un enemigo melee persiga al jugador en tres situaciones controladas: jugador arriba, misma altura al otro lado de un hueco, y jugador abajo con una ruta alternativa por salto.
3. En cada caso registrar el movimiento que el grafo eligió (caminar/saltar/caer), si el enemigo aterrizó donde esperaba y cuánto tardó. Si el mismo patrón sale en una seed, queda reproducido.
4. Después revisar animaciones por clips cortos: correr y saltar del jugador; salto/caída/carrera del melee; y cada telegráfico en el frame exacto de impacto. Una captura a tamaño real basta para localizar cortes, poses congeladas y desajustes de timing.

### Observación en ejecución y estado del puente

- Esta sesión ya conectó al editor Godot `4.7.2-stable`, addon MCP `2026.12.11`, con `res://Scenes/game.tscn` activa. La colisión anterior por el puerto `9080` era entre sesiones y dejó de impedir esta conexión; no cerré procesos ni cambié la configuración global.
- Ejecuté la escena desde el editor y observé el menú y una partida de 1 jugador. La escena carga, genera el Coliseo, muestra HUD y enemigos, y avanzó hasta `19.5 s` de Fase 1. Detuve la partida con F8; no modifiqué archivos.
- **Patrón diagonal del fondo confirmado en pantalla:** antes, los adornos se colocaban con `(x * 3 + y * 5) % 11 == 0`, que forma retículas oblicuas. En esta rama la selección se cambió por un hash estable de coordenada y seed para romper esa repetición. Aún no he capturado una escena después del cambio.
- `Ranged_Run` estaba configurada sin bucle mientras el controlador la mantiene como estado de locomoción; ahora su clip repite igual que `Melee_Run`.
- La lectura del árbol y la vista de juego fueron posibles, pero no pude seguir las variables internas del enemigo durante el salto. En `project_info`, el único autoload listado es `Audio`; no figura `MCPRuntimeProbe`. Sin ese probe no se puede consultar el árbol vivo ni muestrear posición/velocidad desde las herramientas runtime. Tampoco se verificó en esta partida el caso concreto «melee cae en vez de saltar».
- La captura confirma presentación general y el patrón diagonal anterior, no la calidad temporal de todos los clips. Las correcciones del grafo y de `Ranged_Run` quedan pendientes de una ejecución posterior para comparar el resultado visual/físico.

## Orden sugerido para sesiones de ajuste

1. Medir muertes y daño recibido en oleadas de Fase 5 cuando coinciden Ninja + Lizard + Bee, con 1P y 2P.
2. Comparar duración de boss y daño útil de Melee/Ranged, con y sin Blood Hunt/Explosive, especialmente en APEX y Iron Colossus.
3. Revisar ventanas de aviso frente a velocidad real del ataque: Lizard, Ninja, Bee, martillo y portales de Inferno Rider.
4. Mirar las animaciones de jugador (Ranged_Run corregida y saltos) y los clips cortos de Phase4, en tamaño real de juego.
5. Probar navegación en seeds difíciles con perfiles repetibles: plataforma alta, hueco de cinco celdas y jugador en una esquina.

Los puntos de balance y timing de ataques siguen siendo hipótesis para un pase posterior. Las correcciones locales aplicadas se enumeran en las secciones de navegación y observación en ejecución.

## Método y límites

Se inspeccionaron los recursos de fase para la composición, los valores exportados de combate, las funciones que activan daño/telegráficos y las definiciones de `SpriteFrames` cargables. Los valores de duración indicados salen de frames/fps declarados. Ejecuté una partida de Fase 1 hasta mostrar `19.5 s` y luego la detuve; no fue una pelea completa ni un playtest de balance. La conexión actual no registra `MCPRuntimeProbe`, por lo que la observación no permitió muestrear celdas, velocidades ni estados de cada enemigo. No se midió el contraste de todos los telegráficos ni se ejecutaron tests automatizados tras las correcciones.
