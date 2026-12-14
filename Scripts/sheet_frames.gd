class_name SheetFrames
extends RefCounted
## Builds SpriteFrames from a sprite sheet in code, so a scene doesn't need
## dozens of AtlasTexture sub-resources (used by the phase 2 enemies and boss).
##
## "animations" is a Dictionary: name -> [cells, fps, loop], where "cells" is
## an Array of Vector2i (column, row) in the sheet. row() makes those quickly.
## The result is cached by "key", so 10 pooled enemies share one SpriteFrames.

static var cache: Dictionary = {}


static func build(key: String, texture: Texture2D, cell_size: Vector2i, animations: Dictionary) -> SpriteFrames:
	if cache.has(key):
		return cache[key]
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")
	for anim_name in animations:
		var data: Array = animations[anim_name]
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, data[1])
		frames.set_animation_loop(anim_name, data[2])
		for cell in data[0]:
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(Vector2(cell) * Vector2(cell_size), Vector2(cell_size))
			frames.add_frame(anim_name, atlas)
	cache[key] = frames
	return frames


## Cells of one row, from column "first" to column "last" (both included).
static func row(y: int, first: int, last: int) -> Array:
	var cells: Array = []
	for x in range(first, last + 1):
		cells.append(Vector2i(x, y))
	return cells
