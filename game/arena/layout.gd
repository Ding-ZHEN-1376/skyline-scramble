extends RefCounted
## All distances in metres. Rect2 stores the X/Z footprint on each floor.
## The order of both lists is stable. Gameplay and rendering use the same IDs.

const HALF_WIDTH := 16.0
const HALF_DEPTH := 12.0
const FLOOR_HEIGHT := 5.0
const STAIR_X := 12.5
const STAIR_HALF_WIDTH := 1.7
const STAIR_END := 5.0
const RAIL_LENGTH := 4.0

static func _obstacle(kind: String, x: float, z: float, width: float, depth: float, level: int, height: float) -> Dictionary:
	var size := Vector2(width, depth)
	return {"kind":kind, "rect":Rect2(Vector2(x,z)-size*0.5, size), "level":level, "height":height}


static func obstacles() -> Array:
	var items := []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			items.append(_obstacle("ac", sx*6.5, sz*8.5, 3.1, 1.55, 0, 1.36))
			items.append(_obstacle("planter", sx*9., sz*3.8, 1.2, 3., 0, 1.05))
			items.append(_obstacle("bin", sx*2.7, sz*9.4, 1.2, 1.2, 0, 1.0))

			# Two classroom entrances face the central cross-shaped corridor.
			# Leave the outer passage open so opponents can flank via the stairs.
			items.append(_obstacle("wall", sx*2.4, sz*3.3, .21, 2.0, 1, 4.72))
			items.append(_obstacle("wall", sx*2.4, sz*9.64, .21, 4.66, 1, 4.72))
			items.append(_obstacle("wall", sx*3.36, sz*2.4, 1.71, .21, 1, 4.72))
			items.append(_obstacle("wall", sx*8.35, sz*2.4, 2.3, .21, 1, 4.72))
			items.append(_obstacle("wall", sx*9.4, sz*6.9, .21, 5.15, 1, 4.72))
			items.append(_obstacle("desk", sx*4.6, sz*7.7, 1.65, 1.42, 1, 1.03))
			items.append(_obstacle("desk", sx*7.8, sz*8.9, 1.65, 1.42, 1, 1.03))
			items.append(_obstacle("bin", sx*8.2, sz*4., 1.2, 1.2, 1, 1.0))

		for level in 2:
			for side in [-1., 1.]:
				items.append(_obstacle("stair", sx*(STAIR_X+side*STAIR_HALF_WIDTH), 0, .16, STAIR_END*2, level, FLOOR_HEIGHT))
			var closed_end := -STAIR_END if level==0 else STAIR_END
			items.append(_obstacle("stair", sx*STAIR_X, closed_end, 2*STAIR_HALF_WIDTH+.16, .16, level, FLOOR_HEIGHT))
	return items


static func rails() -> Array:
	var panels := []
	for level in 2:
		var y := -FLOOR_HEIGHT * level
		# North / South are indexed west to east. West / East go north to south.
		for sz in [-1., 1.]:
			for i in 8:
				var pos := Vector3(-HALF_WIDTH+(i+.5)*RAIL_LENGTH, y, HALF_DEPTH*sz)
				panels.append({"center":pos, "normal":Vector3.BACK*sz, "level":level})
		for sx in [-1., 1.]:
			for i in 6:
				var pos := Vector3(HALF_WIDTH*sx, y, -HALF_DEPTH+(i+.5)*RAIL_LENGTH)
				panels.append({"center":pos, "normal":Vector3.RIGHT*sx, "level":level})
	return panels
