extends CanvasLayer
# The loading screen between the town and the school (and back), drawn as game_shell.gd draws
# its own: the scene is loaded on a thread while the percentage rises, then swapped in; the
# screen stays until the new scene has had time to build itself (the school day furnishes its
# rooms and fills its classes in its first frames), then fades. It hangs off the tree's root, so it outlives the scene that asked for it.
#   LoadingScreen.go(get_tree(), "res://scenes/school_runtime.tscn", "Đang tới trường")
const SETTLE_SECONDS := 1.2
var path := ""
var title := ""
var percent: Label
var heading: Label
var stage := 0
var shown_progress := 0.0
var clock := 0.0
var root_box: Control
var frames_since := 0

static func go(tree: SceneTree, scene_path: String, words := "Đang tải") -> Node:
	var screen: Node = load("res://scripts/day/loading_screen.gd").new()
	screen.path = scene_path
	screen.title = words
	tree.root.add_child(screen)
	return screen

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The game's own loading look (game_shell.gd): black, the title and the percentage in cream.
	root_box = ColorRect.new()
	(root_box as ColorRect).color = Color.BLACK
	root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box.mouse_filter = Control.MOUSE_FILTER_STOP
	root_box.modulate.a = 0.0
	add_child(root_box)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)
	heading = _title(title + "...", 56)
	column.add_child(heading)
	percent = _title("0%", 36)
	column.add_child(percent)
	var tween := create_tween()
	tween.tween_property(root_box, "modulate:a", 1.0, 0.25)
	await tween.finished
	ResourceLoader.load_threaded_request(path)
	stage = 1

func _process(delta: float) -> void:
	clock += delta
	match stage:
		1:
			var progress := []
			var status := ResourceLoader.load_threaded_get_status(path, progress)
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				stage = 9
				get_tree().change_scene_to_file(path)
				_finish()
				return
			var target: float = 0.85 * (progress[0] if not progress.is_empty() else 0.0)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				var packed: PackedScene = ResourceLoader.load_threaded_get(path)
				stage = 2
				clock = 0.0
				frames_since = 0
				get_tree().change_scene_to_packed(packed)
			_show(target)
		2:
			# The new scene builds itself in its first frames; the bar runs on to full meanwhile.
			# Its first frames can be long ones: time alone could run out before it has drawn.
			frames_since += 1
			clock = minf(clock, frames_since * 0.05)
			_show(0.85 + 0.15 * clampf(clock / SETTLE_SECONDS, 0.0, 1.0))
			if clock >= SETTLE_SECONDS and frames_since >= 20:
				stage = 3
				_finish()

func _show(target: float) -> void:
	shown_progress = maxf(shown_progress, lerpf(shown_progress, target, 0.25))
	percent.text = "%d%%" % roundi(shown_progress * 100.0)

# Same cream lettering as game_shell.gd's loading screen.
func _title(content: String, size_px: int) -> Label:
	var label := Label.new()
	label.text = content
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", Color(0.98, 0.95, 0.86))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	preload("res://scripts/horror_type.gd").title(label)
	return label

func _finish() -> void:
	var tween := create_tween()
	tween.tween_property(root_box, "modulate:a", 0.0, 0.5)
	await tween.finished
	queue_free()
