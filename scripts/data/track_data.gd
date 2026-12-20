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
var waypoints: Array[Vector3] = []

# Obstacles: { "t": float (0..1), "lateral": float (-0.7..0.7), "kind": "rock"|"log"|"buoy" }
var obstacles: Array[Dictionary] = []

# Soap bubble rows: normalized t (0..1) along track
var bubble_rows: Array[float] = []

# Jump ramps: { "t": float (0..1), "lateral": float (-0.6..0.6), "width": float }
var ramps: Array[Dictionary] = []

# Surface zones: { "t_start": float, "t_end": float, "lateral": float, "width": float, "kind": "fast"|"slow" }
var surface_zones: Array[Dictionary] = []

# Split-path sections: { "t_start": float, "t_end": float, "extra_width": float, "divider_width": float }
var split_sections: Array[Dictionary] = []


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
