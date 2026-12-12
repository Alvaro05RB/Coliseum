# FASE 4 — Pack de enemigos + boss (autocontenido)

Carpeta autónoma de práctica. **No modifica** ningún script ni escena existente del proyecto: todo lo nuevo vive en `res://Fase4/`.

Contenido:

| Tipo | Escena | Script |
| --- | --- | --- |
| Enemigo terrestre melee | `Scenes/prism_warden.tscn` | `Scripts/prism_warden.gd` |
| Enemigo terrestre ranged | `Scenes/lattice_weaver.tscn` | `Scripts/lattice_weaver.gd` |
| Enemigo volador | `Scenes/phase_skitter.tscn` | `Scripts/phase_skitter.gd` |
| Boss | `Scenes/prism_sovereign.tscn` | `Scripts/prism_sovereign.gd` |
| Proyectiles / hazards | `crystal_shard`, `crystal_mine`, `crystal_shockwave`, `crystal_spike` | — |
| Spawners variante | `fase4_ground_spawner.tscn`, `fase4_air_spawner.tscn` | reutiliza `enemy_spawner.gd` |
| Sandbox jugable | `fase4_sandbox.tscn` | `Scripts/sandbox_runner.gd` |

---

## 1. Cómo probarlo

**Opción rápida (recomendada).** Abre `res://Fase4/fase4_sandbox.tscn` en Godot y pulsa **F6**. El sandbox instancia tu `Scenes/game.tscn`, sustituye los spawners del coliseo por los de Fase 4, pone al Prism Sovereign como boss y añade un rótulo abajo a la izquierda.

Por defecto el boss aparece a los 6 s. Se puede cambiar sin tocar el `.tscn`:

```
godot --path GameJamPractice res://Fase4/fase4_sandbox.tscn -- --boss-time=20 --seed=1234
```

* `--boss-time=<seg>` — segundos hasta el boss (por defecto 6).
* `--seed=<int>` — semilla fija del coliseo.

**Integración en tu partida normal** (elige una):

1. **Coliseo**: en el nodo `Coliseum` de `game.tscn`, asigna
   `ground_spawner_scene = res://Fase4/Scenes/fase4_ground_spawner.tscn` y
   `air_spawner_scene = res://Fase4/Scenes/fase4_air_spawner.tscn`.
   Esos spawners incluyen tus enemigos actuales **más** los nuevos, así que la mezcla sigue siendo la de siempre.
2. **Solo el boss**: `RunManager.boss_scene = res://Fase4/Scenes/prism_sovereign.tscn`.
3. **Añadir uno suelto**: mete `prism_warden.tscn`, `lattice_weaver.tscn` o `phase_skitter.tscn` dentro del array `enemy_scenes` de cualquiera de tus spawners.

---

## 2. Mecánicas

### Prism Warden — `prism_warden.gd`
Escudero de cristal. Avanza de frente y golpea con el escudo.

* **Escudo frontal**: si le pegas de frente y por la misma altura, reduce el daño al 35 %.
* **Guard break**: al absorber 140 de daño el escudo se rompe 2,2 s (queda vendible, +20 % velocidad).
* **Slam**: al impactar el frame 4 de `attack` pega en un área delante y lanza **dos ondas de choque** rastreras (`crystal_shockwave`) en ambas direcciones.
* Stats: 160 HP · 118 vel · 1,9 s cooldown · 250 pts · 15 % esquiva.

### Lattice Weaver — `lattice_weaver.gd`
Araña tejedora de celosía. Mantiene distancia y controla el suelo.

* **Abanico de 3 shards** (45 daño, 18° de apertura) si tiene línea de visión; retrocede si el jugador se le pega.
* **Mina de proximidad** (90 daño, 1 s de armado, 18 s de vida, máx. 3 activas, 7 s de recarga): la alterna con el abanico cuando el jugador está a ≤ 260 px.
* Stats: 110 HP · 125 vel · 2,2 s cooldown · 220 pts.

### Phase Skitter — `phase_skitter.gd`
Cristal volador inestable. Hostiga y desaparece.

* **Blink**: cada 4,5 s (o si te acercas a menos de 170 px) se desvanece y reaparece al otro lado del jugador, con `spawn_effect`.
* **Ráfaga de 3 shards** dirigidos al jugador, con cadencia de 0,12 s.
* Mantiene 260 px de distancia y se separa de otros voladores (`flying_enemies`).
* Stats: 70 HP · 210 vel · 2,6 s cooldown · 220 pts.

### Prism Sovereign — `prism_sovereign.gd`
Boss de 3 fases. Flota sobre el jugador y alterna patrones.

* **HP dinámico**: se calcula con tu DPS real (melee + ranged), 35 % de uptime y 55 s de combate; mínimo 2000. En el test salió **3250 HP**.
* **Fases** al 60 % y 30 %: más velocidad, menos pausa, tintes distintos y un *vent* forzado al cambiar.
* **Ataques**: púas del suelo (3/3/5 columnas), haces verticales (1/2/3), nova radial (10/14/18), abanico dirigido (5/7/9) y orbes homing (2/3/4).
* **Vent (ventana de castigo)**: cada 3 ataques baja al suelo, queda 3 s vulnerable y recibe **×1,6** daño. Es el momento de pegarle.
* Al morir: cadena de explosiones, `boss_defeated` al grupo `run` y 1500 pts.

Colisiones: enemigos en layer 4, proyectiles con `mask = 2` (jugador). Todos exponen `is_dead` y `take_damage()`, y los spawneados se devuelven al pool con `spawner.release(self)`.

---

## 3. Arte: especificaciones de rejilla

Las hojas actuales son **placeholders dibujados por código**. Sustitúyelas por las de nanobanana3 respetando **exactamente** tamaño, rejilla y orden de filas; las escenas ya están cortadas con `AtlasTexture`, así que no hay que retocar ningún `.tscn`.

| Archivo | Tamaño | Rejilla | Celda | Filas (orden obligatorio) |
| --- | --- | --- | --- | --- |
| `Sprites/warden_sheet.png` | 512×256 | 8×4 | 64×64 | `idle`, `run`, `attack`, `death` |
| `Sprites/weaver_sheet.png` | 512×256 | 8×4 | 64×64 | `idle`, `run`, `attack`, `death` |
| `Sprites/skitter_sheet.png` | 384×320 | 6×5 | 64×64 | `idle`, `fly`, `attack`, `hit`, `death` |
| `Sprites/sovereign_sheet.png` | 512×512 | 4×4 | 128×128 | `idle`, `attack`, `hit`, `death` |
| `Sprites/crystal_shard.png` | 32×32 | — | 32×32 | proyectil único |

Notas de encuadre:

* El personaje mira a **la derecha** en todas las filas (el juego hace `flip_h` para la izquierda).
* **Pies/torso apoyados en el borde inferior** de la celda y centrado horizontal; mismo tamaño entre frames (sin “zoom”).
* En `attack` el frame de disparo/impacto es el **frame 4** del Warden y el **frame 3** de Skitter (el código dispara ahí). Weaver dispara en el **frame 2**.
* `death` debe terminar prácticamente vacío (el sprite se libera después).

---

## 4. Prompts para nanobanana3

Genera **una hoja por personaje** o, si la consistencia falla, **una fila por prompt** y monta luego las filas en la hoja final. Consejos:

* Pide **fondo magenta plano `#FF00FF`** (los modelos no exportan alfa fiable). Recórtalo con cualquier chroma key; el pelo/brillo no debe usar magenta.
* Genera a 1024 px de ancho y **reduce a 512 con vecino más cercano** para pixel art limpio.
* Antes de asignar en Godot: en el `.png` → *Import* → **Filter = Nearest**, *Mipmaps off*.

### Bloque de estilo (pégalo al final de todos los prompts)

```
2D game spritesheet for a sci-fi action platformer, hand-drawn pixel art, 64x64 pixel grid per frame,
hard-edged pixel clusters, no anti-aliasing, no gradients, no soft glow, no blur, limited palette of 12 colors,
single 1px dark outline, flat top-left lighting, character always facing right, feet at the bottom edge of each cell,
horizontally centered, identical scale in every frame, flat solid #FF00FF magenta background,
no grid lines, no frame borders, no shadows on the floor, no text, no watermark
```

Negativo sugerido: `blurry, smooth vector shading, 3d render, photorealistic, motion blur, extra limbs, inconsistent proportions, cropped limbs, overlapping frames, background scenery, gradient background, text, letters, ui`.

### 4.1 Prism Warden — hoja 8×4 de 64 px (`warden_sheet.png`)

> Pixel art spritesheet of a **Prism Warden**: a heavy crystal-armored sentinel knight about 2.2 heads tall, dark steel-blue armor plates with faceted ice-crystal inserts, glowing cyan diamond visor, and a **large translucent ice-crystal tower shield** held in its front hand. Chunky gauntlets, short sturdy legs, crystal shards growing from the shoulders. 8 columns × 4 rows of 64×64 cells, arranged top to bottom:
> **Row 1 `idle`** — 8 frames of a heavy breathing loop, shield held up in front, tiny bob and glow pulse.
> **Row 2 `run`** — 8 frames of a heavy stomping walk to the right, shield still forward, strong weight shift.
> **Row 3 `attack`** — 8 frames: frames 0-2 raise the shield, frame 3 winds up high, **frame 4 shield SLAMS down and forward with shockwave sparks**, frames 5-7 recover to guard.
> **Row 4 `death`** — 8 frames: the knight cracks, the shield tips over, body collapses into scattered crystal shards, last frames almost empty.

### 4.2 Lattice Weaver — hoja 8×4 de 64 px (`weaver_sheet.png`)

> Pixel art spritesheet of a **Lattice Weaver**: a lean crystalline spider-like caster, violet chitin plates over a translucent crystal abdomen, 6 spindly legs, one big magenta eye, small crystal spines along the back, thin lattice seams glowing inside the body. 8 columns × 4 rows of 64×64 cells:
> **Row 1 `idle`** — 8 frames, legs subtly twitching, eye pulsing.
> **Row 2 `run`** — 8 frames, fast scuttling to the right with alternating leg pairs.
> **Row 3 `attack`** — 8 frames: crouch, spines flare, **frame 2 mouth opens and fires a fan of 3 crystal shards**, frames 3-7 recoil and close.
> **Row 4 `death`** — 8 frames: legs curl, body shatters into violet crystals, last frames almost empty.

### 4.3 Phase Skitter — hoja 6×5 de 64 px (`skitter_sheet.png`)

> Pixel art spritesheet of a **Phase Skitter**: a small floating crystal drone, diamond-shaped cyan body with a magenta core visible through a hollow center, two swept-back fin blades, segmented energy tail, faint teleport glitch pixels around it. 6 columns × 5 rows of 64×64 cells:
> **Row 1 `idle`** — 6 frames hovering in place, gentle vertical float, core pulse.
> **Row 2 `fly`** — 6 frames banking to the right, fins tilting, speed trails implied by pose only.
> **Row 3 `attack`** — 6 frames: core charges, **frame 3 fires a crystal shard forward with recoil**, frames 4-5 recover.
> **Row 4 `hit`** — 6 frames of white flash and glitchy sideways jolt.
> **Row 5 `death`** — 6 frames: core overloads, body splits into drifting shards, last frames almost empty.

### 4.4 Prism Sovereign — hoja 4×4 de 128 px (`sovereign_sheet.png`)

> Pixel art spritesheet of the **Prism Sovereign**, a giant floating crystal monarch boss: massive faceted blue crystal torso with a glowing amber core, a hollow crystal head with a single golden eye, jagged gold crown spikes, two detached floating crystal fists with spike tips, a shard halo, ornate gold trim. Imposing, symmetric, boss-scale. 4 columns × 4 rows of 128×128 cells:
> **Row 1 `idle`** — 4 frames of slow hovering, halo and core pulsing.
> **Row 2 `attack`** — 4 frames: arms raised wide, crown flares, core opens into a bright firing aperture.
> **Row 3 `hit`** — 4 frames of white impact flash over the body.
> **Row 4 `death`** — 4 frames: cracks spread, core blows out, body breaks into large drifting shards.

### 4.5 Proyectil — 32×32 (`crystal_shard.png`)

> Single game asset, 32x32: a sharp crystal shard projectile pointing right, cyan translucent body with a bright white inner core and cyan glow rim, pixel art, flat solid #FF00FF background, no shadow.

### 4.6 Arte opcional (no usa sprite)

`crystal_mine`, `crystal_shockwave` y `crystal_spike` se dibujan con `Polygon2D` en sus escenas (`Glow` + `Crystal`/`Spike`/`Warning`). Si quieres arte propio, basta con cambiar los `polygon`/`color` o añadir un `Sprite2D` y ocultar los polígonos: la lógica no depende del dibujo.

---

## 5. Checklist de sustitución de arte

1. Guarda las hojas nuevas con **el mismo nombre y tamaño** en `Fase4/Sprites/`.
2. Importa en Godot con `Filter = Nearest`.
3. Abre `Fase4/fase4_sandbox.tscn` (F6) y comprueba enemigos, boss y proyectiles.
4. Si un frame sale descolocado, el error está en el encuadre de la celda de 64/128 px, no en las escenas.

## 6. Notas

* El pack usa solo SFX ya registrados en `audio.gd` (`shield_block`, `enemy_slash`, `plasma_shot`, `card_throw`, `explosion`, `rewind`, `boss_charge`, `boss_roar`, `boss_death`, `boss_beam_warn`, `boss_slam`).
* Reutiliza `Scenes/plasma_bolt.tscn`, `Scenes/boss_beam.tscn`, `Scenes/projectile_impact.tscn` y `Scenes/spawn_effect.tscn` del proyecto.
* El sandbox crea el `game.tscn` y configura exports **antes** de `add_child`, así que `_ready()` ya los ve. El boss busca el HUD con `find_child("BossPanel")` porque en el sandbox `current_scene` es la raíz del sandbox, no `Game`.
