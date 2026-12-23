extends RefCounted
## Static spatial index and navigation. Both decks share XZ coordinates.
## The walkable ramps replace the two deck cells inside each stairwell.
const L = preload("res://arena/layout.gd")
var blocks := L.obstacles()
var panels := L.rails()
var by_cell := {}
var routes := AStar3D.new()

static func plane(p:Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func deck(y:float) -> int:
	return 1 if y < -L.FLOOR_HEIGHT*0.5 else 0

static func ramp(p:Vector3) -> bool:
	return absf(absf(p.x)-L.STAIR_X)<L.STAIR_HALF_WIDTH and absf(p.z)<=L.STAIR_END

static func floor_at(p:Vector3, previous:float) -> float:
	if ramp(p):
		var slope=(p.z-L.STAIR_END)*L.FLOOR_HEIGHT/(2*L.STAIR_END)
		if absf(slope-previous)<1.0:return slope
	return -L.FLOOR_HEIGHT*deck(previous)

static func cell(p:Vector3,y:float) -> Vector3i:
	return Vector3i(floori(p.x/3),deck(y),floori(p.z/3))

func _init():
	for i in blocks.size():
		var obj=blocks[i]
		var box:Rect2=obj.rect.grow(0.65)
		for x in range(floori(box.position.x/3),floori(box.end.x/3)+1):
			for z in range(floori(box.position.y/3),floori(box.end.y/3)+1):
				var key=Vector3i(x,obj.level,z)
				if not by_cell.has(key):by_cell[key]=[]
				by_cell[key].append(i)
	_make_paths()

func nearby(p:Vector3,y:float) -> Array:
	return by_cell.get(cell(p,y),[])

func panel_id(p:Vector3,y:float,side:Vector3) -> int:
	var offset=deck(y)*28
	if side.z!=0:
		return offset+(8 if side.z>0 else 0)+clampi(floori((p.x+16)/4),0,7)
	return offset+(22 if side.x>0 else 16)+clampi(floori((p.z+12)/4),0,5)

func clear(a:Vector3,b:Vector3,floor_y:float,broken:Dictionary,margin:=0.12) -> bool:
	var start=plane(a)
	var end=plane(b)
	var area=Rect2(start,Vector2.ZERO).expand(end).grow(margin+0.01)
	var level=deck(floor_y)
	for i in blocks.size():
		var obj=blocks[i]
		if obj.level!=level or broken.has(i) or not area.intersects(obj.rect):continue
		var bounds:Rect2=obj.rect.grow(margin)
		var volume=AABB(Vector3(bounds.position.x,-1,bounds.position.y),Vector3(bounds.size.x,2,bounds.size.y))
		if volume.intersects_segment(Vector3(a.x,0,a.z),Vector3(b.x,0,b.z))!=null:return false
	return true

func _make_paths():
	# One-metre grid. Neighbours are tested against expanded walls, so
	# diagonals cannot cut through thin partitions or between two desks.
	var columns={}
	for x in range(-15,16):
		for z in range(-11,12):
			var pos=Vector3(x,0,z)
			var on_steps=ramp(pos)
			for level in (1 if on_steps else 2):
				pos.y=(z-5)*0.5 if on_steps else -5.0*level
				var ok=true
				for n in nearby(pos,pos.y):
					if blocks[n].rect.grow(0.416).has_point(plane(pos)):
						ok=false
						break
				if not ok:continue
				var id=routes.get_point_count()
				routes.add_point(id,pos)
				var column=Vector2i(x,z)
				if not columns.has(column):columns[column]=[]
				columns[column].append(id)
				for offset in [Vector2i(-1,0),Vector2i(0,-1),Vector2i(-1,-1),Vector2i(-1,1)]:
					for other in columns.get(column+offset,[]):
						var p=routes.get_point_position(other)
						if absf(p.y-pos.y)>0.56:continue
						if clear(pos,p,pos.y,{},0.39):
							routes.connect_points(id,other)

func waypoint(start:Vector3,goal:Vector3,broken:Dictionary) -> Vector3:
	if absf(goal.y-start.y)<0.45 and clear(start,goal,start.y,broken,0.405):
		return goal
	var path=routes.get_point_path(routes.get_closest_point(start),routes.get_closest_point(goal))
	for i in range(mini(path.size()-1,5),0,-1):
		if clear(start,path[i],start.y,broken,0.335) and (absf(path[i].y-start.y)<0.65 or ramp(start) and ramp(path[i])):
			return path[i]
	return path[0] if not path.is_empty() else goal
