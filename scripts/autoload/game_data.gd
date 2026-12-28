extends Node

const DuckDataScript = preload("res://scripts/data/duck_data.gd")
const BoatDataScript = preload("res://scripts/data/boat_data.gd")
const TrackDataScript = preload("res://scripts/data/track_data.gd")

const GAME_VERSION: String = "0.2"
const TOTAL_LAPS: int = 3
const TOTAL_RACERS: int = 12
const MAX_ENERGY: float = 100.0
const BUBBLE_ENERGY_GAIN: float = 20.0
const NITRO_ENERGY_COST: float = 10.0
const SIMPLE_SHOOT_ENERGY_COST: float = 5.0
const HOMING_SHOOT_ENERGY_COST: float = 30.0
const STUN_DURATION: float = 1.5

# AI Difficulty presets: 0 = Leicht, 1 = Mittel, 2 = Schwer
var ai_difficulties: Array[Dictionary] = [
	{
		"id": "easy",
		"name": "Entspannt",
		"description": "Gemütliches Rennen zum Kennenlernen.",
		"speed_min": 0.80,
		"speed_max": 0.90,
		"avoid_strength": 0.35,
		"avoid_range": 14.0,
		"shoot_chance": 0.025,
		"shoot_cone": 0.80,
		"shoot_aim_error": 0.16,
		"special_chance": 0.02,
	},
	{
		"id": "medium",
		"name": "Flink",
		"description": "Flotte Gegner mit gezielten Seifen-Attacken.",
		"speed_min": 0.90,
		"speed_max": 0.99,
		"avoid_strength": 0.75,
		"avoid_range": 22.0,
		"shoot_chance": 0.065,
		"shoot_cone": 0.87,
		"shoot_aim_error": 0.07,
		"special_chance": 0.06,
	},
	{
		"id": "hard",
		"name": "Wild",
		"description": "Gnadenlose Profi-Enten im Vollgas-Modus!",
		"speed_min": 0.98,
		"speed_max": 1.07,
		"avoid_strength": 1.15,
		"avoid_range": 28.0,
		"shoot_chance": 0.12,
		"shoot_cone": 0.91,
		"shoot_aim_error": 0.02,
		"special_chance": 0.15,
	},
]

var ducks: Array = []
var boats: Array = []
var tracks: Array = []

var selected_duck_index: int = 0
var selected_boat_index: int = 0
var selected_track_index: int = 0
var selected_ai_difficulty: int = 1 # Default: Flink
var touch_mode: bool = false


func _ready() -> void:
	_setup_input_actions()
	_init_ducks()
	_init_boats()
	_init_tracks()
	touch_mode = _detect_touch_device()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not touch_mode:
		touch_mode = true


func _detect_touch_device() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var js := "Boolean(('ontouchstart' in window) || (navigator.maxTouchPoints > 0) || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches) || /Mobi|Android|iPhone|iPad|iPod/i.test(navigator.userAgent))"
		var res = JavaScriptBridge.eval(js)
		if res != null and bool(res):
			return true
	return false


func get_selected_duck():
	return ducks[clampi(selected_duck_index, 0, ducks.size() - 1)]


func get_selected_boat():
	return boats[clampi(selected_boat_index, 0, boats.size() - 1)]


func get_selected_track():
	return tracks[clampi(selected_track_index, 0, tracks.size() - 1)]


func get_selected_ai_config() -> Dictionary:
	return ai_difficulties[clampi(selected_ai_difficulty, 0, ai_difficulties.size() - 1)]


func _init_ducks() -> void:
	ducks = [
		DuckDataScript.new(
			"quaki",
			"Kapitän Quaki",
			"Der unerschrockene König des Ententeichs.",
			Color(1.0, 0.86, 0.14),
			Color(1.0, 0.48, 0.08),
			"crown",
			"double_speed",
			"Turbo-Quak",
			"Zündet den doppelten Turbo!",
			10.0
		),
		DuckDataScript.new(
			"splashi",
			"Splashi",
			"Immer lässig, immer mitten durch die Wellen.",
			Color(0.28, 0.85, 0.98),
			Color(1.0, 0.52, 0.10),
			"sunglasses",
			"unstoppable",
			"Wellenbrecher",
			"Pflügt unaufhaltsam durch Hindernisse und Flachwasser.",
			10.0
		),
		DuckDataScript.new(
			"flotti",
			"Flotti Lotte",
			"Blitzschnelle Taktikerin mit feinem Gespür.",
			Color(1.0, 0.54, 0.72),
			Color(1.0, 0.44, 0.08),
			"cap",
			"swap_place",
			"Platz-Tausch",
			"Tauscht den Platz blitzschnell nach ganz vorn.",
			0.5
		),
		DuckDataScript.new(
			"bubu",
			"Sir Bubu",
			"Vornehm, gewitzt und voller Zaubertricks.",
			Color(0.95, 0.96, 0.99),
			Color(0.98, 0.42, 0.06),
			"bow",
			"mini_rivals",
			"Mini-Quak",
			"Schrumpft alle Rivalen zu langsamen Mini-Enten.",
			10.0
		),
		DuckDataScript.new(
			"klara",
			"Kanonen-Klara",
			"Immer bereit für eine ordentliche Seifen-Party.",
			Color(0.96, 0.36, 0.22),
			Color(1.0, 0.74, 0.12),
			"helmet",
			"bubble_barrage",
			"Seifen-Salve",
			"Schickt jedem Gegner vor dir einen Zielschuss!",
			1.0
		),
		DuckDataScript.new(
			"benni",
			"Blitz-Benni",
			"Verpasst keine einzige Seifenblase auf dem Wasser.",
			Color(0.32, 0.92, 0.48),
			Color(1.0, 0.50, 0.08),
			"goggles",
			"bubble_magnet",
			"Seifen-Magnet",
			"Zieht nahe Seifenblasen magisch an und gibt Rückenwind.",
			12.0
		),
		DuckDataScript.new(
			"pia",
			"Panzer-Pia",
			"Furchtlose Piraten-Ente mit dickem Fell.",
			Color(0.68, 0.42, 0.96),
			Color(1.0, 0.56, 0.10),
			"bandana",
			"aqua_shield",
			"Seifen-Schild",
			"Schützt vor jedem Treffer und schubst Gegner weg.",
			12.0
		),
		DuckDataScript.new(
			"willi",
			"Wirbel-Willi",
			"Liebt Chaos, hohe Wellen und laute Musik.",
			Color(1.0, 0.62, 0.16),
			Color(0.95, 0.28, 0.08),
			"mohawk",
			"shockwave",
			"Quak-Welle",
			"Wirbelt nahe Gegner durch und gibt extra Schub!",
			5.0
		),
	]


func _init_boats() -> void:
	boats = [
		BoatDataScript.new(
			"allrounder",
			"Enten-Flitzer",
			"Ausgewogenes Holzboot für jede Kurve.",
			Color(0.84, 0.24, 0.20),
			Color(0.97, 0.94, 0.84),
			"classic",
			26.5, 18.5, 2.55,
			3, 3, 3
		),
		BoatDataScript.new(
			"speedboat",
			"Turbo-Torpedo",
			"Pfeilschnell auf der Geraden, sportlich im Drift.",
			Color(0.14, 0.35, 0.86),
			Color(1.0, 0.82, 0.15),
			"speedboat",
			30.5, 15.0, 2.10,
			5, 2, 2
		),
		BoatDataScript.new(
			"rubber",
			"Gummi-Hüpfer",
			"Federleicht, spritzig und extrem wendig.",
			Color(0.18, 0.76, 0.42),
			Color(1.0, 0.96, 0.25),
			"rubber",
			24.0, 23.5, 3.15,
			2, 5, 5
		),
		BoatDataScript.new(
			"catamaran",
			"Wellen-Katamaran",
			"Stabil, kraftvoll und souverän in weiten Bögen.",
			Color(0.62, 0.22, 0.82),
			Color(0.35, 0.92, 0.95),
			"catamaran",
			28.5, 19.5, 2.45,
			4, 4, 3
		),
	]


func _init_tracks() -> void:
	# All 3 tracks are scaled to ~1500m-1650m so 1 lap takes ~60 seconds!

	# Track 1: Grosser Entensee-Lagunen-Kurs (~1550m, ~60s/lap)
	var t1 = TrackDataScript.new(
		"entensee_lagune",
		"Entensee-Lagune",
		"Sonnig & Weit",
		"Türkisblaue Lagune mit schnellen Strömungen, Sandbänken und Insel-Abzweigungen."
	)
	t1.water_color = Color(0.14, 0.64, 0.84)
	t1.deep_water_color = Color(0.05, 0.34, 0.56)
	t1.track_width = 22.0
	t1.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -145),
		Vector3(55, 0, -275),
		Vector3(185, 0, -345),
		Vector3(330, 0, -320),
		Vector3(440, 0, -210),
		Vector3(475, 0, -55),
		Vector3(425, 0, 105),
		Vector3(310, 0, 195),
		Vector3(175, 0, 145),
		Vector3(75, 0, 195),
		Vector3(-25, 0, 140),
		Vector3(-15, 0, 65),
	])
	t1.split_sections.assign([
		{"t_start": 0.20, "t_end": 0.33, "extra_width": 16.0, "divider_width": 6.5},
		{"t_start": 0.62, "t_end": 0.74, "extra_width": 16.0, "divider_width": 6.5},
	])
	t1.surface_zones.assign([
		{"t_start": 0.07, "t_end": 0.14, "lateral": 0.0, "width": 10.0, "kind": "fast"},
		{"t_start": 0.23, "t_end": 0.31, "lateral": -0.58, "width": 9.0, "kind": "fast"},
		{"t_start": 0.24, "t_end": 0.30, "lateral": 0.55, "width": 9.0, "kind": "slow"},
		{"t_start": 0.42, "t_end": 0.48, "lateral": 0.35, "width": 10.5, "kind": "slow"},
		{"t_start": 0.50, "t_end": 0.57, "lateral": -0.25, "width": 10.0, "kind": "fast"},
		{"t_start": 0.65, "t_end": 0.72, "lateral": 0.58, "width": 9.5, "kind": "fast"},
		{"t_start": 0.80, "t_end": 0.86, "lateral": -0.30, "width": 10.5, "kind": "slow"},
		{"t_start": 0.90, "t_end": 0.96, "lateral": 0.0, "width": 11.0, "kind": "fast"},
	])
	t1.ramps.assign([
		{"t": 0.15, "lateral": 0.0, "width": 7.0},
		{"t": 0.27, "lateral": 0.56, "width": 6.5},
		{"t": 0.46, "lateral": -0.32, "width": 7.0},
		{"t": 0.68, "lateral": -0.56, "width": 6.5},
		{"t": 0.88, "lateral": 0.20, "width": 7.0},
	])
	t1.bubble_rows.assign([
		0.03, 0.07, 0.11, 0.15, 0.19, 0.23, 0.27, 0.31, 0.35, 0.39,
		0.43, 0.47, 0.51, 0.55, 0.59, 0.63, 0.67, 0.71, 0.75, 0.79,
		0.83, 0.87, 0.91, 0.95,
	])
	t1.obstacles.assign([
		{"t": 0.09, "lateral": -0.40, "kind": "log"},
		{"t": 0.13, "lateral": 0.42, "kind": "buoy"},
		{"t": 0.25, "lateral": -0.55, "kind": "rock"},
		{"t": 0.38, "lateral": 0.0, "kind": "rock"},
		{"t": 0.44, "lateral": -0.38, "kind": "log"},
		{"t": 0.53, "lateral": 0.38, "kind": "buoy"},
		{"t": 0.60, "lateral": -0.25, "kind": "rock"},
		{"t": 0.71, "lateral": 0.52, "kind": "log"},
		{"t": 0.78, "lateral": 0.22, "kind": "rock"},
		{"t": 0.84, "lateral": -0.35, "kind": "buoy"},
		{"t": 0.94, "lateral": -0.40, "kind": "log"},
	])

	# Track 2: Tropische Schaum-Schlucht (~1600m, ~62s/lap)
	var t2 = TrackDataScript.new(
		"schaum_schlucht",
		"Schaum-Schlucht",
		"Kurvig",
		"Tropische Bucht voller Stromschnellen, Sprungschanzen und geheimer Nebenarme."
	)
	t2.water_color = Color(0.08, 0.72, 0.78)
	t2.deep_water_color = Color(0.03, 0.38, 0.52)
	t2.sky_top_color = Color(0.16, 0.62, 0.96)
	t2.sky_horizon_color = Color(0.92, 0.95, 0.82)
	t2.track_width = 20.0
	t2.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -150),
		Vector3(95, 0, -270),
		Vector3(235, 0, -225),
		Vector3(250, 0, -90),
		Vector3(385, 0, -35),
		Vector3(465, 0, 95),
		Vector3(365, 0, 225),
		Vector3(215, 0, 255),
		Vector3(125, 0, 155),
		Vector3(20, 0, 210),
		Vector3(-75, 0, 130),
		Vector3(-20, 0, 60),
	])
	t2.split_sections.assign([
		{"t_start": 0.14, "t_end": 0.26, "extra_width": 16.0, "divider_width": 6.5},
		{"t_start": 0.45, "t_end": 0.56, "extra_width": 15.0, "divider_width": 6.0},
		{"t_start": 0.74, "t_end": 0.85, "extra_width": 16.0, "divider_width": 6.5},
	])
	t2.surface_zones.assign([
		{"t_start": 0.05, "t_end": 0.11, "lateral": 0.25, "width": 9.5, "kind": "fast"},
		{"t_start": 0.17, "t_end": 0.24, "lateral": 0.58, "width": 8.5, "kind": "fast"},
		{"t_start": 0.18, "t_end": 0.23, "lateral": -0.58, "width": 9.0, "kind": "slow"},
		{"t_start": 0.32, "t_end": 0.39, "lateral": -0.20, "width": 10.5, "kind": "slow"},
		{"t_start": 0.48, "t_end": 0.54, "lateral": -0.56, "width": 8.5, "kind": "fast"},
		{"t_start": 0.61, "t_end": 0.68, "lateral": 0.0, "width": 9.5, "kind": "fast"},
		{"t_start": 0.77, "t_end": 0.83, "lateral": 0.56, "width": 9.0, "kind": "slow"},
		{"t_start": 0.77, "t_end": 0.83, "lateral": -0.56, "width": 8.5, "kind": "fast"},
		{"t_start": 0.90, "t_end": 0.95, "lateral": -0.25, "width": 10.0, "kind": "fast"},
	])
	t2.ramps.assign([
		{"t": 0.10, "lateral": -0.20, "width": 6.5},
		{"t": 0.21, "lateral": -0.56, "width": 6.0},
		{"t": 0.37, "lateral": 0.35, "width": 6.5},
		{"t": 0.52, "lateral": 0.55, "width": 6.0},
		{"t": 0.67, "lateral": 0.0, "width": 7.0},
		{"t": 0.81, "lateral": 0.56, "width": 6.0},
		{"t": 0.93, "lateral": 0.15, "width": 6.5},
	])
	t2.bubble_rows.assign([
		0.03, 0.07, 0.11, 0.15, 0.19, 0.23, 0.27, 0.31, 0.35, 0.39,
		0.43, 0.47, 0.51, 0.55, 0.59, 0.63, 0.67, 0.71, 0.75, 0.79,
		0.83, 0.87, 0.91, 0.95, 0.98,
	])
	t2.obstacles.assign([
		{"t": 0.08, "lateral": -0.35, "kind": "buoy"},
		{"t": 0.19, "lateral": 0.56, "kind": "rock"},
		{"t": 0.29, "lateral": 0.32, "kind": "log"},
		{"t": 0.35, "lateral": -0.30, "kind": "rock"},
		{"t": 0.42, "lateral": 0.0, "kind": "buoy"},
		{"t": 0.50, "lateral": -0.55, "kind": "log"},
		{"t": 0.59, "lateral": 0.38, "kind": "rock"},
		{"t": 0.65, "lateral": -0.38, "kind": "buoy"},
		{"t": 0.71, "lateral": 0.25, "kind": "log"},
		{"t": 0.80, "lateral": -0.54, "kind": "rock"},
		{"t": 0.88, "lateral": -0.25, "kind": "buoy"},
		{"t": 0.95, "lateral": 0.35, "kind": "rock"},
	])

	# Track 3: Vulkan-Wildwasser-Riff (~1650m, ~64s/lap)
	var t3 = TrackDataScript.new(
		"wildwasser_riff",
		"Wildwasser-Riff",
		"Anspruchsvoll",
		"Reißende Fluten, hohe Rampen und knifflige Felsen in der Abenddämmerung."
	)
	t3.water_color = Color(0.08, 0.40, 0.68)
	t3.deep_water_color = Color(0.03, 0.16, 0.36)
	t3.sky_top_color = Color(0.28, 0.34, 0.68)
	t3.sky_horizon_color = Color(0.96, 0.68, 0.48)
	t3.track_width = 18.5
	t3.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -165),
		Vector3(-105, 0, -280),
		Vector3(35, 0, -395),
		Vector3(210, 0, -355),
		Vector3(205, 0, -195),
		Vector3(355, 0, -145),
		Vector3(445, 0, 15),
		Vector3(330, 0, 165),
		Vector3(200, 0, 75),
		Vector3(120, 0, 210),
		Vector3(-30, 0, 185),
		Vector3(-10, 0, 80),
	])
	t3.split_sections.assign([
		{"t_start": 0.18, "t_end": 0.30, "extra_width": 16.0, "divider_width": 6.5},
		{"t_start": 0.48, "t_end": 0.60, "extra_width": 16.0, "divider_width": 6.5},
		{"t_start": 0.76, "t_end": 0.87, "extra_width": 15.0, "divider_width": 6.0},
	])
	t3.surface_zones.assign([
		{"t_start": 0.06, "t_end": 0.13, "lateral": 0.0, "width": 9.0, "kind": "fast"},
		{"t_start": 0.21, "t_end": 0.28, "lateral": -0.58, "width": 8.0, "kind": "fast"},
		{"t_start": 0.21, "t_end": 0.28, "lateral": 0.58, "width": 9.0, "kind": "slow"},
		{"t_start": 0.35, "t_end": 0.42, "lateral": 0.25, "width": 10.0, "kind": "slow"},
		{"t_start": 0.51, "t_end": 0.58, "lateral": 0.58, "width": 8.0, "kind": "fast"},
		{"t_start": 0.64, "t_end": 0.71, "lateral": -0.25, "width": 10.0, "kind": "slow"},
		{"t_start": 0.79, "t_end": 0.85, "lateral": -0.56, "width": 8.0, "kind": "fast"},
		{"t_start": 0.90, "t_end": 0.96, "lateral": 0.0, "width": 9.5, "kind": "fast"},
	])
	t3.ramps.assign([
		{"t": 0.12, "lateral": 0.0, "width": 6.5},
		{"t": 0.25, "lateral": 0.56, "width": 6.0},
		{"t": 0.39, "lateral": -0.35, "width": 6.5},
		{"t": 0.55, "lateral": -0.56, "width": 6.0},
		{"t": 0.68, "lateral": 0.35, "width": 6.5},
		{"t": 0.82, "lateral": 0.55, "width": 6.0},
		{"t": 0.94, "lateral": 0.0, "width": 6.5},
	])
	t3.bubble_rows.assign([
		0.03, 0.07, 0.11, 0.15, 0.19, 0.23, 0.27, 0.31, 0.35, 0.39,
		0.43, 0.47, 0.51, 0.55, 0.59, 0.63, 0.67, 0.71, 0.75, 0.79,
		0.83, 0.87, 0.91, 0.95, 0.98,
	])
	t3.obstacles.assign([
		{"t": 0.08, "lateral": 0.0, "kind": "rock"},
		{"t": 0.15, "lateral": -0.36, "kind": "log"},
		{"t": 0.23, "lateral": -0.55, "kind": "rock"},
		{"t": 0.33, "lateral": 0.34, "kind": "rock"},
		{"t": 0.43, "lateral": -0.28, "kind": "buoy"},
		{"t": 0.53, "lateral": 0.55, "kind": "rock"},
		{"t": 0.62, "lateral": 0.30, "kind": "log"},
		{"t": 0.69, "lateral": -0.34, "kind": "rock"},
		{"t": 0.74, "lateral": 0.0, "kind": "buoy"},
		{"t": 0.81, "lateral": -0.54, "kind": "rock"},
		{"t": 0.88, "lateral": -0.30, "kind": "log"},
		{"t": 0.92, "lateral": 0.32, "kind": "rock"},
		{"t": 0.96, "lateral": -0.25, "kind": "buoy"},
	])

	tracks = [t1, t2, t3]


func _setup_input_actions() -> void:
	_ensure_action("accelerate", [KEY_W, KEY_UP], JOY_BUTTON_A)
	_ensure_action("brake", [KEY_S, KEY_DOWN], JOY_BUTTON_B)
	_ensure_action("steer_left", [KEY_A, KEY_LEFT], JOY_BUTTON_DPAD_LEFT)
	_ensure_action("steer_right", [KEY_D, KEY_RIGHT], JOY_BUTTON_DPAD_RIGHT)
	_ensure_action("nitro", [KEY_SPACE], JOY_BUTTON_RIGHT_SHOULDER)
	_ensure_action("shoot_simple", [KEY_F, KEY_E], JOY_BUTTON_X)
	_ensure_action("shoot_homing", [KEY_R, KEY_C], JOY_BUTTON_LEFT_SHOULDER)
	_ensure_action("special", [KEY_Q, KEY_SHIFT], JOY_BUTTON_Y)
	_ensure_action("pause_race", [KEY_ESCAPE], JOY_BUTTON_START)


func _ensure_action(action_name: String, keys: Array, joy_btn: int = -1) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)
	if joy_btn >= 0:
		var jev := InputEventJoypadButton.new()
		jev.button_index = joy_btn
		if not InputMap.action_has_event(action_name, jev):
			InputMap.action_add_event(action_name, jev)
