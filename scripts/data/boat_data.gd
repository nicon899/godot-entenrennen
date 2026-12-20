class_name BoatData
extends RefCounted

var id: String = ""
var display_name: String = ""
var description: String = ""
var hull_color: Color = Color(0.85, 0.2, 0.2)
var accent_color: Color = Color(0.95, 0.95, 0.95)
var style: String = "classic" # "classic", "speedboat", "rubber", "catamaran"

# Gameplay stats
var max_speed: float = 24.0
var acceleration: float = 16.0
var handling: float = 2.4

# UI display ratings (1 to 5)
var speed_rating: int = 3
var accel_rating: int = 3
var handling_rating: int = 3


func _init(
	p_id: String = "",
	p_name: String = "",
	p_desc: String = "",
	p_hull: Color = Color(0.85, 0.2, 0.2),
	p_accent: Color = Color(0.95, 0.95, 0.95),
	p_style: String = "classic",
	p_speed: float = 24.0,
	p_accel: float = 16.0,
	p_handling: float = 2.4,
	p_speed_r: int = 3,
	p_accel_r: int = 3,
	p_handling_r: int = 3
) -> void:
	id = p_id
	display_name = p_name
	description = p_desc
	hull_color = p_hull
	accent_color = p_accent
	style = p_style
	max_speed = p_speed
	acceleration = p_accel
	handling = p_handling
	speed_rating = p_speed_r
	accel_rating = p_accel_r
	handling_rating = p_handling_r
