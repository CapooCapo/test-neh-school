extends SceneTree
# Pictures for the web store (hub/web/store.js): each skin of NEH School Online in 3D on a clear
# background (hub/assets/store/<skin id>.png), lit like the in-game shop's preview.
# Needs a display: godot --path . --script tools/capture_store_art.gd
const Skins := preload("res://scripts/online/skins.gd")
const OUT := "res://hub/assets/store/"
const SIZE := Vector2i(420, 560)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.62, 0.64, 0.7)
	environment.environment.ambient_light_energy = 0.55
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	viewport.add_child(environment)
	var cam := Camera3D.new()
	cam.fov = 30.0
	viewport.add_child(cam)
	cam.look_at_from_position(Vector3(0.35, 1.12, 4.25), Vector3(0, 0.98, 0), Vector3.UP)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 28, 0)
	key.light_energy = 1.6
	viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, -150, 0)
	rim.light_energy = 0.7
	viewport.add_child(rim)
	for id in Skins.SKINS:
		var model: Node3D = preload("res://scripts/humanoid_model.gd").new()
		model.look = Skins.look(id)
		model.target_height = 1.78
		model.rotation.y = 0.25
		viewport.add_child(model)
		for i in range(30):
			await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.save_png(ProjectSettings.globalize_path(OUT + id + ".png"))
		print("saved ", OUT + id + ".png")
		model.queue_free()
		await process_frame
	quit()
