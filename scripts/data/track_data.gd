class_name TrackData
extends RefCounted

var id: String = ""
var display_name: String = ""
var difficulty: String = "Leicht"
var description: String = ""
var water_color: Color = Color(0.12, 0.56, 0.78)
var deep_water_color: Color = Color(0.05, 0.30, 0.52)
var sky_top_color: Color = Color(0.24, 0.58, 0.95)
var sky_horizon_color: Color = Color(0.75, 0.89, 1.0)
var track_width: float = 20.0
var has_elevation: bool = false
# Elevation keyframes along normalized track progress t (0..1): { "t": float, "y": float }
var elevation_profile: Array[Dictionary] = []
# Explicit waterfall cliff positions: { "t": float, "top_y": float, "bottom_y": float }
var waterfalls: Array[Dictionary] = []
var waypoints: Array[Vector3] = []

# Obstacles: { "t": float (0..1), "lateral": float (-0.7..0.7), "kind": "rock"|"log"|"buoy" }
var obstacles: Array[Dictionary] = []

# Soap bubble rows: normalized t (0..1) along track
var bubble_rows: Array[float] = []

# Jump ramps: { "t": float (0..1), "lateral": float (-0.6..0.6), "width": float }
var ramps: Array[Dictionary] = []

# Surface zones: { "t_start": float, "t_end": float, "lateral": float, "width": float, "kind": "fast"|"slow"|"lava" }
var surface_zones: Array[Dictionary] = []

# Split-path sections: { "t_start": float, "t_end": float, "extra_width": float, "divider_width": float }
var split_sections: Array[Dictionary] = []

# Moving & periodic hazards: { "t": float, "lateral": float, "kind": "nessie"|"lava_geyser"|"whirlpool", "span": float, "speed": float, "phase": float }
var moving_hazards: Array[Dictionary] = []


func _init(
	p_id: String = "",
	p_name: String = "",
	p_difficulty: String = "Leicht",
	p_desc: String = ""
) -> void:
	id = p_id
	display_name = p_name
	difficulty = p_difficulty
	description = p_desc


func sample_elevation(t: float) -> float:
	if not has_elevation or elevation_profile.is_empty():
		return 0.0
	var tc := fposmod(t, 1.0)
	var n := elevation_profile.size()
	if tc <= float(elevation_profile[0]["t"]):
		return float(elevation_profile[0]["y"])
	for i in range(n - 1):
		var a := elevation_profile[i]
		var b := elevation_profile[i + 1]
		var ta := float(a["t"])
		var tb := float(b["t"])
		if tc >= ta and tc <= tb:
			var span := maxf(0.0001, tb - ta)
			var frac := (tc - ta) / span
			return lerpf(float(a["y"]), float(b["y"]), frac)
	return float(elevation_profile[n - 1]["y"])
