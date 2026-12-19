extends CharacterBody3D
## A teammate played by a real person in a Night 1 co-op match: their skin (Rocketbox look) and
## name, moved by server snapshots with a little smoothing.
var look := "Male_Child_01"
var title := "Học sinh"
var model: Node3D
var tag: Label3D
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var have_target := false
var mode := 0
var hidden_now := false
var out_now := false
var torch_on := false

func _ready() -> void:
	model = preload("res://scripts/humanoid_model.gd").new()
	model.look = look
	model.target_height = 1.6
	model.rotation.y = PI
	add_child(model)
	tag = Label3D.new()
	tag.text = title
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0009
	tag.font_size = 26
	tag.outline_size = 8
	tag.modulate = Color(0.75, 0.9, 0.85)
	tag.position.y = 1.95
	add_child(tag)

func apply(point: Vector3, yaw: float, move_mode: int, hidden: bool, torch: bool, out: bool) -> void:
	target_pos = point
	target_yaw = yaw
	mode = move_mode
	hidden_now = hidden
	torch_on = torch
	out_now = out
	if not have_target:
		have_target = true
		global_position = point
		rotation.y = yaw

func _process(delta: float) -> void:
	if not have_target:
		return
	global_position = global_position.lerp(target_pos, clampf(delta * 12.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 12.0, 0.0, 1.0))
	visible = not out_now and not hidden_now
	if model == null or model.animation == null:
		return
	var clips := ["idle", "walk", "sprint", "crouch"]
	var want: String = clips[clampi(mode, 0, clips.size() - 1)]
	if model.animation.current_animation != want:
		model.animation.play(want, 0.2)
	model.animation.speed_scale = 1.0
