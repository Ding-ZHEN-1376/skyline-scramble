extends Node
## Original synth score and short effects are rendered by art/audio/synthesize.py.
## This node and the menu remain active during tree pause.
const LEVELS := {"click": -12.0, "tick": -15.0, "go": -14.0,
	"swing": -13.0, "hit": -8.5, "heavy": -6.5, "grab": -8.5, "throw": -8.0,
	"jump": -14.0, "land": -13.0, "out": -13.0, "win": -6.0, "lose": -8.0}
const SCORE := {"home": -10.0, "battle": -14.0, "pause": -24.0, "results": -20.0}
const VOICES := 14

var _bgm: AudioStreamPlayer
var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _last := {}
var _cursor := 0
var _enabled := true
var _target_db := -10.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_bgm = _player()
	var loop := load("res://audio/skyline.wav") as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = int(round(loop.get_length() * loop.mix_rate))
	_bgm.stream = loop
	_bgm.volume_db = -40.0
	for key in LEVELS:
		_sounds[key] = load("res://audio/%s.wav" % key)
	for i in VOICES: _players.append(_player())
	if _enabled: _bgm.play()

func _player() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	add_child(voice)
	return voice

func _process(dt: float) -> void:
	_bgm.volume_db = move_toward(_bgm.volume_db, _target_db, 47 * dt)

func enable(on: bool) -> void:
	_enabled = on
	if _bgm == null: return
	if not on:
		_bgm.stream_paused = true
		for voice in _players: voice.stop()
	elif _bgm.stream_paused:
		_bgm.stream_paused = false
	elif not _bgm.playing:
		_bgm.play()

func music(state: String) -> void:
	_target_db = SCORE.get(state, -10.0)

func play(key: String) -> void:
	if not _enabled or not _sounds.has(key): return
	var now := Time.get_ticks_msec()
	# Debounce simultaneous pile-ups without suppressing distinct strike sounds.
	if now - int(_last.get(key, -1000)) < 62: return
	_last[key] = now
	var voice := _players[_cursor]
	_cursor = (_cursor+1) % VOICES
	voice.stream = _sounds[key]
	voice.volume_db = LEVELS[key]
	voice.pitch_scale = 1.0
	if key in ["swing","hit","heavy","grab","land","throw","jump"]:
		voice.pitch_scale = _rng.randf_range(.91,1.09)
	voice.play()

## Call shortly before SceneTree.quit() to allow the audio mixer to drain.
func shutdown() -> void:
	_enabled = false
	_bgm.stop()
	for voice in _players: voice.stop()
