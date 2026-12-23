extends Node3D
## 晴樱学园 • A 20 x 16 metre playable roof, centred at the origin.
## Only the court receives real-time shadows. The surroundings are batched,
## with hand-selected face colours, so even a full plaza adds one draw call.

const COURT_SHADER = preload("res://arena/deck.gdshader")
const SKY_SHADER = preload("res://arena/evening.gdshader")
const BLOSSOM_SHADER = preload("res://arena/petals.gdshader")
const UP := Vector3.UP
const RIGHT := Vector3.RIGHT
const CORNERS := 16
const BASE := -12.0

var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _rng := RandomNumberGenerator.new()
var _frame := Transform3D.IDENTITY


func _ready() -> void:
	_rng.seed = 348292
	_lighting()
	_roof()
	_campus()
	_finish_backdrop()
	_falling_petals()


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


func _outline(inset: float, y: float) -> PackedVector3Array:
	var loop := PackedVector3Array()
	for corner in 4:
		var x := 8. if corner == 0 or corner == 3 else -8.
		var z := 6. if corner < 2 else -6.
		for i in CORNERS+1:
			var a := (corner + float(i)/CORNERS) * PI * .5
			loop.append(Vector3(x + (2.-inset)*cos(a), y, z + (2.-inset)*sin(a)))
	return loop


func _roof() -> void:
	var loop := _outline(0., 0.)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(UP)
	for i in loop.size():
		surface.add_vertex(Vector3.ZERO)
		surface.add_vertex(loop[i-1])
		surface.add_vertex(loop[i])
	var mat := ShaderMaterial.new()
	mat.shader = COURT_SHADER
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "Court"
	floor_mesh.mesh = surface.commit()
	floor_mesh.material_override = mat
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)
	var rings := [
		[0.,-.13,"f9ebda"],[.03,-.23,"cf715c"],[.03,-.48,"415e7b"],
		[.42,-.58,"3e586f"],[.42,-1.1,"fff1d3"],[.48,-1.21,"ed9e73"],
		[.50,-11.99,"d6c8bc"]]
	for data: Array in rings:
		var next := _outline(data[0], data[1])
		for i in loop.size():
			var tint := Color(data[2]).lerp(Color("7e8db2"), .18 + .15*cos(TAU*i/loop.size()))
			_quad(loop[i-1], loop[i], next[i], next[i-1], tint)
		loop = next
	for side in 4:
		_frame = Transform3D(Basis(UP, side * PI * .5), Vector3.ZERO)
		var z := 7.52 if side % 2 == 0 else 9.52
		var bays := 7 if side % 2 == 0 else 5
		for floor_no in 3:
			var y := -2.9 - floor_no*3.3
			for i in bays:
				var x := 2.1*(i - (bays - 1)*.5)
				_panel(x, y, z, 1.87, 2.06, Color("577695"))
				_panel(x, y+.32, z+.02, 1.75, 1.23, Color("97b7c8"))
				_panel(x, y, z+.03, .064, 2.06, Color("f9e6cd"))
			_box(Vector3(0,y-1.1,z), Vector3(2.1*bays,.14,.38), Color("f6efe4"))
	_frame = Transform3D.IDENTITY
	# A few petals have landed around the outer lane.
	for i in 112:
		var a := _rng.randf_range(0.,TAU)
		var v := Vector3(cos(a),0.,sin(a))
		var p := v * _rng.randf_range(.74,.97) / maxf(absf(v.x)/10.,absf(v.z)/8.)
		if (p.abs() - Vector3(8.,0,6.)).max(Vector3.ZERO).length() >= 1.94:
			continue
		p.y = .003
		var u := Vector3.FORWARD.rotated(UP,_rng.randf_range(0.,TAU)) * _rng.randf_range(.043,.085)
		var w := u.cross(UP)*.6
		_quad(p-u,p+w,p+u,p-w,Color("ffcede") if i%3 else Color("fff5eb"))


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
			_tree(_frame*Vector3(x, BASE, -13.+offset_z),h,true)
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


func _finish_backdrop() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var scene := MeshInstance3D.new()
	scene.name = "Campus"
	scene.mesh = geometry
	scene.material_override = mat
	scene.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scene)
	_points = PackedVector3Array()
	_colors = PackedColorArray()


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
