extends Node3D
## 晴樱学园 • Two 32 x 24 m decks linked by two walkable flights of stairs.
## The play surfaces receive real-time shadows. Details are batched by the
## smallest unit the camera, or the state of the match, can hide independently.

const COURT_SHADER = preload("res://arena/deck.gdshader")
const SKY_SHADER = preload("res://arena/evening.gdshader")
const BLOSSOM_SHADER = preload("res://arena/petals.gdshader")
const UP := Vector3.UP
const RIGHT := Vector3.RIGHT
const Layout = preload("res://arena/layout.gd")
const RAIL_MAX = preload("res://play/balance.gd").RAIL_HP
const INK := Color("253c59")
const TRIM := Color("fff3dc")
const BRASS := Color("ffc55b")
const SEA := Color("2da89c")
const CORAL := Color("f47562")
const STEEL := Color("527895")
const ROOMS := [Color("16b19f"), Color("ef9651"), Color("e67899"), Color("8771cd")]
const ROOM_TITLES := ["科学教室", "美术教室", "音乐教室", "阅览教室"]
const BASE := -12.0

var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _rng := RandomNumberGenerator.new()
var _frame := Transform3D.IDENTITY
var _top := Node3D.new()
var _lower := Node3D.new()
var _stairs := Node3D.new()
var _flights := []
var _landings := []
var _court := MeshInstance3D.new()
var _surround := Node3D.new()
var _windows: Array[MeshInstance3D] = []
var _rail_nodes: Array[MeshInstance3D] = []
var _rail_meshes: Array = []
var _desks := {}
var _walls := []
var _rail_data := Layout.rails()
var _obstacles := Layout.obstacles()
var _font := SystemFont.new()
var _paint := StandardMaterial3D.new()


func _ready() -> void:
	_rng.seed = 348292
	_lighting()
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_font.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Arial"])
	_font.font_weight = 800
	_campus()
	_batch(self,"Campus")
	_falling_petals()
	_roof()
	sync_campus(Vector3.ZERO,Vector3.ZERO,[],{})


func _lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d6dcff")
	env.ambient_light_energy = 0.67
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var world := WorldEnvironment.new()
	world.name = "Evening"
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "WarmKey"
	sun.rotation_degrees = Vector3(-49, -32, 0)
	sun.light_color = Color("ffe3c5")
	sun.light_energy = 0.65
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_max_distance = 36.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	add_child(sun)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_points.append(a)
	_points.append(b)
	_points.append(c)
	for i in 3:
		_colors.append(color)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(c, d, a, color)


func _box(p: Vector3, size: Vector3, color: Color) -> void:
	var a := _frame * (p - size * 0.5)
	var b := a + _frame.basis.x * size.x
	var d := a + _frame.basis.z * size.z
	var c := b + _frame.basis.z * size.z
	var h := UP * size.y
	_quad(a + h, b + h, c + h, d + h, color.lerp(Color("ffefd3"), 0.23))
	_quad(a, b, b + h, a + h, color.lerp(Color("8591bf"), 0.28))
	_quad(b, c, c + h, b + h, color.lerp(Color("7883b4"), 0.45))
	_quad(c, d, d + h, c + h, color)
	_quad(a, d, d + h, a + h, color.lerp(Color("ffd49c"), 0.19))


func _panel(x: float, y: float, z: float, w: float, h: float, color: Color) -> void:
	var a := _frame * Vector3(x - w * 0.5, y - h * 0.5, z)
	var b := a + _frame.basis.x * w
	_quad(a, b, b + UP*h, a + UP*h, color)


func _beam(a: Vector3, b: Vector3, r: float, col: Color, sides: int = 6) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(RIGHT if absf(axis.y) > .9 else UP).normalized()
	var y := axis.cross(x)
	var prev := x*r
	for i in range(1, sides+1):
		var t := TAU * i / sides
		var v := (x*cos(t) + y*sin(t))*r
		_quad(a + prev, b + prev, b + v, a + v, col.lerp(Color("7c81a1"), .22 * (sin(t)+1.)))
		prev = v


func _campus() -> void:
	_box(Vector3(0,BASE-.52,0), Vector3(320.,1.,320.),Color("8bbeb1"))
	# Distant skyline, with perspective haze baked into the palette.
	for layer in 2:
		for i in 70:
			var a := i*TAU/70. + layer*.2
			var d := _rng.randf_range(83.,105.) if layer == 0 else _rng.randf_range(51.,69.)
			var h := _rng.randf_range(7.,24.) if layer == 0 else _rng.randf_range(7.,16.)
			var w := _rng.randf_range(4.,10.)
			var p := Vector3(cos(a)*d, BASE+h*.5, sin(a)*d)
			var c := Color("bdc6da") if layer==0 else Color("acc4d3")
			c = c.lerp(Color("fae2cc"),_rng.randf()*.6)
			_box(p,Vector3(w,h,w),c)
			if i%3 == 0:
				_box(p + UP*(h*.5+.93), Vector3(w*.63,1.86,w*.7),c)
			for j in range(1,int(h/2.8)):
				var rc := c.lerp(Color("82a3c7"),.48 if layer == 1 else .28)
				_box(p + UP*(2.8*j-h*.5), Vector3(w+.08,.87,w+.08),rc)
	for side in 4:
		_frame = Transform3D(Basis(UP, side*PI*.5), Vector3.ZERO)
		# Paths, cycle lanes, hedges.
		_box(Vector3(0,BASE,-17.5),Vector3(43.,.08,7.4),Color("ecd2b5"))
		_box(Vector3(0,BASE+.05,-18.),Vector3(42.,.04,3.3),Color("8898ab"))
		for i in range(-8,9):
			_box(Vector3(i * 2.3,BASE+.085,-18.), Vector3(1.19,.02,.097), Color("fff1c9"))
		for sign_x in [-1.,1.]:
			_box(Vector3(sign_x*12., BASE+.23,-14.3), Vector3(15.,.49,.75),Color("548e89"))
			_box(Vector3(sign_x*12., BASE+.23,-20.6), Vector3(15.,.49,.75),Color("608e86"))
		var repeated := side%2 == 1
		_school(-12. if repeated else -8., 4 if repeated else 5, 7)
		_school(13. if repeated else 17., 5 if repeated else 4, 6)
		if side == 0:
			_clock(-8.,4.0,-26.)
		elif side == 2:
			_water_tower(Vector3(-5,4,-29))
		else:
			_water_tower(Vector3(-12,1.,-31.))
		for x in [-18.,-9.,-3.,4.,13.,21.]:
			var offset_z := _rng.randf_range(-.95,.95)
			_tree(_frame*Vector3(x, BASE, -22.+offset_z), _rng.randf_range(6.,10.5), false)
		for x in [-13.8, -6., 5., 13.]:
			var offset_z := _rng.randf_range(-.75,.75)
			var h := _rng.randf_range(8.1,12.) if absf(x)>8. else _rng.randf_range(6.6,9.5)
			_tree(_frame*Vector3(x, BASE, -19.7+offset_z),h,true)
	_frame = Transform3D.IDENTITY


func _school(cx: float, floors: int, bays: int) -> void:
	var h := 3.2*floors
	var w := 3.4*bays
	var wall := Color("f8e5cd")
	var sill := Color("fdf3df")
	var accent := Color("de8e75")
	_box(Vector3(cx,BASE+h*.5,-30.),Vector3(w,h,7.),wall)
	for j in floors:
		var y := BASE + j*3.2 + 1.73
		_panel(cx,y+.92,-26.48,w,.92,Color("d3c3bf"))
		for i in bays:
			var x := cx - w*.5 + (i+.5)*3.4
			var glass := Color("6a97b7").lerp(Color("bcdbe9"),_rng.randf()*.83)
			_panel(x,y,-26.46,2.99,2.28,Color("697792"))
			_panel(x,y-.1,-26.44,2.82,1.92,glass)
			var a := _frame * Vector3(x-1.37,y+.54,-26.43)
			var b := _frame * Vector3(x+.08,y+.54,-26.43)
			var c := _frame * Vector3(x-1.01,y-1.09,-26.43)
			var d := _frame * Vector3(x-1.37,y-1.09,-26.43)
			_quad(a,b,c,d,glass.lerp(Color("f8f7d8"),.23))
			_panel(x,y+.88,-26.43,2.86,.38,Color("6385a6"))
			_panel(x,y+.60,-26.42,2.95,.09,sill)
			for k in [-1.,1.]:
				_panel(x+.49*k,y,-26.41,.088,2.21,sill)
			if _rng.randf()<.21:
				_panel(x+.98,y-.1,-26.4,.87,1.28,Color("ffedc5"))
		_box(Vector3(cx,y-1.2,-26.45),Vector3(w,.14,.56),sill)
		_box(Vector3(cx,y+1.32,-26.42), Vector3(w,.27,.42),accent)
	for i in bays+1:
		var x := cx - w*.5 + i*3.4
		_box(Vector3(x,BASE+h*.5,-26.37),Vector3(.34,h,.42),wall)
	_box(Vector3(cx,BASE+h+.17,-30.),Vector3(w+.86,.39,7.89),sill)
	_box(Vector3(cx,BASE+h+.38,-30.),Vector3(w+.56,.15,7.52),accent)
	# Rooftop tennis fence and the penthouse.
	for y in [.52,1.88]:
		_box(Vector3(cx, BASE+h+y,-26.8), Vector3(w,.087,.08),Color("618896"))
	for i in bays*2+1:
		_box(Vector3(cx-w*.5+i*1.7, BASE+h+1.11,-26.8), Vector3(.072,1.7,.068),Color("628895"))
	_box(Vector3(cx-w*.3,BASE+h+1.82,-30),Vector3(4.,3.15,4.18),wall)
	_box(Vector3(cx-w*.3,BASE+h+3.53,-30),Vector3(4.43,.29,4.7),sill)
	_panel(cx-w*.3,BASE+h+1.74,-27.9,1.75,2.7,Color("7996ad"))


func _clock(x: float, y: float, z: float) -> void:
	var center := Vector3(x,y+2.08,z+.85)
	_box(Vector3(x,(BASE+y)*.5+2.,z-1.8),Vector3(5.,y-BASE+4.8,5.),Color("fbead5"))
	_panel(x,(y+BASE)*.5,z+.73,3.,y-BASE,Color("c77767"))
	for j in 5:
		_panel(x,BASE+j*3.19+1.5,z+.75,2.06,2.47,Color("657a98"))
		_panel(x,BASE+j*3.19+1.5,z+.77,.085,2.47,Color("fedcba"))
	_box(Vector3(x,y,z-1.8),Vector3(5.43,.4,5.63),Color("fceacf"))
	for i in 48:
		var a := RIGHT.rotated(Vector3.BACK, TAU*i/48.)
		var b := RIGHT.rotated(Vector3.BACK, TAU*(i+1)/48.)
		_tri(center,center+a*1.68,center+b*1.68,Color("5e6182"))
		_tri(center+Vector3.BACK*.02,center+a*1.49+Vector3.BACK*.02,center+b*1.49+Vector3.BACK*.02,Color("fff5db"))
		if i%4 == 0:
			_beam(center + a*1.2 + Vector3.BACK*.06,center + a*1.42 + Vector3.BACK*.06,.057,Color("675e79"))
	center.z += .11
	_beam(center,center+Vector3(-.61,.5,0),.11,Color("495975"))
	_beam(center,center+Vector3(.74,.77,0),.074,Color("495975"))
	var top := Vector3(x,y+4.51,z-1.8)
	_box(top, Vector3(5.84,.36,5.93),Color("fbb989"))
	for i in 4:
		var a := Vector3(3.25,0.,3.25).rotated(UP, i*PI/2.)
		var b := a.rotated(UP,PI/2.)
		_tri(top+a,top+b,top+UP*3.1,Color("cd6863") if i%2 else Color("ef8d71"))
		_beam(top+a,top+UP*3.1,.082,Color("ffe4b1"))
	_beam(top+UP*3.,top+UP*5.38,.085,Color("7c8491"))
	_tri(top+UP*5.3,top+UP*4.31,top+Vector3(2.1,5.07,-.3),Color("f77870"))


func _water_tower(p: Vector3) -> void:
	for i in 4:
		var v := Vector3(1.9,0.,1.9).rotated(UP,PI*i*.5)
		_beam(_frame*(p+v),_frame*(p+v+UP*4.3),.11, Color("7a8aa1"))
		_beam(_frame*(p+v),_frame*(p+v.rotated(UP,PI*.5)+UP*3.8),.081,Color("8290a0"))
	_box(p+UP*4.31,Vector3(4.63,.39,4.63),Color("467c95"))
	_box(p+UP*6.04,Vector3(4.28,3.17,4.28),Color("f4f8ed"))
	_box(p+UP*7.72,Vector3(4.6,.24,4.6),Color("6098ac"))
	for i in 4:
		_panel(p.x-1.58+i*1.04,p.y+6.1,p.z+2.16,.078,3.1,Color("afcbd7"))
	_panel(p.x,p.y+5.43,p.z+2.17,4.31,.42,Color("6cadaf"))


func _tree(origin: Vector3, h: float, pink: bool) -> void:
	var bark := Color("835f70")
	var fork := origin + UP*h*.56
	var shadow := origin + Vector3(1.5,.128,1.3)
	for i in 9:
		var r := RIGHT*h*.28
		_tri(shadow,shadow+r.rotated(UP,TAU*i/9.),shadow+r.rotated(UP,TAU*(i+1)/9.),Color("81a9a5"))
	_beam(origin,fork,.23,bark)
	var tint := Color("ffb6ce") if pink else Color("7bc5a1")
	for j in 7:
		var theta := j*2.4
		var v := Vector3(cos(theta),0.,sin(theta))
		var p := origin + v*h*(.17 if j else 0.) + UP*h*(.8 + .078*(j%3) if j else 1.026)
		_beam(fork,p,.102,bark,5)
		_blossoms(p,h*_rng.randf_range(.172,.241),tint,pink)


func _blossoms(origin: Vector3, radius: float, tint: Color, pink: bool) -> void:
	var previous := PackedVector3Array()
	var light := Color("ffedeb") if pink else Color("cee6a1")
	var shade := Color("d07199") if pink else Color("408790")
	for j in 5:
		var angle := PI*(j*.25-.5)
		var loop := PackedVector3Array()
		for i in 7:
			var a := (i + .5*(j%2))*TAU/7.
			var v := Vector3(cos(a)*cos(angle)*1.18, sin(angle)*.74,sin(a)*cos(angle))
			var r := _rng.randf_range(.8,1.18) if j>0 and j<4 else 1.
			loop.append(origin+v*radius*r)
		if j>0:
			for i in 7:
				var f := clampf(.27*(j-1) + .093*cos(TAU*i/7.) + _rng.randf_range(-.12,.12),0.,1.)
				var col := shade.lerp(tint, f*2.) if f<.5 else tint.lerp(light,2.*f-1.)
				_tri(loop[i-1],loop[i],previous[i],col)
				_tri(loop[i-1],previous[i],previous[i-1],col.lerp(light,.138))
		previous=loop


func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_points = PackedVector3Array()
	_colors = PackedColorArray()
	_frame = Transform3D.IDENTITY
	return geometry


func _batch(parent: Node3D, label: String, g: ArrayMesh = null) -> MeshInstance3D:
	var scene := MeshInstance3D.new()
	scene.name = label
	scene.mesh = _mesh() if g == null else g
	scene.material_override = _paint
	scene.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(scene)
	return scene


func _falling_petals() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 114:
		var seed_pos := Vector3(_rng.randf_range(-14.,14.),_rng.randf_range(0.,13.),_rng.randf_range(-14.,14.))
		surface.set_uv2(Vector2(_rng.randf_range(0.,TAU),_rng.randf_range(.7,1.4)))
		for v: Vector2 in [Vector2(-1,0),Vector2(0,1),Vector2(1,0),Vector2(-1,0),Vector2(1,0),Vector2(0,-1)]:
			surface.set_uv(v)
			surface.add_vertex(seed_pos)
	var petals := MeshInstance3D.new()
	petals.name = "Sakura"
	petals.mesh = surface.commit()
	petals.custom_aabb = AABB(Vector3(-21.,-3.,-19.),Vector3(42.,21.,38.))
	petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = BLOSSOM_SHADER
	petals.material_override = mat
	add_child(petals)


func _slab(surface: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	var a := Vector3(x0,y,z0)
	var b := Vector3(x1,y,z0)
	var c := Vector3(x1,y,z1)
	var d := Vector3(x0,y,z1)
	for p in [a,b,c,a,c,d]:
		surface.add_vertex(p)


func _floor_mesh(node: MeshInstance3D, shader: Shader, upper: bool, landing_x := 0.) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(UP)
	if not is_zero_approx(landing_x):
		_slab(surface,landing_x-1.818,landing_x+1.818,5.,8.27,0.)
	elif upper:
		# Leave the two 3.4 x 10 m shafts physically open.
		_slab(surface,-16,16,-12,-5,0)
		_slab(surface,-16,16,5,12,0)
		_slab(surface,-16,-14.2,-5,5,0)
		_slab(surface,-10.8,10.8,-5,5,0)
		_slab(surface,14.2,16,-5,5,0)
	else:
		_slab(surface,-16,16,-12,12,-5)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.mesh = surface.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _roof() -> void:
	_top.name = "RoofFixtures"
	_lower.name = "Classrooms"
	_stairs.name = "Stairs"
	_surround.name = "Building"
	_court.name = "Court"
	for group in [_top,_lower,_stairs,_surround,_court]:
		add_child(group)
	_floor_mesh(_court, COURT_SHADER, true)
	var tiles := MeshInstance3D.new()
	tiles.name = "ClassroomFloor"
	_surround.add_child(tiles)
	_floor_mesh(tiles, preload("res://arena/classroom.gdshader"), false)
	_facade()
	_make_stairs()
	_make_rails()
	_furniture()


func _facade() -> void:
	# Storeys below the playable level recede into the landscape.
	_box(Vector3(0,-8.69,0),Vector3(31.3,6.82,23.3),Color("e5cec2"))
	for side in 4:
		_frame = Transform3D(Basis(UP,side*PI*.5),Vector3.ZERO)
		var z := 12. if side%2==0 else 16.
		var count := 8 if side%2==0 else 6
		var span := 4.*count
		_box(Vector3(0,-5.12,z-.16),Vector3(span,.25,.34),TRIM)
		_box(Vector3(0,-5.31,z-.16),Vector3(span,.16,.34),CORAL)
		for story in 2:
			var y := -6.85-3.28*story
			for i in count:
				var x := (i+.5)*4.-span*.5
				_panel(x,y,z-.31,3.6,2.21,STEEL)
				_panel(x,y+.14,z-.30,3.4,1.72,Color("85b0c2"))
				for delta in [-.81,0.,.81]:
					_panel(x+delta,y,z-.28,.065,2.13,TRIM)
				_panel(x,y+.62,z-.26,3.48,.064,TRIM)
			_box(Vector3(0,y-1.15,z-.26),Vector3(span,.14,.32),TRIM)
	_batch(_surround,"Facade")
	for side in 4:
		_frame = Transform3D(Basis(UP,side*PI*.5),Vector3.ZERO)
		var z := 12. if side%2==0 else 16.
		var span := 32. if side%2==0 else 24.
		_box(Vector3(0,-.082,z-.095),Vector3(span,.16,.19),TRIM)
		_box(Vector3(0,-.217,z-.105),Vector3(span,.11,.21),CORAL)
	_batch(_top,"Eaves")
	# Wind-blown petals collect near the outside of the court.
	for i in 136:
		var a := _rng.randf_range(0.,TAU)
		var n := Vector3(cos(a),0,sin(a))
		var p := n*_rng.randf_range(.74,.975)/maxf(absf(n.x)/15.5,absf(n.z)/11.5)
		if absf(absf(p.x)-12.5)<2. and p.z<8.3 and p.z> -5.6:continue
		p.y = .007
		var u := Vector3.FORWARD.rotated(UP,_rng.randf_range(0.,TAU))*_rng.randf_range(.042,.091)
		var w := u.cross(UP)*.6
		_quad(p-u,p+w,p+u,p-w,Color("ffcede") if i%3 else Color("fff5eb"))
	_batch(_top,"Petals")


func _text(parent: Node3D, title: String, p: Vector3, size: float, yaw: float, color: Color, flat := false) -> Label3D:
	var sign := Label3D.new()
	sign.font = _font
	sign.text = title
	sign.font_size = 80
	sign.pixel_size = size/80.
	sign.modulate = color
	sign.outline_size = 0
	sign.position = p
	sign.rotation = Vector3(-PI*.5 if flat else 0.,yaw,0.)
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sign)
	return sign


func _arch_bar(a: Vector3, b: Vector3, r: float, color: Color, sides := 6) -> void:
	_beam(_frame*a,_frame*b,r,color,sides)


func _disc(center: Vector3, r: float, tone: Color, vertical := false, sides := 20) -> void:
	for i in sides:
		var a := (TAU*i)/sides
		var b := (TAU*(i+1))/sides
		var d := UP if vertical else Vector3.BACK
		_tri(_frame*center,_frame*(center+(RIGHT*cos(a)+d*sin(a))*r),_frame*(center+(RIGHT*cos(b)+d*sin(b))*r),tone)


func _make_stairs() -> void:
	for sign_x in [-1.,1.]:
		var x: float = sign_x*Layout.STAIR_X
		var accent := SEA if x<0 else CORAL
		var mark := "A" if x<0 else "B"
		var landing := MeshInstance3D.new()
		landing.name = "Landing"+mark
		_stairs.add_child(landing)
		_floor_mesh(landing,COURT_SHADER,true,x)
		_landings.append(landing)
		# This short approach remains visible even when the upper floor is cut
		# away, so a player climbing the steps sees where they lead.
		_text(landing,"教学楼  "+mark,Vector3(x,.012,6.92),.47,0,TRIM,true)
		_frame = Transform3D(Basis.IDENTITY,Vector3(x,-5,0))
		for i in 25:
			var z := -4.8+i*.4
			var y := .10+i*.2
			_box(Vector3(0,y-.124,z),Vector3(3.4,.247,.401),Color("6c92af") if i%5 else STEEL)
			_box(Vector3(0,y-.015,z-.175),Vector3(3.38,.03,.055),BRASS if i%5==0 else TRIM)
			if i%5==1:
				_box(Vector3(0,y+.001,z),Vector3(1.55,.006,.354),accent)
		for side in [-1.,1.]:
			var edge := Vector3(1.69*side,0,0)
			_tri(_frame*(edge+Vector3(0,0,-5)),_frame*(edge+Vector3(0,0,5)),_frame*(edge+Vector3(0,4.937,5)),Color("80afbf"))
			_arch_bar(edge+Vector3(0,.02,-5),edge+Vector3(0,4.93,5),.087,accent)
			for i in 9:
				var z := i*1.25-5
				var y := i*.625
				_box(Vector3(side*1.676,y+.38,z),Vector3(.101,1.11,.106),INK)
			for h in [.21,.89]:
				_arch_bar(Vector3(side*1.676,h,-5),Vector3(side*1.676,h+5,5),.059 if h>.5 else .043,TRIM if h>.5 else accent)
		# A solid back closes the unusable end of the upper landing.
		_box(Vector3(0,2.42,5.067),Vector3(3.39,4.84,.12),Color("80afbf"))
		_box(Vector3(0,4.904,5.04),Vector3(3.40,.161,.122),STEEL)
		_box(Vector3(0,1.78,5.1),Vector3(2.4,1.25,.11),INK)
		_box(Vector3(0,1.78,5.17),Vector3(2.23,1.09,.05),accent)
		var flight := _batch(_stairs,"Flight"+mark)
		_flights.append(flight)
		_text(flight,mark+"  ← 绕行",Vector3(x,-3.22,5.206),.374,0,TRIM)
		# Painted arrows underfoot also guide a player with the camera reversed.
		_text(_top,"教学楼  "+mark,Vector3(x,.012,6.92),.47,0,TRIM,true)
		_frame = Transform3D(Basis.IDENTITY,Vector3(x,-5,0))
		_box(Vector3(0,.08,.01),Vector3(3.452,.165,9.923),STEEL)
		for side in [-1.,1.]:
			_box(Vector3(side*1.734,.125,.05),Vector3(.061,.218,9.92),accent)
		_box(Vector3(0,.008,-6.5),Vector3(3.4,.012,2.9),INK)
		_box(Vector3(0,.019,-6.5),Vector3(3.2,.01,2.72),accent)
		_text(_lower,"天台  "+mark,Vector3(x,-4.963,-6.98),.51,PI,TRIM,true)
		for side in [-1.,1.]:
			_arch_bar(Vector3(side*.76,.04,-6.14),Vector3(0,.04,-5.68),.105,TRIM)
		_batch(_stairs,"Foot"+mark)
	for sign_x in [-1.,1.]:
		var x: float = sign_x*Layout.STAIR_X
		var accent := SEA if x<0 else CORAL
		# Yellow safety posts mark the walkable end, distinct from breakable rails.
		for side in [-1.,1.]:
			var edge_x: float = x+1.7*side
			for i in 9:
				_box(Vector3(edge_x,.49,i*1.25-5),Vector3(.11,.98,.11),INK)
			_box(Vector3(edge_x,.45,0),Vector3(.12,.071,10.),STEEL)
			_box(Vector3(edge_x,.95,0),Vector3(.134,.12,10.1),BRASS)
			_box(Vector3(edge_x,-.078,0),Vector3(.16,.19,10.),STEEL)
			_box(Vector3(edge_x,.67,5.),Vector3(.223,1.34,.21),accent)
			_box(Vector3(edge_x,1.36,5.),Vector3(.25,.11,.25),TRIM)
		for y in [.14,.49,.96]:
			_box(Vector3(x,y,-5.),Vector3(3.4,.108,.13),BRASS if y>.7 else STEEL)
		_box(Vector3(x,.58,-5.08),Vector3(2.25,.629,.074),INK)
		_text(_top,"入口在对面",Vector3(x,.58,-5.125),.285,PI,TRIM)
	_batch(_top,"StairGates")


func _make_rails() -> void:
	# Mesh variants are shared by all 28 panels on a floor. Local +Z points out.
	for level in 2:
		var choices := []
		for hp in RAIL_MAX+1:
			_panel_mesh(hp,level)
			choices.append(_mesh())
		_rail_meshes.append(choices)
	# High transoms and window mullions are hidden independently from the sill
	# when the camera looks over that side of the lower floor.
	_box(Vector3(0,4.35,.04),Vector3(4,.61,.21),TRIM)
	_box(Vector3(0,3.99,0),Vector3(4,.112,.257),STEEL)
	_box(Vector3(0,3.33,0),Vector3(4,.091,.17),TRIM)
	for x in [-1.932,1.932]:
		_box(Vector3(x,2.31,0),Vector3(.128,4.62,.24),TRIM)
		_box(Vector3(x,2.24,-.116),Vector3(.058,3.97,.037),STEEL)
	_box(Vector3(0,3.69,0),Vector3(.073,.69,.11),STEEL)
	for x in [-1.,1.]:
		_box(Vector3(x,3.64,.013),Vector3(1.876,.489,.036),Color("92bdd3"))
		_panel(x,3.83,-.016,1.876,.105,Color("bee0e1"))
	var glass := _mesh()
	for i in _rail_data.size():
		var item: Dictionary = _rail_data[i]
		var n: Vector3 = item.normal
		var panel := _batch(_top if item.level==0 else _lower,"Rail%02d"%i,_rail_meshes[item.level][RAIL_MAX])
		panel.transform = Transform3D(Basis(UP,atan2(n.x,n.z)),item.center)
		_rail_nodes.append(panel)
		if item.level==1:
			var window := _batch(_lower,"Window%02d"%i,glass)
			window.transform = panel.transform
			_windows.append(window)


func _panel_mesh(hp: int, level: int) -> void:
	# Read durability directly from the lit tabs, warning paint and sagging rails.
	var integrity := float(hp)/RAIL_MAX
	var accent := Color("29ccb6") if integrity>.6 else (Color("ffae3f") if integrity>.25 else Color("f34844"))
	if hp==0:
		_box(Vector3(0,.016,-.204),Vector3(3.97,.028,.392),Color("f0544f"))
		for k in 9:
			var x := k*.441-1.76
			_quad(Vector3(x-.2,.036,-.39),Vector3(x-.05,.036,-.39),Vector3(x+.2,.036,-.022),Vector3(x+.05,.036,-.022),TRIM)
		for x in [-1.92,1.92]:
			_box(Vector3(x,.122,0),Vector3(.14,.244,.152),INK)
			_box(Vector3(x,.26,0),Vector3(.135,.043,.125),accent)
		return
	if level==1:
		_box(Vector3(0,.284,0),Vector3(3.971,.568,.18),Color("8cbbca"))
		_box(Vector3(0,.573,0),Vector3(3.989,.115,.34),TRIM)
		_box(Vector3(0,.069,-.101),Vector3(3.96,.138,.071),STEEL)
	else:
		_box(Vector3(0,.083,0),Vector3(3.955,.166,.22),STEEL)
		_box(Vector3(0,.15,-.089),Vector3(3.938,.062,.076),TRIM)
	var low := .61 if level==1 else .177
	var top := 1.22 if level==1 else 1.09
	var sag := .33*(1.-integrity)
	for sign_x in [-1.,1.]:
		var x: float = sign_x*1.93
		_box(Vector3(x,top*.51,0),Vector3(.114,top*1.02,.149),STEEL)
		_box(Vector3(x,top+.042,0),Vector3(.14,.085,.17),TRIM)
		_arch_bar(Vector3(x,top,0),Vector3(0,top-sag,0),.064,STEEL)
		_arch_bar(Vector3(x,top+.043,-.024),Vector3(0,top-sag+.043,-.024),.039,accent)
		_arch_bar(Vector3(x,top-.29,0),Vector3(0,top-sag-.29,0),.029,STEEL)
		for k in range(1,5):
			var px: float = k*.385*sign_x
			_arch_bar(Vector3(px,low,0),Vector3(px+sign_x*sag*.25,top-sag*(1.-absf(px)/1.93),0),.022,STEEL,4)
	_box(Vector3(0,top-sag-.112,-.067),Vector3(1.311,.354,.099),INK)
	var width := 1.184/RAIL_MAX
	for i in RAIL_MAX:
		_box(Vector3((i+.5-RAIL_MAX*.5)*width,top-sag-.11,-.125),Vector3(width*.741,.154,.028),accent if i<hp else STEEL)
	if hp<RAIL_MAX:
		for x in [-1.55,1.55]:
			_box(Vector3(x,low+.008,0),Vector3(.472,.112,.138),accent)


func _furniture() -> void:
	for i in _obstacles.size():
		var item: Dictionary = _obstacles[i]
		var rect: Rect2 = item.rect
		var pos: Vector2 = rect.get_center()
		var floor_y: float = -Layout.FLOOR_HEIGHT*item.level
		var room := (2 if pos.y>0. else 0)+(1 if pos.x>0. else 0)
		var anchor := Vector3(pos.x,floor_y,pos.y)
		var group := _top if item.level==0 else _lower
		_frame = Transform3D(Basis(UP,PI if pos.y>0 else 0.),anchor)
		match item.kind:
			"ac":
				_ac()
			"planter":
				_planter()
			"bin":
				_bin()
			"desk":
				var frame := _frame
				_desk(ROOMS[room],false)
				var desk := _batch(group,"Desk%02d"%i)
				desk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_frame = frame
				_desk(ROOMS[room],true)
				var debris := _batch(group,"Papers%02d"%i)
				debris.visible = false
				_desks[i] = [desk,debris]
				continue
			"wall":
				_room_wall(rect,anchor,room,i)
				continue
			"stair":
				continue
		var prop := _batch(group,item.kind.capitalize()+str(i))
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_frame = Transform3D.IDENTITY


func _ac() -> void:
	var shell := Color("ede9d8")
	var blue := Color("7393aa")
	for dx in [-1.21,1.21]:
		_box(Vector3(dx,.079,0),Vector3(.3,.158,1.42),INK)
	_box(Vector3(0,.685,0),Vector3(3.03,1.057,1.488),shell)
	_box(Vector3(0,1.219,0),Vector3(3.1,.111,1.55),STEEL)
	_box(Vector3(0,1.275,0),Vector3(3.09,.07,1.53),TRIM)
	for dx in [-.74,.74]:
		var center := Vector3(dx,1.325,0)
		_disc(center,.638,blue)
		_disc(center+UP*.004,.556,INK)
		for j in 8:
			var dir := RIGHT.rotated(UP,j*TAU/8)
			_arch_bar(center+dir*.09+UP*.019,center+dir.rotated(UP,.61)*.431+UP*.019,.055,blue)
		_disc(center+UP*.046,.115,TRIM)
		for j in range(-3,4):
			var w := sqrt(.541*.541-j*j*.0196)
			_arch_bar(center+Vector3(-w,.057,j*.14),center+Vector3(w,.057,j*.14),.016,shell,4)
	for side in [-1.,1.]:
		_box(Vector3(.23,.691,.748*side),Vector3(2.28,.796,.03),INK)
		for row in 6:
			_box(Vector3(.23,.396+row*.119,.767*side),Vector3(2.23,.064,.036),blue)
		_box(Vector3(-1.135,1.,.756*side),Vector3(.42,.161,.042),CORAL)
		_box(Vector3(-1.135,.827,.755*side),Vector3(.411,.069,.041),STEEL)
		_box(Vector3(-1.135,.418,.755*side),Vector3(.411,.24,.041),BRASS)
		_box(Vector3(-1.135,.418,.779*side),Vector3(.306,.071,.016),INK)


func _planter() -> void:
	_box(Vector3(0,.255,0),Vector3(1.10,.47,2.92),Color("d97c5e"))
	_box(Vector3(0,.108,0),Vector3(1.14,.096,2.94),Color("a67160"))
	_box(Vector3(0,.52,0),Vector3(1.2,.112,3.),Color("ffba83"))
	_box(Vector3(0,.581,0),Vector3(1.076,.023,2.88),Color("715979"))
	for j in 6:
		var bush := _frame*Vector3(.052*cos(j*4.),.775,j*.458-1.145)
		_blossoms(bush,.427,Color("51bd91"),false)
		for i in 3:
			var p := bush+Vector3(0,.282,.052*i)
			p.x += .275*cos(i*1.7+j)
			_blossoms(p,.124,Color("ff8eb6"),true)


func _bin() -> void:
	# Keep the top genuinely open so a trapped character remains visible.
	var rim := Color("37cbb4")
	var blue := Color("21798a")
	_disc(Vector3.UP*.018,.523,INK)
	for j in 16:
		var a := RIGHT.rotated(UP,TAU*j/16.)
		var b := RIGHT.rotated(UP,TAU*(j+1)/16.)
		_quad(_frame*(a*.49),_frame*(b*.49),_frame*(b*.576+UP*.968),_frame*(a*.576+UP*.968),blue if j%2==0 else Color("288696"))
		_quad(_frame*(a*.485+UP*.02),_frame*(b*.485+UP*.02),_frame*(b*.51+UP*.961),_frame*(a*.51+UP*.961),INK)
		for band in [[.505,.065,.047,INK],[.571,.836,.034,TRIM],[.556,.957,.061,rim]]:
			_arch_bar(a*band[0]+UP*band[1],b*band[0]+UP*band[1],band[2],band[3])
	for i in 4:
		var dir := RIGHT.rotated(UP,i*PI*.5)
		var across := dir.cross(UP)
		for k in 2:
			var mid := dir*.571+UP*(.329+k*.203)
			for s in [-1.,1.]:
				_arch_bar(mid+across*s*.147+UP*.092,mid,.035,BRASS)


func _desk(accent: Color, shattered: bool) -> void:
	var wood := Color("d78348")
	if shattered:
		var base := _frame
		for k in 9:
			var offset := Vector3(_rng.randf_range(-.75,.75),k*.014+.016,_rng.randf_range(-.65,.65))
			_frame = base*Transform3D(Basis(UP,_rng.randf_range(-.76,.81)),offset)
			_box(Vector3.ZERO,Vector3(.478,.038,.127) if k<4 else Vector3(.29,.008,.212),wood if k<4 else (TRIM if k%2 else accent))
		return
	# Paired desk and chair, with an open shelf, textbooks, stationery and a bag.
	for side in [-1.,1.]:
		for z in [-.565,-.064]:
			_box(Vector3(.67*side,.383,z),Vector3(.078,.75,.082),STEEL)
			_box(Vector3(.67*side,.046,z),Vector3(.11,.088,.108),INK)
		_box(Vector3(side*.69,.231,-.318),Vector3(.086,.057,.596),STEEL)
		for z in [.181,.572]:
			_box(Vector3(.282*side,.234,z),Vector3(.061,.458,.065),STEEL)
		_box(Vector3(.278*side,.63,.626),Vector3(.053,.74,.061),STEEL)
	_box(Vector3(0,.61,-.31),Vector3(1.42,.154,.611),INK)
	_box(Vector3(0,.584,.007),Vector3(1.412,.085,.04),STEEL)
	_box(Vector3(0,.734,-.308),Vector3(1.65,.091,.762),wood)
	_box(Vector3(0,.781,-.308),Vector3(1.649,.021,.761),Color("ffc879"))
	_box(Vector3(0,.464,.367),Vector3(.752,.078,.52),wood)
	_box(Vector3(0,.913,.61),Vector3(.767,.219,.111),wood)
	_box(Vector3(0,.962,.609),Vector3(.758,.066,.115),Color("ffbf6d"))
	_box(Vector3(.41,.818,-.337),Vector3(.402,.044,.305),TRIM)
	_box(Vector3(.41,.849,-.337),Vector3(.411,.022,.331),accent)
	_box(Vector3(.51,.868,-.337),Vector3(.128,.021,.178),TRIM)
	for i in 2:
		_box(Vector3(-.369+.262*i,.803,-.332),Vector3(.249,.021,.34),TRIM)
		for row in 4:
			_box(Vector3(-.382+.262*i,.815,-.425+row*.056),Vector3(.173,.006,.012),STEEL)
	_box(Vector3(.507,.365,.42),Vector3(.288,.431,.238),accent)
	_box(Vector3(.507,.343,.54),Vector3(.212,.164,.042),INK)
	_box(Vector3(.507,.431,.552),Vector3(.17,.041,.061),BRASS)


func _room_wall(rect: Rect2, anchor: Vector3, room: int, index: int) -> void:
	var along_z := rect.size.y > rect.size.x
	var span := maxf(rect.size.x,rect.size.y)
	var yaw := -signf(anchor.x)*PI*.5 if along_z else (PI if anchor.z>0 else 0.)
	var frame := Transform3D(Basis(UP,yaw),anchor)
	_frame = frame
	var accent: Color = ROOMS[room]
	var paint := accent.lerp(TRIM,.67)
	# Keep this skirt even when the camera cuts the wall away.
	_box(Vector3(0,.111,0),Vector3(span-.024,.219,.239),STEEL)
	_box(Vector3(0,.22,0),Vector3(span,.059,.248),accent)
	_batch(_lower,"Base%02d"%index)
	_frame = frame
	# Stagger end cuts so coplanar faces cannot flicker when a wall is sliced.
	_box(Vector3(0,2.46,0),Vector3(span-.042,4.45,.198),Color("ffeaca"))
	_box(Vector3(0,.731,0),Vector3(span-.054,.945,.221),paint)
	for h in [1.231,3.83]:
		_box(Vector3(0,h,0),Vector3(span-.062,.102,.24),accent)
	_box(Vector3(0,4.641,0),Vector3(span-.013,.149,.3),STEEL)
	for side in [-1.,1.]:
		_box(Vector3((span*.5-.094)*side,2.439,0),Vector3(.157,4.391,.274),TRIM)
		_box(Vector3((span*.5-.094)*side,3.816,0),Vector3(.161,.515,.291),accent)
	var chalk := along_z and absf(anchor.x)>9.
	if chalk:
		_board(room)
	elif span>3.:
		_notice(accent)
		_frame = frame*Transform3D(Basis(UP,PI),Vector3.ZERO)
		_board(room)
	else:
		for side in 2:
			_frame = frame*Transform3D(Basis(UP,PI*side),Vector3.ZERO)
			_box(Vector3(0,2.48,.13),Vector3(span-.39,1.79,.061),STEEL)
			_box(Vector3(0,2.48,.167),Vector3(span-.554,1.618,.037),Color("91c5d4"))
			_box(Vector3(0,3.066,.194),Vector3(span-.581,.357,.028),Color("bfdde4"))
			_box(Vector3(0,2.814,.198),Vector3(span-.43,.083,.056),TRIM)
			_box(Vector3(0,2.479,.198),Vector3(.068,1.673,.056),TRIM)
			_box(Vector3(0,1.563,.19),Vector3(span-.307,.083,.265),TRIM)
	var segment := _batch(_lower,"Wall%02d"%index)
	_walls.append([rect,segment])
	if chalk or span>3.:
		var facing := yaw if chalk else yaw+PI
		var push := Vector3.BACK.rotated(UP,facing)
		_text(segment,ROOM_TITLES[room],anchor+push*.217+UP*2.773,.362,facing,TRIM)
	if (along_z and span>3. and not chalk) or (not along_z and span>2.):
		var center := Vector3(anchor.x,-5,signf(anchor.z)*5.804) if along_z else Vector3(signf(anchor.x)*5.709,-5,anchor.z)
		_entry(center,yaw,room,index,along_z)


func _board(room: int) -> void:
	_box(Vector3(0,2.382,.124),Vector3(3.91,1.979,.102),Color("cc8757"))
	_box(Vector3(0,2.382,.188),Vector3(3.768,1.823,.028),Color("226460"))
	_box(Vector3(0,1.388,.21),Vector3(4.035,.088,.183),Color("f7bc81"))
	for i in 3:
		_box(Vector3(-1.33+i*.246,1.453,.232),Vector3(.15,.038,.044),BRASS if i==1 else TRIM)
	_box(Vector3(1.22,1.485,.24),Vector3(.279,.121,.081),INK)
	_box(Vector3(1.22,1.514,.269),Vector3(.274,.068,.059),Color("fc9c67"))
	for i in 6:
		_box(Vector3(-1.38+.533*i,2.441,.217),Vector3(.46,.022,.013),Color("ffdf8b"))
	var tint := Color("acdad0")
	match room:
		0:
			# Lab: orbital diagram.
			for k in 3:
				var u := RIGHT.rotated(Vector3.BACK,k*PI/3.)
				var v := u.cross(Vector3.BACK)
				var center := Vector3(0,1.982,.221)
				for j in 16:
					var angle := j*TAU/16
					var a := u*cos(angle)*.436+v*sin(angle)*.191
					var b := u*cos(angle+TAU/16)*.436+v*sin(angle+TAU/16)*.191
					_arch_bar(center+a,center+b,.012,tint,4)
			_disc(Vector3(0,1.982,.227),.071,BRASS,true)
		1:
			_disc(Vector3(.748,2.135,.217),.171,BRASS,true)
			for k in 3:
				var x := (k-1)*.576
				var y := 2.26 if k==1 else 2.
				_arch_bar(Vector3(x-.48,1.717,.225),Vector3(x,y,.225),.022,tint)
				_arch_bar(Vector3(x,y,.225),Vector3(x+.48,1.717,.225),.022,tint)
		2:
			for k in 5:
				_arch_bar(Vector3(-1.4,1.749+.108*k,.223),Vector3(1.4,1.749+.108*k,.223),.007,tint,4)
			for k in 6:
				var x := k*.4-1.
				var y := 1.8+(k*3%7)*.054
				_disc(Vector3(x,y,.249),.063,TRIM,true)
				_arch_bar(Vector3(x+.053,y,.241),Vector3(x+.053,y+.242,.241),.012,TRIM)
		3:
			for side in [-1.,1.]:
				for y in [1.69,1.85,2.01,2.17]:
					_arch_bar(Vector3(0,y,.219),Vector3(.73*side,y+.113,.219),.019,tint)
				_arch_bar(Vector3(.73*side,1.803,.219),Vector3(.73*side,2.283,.219),.019,tint)
			_arch_bar(Vector3(0,1.69,.219),Vector3(0,2.17,.219),.019,tint)


func _notice(accent: Color) -> void:
	_box(Vector3(0,2.371,.158),Vector3(3.66,1.85,.093),STEEL)
	_box(Vector3(0,2.371,.224),Vector3(3.48,1.69,.047),Color("d5a27a"))
	var tones := [TRIM,Color("ffe495"),Color("b2eae2"),Color("f4c1c3")]
	for i in 5:
		var x := i*.66-1.32
		var y := 2.43+sin(i*1.8)*.124
		_box(Vector3(x,y,.25),Vector3(.57,.889,.031),tones[i%4])
		_box(Vector3(x,y+.232,.269),Vector3(.428,.184,.012),accent)
		for row in 3:
			_box(Vector3(x,y+.027-row*.118,.273),Vector3(.415,.026,.015),STEEL)
		_disc(Vector3(x,y+.382,.28),.044,CORAL,true,8)


func _entry(center: Vector3, yaw: float, room: int, index: int, along_z: bool) -> void:
	_frame = Transform3D(Basis(UP,yaw),center)
	var accent: Color = ROOMS[room]
	_box(Vector3(0,3.991,0),Vector3(3.004,1.425,.222),TRIM)
	_box(Vector3(0,4.639,0),Vector3(3.01,.15,.305),STEEL)
	for side in [-1.,1.]:
		_box(Vector3(1.44*side,1.645,0),Vector3(.109,3.29,.241),STEEL)
		_box(Vector3(1.439*side,1.735,0),Vector3(.112,2.98,.259),accent)
	_box(Vector3(0,3.258,0),Vector3(2.9,.171,.283),STEEL)
	_box(Vector3(0,3.739,0),Vector3(2.66,.729,.33),INK)
	_box(Vector3(0,3.74,0),Vector3(2.537,.629,.353),accent)
	var header := _batch(_lower,"Door%02d"%index)
	for side in 2:
		var facing := yaw+PI*side
		var normal := Vector3.BACK.rotated(UP,facing)
		var title: String = ROOM_TITLES[room] if side==0 else "走 廊"
		_text(header,title,center+UP*3.743+normal*.189,.393,facing,TRIM)
	var size := Vector2(.214,3.018) if along_z else Vector2(3.018,.214)
	_walls.append([Rect2(Vector2(center.x,center.z)-size*.5,size),header])


func sync_campus(focus: Vector3, eye: Vector3, rail_hp: Array, broken: Dictionary) -> void:
	var menu := rail_hp.is_empty()
	var below := focus.y < -.22
	_top.visible = not below and not menu
	_lower.visible = below
	_court.visible = not below
	get_node("Sakura").visible = not below
	for i in _flights.size():
		var x := Layout.STAIR_X if i==1 else -Layout.STAIR_X
		var climbing := below and absf(focus.x-x)<1.78 and absf(focus.z)<5.04
		_landings[i].visible = climbing and focus.y > -3.2
		_flights[i].visible = climbing or not below or not _stairs_mask_player(x,focus,eye)
	if menu:return
	for i in _rail_nodes.size():
		var panel := _rail_nodes[i]
		if (i<28) == below:continue
		var strength := float(rail_hp[i]) if i<rail_hp.size() else 1.
		var state := clampi(roundi(strength*RAIL_MAX),0,RAIL_MAX)
		var desired: ArrayMesh = _rail_meshes[int(i>=28)][state]
		if panel.mesh != desired:
			panel.mesh = desired
		if below:
			var normal: Vector3 = _rail_data[i].normal
			_windows[i-28].visible = (eye-panel.position).dot(normal)<-.32
	if not below:return
	for i in _desks:
		var knocked := broken.has(i)
		_desks[i][0].visible = not knocked
		_desks[i][1].visible = knocked
	# A segment near the player must not mask the character in a third-person view.
	# Hide only its tall mesh. A low plinth still shows the collision boundary.
	for wall in _walls:
		var rect: Rect2 = wall[0].grow(.69)
		var bounds := AABB(Vector3(rect.position.x,-5,rect.position.y),Vector3(rect.size.x,5,rect.size.y))
		wall[1].visible = bounds.intersects_segment(focus+UP*.52,eye)==null


func _stairs_mask_player(x: float, focus: Vector3, eye: Vector3) -> bool:
	# Check the sloping flight in short segments, not as a five-metre wall.
	for k in 5:
		var box := AABB(Vector3(x-1.97,-5,-5.+k*2),Vector3(3.94,k+1.52,2.12))
		if box.intersects_segment(focus+UP*.83,eye)!=null:return true
	return false
