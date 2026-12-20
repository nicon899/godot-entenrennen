class_name DuckData
extends RefCounted

var id: String = ""
var display_name: String = ""
var description: String = ""
var body_color: Color = Color(1.0, 0.85, 0.15)
var beak_color: Color = Color(1.0, 0.45, 0.08)
var accessory: String = "none" # "crown", "cap", "sunglasses", "bow"
var special_id: String = "double_speed"
var special_name: String = "Turbo-Quak"
var special_description: String = "Doppelte Geschwindigkeit fuer 20 Sekunden"
var special_duration: float = 20.0
var special_speed_multiplier: float = 2.0


func _init(
	p_id: String = "",
	p_name: String = "",
	p_desc: String = "",
	p_body_color: Color = Color(1.0, 0.85, 0.15),
	p_beak_color: Color = Color(1.0, 0.45, 0.08),
	p_accessory: String = "none"
) -> void:
	id = p_id
	display_name = p_name
	description = p_desc
	body_color = p_body_color
	beak_color = p_beak_color
	accessory = p_accessory
