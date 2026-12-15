extends Node3D
# One security camera on Night 2: a box on a wall bracket that pans to and fro, a red light that
# paints on the floor exactly the cone it watches, and a red LED. Anyone in that cone, with nothing
# in between, is seen (sees()); the walls and corners the light does not reach are its blind spots.
# Off (no power, server broken) it goes dark and sees nothing.

const RED := Color(1.0, 0.12, 0.08)
var label := ""
var place := ""
var yaw := 0.0
var pitch := -0.35
var pan := 0.5
var period := 9.0
var reach := 15.0
var half_angle := 22.0
var live := true
var clock := 0.0
var head: Node3D
var beam: SpotLight3D
var led: MeshInstance3D
var led_mat: StandardMaterial3D
# Seconds of seeing someone, and a short flash after an alert.
var watching := 0.0
var alarm := 0.0

func setup(info: Dictionary) -> void:
	label = info.label
	place = info.place
	position = info.at
	yaw = info.yaw
	pitch = info.get("pitch", pitch)
	pan = info.get("pan", pan)
	period = info.get("period", period)
	reach = info.get("reach", reach)
	half_angle = info.get("half", half_angle)
	clock = info.get("phase", 0.0) * period
	name = "SecurityCamera_" + label.replace(" ", "")
	_build()

func _build() -> void:
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.82, 0.82, 0.8)
	body.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)
	dark.roughness = 0.3
	var bracket := _box(self, Vector3(0.05, 0.22, 0.05), Vector3(0, 0.08, 0), body)
	bracket.name = "Bracket"
	head = Node3D.new()
	head.name = "Head"
	add_child(head)
	_box(head, Vector3(0.14, 0.12, 0.3), Vector3(0, 0, -0.08), body)
	_box(head, Vector3(0.18, 0.02, 0.34), Vector3(0, 0.07, -0.1), body)
	var lens := MeshInstance3D.new()
	var glass := CylinderMesh.new()
	glass.top_radius = 0.04
	glass.bottom_radius = 0.045
	glass.height = 0.04
	lens.mesh = glass
	lens.material_override = dark
	lens.rotation.x = PI / 2
	lens.position = Vector3(0, 0, -0.24)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(lens)
	led = MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.014
	dot.height = 0.028
	led.mesh = dot
	led_mat = StandardMaterial3D.new()
	led_mat.albedo_color = RED
	led_mat.emission_enabled = true
	led_mat.emission = RED
	led_mat.emission_energy_multiplier = 4.0
	led.material_override = led_mat
	led.position = Vector3(0.05, 0.035, -0.235)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(led)
	# The light it watches by: what it paints red on the floor is what it sees.
	beam = SpotLight3D.new()
	beam.name = "Watch"
	beam.light_color = RED
	beam.light_energy = 5.0
	beam.spot_range = reach
	beam.spot_angle = half_angle
	beam.spot_attenuation = 0.0
	beam.spot_angle_attenuation = 0.2
	beam.shadow_enabled = true
	beam.position = Vector3(0, 0, -0.3)
	head.add_child(beam)
	_aim()

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	# The light starts at the lens: the camera's own body must not throw it into shadow.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh

func _aim() -> void:
	head.rotation = Vector3(pitch, yaw + sin(clock / period * TAU) * pan, 0)

func set_live(on: bool) -> void:
	live = on
	beam.visible = on
	led.visible = on
	watching = 0.0
	alarm = 0.0

func tick(delta: float) -> void:
	if not live:
		return
	clock += delta
	alarm = maxf(0.0, alarm - delta)
	_aim()
	# A slow blink; solid while it has someone.
	led.visible = watching > 0.0 or alarm > 0.0 or fmod(clock, 1.6) < 0.8
	led_mat.emission_energy_multiplier = 9.0 if alarm > 0.0 else 4.0

func lens() -> Vector3:
	return head.global_position + -head.global_basis.z * 0.26

func forward() -> Vector3:
	return -head.global_basis.z

# Whether `point` is inside the watched cone with nothing solid in between.
func sees(point: Vector3, exclude: Array[RID]) -> bool:
	if not live:
		return false
	var from := lens()
	var to := point - from
	if to.length() > reach or rad_to_deg(forward().angle_to(to)) > half_angle:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, point, 1)
	query.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Whether the camera itself is in the player's view and near enough to make out.
func noticed_from(camera: Camera3D, exclude: Array[RID]) -> bool:
	if not live or camera.global_position.distance_to(global_position) > 14.0:
		return false
	if camera.is_position_behind(global_position) or not camera.is_position_in_frustum(global_position):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, global_position + Vector3.DOWN * 0.1, 1)
	query.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
