extends Node
# Choices in the town on a school day (school_morning.gd, school_evening.gd): a card for menus
# (the phone, a notice board, a stall's work) and a conversation with someone in the street, in the
# town's dialogue box (town_story.gd open_custom). Both hold the player still while open and
# return the index chosen:  var picked: int = await choices.card("Điện thoại", "...", ["A", "B"])
const Card := preload("res://scripts/day/day_card.gd")
const Person := preload("res://scripts/town/town_person.gd")
var world: Node3D
var view: Card

func setup(town: Node3D) -> void:
	world = town
	name = "TownChoices"
	view = Card.new()
	world.hud.add_child(view)
	view.setup()
	view.z_index = 40

func is_open() -> bool:
	return view.is_open() or world.story.talking_now()

func card(title: String, text: String, options: Array, note := "") -> int:
	world.player.enabled = false
	world.player.velocity = Vector3.ZERO
	view.open(title, text, options, note)
	var index: int = await view.chosen
	world.player.enabled = not world.ending
	return index

class Waiter:
	signal done(index: int)
	func pick(index: int) -> void:
		done.emit(index)

# `lines` are [who, text] said one after another, or [who, text, look] when someone else speaks (the
# portrait changes to them); the last one carries the `options`. Closed with Escape before a
# choice, it returns -1.
func talk(speaker: String, look: String, lines: Array, options: Array) -> int:
	var box: Control = world.story.open_custom(speaker, look)
	var showing := look
	# One waiter per talk, so a box closing late never answers the next talk.
	var waiter := Waiter.new()
	box.tree_exiting.connect(waiter.pick.bind(-1), CONNECT_ONE_SHOT)
	for i in range(lines.size() - 1):
		showing = _portrait(box, lines[i], showing)
		box.show_line(lines[i][0], lines[i][1], [{"text": "Tiếp", "action": waiter.pick.bind(0)}])
		if await waiter.done < 0:
			return -1
	var items := []
	for i in range(options.size()):
		items.append({"text": options[i], "action": waiter.pick.bind(i)})
	var last: Array = lines[-1]
	_portrait(box, last, showing)
	box.show_line(last[0], last[1], items)
	var index: int = await waiter.done
	if index >= 0:
		world.story.close()
	return index

# The portrait shows whoever says `line` when it names a look of its own.
func _portrait(box: Control, line: Array, showing: String) -> String:
	if line.size() < 3 or str(line[2]) == showing or box.actor == null:
		return showing
	var old: Node3D = box.actor
	var actor: Node3D = Person.new()
	actor.look = line[2]
	actor.motion = "talk"
	actor.height = 1.7
	old.get_parent().add_child(actor)
	actor.transform = old.transform
	old.queue_free()
	box.actor = actor
	return line[2]

# A line or two with nothing to choose.
func say(speaker: String, look: String, lines: Array) -> void:
	await talk(speaker, look, lines, ["Tiếp"])
