extends CanvasLayer
## All artwork and hit regions share a 1600 × 900 reference canvas.
## The game owns pause, mouse capture, and Esc. This layer never captures HUD clicks.
signal command(key: String, value: int)

const INK := Color("152442")
const DARK := Color("0d1836")
const PAPER := Color("fffae9")
const WHITE := Color("ffffff")
const LIME := Color("ffe640")
const MINT := Color("44e2c9")
const PINK := Color("ff6480")
const MUTED := Color("52617b")
const Roster = preload("res://play/roster.gd")
const NAMES = Roster.NAMES
const TINT = Roster.TINT

var _layer: Control
var local_roster:=false
var _cn: SystemFont
var _en: SystemFont
var _num: SystemFont
var _page := ""
var _before_help := "home"
var _who := 0
var _bots := 4
var _training := false
var _sound := true
var _time := 0.0
var _age := 0.0
var _pulse := 0.0
var _fill := 0.0
var _data := {}
var _report := {}
var _targets := {}
var _hover := ""
var _pressed := ""
var _last_combo := 0
var _keyboard := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_cn = _font(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"], 800)
	_en = _font(["Arial Black", "Segoe UI Black", "Arial", "DejaVu Sans"], 900)
	_num = _font(["Impact", "Arial Black", "DejaVu Sans"], 800)
	_layer = Control.new()
	_layer.name = "Illustration"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.size = Vector2(1600, 900)
	_layer.draw.connect(_paint)
	get_viewport().size_changed.connect(_fit)
	_fit()

func _font(families: PackedStringArray, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = families
	f.font_weight = weight
	return f

func _fit() -> void:
	_layer.scale = get_viewport().get_visible_rect().size / _layer.size

func _process(delta: float) -> void:
	if _page.is_empty(): return
	_time += delta
	_age += delta
	_pulse = maxf(0, _pulse - delta)
	_layer.queue_redraw()

func _go(page: String) -> void:
	_page = page
	_age = 0
	_pressed = ""
	_hover = ""
	_targets.clear()
	_layer.queue_redraw()

func home(selected: int, count: int) -> void:
	_who = clampi(selected, 0, NAMES.size()-1)
	_bots = clampi(count, 1, 4)
	_go("home")

func loading(training: bool) -> void:
	_training = training
	_fill = 0.0
	_go("loading")

func progress(ratio: float) -> void:
	_fill = clampf(ratio, 0, 1)

func battle(training: bool) -> void:
	_training = training
	_data = {}
	_last_combo = 0
	_go("battle")

func hud(info: Dictionary) -> void:
	_data = info
	var combo := int(info.get("combo", 0))
	if combo > _last_combo: _pulse = 0.21
	_last_combo = combo

func pause_menu() -> void:
	_go("pause")

func results(won: bool, rank: int, kos: int, seconds: int) -> void:
	_report = {"won": won, "rank": rank, "kos": kos, "time": seconds}
	_go("results")

func back() -> void:
	match _page:
		"mode", "credits": _go("home")
		"setup": _go("mode")
		"help": _go(_before_help)
		"pause": _act("resume")
		"results": _act("home")
		"battle": _act("pause")

func _act(key: String) -> void:
	if key.is_empty(): return
	if key != "sound": command.emit("click", 0)
	match key:
		"mode": _go("mode")
		"credits": _go("credits")
		"help":
			_before_help = _page
			_go("help")
		"back": back()
		"versus", "practice":
			_training = key == "practice"
			_go("setup")
		"sound":
			_sound = not _sound
			command.emit("sound", int(_sound))
			if _sound: command.emit("click", 0)
		"prev", "next": _select(wrapi(_who + (1 if key == "next" else -1), 0, NAMES.size()))
		"start": command.emit("start", 0 if _training else _bots)
		"resume":
			battle(_training)
			command.emit("resume", 0)
		"quit", "home", "restart", "pause": command.emit(key, 0)
		_:
			if key.begins_with("hero"): _select(int(key.trim_prefix("hero")))
			elif key.begins_with("bot"):
				_bots = int(key.right(1))
				command.emit("ai", _bots)

func _select(id: int) -> void:
	_who = id
	command.emit("preview", id)

func _point(p: Vector2) -> String:
	for key in _targets:
		if _targets[key].has_point(p): return key
	return ""

func _input(event: InputEvent) -> void:
	if _page in ["", "battle", "loading"]: return
	if event is InputEventMouse:
		_keyboard = false
		_hover = _point(event.position / _layer.scale)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed = _hover
			else:
				if _pressed == _hover: _act(_hover)
				_pressed = ""
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _targets.is_empty(): return
		var keys := _targets.keys()
		if keys.size() > 1 and keys.has("sound"): keys.erase("sound")
		if keys.size() > 1 and keys.has("back"): keys.erase("back")
		match event.keycode:
			KEY_UP, KEY_DOWN:
				var i := keys.find(_hover)
				var dir := 1 if event.keycode == KEY_DOWN else -1
				_hover = keys[wrapi(i + dir if i >= 0 else 0, 0, keys.size())]
				_keyboard = true
			KEY_LEFT, KEY_RIGHT:
				if not _page in ["home", "mode", "setup"]: return
				_act("prev" if event.keycode == KEY_LEFT else "next")
			KEY_ENTER, KEY_KP_ENTER:
				var preferred := "start" if _page == "setup" else str(keys[0])
				_act(_hover if _keyboard and keys.has(_hover) else preferred)
			_: return
		get_viewport().set_input_as_handled()

# Ink, type and die-cut shapes
func _text(s: String, x: float, y: float, size: int, color: Color = INK, f: Font = null, align: int = 0, edge: int = 0, stroke: Color = INK) -> void:
	if f == null: f = _cn
	if align != 0:
		x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * (0.5 if align == 1 else 1.0)
	var p := Vector2(roundf(x), roundf(y + (f.get_ascent(size) - f.get_descent(size)) * .5))
	if edge > 0: _layer.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge, stroke)
	_layer.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _fighter_text(id: int, x: float, y: float, width: float, size: int, color: Color, align: int = 0) -> void:
	var label: String = NAMES[id]
	var f := _en if label.to_utf8_buffer().size() == label.length() else _cn
	var extent := f.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if extent > width:
		size = maxi(1, floori(size * width / extent))
	_text(label,x,y,size,color,f,align)

func _poly(points: PackedVector2Array, color: Color, border: float = 0.0, line: Color = INK) -> void:
	_layer.draw_colored_polygon(points, color)
	if border > 0:
		points.append(points[0])
		_layer.draw_polyline(points, line, border, true)

func _plate(x: float, y: float, w: float, h: float, col: Color, skew: float = 14, border: float = 0, shadow: float = 0, line: Color = INK) -> void:
	if shadow > 0: _plate(x, y + shadow, w, h, line, skew, border)
	_poly([Vector2(x + skew,y), Vector2(x+w,y), Vector2(x+w-skew,y+h), Vector2(x,y+h)], col, border, line)

func _line(a: Vector2, b: Vector2, c: Color, w: float) -> void:
	_layer.draw_line(a, b, c, w, true)

func _star(pos: Vector2, radius: float, c: Color, tips: int = 4, turn: float = 0.0, edge: float = 0) -> void:
	var pts := PackedVector2Array()
	for i in range(tips * 2):
		pts.append(pos + Vector2.UP.rotated(turn + PI * i / tips) * radius * (1 if i % 2 == 0 else 0.38))
	_poly(pts, c, edge)

func _dots(a: Vector2, cols: int, rows: int, space: float, color: Color) -> void:
	for j in rows:
		for i in cols:
			var k := 1.0 - float(i + j) / float(cols + rows)
			_layer.draw_circle(a + Vector2((i + .5 * (j%2)) * space, j * space), 5 * k, color, true, -1, true)

func _icon(kind: String, cx: float, cy: float, size: float, col: Color) -> void:
	_layer.draw_set_transform(Vector2(cx,cy), 0, Vector2.ONE * size / 40)
	match kind:
		"mode", "start", "resume":
			_poly([Vector2(-12,-17), Vector2(17,0), Vector2(-12,17)], col)
		"prev", "next", "back":
			var dir := 1 if kind == "next" else -1
			_layer.draw_polyline([Vector2(-7*dir,-13),Vector2(7*dir,0),Vector2(-7*dir,13)], col, 6, true)
		"help":
			_layer.draw_rect(Rect2(-21,-14,42,28),col,false,3,true)
			for i in 5:
				for j in 2: _layer.draw_rect(Rect2(-16 + 7*i,-9 + j*6,4,4),col)
			_line(Vector2(-10,7),Vector2(10,7),col,3)
		"quit":
			_layer.draw_arc(Vector2.ZERO, 15, -.99, 4.13, 40, col, 4.5, true)
			_line(Vector2(0,-20),Vector2(0,0),col,4.5)
		"sound":
			_poly([Vector2(-19,-7),Vector2(-11,-7),Vector2(0,-16),Vector2(0,16),Vector2(-11,7),Vector2(-19,7)],col)
			if _sound:
				for r in [11,19]: _layer.draw_arc(Vector2.ZERO,r,-.8,.8,18,col,3.5,true)
			else:
				_line(Vector2(6,-6),Vector2(18,6),col,3)
				_line(Vector2(6,6),Vector2(18,-6),col,3)
		"home":
			_poly([Vector2(-21,0),Vector2(0,-18),Vector2(21,0),Vector2(15,0),Vector2(15,16),Vector2(4,16),Vector2(4,3),Vector2(-4,3),Vector2(-4,16),Vector2(-15,16),Vector2(-15,0)], col)
		"versus":
			for i in [-1,1]:
				_line(Vector2(-i*12,12),Vector2(i*14,-14),col, 6)
				_line(Vector2(-i*16,0),Vector2(0,16),col, 4)
				_line(Vector2(-i*18,18),Vector2(-i*13,13),col, 5)
		"practice":
			for r in [17,10,3]: _layer.draw_arc(Vector2.ZERO,r,0,TAU,48,col,3.5,true)
		"lock":
			_layer.draw_arc(Vector2(0,-3),10, PI, TAU, 24, col,4,true)
			_layer.draw_rect(Rect2(-15,-4,30,21),col)
		"restart":
			_layer.draw_arc(Vector2.ZERO, 15, -2.48, 3.1, 44,col,4,true)
			_poly([Vector2(-17,-4),Vector2(-16,-19),Vector2(-4,-5)],col)
		"crown":
			_poly([Vector2(-21,-10),Vector2(-9,-2),Vector2(0,-16),Vector2(9,-2),Vector2(21,-10),Vector2(16,9),Vector2(-16,9)],col)
			_line(Vector2(-16,14),Vector2(16,14),col,3)
		"dash":
			_poly([Vector2(2,-19),Vector2(-14,4),Vector2(-3,4),Vector2(-7,19),Vector2(15,-5),Vector2(4,-5),Vector2(9,-19)],col)
	_layer.draw_set_transform(Vector2.ZERO)

func _emblem(id: int, x: float, y: float, scale: float, color: Color) -> void:
	_layer.draw_set_transform(Vector2(x,y),0,Vector2.ONE * scale)
	match id:
		0:
			for i in 6:
				_layer.draw_arc(Vector2(8,0).rotated(i*PI/3),7.6,0,TAU,20,color,2.9,true)
		1:
			for i in 12:
				var v := Vector2.RIGHT.rotated(i*PI/6)
				_line(v*5, v*(17 if i%2 == 0 else 13),color,3.4)
			_layer.draw_circle(Vector2.ZERO,5,color)
		2:
			_layer.draw_arc(Vector2.ZERO,13,-.72, 4.62,36,color,4,true)
			_line(Vector2(-13,14),Vector2(15,-16),color,4.3)
		3:
			_star(Vector2(-3,2),16,color)
			_star(Vector2(10,-10),7,color)
		4:
			for i in range(-1,2):
				_layer.draw_polyline([Vector2(-16,i*8),Vector2(-8,i*8-3),Vector2(8,i*8+3),Vector2(16,i*8)], color,3.7,scale < 2.0)
		5:
			for i in 3:
				var v := Vector2.UP.rotated(i*TAU/3.0)
				var u := v.orthogonal()
				_poly([v*18 - u*3, v*3 - u*7, -v*4 - u*13, v*10 - u*12],color)
			_layer.draw_circle(Vector2.ZERO,4,color)
		6:
			for i in 4:
				var v := Vector2.UP.rotated(i*PI/2)
				var u := v.orthogonal()
				_poly([v*18, v*9 + u*6, v*2, v*9 - u*6],color)
		7:
			_poly([Vector2(-15,-10),Vector2(-4,-2),Vector2(12,-16),Vector2(5,0),Vector2(16,13),Vector2(1,8),Vector2(-13,16),Vector2(-7,3)],color)
			_layer.draw_circle(Vector2(13,-8),3,color)
		8:
			_layer.draw_circle(Vector2(-7,-3),8,color)
			_layer.draw_circle(Vector2(4,-7),10,color)
			_layer.draw_circle(Vector2(12,1),6,color)
			_poly([Vector2(-7,-7),Vector2(12,0),Vector2(12,7),Vector2(-7,7)],color)
			_line(Vector2(-10,13),Vector2(7,13),color,3)
		9:
			_poly([Vector2(-16,-12),Vector2(0,-5),Vector2(16,-12),Vector2(12,6),Vector2(0,16),Vector2(-12,6)],color)
			_star(Vector2(0,-12),6,color)
	_layer.draw_set_transform(Vector2.ZERO)

func _hit(key: String, x: float, y: float, w: float, h: float) -> bool:
	var r := Rect2(x, y, w, h)
	_targets[key] = r
	if not _keyboard and r.has_point(_layer.get_local_mouse_position()): _hover = key
	return _hover == key

func _button(id: String, label: String, x: float, y: float, w: float, h: float, primary: bool = false, subtitle: String = "") -> void:
	var enabled := id != "lock"
	var hot := enabled and _hit(id, x, y, w, h)
	var push := _pressed == id
	x += 7 if hot else 0
	y += 5 if push else 0
	var col := (LIME if primary else WHITE) if enabled else Color("dce1e6")
	if hot: col = MINT if primary else LIME
	var ink := INK if enabled else MUTED
	_plate(x, y, w, h, col, 19, 4, 2 if push else 7, ink)
	if enabled:
		_plate(x + 16, y + 5, 75, h-10, INK if primary else col, 15)
	_icon(id,x+54,y+h*.5,41 if primary else 36,col if primary else ink)
	if subtitle == "":
		_text(label, x+105, y+h*.5-2, 39 if primary else 31, ink, _cn, 0, 1, ink)
	else:
		_text(label, x+102, y+h*.5-18, 32, ink, _cn, 0, 1, ink)
		_text(subtitle, x+103, y+h*.5+21, 21, MUTED)
	if enabled:
		_icon("next", x+w-46 + (3*sin(_time*9) if hot else 0), y+h*.5, 25, ink)
		if primary: _icon("next", x+w-60 + (3*sin(_time*9) if hot else 0), y+h*.5, 25, ink)

func _sound_toggle() -> void:
	var hot := _hit("sound",1487,38,71,56)
	_plate(1487,38,71,56,LIME if hot else PAPER,10,3,4)
	_icon("sound",1522,66,31,INK)

func _back_button() -> void:
	var hot := _hit("back",76,48,138,54)
	_plate(76,48,138,54, LIME if hot else WHITE,12,3,4)
	_icon("prev",108,75,24,INK)
	_text("返回",133,74,23)

func _ticker() -> void:
	_plate(-90,828,628,88,INK,22)
	_star(Vector2(95,864),15,LIME)
	_text("晴樱学园  /  双层乱斗",127,863,22,WHITE)
	for i in range(4): _plate(420 + i*20,850,19,26,MINT if i == int(_time*3)%4 else Color("35496c"),9)

func _backdrop() -> void:
	# The stage and selected fighter stay visible beyond the slanted paper edge.
	_plate(-296,-20,1063,940,INK,227)
	_plate(-319,-20,1075,940,MINT,227)
	_plate(-345,-20,1078,940,PAPER,227)
	_dots(Vector2(-2,0),21,13,17,Color("eddeb580"))
	_dots(Vector2(468,8),13,10,16,Color("f1d59e66"))
	for i in 8:
		var p := wrapf(i * 141.0 + _time * 31,-115,1000)
		_plate(753 - .2415*p, p, 14, 53, WHITE, 13)
	for i in 3: _plate(-30,616+i*46,115-i*17,32,Color("f4e9c9"),22)
	_ticker()

func _logo() -> void:
	var bob := 4.0 * sin(_time * 2.2)
	var m := Transform2D(-.086, Vector2(64,177 + bob))
	m.y.x -= .19
	_layer.draw_set_transform_matrix(m)
	# inked action lines, burst and hand-set word mark
	_poly([Vector2(-100,12),Vector2(14,44),Vector2(-48,-47),Vector2(90,12),Vector2(59,-51),Vector2(189,21),Vector2(441,36),Vector2(528,-53),Vector2(518,7),Vector2(613,-21),Vector2(549,57),Vector2(605,94),Vector2(473,95),Vector2(389,158),Vector2(276,135),Vector2(-33,158),Vector2(14,107),Vector2(-81,96)],MINT,4)
	_star(Vector2(474,-36),38,LIME,5,.25,4)
	_star(Vector2(535,-64),17,PINK,4,.18,3)
	_star(Vector2(12,-74),21,INK)
	_star(Vector2(41,-56),10,INK)
	_line(Vector2(126,-29), Vector2(299,-29),INK,6)
	_line(Vector2(267,-43), Vector2(383,-43),INK,6)
	for i in [1,0]:
		_text("天台乱斗!",0,62+i*12,123,INK,_cn,0,17,INK)
	_text("天台",0,62,123,WHITE,_cn,0,3,WHITE)
	_text("乱斗!",246,62,123,LIME,_cn,0,3,LIME)
	_plate(54,134,456,56,INK,12)
	_text("SKYLINE  SCRAMBLE",281,161,30,WHITE,_en,1)
	_star(Vector2(78,161),11,LIME)
	_star(Vector2(486,161),11,LIME)
	_layer.draw_set_transform(Vector2.ZERO)
	_star(Vector2(617,292+bob),29,PINK,4,-.08,4)
	_star(Vector2(586,320+bob),13,INK)
	_star(Vector2(55,343+bob),15,LIME,4,.12,3)

func _nameplate() -> void:
	var accent: Color = TINT[_who]
	_plate(930,778,383,76,INK,15,4,5)
	_plate(935,783,76,66,accent,12)
	_emblem(_who,973,816,1.2,INK)
	_fighter_text(_who,1149,815,267,33,WHITE,1)
	for side in [-1,1]:
		var x: int = 1087 + side * 234
		var key := "prev" if side == -1 else "next"
		var hot := _hit(key, x,783,69,66)
		_plate(x,783,69,66,LIME if hot else PAPER,12,4,5)
		_icon(key,x+34,816,32,INK)
	var step := minf(36, 326.0 / NAMES.size())
	for i in NAMES.size():
		var col: Color = accent if _who == i else PAPER
		_plate(1121 + (i - NAMES.size()*.5)*step + 3,866,step-6,10,col,4,2)

func _title(caption: String, section: String) -> void:
	_plate(78,150,72,57,MINT,14)
	_text(caption,91,175,56,INK,_cn,0,2,INK)
	_text(section,88,234,20,MUTED,_en)
	_back_button()

func _menu() -> void:
	_backdrop()
	match _page:
		"home":
			_logo()
			_button("mode","开始游戏",94,412,462,100,true)
			_button("help","操作说明",78,546,428,78)
			_button("quit","退出游戏",62,652,428,78)
			var hot := _hit("credits",1292,38,177,56)
			_plate(1292,38,177,56,LIME if hot else PAPER,10,3,4)
			_star(Vector2(1326,66),14,INK,5,.14)
			_text("制作名单",1352,65,22)
		"mode":
			_title("选择模式","GAME MODE")
			_button("versus","人机乱斗",92,311,497,116,true,"双层追逐，最后留在校舍的人获胜")
			_button("practice","木桩训练",75,462,497,116,false,"练习连招、飞踢与抓举投掷")
			_button("lock","玩家对战",58,613,497,116,false,"在线联机暂未开放")
		"setup":
			_title("选择角色","PRACTICE" if _training else "FREE FOR ALL")
			_plate(313,214,255,38,INK,8)
			_layer.draw_arc(Vector2(349,233),12,-.96,4.1,32,MINT,3,true)
			_poly([Vector2(353,216),Vector2(363,230),Vector2(348,226)],MINT)
			_text("右键拖动旋转角色",376,232,20,PAPER)
			for i in NAMES.size():
				var row := i%5
				var x := 80 - row*7 + floori(i/5.0)*246
				var y := 270 + row*65
				var chosen := _who == i
				var hot := _hit("hero"+str(i),x,y,231,54)
				if chosen or hot: x += 5
				var col: Color = TINT[i]
				_plate(x,y,231,54,INK if chosen else (LIME if hot else WHITE),10,3,3)
				_plate(x+7,y+4,51,46,col,8)
				_emblem(i,x+32,y+27,.83,INK)
				_fighter_text(i,x+63,y+26,133,23,WHITE if chosen else INK)
				if chosen:
					_layer.draw_polyline([Vector2(x+199,y+27),Vector2(x+205,y+33),Vector2(x+217,y+20)],col,4,true)
			if _training:
				_text("训练中按 R 可重置木桩",75,637,24,MUTED)
			else:
				_text("AI  对手",66,637,26)
				for i in 4:
					var x := 205+i*78
					var hot := _hit("bot"+str(i+1),x,609,64,54)
					var active := _bots == i+1
					_plate(x,609,64,54,MINT if active else (LIME if hot else WHITE),9,3,4)
					_text(str(i+1),x+32,635,29,INK,_en,1)
			_button("start","开始训练" if _training else "出发！",59,703,442,82,true)
	_nameplate()
	_sound_toggle()

func _loading() -> void:
	_layer.draw_rect(Rect2(0,0,1600,900),INK)
	_dots(Vector2(0,0),25,22,21,Color("ffffff28"))
	_plate(1110,-30,1000,980,MINT,270)
	for i in 6:
		var p := wrapf(i*193 - _time*160,-230,930)
		_plate(1339-p*.276,p,64,174,INK,48)
	_emblem(_who,1440,425,5.6,INK)
	_plate(149,236,319,55,LIME,11)
	_text("木桩训练" if _training else "人机乱斗   /   %d AI"%_bots,309,263,27,INK,_cn,1)
	_text("晴樱学园 · 双层校舍",142,374,91,PAPER,_cn,0,2,PAPER)
	_text("R   重置木桩，继续练习连招" if _training else "走近菱形徽章获得强化，击破护栏后再投出对手",158,509,31,WHITE)
	_plate(151,611,838,28,DARK,6,2,0,WHITE)
	if _fill > .01: _plate(156,615,828*_fill,20,LIME,5)
	_text("LOADING" + ".".repeat(int(_time*5)%4),153,675,23,MINT,_en)
	_text("%d%%" % int(_fill*100),987,675,28,PAPER,_en,2)

func _overlay() -> void:
	_layer.draw_rect(Rect2(0,0,1600,900),Color("0b1434c5"))
	_dots(Vector2(0,-4),23,19,19,Color("ffffff20"))

func _credits() -> void:
	_plate(226,85,1148,734,PAPER,66,6,12)
	_plate(267,116,382,81,MINT,20,4,5)
	_text("制作名单",458,154,46,INK,_cn,1,1)
	_text("CREDITS",1260,159,24,MUTED,_en,2)
	_text("本机版  /  十人角色技术演示" if local_roster else "公开版  /  程序生成的拳击机器人",355,250,27)
	_text("下列本机模型未获游戏发行授权",1255,250,23,MUTED,_cn,2)
	_line(Vector2(350,292),Vector2(1250,292),Color("d8d2c1"),3)
	for i in range(3):
		var y := 337 + i*109
		_plate(338,y-10,16,21,MINT,5)
		_text(["本机模型","模型合集","相关署名"][i],369,y,24,MUTED)
	_text("ChatGPT  /  Claude  /  Grok  /  Gemini  /  DeepSeek",538,336,22,INK,_en)
	_text("GLM、Qwen、Kimi、MiniMax、豆包",538,380,24)
	_text("sdn1111《AI娘人物模型全家桶》",538,445,23)
	_text("哔哩哔哩  @hihihihi202",538,489,23)
	_text("ApprenTice、ZipZipPipe《大 AI 与小 AI 们》、上善无形",538,554,23)
	_text("豆包形象源自豆包",538,598,23)
	_line(Vector2(331,636),Vector2(1230,636),Color("d8d2c1"),3)
	_text("部分改编采用 CC BY-NC-SA 4.0，详见随附《素材说明.md》。",793,666,21,MUTED,_cn,1)
	_button("back","返 回",641,711,318,66,true)

func _help() -> void:
	_plate(256,94,1088,712,PAPER,66,6,12)
	_plate(293,124,379,83,MINT,20,4,5)
	_text("操作说明",481,164,46,INK,_cn,1,1)
	_text("CONTROLS",1247,168,24,MUTED,_en,2)
	var pairs := [
		["W A S D","移动"],["移动鼠标","转动视角"],["鼠标滚轮","缩放镜头"],["空格","跳跃"],["Shift","冲撞"],["Esc","暂停 / 返回"],
		["鼠标左键","连续出拳"],["鼠标右键","踢击 / 空中飞踢"],["E","抓举对手或道具"],["举起后","E 投掷 / 右键摔地"],["R","重置木桩（训练）"],["F11","切换全屏"]]
	for i in pairs.size():
		var x := 354 if i < 6 else 823
		var y := 238 + (i%6)*67
		_plate(x,y,167,51,INK,10)
		_text(pairs[i][0],x+84,y+25,23,WHITE,_cn,1)
		_text(pairs[i][1],x+190,y+24,25,INK)
	_button("back","返 回",641,680,318,72,true)

func _pause() -> void:
	_plate(486,76,628,744,PAPER,90,6,12)
	_text("已暂停",810,170,65,INK,_cn,1,2)
	_text("PAUSED",809,238,22,MUTED,_en,1)
	_button("resume","继续游戏",608,302,430,88,true)
	_button("restart","重新开始",592,426,430,79)
	_button("help","操作说明",576,539,430,79)
	_button("home","返回主页",560,652,430,79)
	_sound_toggle()

func _clock(secs: int) -> String:
	return "%02d:%02d" % [int(secs / 60.0), secs % 60]

func _results() -> void:
	var won: bool = _report.won
	if won:
		for i in 42:
			var x := wrapf(127*i + sin(i+_time*3)*27,-10,1600)
			var y := wrapf(73*i + _time*(72 + i%7*11),-20,900)
			_plate(x,y,15,18,[MINT,LIME,PINK,PAPER][i%4],5)
	_plate(281,188,1038,568,PAPER,61,6,11)
	_plate(414,119,772,158,LIME if won else MINT,31,6,9)
	_icon("crown" if won else "dash",545,195,88,INK)
	_text("校园冠军！" if won else "本局结束",841,192,78,INK,_cn,1,3)
	_star(Vector2(1189,98),44,LIME,4,.11,4)
	_star(Vector2(1240,149),23,PINK,4,-.11,3)
	_fighter_text(_who,800,343,690,39,INK,1)
	var stats := [["本局排名", "No. " + str(_report.rank)],["淘汰数",str(_report.kos)],["对局用时",_clock(_report.time)]]
	for i in 3:
		var x := 515 + i*285
		if i > 0: _line(Vector2(x-131,414),Vector2(x-152,539),Color("d1ccbe"),3)
		_text(stats[i][0],x,430,26,MUTED,_cn,1)
		_text(stats[i][1],x,505,62,INK,_num,1)
	_button("restart","再来一局",392,604,390,86,true)
	_button("home","返回主页",818,604,390,86)

func _meter(y: float, label: String, ratio: float, color: Color) -> void:
	_text(label,67,y + 7,18,WHITE)
	_plate(120,y,222,15,Color("405174"),4)
	if ratio > .024: _plate(120,y,222 * clampf(ratio,0,1),15,color,4)
	for i in range(1,5): _plate(120+44*i,y,6,15,INK,4)

func _radar(sim) -> void:
	var player=sim.bodies[0]
	var level=sim.Campus.deck(player.base)
	var scale=6.4
	var mid=Vector2(165,698)
	var map_rect=Rect2(mid-Vector2(16,12)*scale,Vector2(32,24)*scale)
	var floor_title="天台" if level==0 else "教学楼"
	if sim.Campus.ramp(player.p):floor_title="楼梯"
	_plate(45,575,240,216,Color("14213eec"),5,3,4)
	_text(floor_title,64,598,22,PAPER)
	var others=0
	for i in range(1,sim.fighters):
		var b=sim.bodies[i]
		if b.active and sim.Campus.deck(b.base)!=level:others+=1
	_text(("木桩" if _training else "对手")+"在另层  "+str(others),268,598,16,MINT,_cn,2)
	_layer.draw_rect(map_rect,Color("34556e"))
	for sign_x in [-1,1]:
		var p=mid+Vector2(sign_x*12.5,0)*scale
		_layer.draw_rect(Rect2(p-Vector2(10,32),Vector2(20,64)),Color("269e9c"))
		for y in range(-19,24,13):
			var s=1 if level==1 else -1
			_layer.draw_polyline([p+Vector2(-6,y-3*s),p+Vector2(0,y+3*s),p+Vector2(6,y-3*s)],WHITE,2,true)
	for i in sim.board.blocks.size():
		var obj=sim.board.blocks[i]
		if obj.level!=level or obj.kind=="stair" or sim.broken.has(i):continue
		var rect:Rect2=obj.rect
		_layer.draw_rect(Rect2(mid+rect.position*scale,rect.size*scale).grow(.7),PINK if obj.kind=="bin" else Color("98afbf"))
	for n in range(level*28,(level+1)*28):
		var panel=sim.board.panels[n]
		var p=mid+Vector2(panel.center.x,panel.center.z)*scale
		var off=Vector2(panel.normal.z,panel.normal.x)*scale*1.9
		var hp=sim.rail_hp[n]
		_line(p-off,p+off,PINK if hp<=0 else (LIME if hp<1 else WHITE),4 if hp<=0 else 2)
	for item in sim.drops:
		if item.timer>0 or sim.Campus.deck(item.p.y)!=level:continue
		var p=mid+Vector2(item.p.x,item.p.z)*scale
		_poly([p+Vector2(0,-5),p+Vector2(5,0),p+Vector2(0,5),p-Vector2(5,0)],sim.COLORS[item.kind])
	for i in range(1,sim.fighters):
		var b=sim.bodies[i]
		if not b.active or sim.Campus.deck(b.base)!=level:continue
		if not b.dummy and sim.time<sim.B.PRESSURE_AT and not sim.board.clear(player.p,b.p,player.base,sim.broken):continue
		var pos=mid+Vector2(b.p.x,b.p.z)*scale
		_layer.draw_circle(pos,6,INK)
		_layer.draw_circle(pos,4,PINK if not b.dummy else PAPER)
	var pos=mid+Vector2(player.p.x,player.p.z)*scale
	var face=Vector2(player.look.x,player.look.z)
	var flank=face.orthogonal()
	_layer.draw_circle(pos,8,INK)
	_poly([pos+face*12,pos-face*6+flank*6,pos-face*6-flank*6],LIME)
	if player.buff_time>0:
		var color=sim.COLORS[player.buff]
		_plate(35,175,235,49,color,9,3,4)
		_text(sim.BOOSTS[player.buff]+"   "+str(ceili(player.buff_time))+" 秒",149,199,23,INK,_cn,1)
	if sim.training and sim.time<8:
		_text("菱形徽章   速 / 力 / 盾",48,548,19,WHITE,_cn,0,5)

func _hud() -> void:
	if _data.is_empty(): return
	var who := int(_data.get("player",_who))
	var stun := float(_data.get("stun",0))
	var dash := float(_data.get("dash",1))
	var alive: Array = _data.get("alive",[])
	_plate(31,27,354,135,Color("152442ed"),19,3,4)
	_plate(45,26,335,57,TINT[who],9,3)
	_emblem(who,86,54,1,INK)
	_fighter_text(who,118,54,191,26,INK)
	_text("1P",351,54,22,INK,_en,2)
	_meter(97,"失衡",stun,PINK if stun > .7 else LIME)
	_meter(129,"冲撞",dash,MINT if dash >= .99 else WHITE)
	_plate(692,23,216,61,INK,10,3,3)
	_text(_clock(int(_data.get("seconds",0))),800,52,38,WHITE,_num,1)
	if _training:
		_plate(1249,28,319,142,Color("152442ed"),20,3,3)
		_text("训练命中",1292,63,23,WHITE)
		_text(str(_data.get("hits",0)),1529,62,31,LIME,_en,2)
		_text("击退速度",1284,113,21,WHITE)
		_text("%.1f m/s" % float(_data.get("power",0)),1524,112,25,MINT,_en,2)
		var combo := int(_data.get("combo",0))
		if combo > 0:
			var pulse := int(17*_pulse / .21)
			_text("%d" % combo,1458,230,85 + pulse,LIME,_num,2,9)
			_text("连击",1472,248,30,WHITE,_cn,0,6)
	else:
		_plate(1238,26,330,61,INK,10,3,3)
		_icon("crown",1281,55,30,LIME)
		_text("存活  %d" % alive.size(),1312,54,24,WHITE)
		_text("淘汰  %d" % _data.get("kos",0),1539,54,24,LIME,_cn,2)
		var j := 0
		for id in alive:
			if id == who: continue
			var y := 103+j*45
			_plate(1350,y,213,38,Color("152442e8"),8)
			_emblem(id,1375,y+19,.72,TINT[id])
			_fighter_text(id,1403,y+18,145,19,WHITE)
			j += 1
	if _data.has("round"):_radar(_data.round)
	var hint := str(_data.get("hint",""))
	if hint != "":
		var width := _cn.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x + 93
		_plate(800-width*.5,733,width,55,LIME,13,4,4)
		_text(hint,800,760,26,INK,_cn,1)
	var banner := str(_data.get("banner",""))
	if banner != "":
		_text(banner,800,345,97,LIME,_cn,1,12)
	var keys := [["左键","连拳"],["右键","踢击 / 摔地"],["E","抓举 / 投掷"],["Shift","冲撞"],["空格","跳跃"]]
	if _training: keys.append(["R","重置木桩"])
	keys.append(["Esc","暂停"])
	var total := 0.0
	for pair in keys:
		total += (64 if pair[0].length() > 1 else 41) + _cn.get_string_size(pair[1],HORIZONTAL_ALIGNMENT_LEFT,-1,20).x + 39
	var x := 800 - (total-31)*.5
	_plate(x-31,815,total+31,58,Color("152442e8"),12)
	for pair in keys:
		var w := 64 if pair[0].length() > 1 else 41
		_plate(x,826,w,36,PAPER,6)
		_text(pair[0],x+w*.5,843,19,INK,_cn,1)
		_text(pair[1],x+w+8,843,20,WHITE)
		x += w + _cn.get_string_size(pair[1],HORIZONTAL_ALIGNMENT_LEFT,-1,20).x + 39

func _paint() -> void:
	_targets.clear()
	match _page:
		"home", "mode", "setup": _menu()
		"loading": _loading()
		"battle": _hud()
		"pause":
			_overlay()
			_pause()
		"help":
			_overlay()
			_help()
		"credits":
			_overlay()
			_credits()
		"results":
			_overlay()
			_results()
	if _page != "battle" and _age < .23:
		# A moving diagonal wipe on menu transitions; never masks gameplay.
		_plate(-380, -4, 2050 * pow(1 - _age / .23, 3) + 368, 908, MINT, 260)
