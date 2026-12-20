extends Node

const DuckDataScript = preload("res://scripts/data/duck_data.gd")
const BoatDataScript = preload("res://scripts/data/boat_data.gd")
const TrackDataScript = preload("res://scripts/data/track_data.gd")

const TOTAL_LAPS: int = 3
const MAX_ENERGY: float = 100.0
const BUBBLE_ENERGY_GAIN: float = 20.0
const NITRO_ENERGY_COST: float = 25.0
const SHOOT_ENERGY_COST: float = 30.0
const STUN_DURATION: float = 3.0

var ducks: Array = []
var boats: Array = []
var tracks: Array = []

var selected_duck_index: int = 0
var selected_boat_index: int = 0
var selected_track_index: int = 0


func _ready() -> void:
	_setup_input_actions()
	_init_ducks()
	_init_boats()
	_init_tracks()


func get_selected_duck():
	return ducks[clampi(selected_duck_index, 0, ducks.size() - 1)]


func get_selected_boat():
	return boats[clampi(selected_boat_index, 0, boats.size() - 1)]


func get_selected_track():
	return tracks[clampi(selected_track_index, 0, tracks.size() - 1)]


func _init_ducks() -> void:
	ducks = [
		DuckDataScript.new(
			"quaki",
			"Kapitaen Quaki",
			"Mutiger Allrounder mit goldener Kapitaenskrone.",
			Color(1.0, 0.86, 0.14),
			Color(1.0, 0.48, 0.08),
			"crown"
		),
		DuckDataScript.new(
			"splashi",
			"Splashi",
			"Liebt hohe Wellen und kuehle Sonnenbrillen.",
			Color(0.32, 0.85, 0.96),
			Color(1.0, 0.52, 0.10),
			"sunglasses"
		),
		DuckDataScript.new(
			"flotti",
			"Flotti Lotte",
			"Immer mit Sportkappe auf der Ueberholspur.",
			Color(1.0, 0.56, 0.72),
			Color(1.0, 0.44, 0.08),
			"cap"
		),
		DuckDataScript.new(
			"bubu",
			"Sir Bubu",
			"Der elegante Champion vom Seerosen-Teich.",
			Color(0.95, 0.96, 0.98),
			Color(0.98, 0.42, 0.06),
			"bow"
		),
	]


func _init_boats() -> void:
	boats = [
		BoatDataScript.new(
			"allrounder",
			"Enten-Flitzer",
			"Ausgewogenes Holzboot fuer jede Strecke.",
			Color(0.84, 0.24, 0.20),
			Color(0.97, 0.94, 0.84),
			"classic",
			25.0, 17.5, 2.55,
			3, 3, 3
		),
		BoatDataScript.new(
			"speedboat",
			"Turbo-Torpedo",
			"Hohe Endgeschwindigkeit, aber etwas traege in engen Kurven.",
			Color(0.14, 0.35, 0.86),
			Color(1.0, 0.82, 0.15),
			"speedboat",
			29.0, 14.0, 2.05,
			5, 2, 2
		),
		BoatDataScript.new(
			"rubber",
			"Gummi-Huepfer",
			"Blitzschneller Antritt und super wendig.",
			Color(0.18, 0.76, 0.42),
			Color(1.0, 0.96, 0.25),
			"rubber",
			22.5, 22.5, 3.15,
			2, 5, 5
		),
		BoatDataScript.new(
			"catamaran",
			"Wellen-Katamaran",
			"Stabil, schnell und stark in weiten Kurven.",
			Color(0.62, 0.22, 0.82),
			Color(0.35, 0.92, 0.95),
			"catamaran",
			27.0, 18.5, 2.45,
			4, 4, 3
		),
	]


func _init_tracks() -> void:
	# Track 1: Ententeich-Rundkurs (Easy wide circuit)
	var t1 = TrackDataScript.new(
		"ententeich",
		"Ententeich-Rundkurs",
		"Leicht",
		"Weite Kurven auf dem sonnigen Ententeich - ideal zum Einsteigen."
	)
	t1.water_color = Color(0.14, 0.62, 0.82)
	t1.deep_water_color = Color(0.06, 0.34, 0.56)
	t1.track_width = 18.0
	t1.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -65),
		Vector3(28, 0, -115),
		Vector3(85, 0, -125),
		Vector3(135, 0, -85),
		Vector3(135, 0, -20),
		Vector3(110, 0, 35),
		Vector3(55, 0, 55),
		Vector3(10, 0, 40),
	])
	t1.bubble_rows.assign([0.09, 0.22, 0.37, 0.52, 0.68, 0.84])
	t1.obstacles.assign([
		{"t": 0.16, "lateral": -0.35, "kind": "log"},
		{"t": 0.30, "lateral": 0.38, "kind": "rock"},
		{"t": 0.46, "lateral": 0.0, "kind": "buoy"},
		{"t": 0.60, "lateral": -0.32, "kind": "rock"},
		{"t": 0.76, "lateral": 0.30, "kind": "log"},
		{"t": 0.91, "lateral": -0.25, "kind": "buoy"},
	])

	# Track 2: Badewannen-Bucht (Medium S-curves & chicane)
	var t2 = TrackDataScript.new(
		"badewannen_bucht",
		"Badewannen-Bucht",
		"Mittel",
		"Schaumige S-Kurven und enge Passagen in der tropischen Bucht."
	)
	t2.water_color = Color(0.10, 0.72, 0.78)
	t2.deep_water_color = Color(0.04, 0.40, 0.52)
	t2.sky_top_color = Color(0.18, 0.65, 0.95)
	t2.sky_horizon_color = Color(0.88, 0.94, 0.85)
	t2.track_width = 15.5
	t2.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -65),
		Vector3(45, 0, -110),
		Vector3(95, 0, -85),
		Vector3(85, 0, -35),
		Vector3(135, 0, -10),
		Vector3(155, 0, 45),
		Vector3(105, 0, 85),
		Vector3(45, 0, 65),
		Vector3(5, 0, 45),
	])
	t2.bubble_rows.assign([0.08, 0.19, 0.31, 0.44, 0.57, 0.71, 0.85])
	t2.obstacles.assign([
		{"t": 0.14, "lateral": 0.32, "kind": "buoy"},
		{"t": 0.25, "lateral": -0.35, "kind": "rock"},
		{"t": 0.37, "lateral": 0.28, "kind": "log"},
		{"t": 0.49, "lateral": -0.15, "kind": "buoy"},
		{"t": 0.62, "lateral": 0.35, "kind": "rock"},
		{"t": 0.74, "lateral": -0.35, "kind": "log"},
		{"t": 0.82, "lateral": 0.22, "kind": "buoy"},
		{"t": 0.92, "lateral": -0.25, "kind": "rock"},
	])

	# Track 3: Wildwasser-Riff (Hard, tight winding course)
	var t3 = TrackDataScript.new(
		"wildwasser_riff",
		"Wildwasser-Riff",
		"Schwer",
		"Scharfe Haarnadelkurven und viele Felsen - nur fuer echte Enten-Profis!"
	)
	t3.water_color = Color(0.08, 0.42, 0.68)
	t3.deep_water_color = Color(0.03, 0.18, 0.38)
	t3.sky_top_color = Color(0.32, 0.42, 0.78)
	t3.sky_horizon_color = Color(0.95, 0.74, 0.58)
	t3.track_width = 14.0
	t3.waypoints.assign([
		Vector3(0, 0, 0),
		Vector3(0, 0, -70),
		Vector3(-42, 0, -115),
		Vector3(15, 0, -155),
		Vector3(80, 0, -135),
		Vector3(65, 0, -75),
		Vector3(125, 0, -55),
		Vector3(150, 0, 10),
		Vector3(95, 0, 50),
		Vector3(65, 0, 10),
		Vector3(25, 0, 55),
		Vector3(0, 0, 42),
	])
	t3.bubble_rows.assign([0.07, 0.17, 0.28, 0.39, 0.50, 0.61, 0.73, 0.86])
	t3.obstacles.assign([
		{"t": 0.12, "lateral": 0.0, "kind": "rock"},
		{"t": 0.22, "lateral": -0.36, "kind": "log"},
		{"t": 0.33, "lateral": 0.34, "kind": "rock"},
		{"t": 0.43, "lateral": -0.28, "kind": "buoy"},
		{"t": 0.54, "lateral": 0.32, "kind": "rock"},
		{"t": 0.65, "lateral": -0.34, "kind": "log"},
		{"t": 0.76, "lateral": 0.0, "kind": "rock"},
		{"t": 0.84, "lateral": -0.32, "kind": "buoy"},
		{"t": 0.92, "lateral": 0.30, "kind": "log"},
	])

	tracks = [t1, t2, t3]


func _setup_input_actions() -> void:
	_ensure_action("accelerate", [KEY_W, KEY_UP], JOY_BUTTON_A)
	_ensure_action("brake", [KEY_S, KEY_DOWN], JOY_BUTTON_B)
	_ensure_action("steer_left", [KEY_A, KEY_LEFT], JOY_BUTTON_DPAD_LEFT)
	_ensure_action("steer_right", [KEY_D, KEY_RIGHT], JOY_BUTTON_DPAD_RIGHT)
	_ensure_action("nitro", [KEY_SPACE], JOY_BUTTON_RIGHT_SHOULDER)
	_ensure_action("shoot", [KEY_F, KEY_E], JOY_BUTTON_X)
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
