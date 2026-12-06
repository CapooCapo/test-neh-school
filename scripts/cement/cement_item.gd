extends Node3D
# Something in the cement chapter to press E on: a box of interaction around a visual built by
# whoever makes it. `on_use` runs on E; `prompt` is what the HUD shows while looking at it.
var prompt := ""
var on_use: Callable
var size := Vector3(0.6, 0.6, 0.6)
var visual: Node3D

func _ready() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var area := Area3D.new()
	area.name = "Interaction"
	area.collision_layer = 16
	area.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	area.add_child(collider)
	add_child(area)

func interaction_text() -> String:
	return prompt

func interact(_actor: CharacterBody3D) -> bool:
	if not visible or not on_use.is_valid():
		return false
	on_use.call()
	return true

func set_available(available: bool) -> void:
	visible = available
	get_node("Interaction").monitorable = available
	(get_node("Interaction/" + get_node("Interaction").get_child(0).name) as CollisionShape3D).disabled = not available
