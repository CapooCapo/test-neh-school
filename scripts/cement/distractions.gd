extends Node3D
# Two bookshelves in the ground-floor halls: pushed over, whoever is near enough comes to look.
# It tells a guard nothing about the player. What has been pushed is in the night's `state`.
const Item := preload("res://scripts/cement/cement_item.gd")
const SHELF := preload("res://assets/polyhaven_kiting/wooden_bookshelf_worn/wooden_bookshelf_worn_1k.gltf")
const SHELVES := {"hall_a": Vector3(10.0, 0.0, 6.44), "hall_b": Vector3(10.0, 0.0, -41.56)}
const SHELF_SIZE := Vector3(1.37, 2.06, 0.58)
const SHELF_NOISE := 30.0
const FALL_SECONDS := 0.45
var night: Node
var world: Node3D
# Shelf id -> {item, pivot, crash}.
var shelves := {}

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "Distractions"
	for id in SHELVES:
		_build_shelf(id)

# Back in line with the night's state, at the start and after a restore.
func reset(state: Dictionary) -> void:
	for id in shelves:
		var down: bool = state.shelves.has(id)
		_pose_shelf(PI / 2 if down else 0.0, id)
		shelves[id].item.set_available(not down)

# --- The shelves ---

# It goes over along the wall, away from whoever pushes: the hall stays open.
func _push_shelf(id: String) -> void:
	if night.state.shelves.has(id):
		return
	night.state.shelves.append(id)
	shelves[id].item.set_available(false)
	var away := -1.0 if world.player.global_position.x > SHELVES[id].x else 1.0
	var tween := create_tween()
	tween.tween_method(_pose_shelf.bind(id), 0.0, away * PI / 2, FALL_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		shelves[id].crash.play()
		world.emit_noise(SHELVES[id] + Vector3.UP * 0.5, SHELF_NOISE, "shelf"))

# Tipped by `angle` over its lower corner, to +x when positive.
func _pose_shelf(angle: float, id: String) -> void:
	var corner := Vector3(signf(angle) * SHELF_SIZE.x * 0.5, 0, 0)
	var turn := Basis(Vector3.BACK, -angle)
	shelves[id].pivot.transform = Transform3D(turn, SHELVES[id] + corner - turn * corner)

# --- Building ---

func _item(title: String, at: Vector3, size: Vector3, use: Callable) -> Node3D:
	var item := Item.new()
	item.name = title
	item.size = size
	item.position = at
	item.on_use = use
	world.add_child(item)
	return item

func _build_shelf(id: String) -> void:
	var pivot := Node3D.new()
	pivot.name = "PushShelf_" + id
	world.add_child(pivot)
	pivot.add_child(SHELF.instantiate())
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SHELF_SIZE
	shape.shape = box
	body.position.y = SHELF_SIZE.y * 0.5
	body.add_child(shape)
	pivot.add_child(body)
	var crash := AudioStreamPlayer3D.new()
	crash.stream = preload("res://assets/audio/floor_thud.wav")
	crash.unit_size = 10.0
	crash.max_distance = 60.0
	crash.position.y = 0.5
	pivot.add_child(crash)
	var item := _item("PushShelfUse_" + id, SHELVES[id] + Vector3(0, 1.1, 0.1), Vector3(SHELF_SIZE.x, 1.6, 0.7), _push_shelf.bind(id))
	item.prompt = "E / Xô đổ kệ"
	shelves[id] = {"item": item, "pivot": pivot, "crash": crash}
