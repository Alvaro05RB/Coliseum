# Auditoría técnica desde código — GameJamPractice

Fecha: 2026-12-17
Base revisada: `master` en `c75118b` (`origin/master`)
Motor: Godot 4.7.2 estable
Alcance: scripts, escenas, recursos de fases y configuración actuales. No se usaron auditorías ni documentos de diseño anteriores como fuente de verdad.

## Resumen

El juego arranca y la generación procedural actual pasó 500 semillas consecutivas (1–500): 500/500 mapas validados, todos al primer intento, ninguno requirió reparación. Eso es evidencia favorable para la configuración por defecto, no una prueba exhaustiva de todas las combinaciones configurables ni del juego en sesiones largas.

Hallazgos confirmados por inspección estática:

1. **[Media] El mapa inválido se sigue instalando tras fallar validación y reparación.** `generate()` conserva `ok == false` si se agotan `max_attempts` y `repair_layout()` no logra corregir el mapa, pero aun así borra la navegación, elige spawners, pinta el mapa, instancia spawners y coloca jugadores; finalmente devuelve `false`. El llamador de `_ready()` no comprueba el resultado. En esas condiciones la partida puede iniciar sobre una arena que el propio validador ha declarado inválida. Evidencia: `Scripts/coliseum_generator.gd`, `generate()` (líneas 161–189) y `_ready()` (122–133).

2. **[Media] Las propiedades exportadas del generador no se validan antes de usarse como límites e índices.** `width`, `height`, salto, altura del jugador, tiers y rangos de plataformas/spawners se editan en Inspector. `build_layout()` y sus helpers indexan la cuadrícula directamente y usan `randi_range(min, max)`; combinaciones inválidas (p. ej. tamaño menor que los bordes requeridos, alturas que atraviesen el techo, rangos min/max invertidos) pueden generar rangos inválidos, indexación fuera de límites o una generación sin superficies útiles. La prueba 500/500 solo cubrió los valores por defecto. Evidencia: declaraciones `@export` (líneas 34–61), `fill_borders()` (líneas 226–234), `place_pillars()` (237–264), `place_platforms()` (269–304) y `pick_air_spawner_cell()` (576–586).

3. **[Baja] Fallar al encontrar suficientes spawners no invalida el mapa ni avisa al jugador/desarrollador de forma resumida.** La selección devuelve `(-1,-1)` tras 100 intentos y simplemente omite ese spawner. El número real puede ser menor que `ground_spawner_count`/`air_spawner_count`, reduciendo la presión y variedad de enemigos en mapas/configuraciones congestionados sin que `generate()` indique fallo. Evidencia: `choose_spawner_cells()` (541–554), `pick_ground_spawner_cell()` (559–574), `pick_air_spawner_cell()` (576–586). En la muestra por defecto no se midió el número mínimo conseguido en todas las semillas; el riesgo queda confirmado por el comportamiento del código, no como fallo observado en las 500.

4. **[Baja, reproducible solo en salida de cierre headless] Godot informa de objetos/recursos retenidos al terminar con `--quit-after`.** Arranque de juego: código de salida 0, fase 1 inicia, mapa validado. Al terminar el proceso de prueba, el motor reportó `226 ObjectDB instances`, `176 resources`, varios `RID allocations` sin liberar. Una prueba batch de editor también emitió esos mensajes. No se ha demostrado que sea fuga acumulativa durante una sesión normal: el cierre abrupto puede explicar parte o todo. Mantener como indicio; hace falta perfilado en ejecución prolongada antes de clasificarlo como bug del juego.

## Generación procedural y navegación

- El mapa usa RNG semillado para el diseño; el tema visual usa RNG global independiente. Por tanto, misma semilla repite el layout, pero no necesariamente el tema. El código lo declara intencionadamente.
- Validación: límites, espacio del jugador y accesibilidad por BFS desde el spawn, con caminata, caída y salto simplificado; repara superficies inaccesibles y vuelve a validar.
- Resultado ejecutado con Godot 4.7.2: 500 seeds (1–500), 500 OK, 0 reparaciones, todo a 1 intento.
- El validador supone un único spawn central en la grilla. El segundo jugador se coloca a +90 px y se reposiciona sin validación de colisión, pero en el layout por defecto la zona central se mantiene libre; no se observó colisión.
- El modelo de alcance de salto y caída es discreto. No se comparó automáticamente contra trayectorias físicas para cada superficie; los comentarios del código citan calibración en juego, pero no son evidencia de esta auditoría.
- La navegación enemiga amplía los saltos a 5 celdas frente al salto de validación de jugador. Se genera grafo inverso y se cachean campos de distancia; el límite de caché es 100, aunque se permite crecer a 101 antes de limpiar. Esto afecta memoria marginalmente, no corrección.

## Comprobaciones de ejecución

- `Godot_v4.7.2-stable_win64_console.exe --headless --path . --quit-after 3`: exit 0; arranque y fase 1; validación procedural OK.
- Batch temporal de la escena `coliseum.tscn` con seeds 1–500: `500 / 500 valid, 0 needed repair`.
- El escaneo de editor headless (`--headless --editor --path . --quit`) reproduce `UID duplicate detected between res://enemyAdrian.tscn and res://Scenes/enemyAdrian.tscn`. Los encabezados visibles de ambas escenas tienen UID distintos, así que el aviso podría estar relacionado con la caché/identidad de recurso; sigue siendo un warning confirmado del importador y requiere limpiar/regenerar metadatos o quitar/renombrar la escena duplicada para localizar su causa. No bloqueó la carga.
- La ejecución `--script` aislada no representa el proyecto normal porque no arranca los autoloads; falló por `Audio` ausente. Se descartó esa ejecución como prueba funcional y se repitió con el autoload cargado para el batch.

## Qué priorizaría en la rama nueva

1. Hacer que la generación sea transaccional: si no valida al final, no pintar/instanciar spawners ni empezar la partida; devolver error visible y conservar o construir un mapa fallback garantizado.
2. Validar/clamp de parámetros exportados al inicio, incluyendo dimensiones mínimas, min/max y espacio vertical.
3. Informar número de spawners solicitados frente a colocados y definir si quedarse corto invalida el layout o es aceptable.
4. Después probar mecánicas de combate en runtime —incluido tirón magnético, colisiones y co-op—. La revisión de código no demuestra game feel ni todos los estados de combate.

## Límites de esta auditoría

Es una revisión estática amplia de scripts/configuración más pruebas headless de arranque y generación. No simula una partida completa, todos los jefes/ataques, dos mandos, ni perfiles de memoria largos. Por ello, ausencia de otros hallazgos no equivale a ausencia de bugs. Los documentos externos de auditoría/balance no se usaron para afirmar el estado actual.

## Revisión adicional de combate, jefes, co-op y oleadas (estado actual)

- **Imán del jefe de Fase 4:** la versión actual aplica el desplazamiento con `CharacterBody2D.move_and_collide()` y no modifica `player.global_position` directamente. Esto respeta la colisión del jugador en el desplazamiento horizontal; el fallo descrito por el informe antiguo ya no está en el código actual. Evidencia: `Scripts/phase4_boss.gd`, `_apply_magnetic_pull()` (829–843). No marqué el imán como bug confirmado sin playtest de paredes/plataformas y ambos jugadores.
- **BossTarget:** rota objetivo entre jugadores vivos al terminar una ventana de 4–7 s (o cuando un objetivo muere); cada boss integra el helper en física. Inspección estática sin defecto confirmado.
- **BossUnstuck:** detecta fosos cerrados y desplaza bosses tras una advertencia; en código, mientras el boss se warpea deshabilita su física y la restaura al terminar. No hay prueba dinámica del caso de destrucción del boss durante la espera.
- **Oleadas/spawner:** el pool por tipo usa `scene_file_path`, marca los enemigos como disabled al almacenarlos y restaura el estado al activarlos. El proceso de summon comprueba si el spawner salió del árbol o comenzó a retirarse durante la espera. Inspección estática sin defecto confirmado.
- **RunManager:** controla intro, oleadas, vaciado, bosses, avance de fase y modo endless; el límite temporal de limpieza evita bloquear el combate indefinidamente. Los bosses inspeccionados notifican muerte desde `die()`, protegida por `is_dead` en sus rutas principales. No ejecuté una partida hasta el final de cada fase, así que los cambios de estado y recompensas no quedan validados en runtime.
- **Co-op:** el segundo jugador se crea duplicando el nodo Player y se enlazan barras, buffs, sombras y entradas. No hice prueba con dos gamepads ni desconexión de dispositivo; sin defecto estático inequívoco hallado.

## Estado de confianza

La auditoría cubre los scripts del sistema procedural y navegación con lectura completa, y revisa estáticamente los flujos principales de combate, oleadas, jefes y co-op. Se inspeccionaron estados y helpers clave de IRON COLOSSUS, OMEGA-X, INFERNO RIDER, pool de enemigos y gestión de fases. El juego solo se ejecutó brevemente headless; no se ha hecho playtest interactivo ni validación de balance/feeling. Los apartados "sin defecto confirmado" significan que la inspección disponible no sustentó reportar un bug, no que esos sistemas estén demostrados libres de fallos.


## Seguimiento en la rama `fix/procedural-generation-guards`

La auditoría se hizo sobre `master` en `c75118b`. Después abrí una rama de trabajo y ya abordé los dos primeros hallazgos del generador en `Scripts/coliseum_generator.gd`:

- Se rechazan dimensiones y rangos incoherentes antes de indexar o sortear celdas, con errores que identifican cada opción inválida.
- Si se agotan los intentos aleatorios, se crea una arena plana de respaldo y se valida antes de pintarla. Si tampoco valida, `generate()` devuelve `false` sin reemplazar el mapa visible ni instanciar spawners.
- `_ready()` informa explícitamente si la generación falla.

Comprobación de esta rama:

- Parseo/importación headless en Godot 4.7.2: sin errores GDScript; permanece el warning del UID duplicado ya documentado.
- Arranque real headless: validó la arena y arrancó Fase 1.
- Batch procedural seeds 1–500: 500/500 válidas, 0 reparaciones.
- Prueba dirigida con `width = 10`: la configuración se rechazó y `generate()` devolvió `false` con el error de ancho esperado, sin fallo de índice/rango.

Los avisos de recursos retenidos al terminar con `--quit` siguen apareciendo y aún no están atribuidos a una fuga de gameplay; no se han usado como criterio de aprobación.
