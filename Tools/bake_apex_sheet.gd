extends SceneTree
## Bakes THE APEX spritesheet from the code-drawn rig (apex_rig.gd).
##
## Run it from the project folder (it needs a window, rendering is required):
##   Godot --path . -s res://Tools/bake_apex_sheet.gd
## Output: Sprites/apex_sheet.webp (cells of CELL x CELL, COLUMNS per row, the
## animations one after another in the order of ApexRig.ANIMS).
## boss_apex.gd cuts the sheet into SpriteFrames at runtime (same ANIMS table).

const CELL := 336
## The rig is drawn smaller than its design size (keeps the texture light).
const RIG_SCALE := 0.75
const COLUMNS := 12
## Where the rig's origin (between the feet) goes inside a cell.
const FEET := Vector2(135, 326)
const OUTPUT := "res://Sprites/apex_sheet.webp"


func _initialize() -> void:
	bake.call_deferred()


func bake() -> void:
	var rig_script: GDScript = load("res://Tools/apex_rig.gd")
	var anims: Array = rig_script.get("ANIMS") if rig_script.get("ANIMS") != null else rig_script.new().ANIMS

	var viewport := SubViewport.new()
	viewport.size = Vector2i(CELL, CELL)
	viewport.transparent_bg = true
	viewport.msaa_2d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var rig: Node2D = rig_script.new()
	rig.position = FEET
	rig.scale = Vector2(RIG_SCALE, RIG_SCALE)
	viewport.add_child(rig)

	var total := 0
	for anim in anims:
		total += int(anim[1])
	var rows := ceili(float(total) / COLUMNS)
	var sheet := Image.create(CELL * COLUMNS, CELL * rows, false, Image.FORMAT_RGBA8)

	var index := 0
	for anim in anims:
		var frames: int = anim[1]
		var loops: bool = anim[3]
		for i in frames:
			var t := float(i) / frames if loops else (float(i) / (frames - 1) if frames > 1 else 0.0)
			rig.call("set_pose", anim[0], t)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			var cell := Vector2i((index % COLUMNS) * CELL, (index / COLUMNS) * CELL)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, Vector2i(CELL, CELL)), cell)
			index += 1

	var err := sheet.save_webp(OUTPUT)  # lossless
	print("Baked %d frames (%d x %d) -> %s: %s" % [index, sheet.get_width(), sheet.get_height(), OUTPUT, error_string(err)])
	quit()
