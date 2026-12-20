class_name WorldAnimator
extends Node3D

var clouds: Array[Node3D] = []
var seagulls: Array[Dictionary] = [] # { "node": Node3D, "center": Vector3, "radius": float, "speed": float, "angle": float }
var spectators: Array[Dictionary] = [] # { "node": Node3D, "base_y": float, "phase": float }
var lighthouse_beams: Array[Node3D] = []

var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta

	# Slowly drift clouds
	for c in clouds:
		if is_instance_valid(c):
			c.position.x += delta * 2.2
			if c.position.x > 680.0:
				c.position.x = -340.0

	# Circle seagulls overhead
	for g in seagulls:
		var node: Node3D = g["node"]
		if not is_instance_valid(node):
			continue
		g["angle"] = float(g["angle"]) + delta * float(g["speed"])
		var a: float = g["angle"]
		var r: float = g["radius"]
		var center: Vector3 = g["center"]
		var pos := center + Vector3(cos(a) * r, sin(_time * 2.4 + a) * 1.4, sin(a) * r)
		node.position = pos
		node.rotation.y = -a
		node.rotation.z = 0.22

	# Cheerfully hop spectator ducks on the docks!
	for s in spectators:
		var node: Node3D = s["node"]
		if not is_instance_valid(node):
			continue
		var phase: float = s["phase"]
		var hop := absf(sin(_time * 6.5 + phase)) * 0.42
		node.position.y = float(s["base_y"]) + hop
		node.rotation.z = sin(_time * 6.5 + phase) * 0.14

	# Rotate lighthouse beams
	for b in lighthouse_beams:
		if is_instance_valid(b):
			b.rotate_y(delta * 0.75)
