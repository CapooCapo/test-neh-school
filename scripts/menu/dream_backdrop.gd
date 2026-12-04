extends Node3D
# The Dream School menu's backdrop: the meadow dream (dream_meadow.tscn in preview mode) under
# a sky the player can change, seen from a few slow camera "postcards" that drift with the mouse.
# Soap bubbles rise in front of the camera: click one and it pops in a burst of sparks (now and
# then a golden one). Click a fish swimming in the air and it does a roll and darts off.
# The sky can be changed from the menu, blended and never cut: clear day, the dark meadow with its
# one bright place, a pink dusk with paper lanterns rising, and a night of stars with fireflies.
signal popped(kind: String, at: Vector2)
signal shot_changed(index: int)
const MEADOW := "res://scenes/dream_meadow.tscn"
const Settings := preload("res://scripts/game_settings.gd")
const POST := preload("res://assets/materials/dreamcore_post.gdshader")
const BUBBLE := preload("res://assets/materials/menu_bubble.gdshader")
const NIGHT_SKY := "res://assets/polyhaven_meadow/qwantani_night_puresky_2k.hdr"
const POP := "res://assets/audio/coaster/memory_glass.ogg"
const SWISH := "res://assets/audio/coaster/swish_%d.ogg"
const DREAM_MUSIC := "res://assets/music/dream_ambient.ogg"
# Where each postcard looks from (height above the grass) and at; `orbit` turns it slowly round
# the tree (radians a second). FRAME_YAW turns every view a little left, so what it looks at sits
# right of the menu's buttons.
const SHOTS := [
	{"name": "Cây và giường", "eye": Vector3(13.5, 1.5, 13.0), "look": Vector3(-0.6, 4.6, -0.6), "orbit": 0.014},
	{"name": "Bầy cá", "eye": Vector3(6.5, 1.0, 6.5), "look": Vector3(-2.0, 9.5, -3.0), "orbit": 0.012},
	{"name": "Cánh đồng", "eye": Vector3(1.0, 1.9, 5.0), "look": Vector3(42.0, 5.0, 88.0), "orbit": 0.0},
	{"name": "Trên cao", "eye": Vector3(17.0, 11.0, 19.0), "look": Vector3(-1.0, 7.0, -1.0), "orbit": 0.016},
]
const FRAME_YAW := 0.2
const SHOT_SECONDS := 26.0
const GLIDE := 3.5
const INTRO := 1.4
const MOOD_RATE := 0.22
const SKIES := {
	"day": {"name": "Trời trong", "bright": 1.0, "night": 0.0, "dusk": 0.0, "fireflies": 0.0, "lanterns": 0.0},
	"glow": {"name": "Chỗ sáng", "bright": 0.0, "night": 0.0, "dusk": 0.0, "fireflies": 0.0, "lanterns": 0.0},
	"dusk": {"name": "Hoàng hôn", "bright": 1.0, "night": 0.0, "dusk": 1.0, "fireflies": 0.0, "lanterns": 1.0},
	"stars": {"name": "Đêm sao", "bright": 0.0, "night": 1.0, "dusk": 0.0, "fireflies": 1.0, "lanterns": 0.0},
}
const SKY_ORDER := ["day", "glow", "dusk", "stars"]
const MAX_BUBBLES := 12
const GOLD_CHANCE := 0.1

var meadow: Node3D
var camera: Camera3D
var post: ShaderMaterial
var clock := 0.0
var intro_left := INTRO
var shot := 0
var shot_from := 0
var glide := 1.0
var shot_clock := 0.0
var sway := Vector2.ZERO
var mood := {"bright": 0.0, "night": 0.0, "dusk": 0.0, "fireflies": 0.0, "lanterns": 0.0}
var target := {"bright": 0.0, "night": 0.0, "dusk": 0.0, "fireflies": 0.0, "lanterns": 0.0}
var shown := {}
var sky := "day"
var sun_day: Quaternion
var sun_dusk: Quaternion
var sun_night: Quaternion
var bubbles: Array[Dictionary] = []
var spawn_left := 0.5
var fireflies: GPUParticles3D
var lanterns: Array[Dictionary] = []
var lantern_root: Node3D
var pop_sound: AudioStreamPlayer
var swish_sound: AudioStreamPlayer
var music_now: AudioStreamPlayer
var music_path := ""
var hovering := false
var quiet := false

func _ready() -> void:
	quiet = OS.get_cmdline_args().has("--script")
	meadow = load(MEADOW).instantiate()
	meadow.preview = true
	meadow.quality = clampi(int(Settings.read("quality")), 0, 2)
	add_child(meadow)
	# The meadow's own light-following stays off: this backdrop drives its sky and its fish.
	meadow.set_process(false)
	meadow.night = true
	var sun: DirectionalLight3D = meadow.sun
	sun_day = sun.basis.get_rotation_quaternion()
	var e := deg_to_rad(13.0)
	var a: float = meadow.SUN_AZIMUTH
	sun_dusk = Basis.looking_at(-Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)), Vector3.UP).get_rotation_quaternion()
	sun_night = Basis.looking_at(Vector3(0.75, -0.45, 0.45).normalized(), Vector3.UP).get_rotation_quaternion()
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.far = 3000.0
	add_child(camera)
	camera.current = true
	var look := CanvasLayer.new()
	look.layer = -1
	add_child(look)
	post = ShaderMaterial.new()
	post.shader = POST
	post.set_shader_parameter("soft_edges", 0.4)
	post.set_shader_parameter("vignette", 0.22)
	var screen := ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.material = post
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	look.add_child(screen)
	_fireflies()
	_lanterns()
	pop_sound = AudioStreamPlayer.new()
	pop_sound.stream = load(POP)
	pop_sound.volume_db = -10
	pop_sound.max_polyphony = 4
	add_child(pop_sound)
	swish_sound = AudioStreamPlayer.new()
	var swishes := AudioStreamRandomizer.new()
	for i in [1, 3, 5, 8, 10]:
		swishes.add_stream(-1, load(SWISH % i))
	swish_sound.stream = swishes
	swish_sound.volume_db = -12
	add_child(swish_sound)
	_paint(true)
	_place_camera(0.0)
	set_music(DREAM_MUSIC)

# One of SKY_ORDER; it fades in over a few seconds (after the opening, if still in it).
func set_sky(next: String) -> void:
	if not SKIES.has(next):
		return
	sky = next
	if intro_left <= 0.0:
		_aim_mood()

func sky_name(id := "") -> String:
	return SKIES[sky if id == "" else id].name

func _aim_mood() -> void:
	for key in target:
		target[key] = SKIES[sky][key]
	if target.night > 0.0 and meadow.sky_material.get_shader_parameter("night_sky") == null:
		meadow.sky_material.set_shader_parameter("night_sky", load(NIGHT_SKY))

func set_music(path: String) -> void:
	if path == music_path or not ResourceLoader.exists(path):
		return
	music_path = path
	var old := music_now
	music_now = AudioStreamPlayer.new()
	var stream: AudioStream = load(path).duplicate()
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	music_now.stream = stream
	music_now.volume_db = -40.0
	add_child(music_now)
	if quiet:
		return
	music_now.play()
	var fade := create_tween().set_parallel()
	fade.tween_property(music_now, "volume_db", -13.0, 2.5)
	if old != null:
		fade.tween_property(old, "volume_db", -50.0, 2.0)
		fade.chain().tween_callback(old.queue_free)

func next_shot(step: int) -> void:
	set_shot(posmod(shot + step, SHOTS.size()))

func set_shot(index: int) -> void:
	if index == shot:
		return
	shot_from = shot
	shot = index
	glide = 0.0
	shot_clock = 0.0
	shot_changed.emit(shot)

func shot_name(index := -1) -> String:
	return SHOTS[shot if index < 0 else index].name

# --- camera -----------------------------------------------------------------------------------

func _pose(index: int) -> Array:
	var plan: Dictionary = SHOTS[index]
	var turn := Basis(Vector3.UP, clock * plan.orbit)
	var eye: Vector3 = turn * plan.eye
	var look: Vector3 = turn * plan.look
	eye.y += meadow.ground_height(eye.x, eye.z)
	return [eye, look]

func _place_camera(delta: float) -> void:
	var t := smoothstep(0.0, 1.0, glide)
	var a := _pose(shot_from)
	var b := _pose(shot)
	var eye: Vector3 = a[0].lerp(b[0], t)
	var look: Vector3 = a[1].lerp(b[1], t)
	# A small rise in the middle of a glide, like being carried.
	eye.y += sin(t * PI) * 2.0
	var mouse := _mouse_unit()
	sway = sway.lerp(mouse, clampf(delta * 1.8, 0.0, 1.0))
	var basis := Basis.looking_at(look - eye, Vector3.UP)
	basis = Basis(Vector3.UP, FRAME_YAW - sway.x * 0.05) * basis
	basis = basis * Basis(Vector3.RIGHT, -sway.y * 0.03 + sin(clock * 0.21) * 0.006)
	camera.global_transform = Transform3D(basis, eye + basis.x * sway.x * 0.25 + Vector3(0, sin(clock * 0.33) * 0.05, 0))

func _mouse_unit() -> Vector2:
	var rect := get_viewport().get_visible_rect()
	var at := get_viewport().get_mouse_position()
	return ((at - rect.position) / rect.size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)

# --- mood -------------------------------------------------------------------------------------

func _paint(force := false) -> void:
	var b: float = smoothstep(0.0, 1.0, mood.bright)
	var n: float = smoothstep(0.0, 1.0, mood.night)
	var d: float = smoothstep(0.0, 1.0, mood.dusk) * b
	var now := Vector3(b, n, d)
	# Every change to the sky re-renders its reflections: only when it moved.
	if force or not shown.has("sky") or (shown.sky as Vector3).distance_to(now) > 0.0008:
		shown.sky = now
		var dome: ShaderMaterial = meadow.sky_material
		dome.set_shader_parameter("bright", b)
		dome.set_shader_parameter("night", n)
		dome.set_shader_parameter("dusk", d)
		var env: Environment = meadow.environment
		env.ambient_light_energy = lerpf(lerpf(0.35, 1.0, b), 0.55, n)
		env.tonemap_exposure = lerpf(lerpf(1.0, 0.92, b), 1.25, n)
		env.fog_density = lerpf(lerpf(0.007, 0.0045, b), 0.0036, n)
		env.fog_light_color = Color(0.12, 0.15, 0.26).lerp(Color(0.86, 0.88, 0.98), b).lerp(Color(1.0, 0.76, 0.74), d).lerp(Color(0.2, 0.25, 0.4), n)
		env.adjustment_saturation = lerpf(0.8, 1.05, b) + 0.12 * d
		post.set_shader_parameter("lift", lerpf(lerpf(0.04, 0.09, b), 0.05, n))
		post.set_shader_parameter("lift_tint", Color(0.3, 0.34, 0.6).lerp(Color(0.86, 0.78, 0.92), b).lerp(Color(0.95, 0.7, 0.86), d).lerp(Color(0.2, 0.22, 0.45), n))
		post.set_shader_parameter("gain_tint", Color(0.92, 0.96, 1.0).lerp(Color(1.0, 0.97, 0.93), b).lerp(Color(1.05, 0.9, 0.88), d).lerp(Color(0.95, 0.95, 1.0), n))
		post.set_shader_parameter("halo", lerpf(lerpf(0.45, 0.25, b), 0.6, n) + d * 0.12)
		var sun: DirectionalLight3D = meadow.sun
		sun.light_color = Color(0.55, 0.65, 1.0).lerp(Color(1.0, 0.95, 0.86), b).lerp(Color(1.0, 0.62, 0.45), d).lerp(Color(0.62, 0.72, 1.0), n)
		sun.light_energy = lerpf(lerpf(lerpf(0.12, 1.5, b), 1.3, d), 0.45, n)
		sun.basis = Basis(sun_day.slerp(sun_dusk, d).slerp(sun_night, n))
		sun.shadow_enabled = n < 0.5
		meadow.shaft_light.light_energy = lerpf(12.0, 2.0, b) * (1.0 - n)
		meadow.pool.emission_energy = lerpf(0.35, 0.0, b) * (1.0 - n)
		for m: ShaderMaterial in meadow.beam_materials:
			m.set_shader_parameter("strength", lerpf(0.11, 0.025, b) * m.get_meta("weight", 1.0) * (1.0 - n) * (1.0 - d * 0.6))
		meadow.bubbles.set_shader_parameter("appear", smoothstep(0.3, 1.0, b) * (1.0 - n))
	# The fish come when the sky is light, swimming in from far off.
	var lit: bool = b > 0.5 and n < 0.5
	if lit != meadow.lit:
		meadow.lit = lit
		meadow.bright_from = meadow.clock
	fireflies.emitting = mood.fireflies > 0.02
	fireflies.amount_ratio = mood.fireflies
	lantern_root.visible = mood.lanterns > 0.01

func _tick_mood(delta: float) -> void:
	for key in mood:
		var rate := MOOD_RATE * (1.6 if key == "fireflies" or key == "lanterns" else 1.0)
		mood[key] = move_toward(mood[key], target[key], delta * rate)
	_paint()

# --- fireflies and lanterns ---------------------------------------------------------------------

func _fireflies() -> void:
	fireflies = GPUParticles3D.new()
	fireflies.amount = 160
	fireflies.lifetime = 7.0
	fireflies.preprocess = 7.0
	fireflies.emitting = false
	fireflies.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 18, 60))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(20, 1.4, 20)
	process.direction = Vector3(0, 1, 0)
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.4
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 4.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	fireflies.process_material = process
	var dot := QuadMesh.new()
	dot.size = Vector2(0.08, 0.08)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.vertex_color_use_as_albedo = true
	glow.albedo_color = Color(3.2, 2.8, 0.9)
	dot.material = glow
	fireflies.draw_pass_1 = dot
	add_child(fireflies)
	fireflies.global_position = meadow.on_ground(0, 4) + Vector3(0, 1.0, 0)

# Paper sky lanterns rising round the tree, each on its own slow, swaying way up.
func _lanterns() -> void:
	lantern_root = Node3D.new()
	lantern_root.name = "Lanterns"
	lantern_root.visible = false
	add_child(lantern_root)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(1.0, 0.6, 0.32)
	paper.emission_enabled = true
	paper.emission = Color(1.0, 0.52, 0.2)
	paper.emission_energy_multiplier = 2.6
	paper.roughness = 0.9
	var body := CylinderMesh.new()
	body.top_radius = 0.26
	body.bottom_radius = 0.2
	body.height = 0.55
	body.radial_segments = 10
	body.rings = 1
	body.material = paper
	var rng := RandomNumberGenerator.new()
	rng.seed = 515
	for i in range(28):
		var lantern := MeshInstance3D.new()
		lantern.mesh = body
		lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern_root.add_child(lantern)
		var angle := rng.randf() * TAU
		lanterns.append({"node": lantern, "angle": angle, "radius": rng.randf_range(4.0, 26.0),
			"speed": rng.randf_range(0.35, 0.75), "start": rng.randf() * 46.0, "sway": rng.randf() * TAU})

func _tick_lanterns() -> void:
	if not lantern_root.visible:
		return
	var grow: float = smoothstep(0.0, 1.0, mood.lanterns)
	for l in lanterns:
		var rise: float = fmod(l.start + clock * l.speed, 46.0)
		var a: float = l.angle + clock * 0.02
		var at := Vector3(cos(a) * l.radius, 0.0, sin(a) * l.radius)
		at += Vector3(sin(clock * 0.4 + l.sway), 0, cos(clock * 0.33 + l.sway)) * 0.6
		at.y = meadow.ground_height(at.x, at.z) + 0.8 + rise
		var node: MeshInstance3D = l.node
		node.position = at
		node.rotation = Vector3(sin(clock * 0.7 + l.sway) * 0.08, l.sway, cos(clock * 0.6 + l.sway) * 0.08)
		# Lit on the ground, gone as a dot near the top.
		node.scale = Vector3.ONE * grow * smoothstep(0.0, 1.5, rise) * (1.0 - smoothstep(40.0, 46.0, rise))

# --- bubbles you can pop --------------------------------------------------------------------------

func _spawn_bubble() -> void:
	var rect := get_viewport().get_visible_rect()
	var screen := rect.position + rect.size * Vector2(randf_range(0.4, 0.96), randf_range(0.62, 1.02))
	var gold := randf() < GOLD_CHANCE
	var radius := randf_range(0.42, 0.55) if gold else randf_range(0.22, 0.5)
	var at := camera.project_position(screen, randf_range(4.5, 11.0))
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	var skin := ShaderMaterial.new()
	skin.shader = BUBBLE
	mesh.material_override = skin
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.scale = Vector3.ONE * radius
	add_child(mesh)
	mesh.global_position = at
	mesh.set_instance_shader_parameter("seed", randf())
	mesh.set_instance_shader_parameter("gold", 1.0 if gold else 0.0)
	mesh.set_instance_shader_parameter("fade", 0.0)
	bubbles.append({"node": mesh, "radius": radius, "gold": gold, "age": 0.0, "rise": randf_range(0.35, 0.7),
		"drift": Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.2, 0.2)), "phase": randf() * TAU, "popping": -1.0, "leaving": -1.0})

func _tick_bubbles(delta: float) -> void:
	spawn_left -= delta
	if spawn_left <= 0.0 and bubbles.size() < MAX_BUBBLES and intro_left <= 0.0:
		_spawn_bubble()
		spawn_left = randf_range(0.8, 1.8)
	var gone: Array[Dictionary] = []
	for bubble in bubbles:
		var node: MeshInstance3D = bubble.node
		bubble.age += delta
		if bubble.popping >= 0.0:
			bubble.popping += delta / 0.22
			node.set_instance_shader_parameter("pop", minf(bubble.popping, 1.0))
			if bubble.popping >= 1.0:
				gone.append(bubble)
			continue
		var p: float = bubble.phase
		node.global_position += (Vector3(sin(clock * 0.9 + p) * 0.12, bubble.rise, cos(clock * 0.7 + p) * 0.1) + bubble.drift) * delta
		var fade := smoothstep(0.0, 0.8, bubble.age)
		var off_top := camera.unproject_position(node.global_position).y < -40.0 or camera.is_position_behind(node.global_position)
		if (off_top or bubble.age > 24.0) and bubble.leaving < 0.0:
			bubble.leaving = 0.0
		if bubble.leaving >= 0.0:
			bubble.leaving += delta / 0.8
			fade *= 1.0 - minf(bubble.leaving, 1.0)
			if bubble.leaving >= 1.0:
				gone.append(bubble)
		node.set_instance_shader_parameter("fade", fade)
	for bubble in gone:
		bubbles.erase(bubble)
		(bubble.node as Node).queue_free()

func _screen_radius(at: Vector3, radius: float) -> float:
	var distance := camera.global_position.distance_to(at)
	var half := get_viewport().get_visible_rect().size.y * 0.5
	return radius / (maxf(distance, 0.1) * tan(deg_to_rad(camera.fov) * 0.5)) * half

func bubble_at(screen: Vector2) -> Dictionary:
	var best := {}
	var nearest := INF
	for bubble in bubbles:
		var node: MeshInstance3D = bubble.node
		if bubble.popping >= 0.0 or bubble.leaving >= 0.0 or camera.is_position_behind(node.global_position):
			continue
		var reach := _screen_radius(node.global_position, bubble.radius) * 1.2 + 8.0
		var distance := camera.global_position.distance_to(node.global_position)
		if camera.unproject_position(node.global_position).distance_to(screen) < reach and distance < nearest:
			nearest = distance
			best = bubble
	return best

func fish_at(screen: Vector2) -> Dictionary:
	for fish: Dictionary in meadow.fishes:
		var node: Node3D = fish.node
		if not node.visible or camera.is_position_behind(node.global_position):
			continue
		if not fish.has("menu_reach"):
			fish.menu_reach = _fish_size(node)
		if camera.unproject_position(node.global_position).distance_to(screen) < _screen_radius(node.global_position, fish.menu_reach) + 10.0:
			return fish
	return {}

func _fish_size(node: Node3D) -> float:
	var box := AABB()
	var first := true
	for mesh: VisualInstance3D in node.find_children("*", "VisualInstance3D", true, false):
		var b := mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return maxf(box.get_longest_axis_size() * 0.45, 0.6)

# Pops a bubble or tickles a fish under `screen`; false when there was nothing there.
func poke(screen: Vector2) -> bool:
	var bubble := bubble_at(screen)
	if not bubble.is_empty():
		bubble.popping = 0.0
		var node: MeshInstance3D = bubble.node
		_burst(node.global_position, bubble.gold, bubble.radius)
		pop_sound.pitch_scale = [1.0, 1.125, 1.25, 1.5, 1.68][randi() % 5] * (0.85 if bubble.gold else 1.0)
		pop_sound.play()
		popped.emit("gold" if bubble.gold else "bubble", screen)
		return true
	var fish := fish_at(screen)
	if not fish.is_empty() and clock > fish.get("menu_cool", 0.0):
		fish.menu_cool = clock + 6.0
		var node: Node3D = fish.node
		var model: Node3D = node.get_child(0)
		var roll := create_tween()
		roll.tween_property(model, "rotation:z", model.rotation.z + TAU, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var speed: float = fish.speed
		fish.speed = speed * 2.4
		get_tree().create_timer(2.5).timeout.connect(func() -> void: fish.speed = speed)
		_burst(node.global_position, false, fish.menu_reach)
		swish_sound.play()
		popped.emit("fish", screen)
		return true
	return false

func _burst(at: Vector3, gold: bool, size: float) -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 22 if gold else 14
	sparks.lifetime = 0.9
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 1.0 * maxf(size, 0.4) * 2.0
	sparks.initial_velocity_max = 2.4 * maxf(size, 0.4) * 2.0
	sparks.gravity = Vector3(0, -0.8, 0)
	sparks.damping_min = 1.5
	sparks.damping_max = 2.5
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.vertex_color_use_as_albedo = true
	quad.material = glow
	sparks.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, Color(3.0, 2.4, 1.0) if gold else Color(2.2, 2.2, 2.6))
	ramp.set_color(1, Color(1.0, 0.6, 0.9, 0.0))
	sparks.color_ramp = ramp
	add_child(sparks)
	sparks.global_position = at
	sparks.emitting = true
	get_tree().create_timer(1.6).timeout.connect(sparks.queue_free)

# --- every frame ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	clock += delta
	meadow.clock += delta
	meadow._tick_fish(delta)
	if intro_left > 0.0:
		intro_left -= delta
		if intro_left <= 0.0:
			_aim_mood()
	_tick_mood(delta)
	_tick_lanterns()
	_tick_bubbles(delta)
	glide = minf(glide + delta / GLIDE, 1.0)
	shot_clock += delta
	if shot_clock > SHOT_SECONDS:
		next_shot(1)
	_place_camera(delta)
	_tick_hover()

func _tick_hover() -> void:
	var over_ui := get_viewport().gui_get_hovered_control() != null
	var at := get_viewport().get_mouse_position()
	var hot := {} if over_ui else bubble_at(at)
	for bubble in bubbles:
		(bubble.node as GeometryInstance3D).set_instance_shader_parameter("hot", 1.0 if bubble == hot else 0.0)
	var now := not over_ui and (not hot.is_empty() or not fish_at(at).is_empty())
	if now != hovering:
		hovering = now
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if now else Input.CURSOR_ARROW)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if poke(event.position):
			get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
