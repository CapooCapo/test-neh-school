extends CharacterBody3D
# Something thrown to be heard where it lands: a stick of chalk (Night 1) or an empty can
# (Night 2). Chalk is gone after a while; a can clatters louder and stays on the floor, where E
# picks it up again (scripts/cement/camera_system.gd).

const CAN_NOISE := 22.0
const CHALK_NOISE := 17.0
var world: Node3D
var kind := "chalk"
var lifetime := 0.0
var landed := false

func _ready() -> void:
	collision_layer = 0
	collision_mask = 5
	add_collision_exception_with(world.player)
	var mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	if kind == "can":
		var tube := CylinderMesh.new()
		tube.top_radius = 0.033
		tube.bottom_radius = 0.033
		tube.height = 0.12
		tube.radial_segments = 12
		mesh.mesh = tube
		mat.albedo_color = Color(0.62, 0.66, 0.6)
		mat.metallic = 0.8
		mat.roughness = 0.35
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.05, 0.14)
		mesh.mesh = box
		mat.albedo_color = Color(0.8, 0.79, 0.7)
	mesh.material_override = mat
	mesh.name = "Mesh"
	add_child(mesh)
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.04
	collision.shape = sphere
	add_child(collision)

func _physics_process(delta: float) -> void:
	if not world.simulation_active():
		return
	lifetime += delta
	if not landed:
		velocity.y -= 15 * delta
		if move_and_collide(velocity * delta) != null:
			landed = true
			velocity = Vector3.ZERO
			if kind == "can":
				world.soundscape.at("can_clatter", global_position, -4)
				world.emit_noise(global_position, CAN_NOISE, "can")
				_settle()
			else:
				world.emit_noise(global_position, CHALK_NOISE, "decoy")
	if lifetime > 6 and kind != "can":
		queue_free()

# A can rolls to a stop lying on its side, on the floor under where it hit.
func _settle() -> void:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.1, global_position - Vector3.UP * 4.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.position + Vector3.UP * 0.033
	var mesh: Node3D = get_node("Mesh")
	mesh.rotation = Vector3(PI / 2, 0, randf() * TAU)
	set_physics_process(false)
	var night: Node = world.get("cement_night")
	if night != null and night.get("cameras") != null:
		night.cameras.can_landed(self)
