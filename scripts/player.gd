extends CharacterBody3D

const WALK_SPEED := 3.0
const RUN_SPEED := 5.2
const LOOK_SENSITIVITY := 0.0022
const MAX_STAMINA := 130.0
const FLASHLIGHT_DRAIN := 0.3375
const TORCH_ENERGY := 1.38
const CRANK_ENERGY := 1.035
const CRANK_DRAIN := 10.0
const CRANK_PUMP_MIN := 9
const CRANK_PUMP_MAX := 14
# The price of free light: every squeeze can be heard, so it cannot be spammed beside the guard.
const CRANK_NOISE := 9.0
const CRANK_LOW := 20.0
const GRAVITY := 18.0
const STAND_HEIGHT := 1.75
const STAND_EYE := 1.62
# Crouching (hold C) lowers the body for real: low cover hides the chest the
# guard looks for, and the capsule fits under things a standing one cannot.
const CROUCH_HEIGHT := 1.1
const CROUCH_EYE := 1.0
const CROUCH_SPEED := 1.5
const CROUCH_SIGHT := 0.7
const STAND_SIGHT := 1.2
# A low hop (~0.45 m at GRAVITY): clears low clutter but not desks or gates.
const JUMP_VELOCITY := 4.0
const JUMP_STAMINA := 12.0
# Stamina spent per second of sprinting: a full bar lasts about 6.8 s.
const SPRINT_DRAIN := 19.0
const LANDING_NOISE := 8.0
# Head motion at full sprint; walking and crouching scale it down by speed.
# The head dips on every footfall but sways sideways once per stride (left foot,
# right foot), rolling slightly with the sway.
const BOB_HEIGHT := 0.06
const BOB_SWAY := 0.035
const BOB_ROLL := 0.02
# Z / X lean the head out to the left or right: round a pillar, a doorway, a corner. The body
# stays behind cover; let go and the head comes back.
const LEAN_REACH := 0.6
const LEAN_ROLL := 0.17
const LEAN_SPEED := 5.0
signal damaged(amount: float)
signal died
var health := 100.0
var invulnerable_time := 0.0
var stamina := MAX_STAMINA
# Raised for Night 1 (world.HUNT_STAMINA); MAX_STAMINA elsewhere.
var max_stamina := MAX_STAMINA
# Caught on Night 1: no moving or using anything, but the head still turns.
var captive := false
# Vaulting a low window of the kiting course (kiting_course.gd).
const VAULT_SECONDS := 0.45
const VAULT_STAMINA := 6.0
const VAULT_NOISE := 10.0
var vault_time := 0.0
# Sprint + C: a slide that carries the run's speed low along the ground, for some breath.
const SLIDE_SECONDS := 0.75
const SLIDE_SPEED := 7.6
const SLIDE_STAMINA := 18.0
const SLIDE_FROM := 4.6
var slide_time := 0.0
var slide_dir := Vector3.ZERO
var was_running := false
# Fatigue, 0..1: while the guard is chasing, every second and every bit of breath won back make
# the next breath come back slower. Shaking him off, or being caught, clears it.
const FATIGUE_PER_SECOND := 1.0 / 80.0
const FATIGUE_PER_STAMINA := 1.0 / 450.0
const FATIGUE_GRIP := 0.85
const FATIGUE_SHAKEN := 4.0
var fatigue := 0.0
var unchased := 0.0
# Hold the right mouse button to look back over the shoulder while running on. The head turns
# like a real one: it eases out, sweeps, eases in (LOOK_BACK_SECONDS each way), the view dips and
# leans a little mid-turn, and the hands drop out of sight once the head is round.
const LOOK_BACK_SECONDS := 0.32
const LOOK_BACK_YAW := 2.75
const LOOK_BACK_SHIFT := -0.09
const LOOK_BACK_ROLL := 0.07
var look_back := 0.0
var look_back_eased := 0.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var enabled := true
var step_time := 0.0
var bob_amount := 0.0 # 0 standing still .. 1 at full sprint.
var door_target: Node3D
var hidden_spot: Node3D
var saved_flashlight := false
var startle := 0.0
var battery := 100.0
var fear := 0.0
var breath := 100.0
const BAG_SIZE := 6
const PHOTO_COST := 20.0
const BATTERY_RECHARGE := 50.0
const CHALK_CHARGE_SECONDS := 1.5
const CHALK_MAX_RANGE_MULTIPLIER := 5.0
const ITEM_NAMES := {"torch": "Đèn pin", "crank": "Đèn bấm tay", "camera": "Máy ảnh", "battery": "Pin", "medicine": "Sơ cứu", "chalk": "Phấn", "medal": "Huy chương mạ", "axe": "Cây rìu", "can": "Lon rỗng"}
# Held and let go to throw: a decoy where it lands (chalk on Night 1, empty cans on Night 2).
const THROWN := ["chalk", "can"]
var inventory: Array[String] = ["torch", "camera", "chalk", "chalk", "chalk", ""]
# Night 0: Peter photographs with his own phone; it works exactly like the camera (Night 1 keeps the camera).
var camera_is_phone := false
var selected_slot := 0
# A slot nothing but its own item goes into: Night 1 keeps one free for the axe. -1: none.
var reserved_slot := -1
# selected_slot while nothing is in hand (item put away with its number key).
const EMPTY_HANDS := -1
var chalk_charging := false
var chalk_charge_time := 0.0
var chalk_charge_source := ""
# Compatibility for the decoy systems; all chalk is physically in the six slots.
var chalk: int:
	get:
		return inventory.count("chalk")
	set(value):
		for i in range(BAG_SIZE):
			if inventory[i] == "chalk":
				inventory[i] = ""
		for i in range(clampi(value, 0, BAG_SIZE)):
			add_item("chalk")
var held_visual: Node3D
var holding_breath := false
var seized := false
var crank_charge := 100.0
var crank_on := false
var crank_kick := 0.0
var stamina_care := 1.0
var breath_exhausted := false
var sprint_exhausted := false
var noise_clock := 0.0
var breathing_clock := 0.0
var crouching := false
var crouch_blend := 0.0 # Eases the camera between standing (0) and crouched (1).
var lean := 0.0
var lean_offset := 0.0
var jump_held := false # Jump on the press only, not while Space stays down after a QTE.
var airborne_time := 0.0
# Right click toggles the viewfinder; the shutter only fires through it.
var camera_aiming := false
# How far the phone is zoomed in while aiming in Night 1 (the wheel); 1 is the eye's own view.
const PHONE_ZOOM_MAX := 4.0
var phone_zoom := 1.0
@onready var camera: Camera3D = $Camera3D
@onready var flashlight: SpotLight3D = $Camera3D/Flashlight

func _ready() -> void:
	collision_mask = 5
	$Collision.shape = $Collision.shape.duplicate()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	held_visual = preload("res://scripts/held_item.gd").new()
	held_visual.name = "HeldItem"
	held_visual.player = self
	camera.add_child(held_visual)
	flashlight.light_energy = TORCH_ENERGY

func selected_item() -> String:
	# inventory[-1] would quietly return the last slot.
	return "" if selected_slot == EMPTY_HANDS else inventory[selected_slot]

func item_name(kind: String) -> String:
	return "Điện thoại" if kind == "camera" and camera_is_phone else ITEM_NAMES[kind]

func add_item(kind: String) -> bool:
	if not ITEM_NAMES.has(kind):
		return false
	if kind in ["torch", "crank", "camera"] and inventory.has(kind):
		return false
	for slot in range(BAG_SIZE):
		if inventory[slot].is_empty() and slot != reserved_slot:
			inventory[slot] = kind
			return true
	return false

func select_slot(slot: int) -> void:
	if slot < EMPTY_HANDS or slot >= BAG_SIZE:
		return
	if slot != selected_slot:
		cancel_chalk_charge()
		flashlight.hide()
		saved_flashlight = false
		crank_on = false
		camera_aiming = false
	selected_slot = slot

# Number keys: pick a slot, or press the held slot's number again to put the
# item away. Only the keys toggle; select_slot() itself never puts things away,
# so F on an already-held torch still switches it on.
func press_slot(slot: int) -> void:
	if slot == selected_slot and not selected_item().is_empty():
		select_slot(EMPTY_HANDS)
	else:
		select_slot(slot)

func select_item(kind: String) -> bool:
	var slot := inventory.find(kind)
	if slot < 0:
		return false
	select_slot(slot)
	return true

func cycle_item(step: int) -> void:
	for offset in range(1, BAG_SIZE + 1):
		var slot := posmod(selected_slot + offset * step, BAG_SIZE)
		if not inventory[slot].is_empty():
			select_slot(slot)
			return

func can_use_item() -> bool:
	var world: Node3D = get_parent()
	return enabled and not seized and health > 0 and world.simulation_active() and not world.map_panel.visible and (world.journal == null or not world.journal.panel_visible()) and (world.progression == null or not world.progression.panel_visible() and not world.progression.controls_player())

func use_selected_item() -> bool:
	if not can_use_item():
		return false
	match selected_item():
		"torch":
			if is_hidden() or battery <= 0:
				return false
			flashlight.visible = not flashlight.visible
			get_parent().soundscape.cue("torch", -22)
			return true
		"crank":
			if is_hidden():
				return false
			crank_on = not crank_on
			flashlight.visible = crank_on and crank_charge > 0
			get_parent().soundscape.cue("torch", -22)
			return true
		"camera":
			return take_photo()
		"axe":
			# Only the cement chapter hands one out (scripts/cement/cement_wall.gd).
			var night: Node = get_parent().get("cement_night")
			if night == null or not night.wall.swing():
				return false
			night.cameras.axe_swung()
			return true
		"chalk", "can":
			return begin_chalk_charge("mouse")
		"battery":
			if battery >= 100:
				get_parent().notify("Pin đang đầy")
				return false
			battery = minf(100, battery + BATTERY_RECHARGE)
		"medicine":
			if health >= 100:
				get_parent().notify("Chưa cần sơ cứu")
				return false
			health = minf(100, health + 30)
		_:
			return false
	inventory[selected_slot] = ""
	get_parent().soundscape.cue("pickup", -22)
	return true

func pump_crank() -> bool:
	if not can_use_item() or selected_item() != "crank" or is_hidden():
		return false
	crank_charge = minf(100.0, crank_charge + randi_range(CRANK_PUMP_MIN, CRANK_PUMP_MAX))
	crank_kick = 1.0
	if crank_on:
		flashlight.show()
	get_parent().soundscape.at("crank", global_position, -14)
	get_parent().emit_noise(global_position, CRANK_NOISE, "crank")
	return true

func take_photo() -> bool:
	if not can_use_item() or selected_item() != "camera" or is_hidden():
		return false
	# The phone has a battery of its own: the torch running flat must not block the night's sheet.
	var sheet: bool = _phone_night() and get_parent().cement_night.torn.in_frame()
	if battery < PHOTO_COST and not sheet:
		get_parent().notify(item_name("camera") + " cần 20% pin")
		return false
	if not get_parent().camera_flash.trigger():
		return false
	if sheet:
		get_parent().cement_night.torn.phone_photo()
	else:
		battery -= PHOTO_COST
	flashlight.hide()
	if get_parent().get("progression") != null:
		get_parent().progression.photo_taken()
	return true

func _phone_night() -> bool:
	return camera_is_phone and get_parent().get("cement_night") != null

func _zooming() -> bool:
	return camera_aiming and selected_item() == "camera" and _phone_night()

func drop_selected_item() -> bool:
	if not can_use_item() or is_hidden() or selected_item().is_empty() or selected_item() in ["axe", "can"] or selected_item() == "camera" and camera_is_phone:
		return false
	# A floor ray keeps dropped items reachable and out of walls/closed doors.
	var forward := -global_basis.z
	var head := global_position + Vector3(0, 1.2, 0)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(head, head + forward * 0.8, 5)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var offset := forward * 0.65 if hit.is_empty() else Vector3.ZERO
	query.from = head + offset
	query.to = global_position + offset - Vector3.UP * 1.3
	hit = space.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < 0.65:
		return false
	var item: Node3D = preload("res://scripts/survival_item.gd").new()
	item.world = get_parent()
	item.kind = selected_item()
	item.dropped = true
	item.position = hit.position + Vector3.UP * 0.16
	get_parent().survival.add_child(item)
	inventory[selected_slot] = ""
	cancel_chalk_charge()
	flashlight.hide()
	saved_flashlight = false
	get_parent().soundscape.cue("paper", -24)
	return true

# Things E picks up into the hand, as opposed to doors, hiding spots or people:
# only these play the grab.
func is_pickup(target: Node3D) -> bool:
	var script: Script = target.get_script()
	if script == preload("res://scripts/survival_item.gd"):
		return target.kind != "gate"
	if script == preload("res://scripts/night_story_interactable.gd"):
		return true
	return false

func get_interaction_target() -> Node3D:
	if get_parent().get("progression") != null and get_parent().progression.controls_player():
		return null
	if get_parent().get("progression") != null and get_parent().progression.panel_visible():
		return null
	if not enabled:
		return null
	if is_hidden():
		return hidden_spot
	var origin := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * 2.6, 29)
	query.collide_with_areas = true
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var parent: Node = hit.collider.get_parent()
		if parent.has_method("interact"):
			return parent as Node3D
	return null

func get_door_target() -> Node3D:
	var target := get_interaction_target()
	return target if target != null and target.has_method("request_toggle") else null

func _unhandled_input(event: InputEvent) -> void:
	if get_parent().get("survival") == null:
		return
	if get_parent().get("progression") != null and get_parent().progression.controls_player():
		return
	if get_parent().survival.opening.playing or get_parent().journal != null and get_parent().journal.panel_visible() or get_parent().progression != null and get_parent().progression.panel_visible():
		cancel_chalk_charge()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		release_chalk_charge("mouse")
		return
	if event is InputEventKey and event.keycode == KEY_G and not event.pressed:
		release_chalk_charge("key")
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and enabled and (not seized or captive):
		var turn := LOOK_SENSITIVITY / (phone_zoom if _zooming() else 1.0)
		rotation.y -= event.relative.x * turn
		if is_hidden():
			var forward: float = hidden_spot.rotation.y + PI
			rotation.y = forward + clampf(wrapf(rotation.y - forward, -PI, PI), -0.65, 0.65)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * turn, -1.35, 1.35)
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and can_use_item():
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not held_visual.fire_finger_gun() and (selected_item() != "camera" or camera_aiming and held_visual.camera_raised()):
				use_selected_item()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# With the camera in hand it raises the viewfinder; otherwise holding it turns the
			# head back (_process).
			if selected_item() == "camera":
				camera_aiming = not camera_aiming and not is_hidden()
				phone_zoom = 1.0
			else:
				pump_crank()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _zooming():
			phone_zoom = clampf(phone_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.15), 1.0, PHONE_ZOOM_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_item(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_item(1)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cancel_chalk_charge()
		if can_use_item() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if event.keycode == KEY_1 and event.ctrl_pressed and not is_hidden():
				held_visual.toggle_finger_gun()
			elif event.keycode >= KEY_1 and event.keycode <= KEY_6:
				press_slot(event.keycode - KEY_1)
			if event.keycode == KEY_F and not is_hidden():
				if select_item("torch") or select_item("crank"):
					use_selected_item()
			if event.keycode == KEY_G:
				if select_item("chalk"):
					begin_chalk_charge("key")
			if event.keycode == KEY_Q:
				drop_selected_item()
		if event.keycode == KEY_E and not seized and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if not get_parent().simulation_active():
				return
			if is_hidden():
				end_hide()
				return
			var target := get_interaction_target()
			if target != null:
				var pickup := is_pickup(target)
				if target.interact(self) and pickup:
					held_visual.grab_with_right_hand()

func _physics_process(delta: float) -> void:
	tick_chalk_charge(delta)
	if not get_parent().simulation_active():
		velocity = Vector3.ZERO
		return
	invulnerable_time = maxf(0.0, invulnerable_time - delta)
	if get_parent().progression != null and get_parent().progression.controls_player():
		# Scripted runs drive the camera and expect a standing capsule.
		lean = 0.0
		lean_offset = 0.0
		if crouching:
			set_crouching(false, true)
		get_parent().progression.tick_player(delta)
		return
	if seized:
		velocity = Vector3.ZERO
		return
	# A vault, once started, always finishes: never left astride the sill.
	if vault_time > 0.0:
		_tick_vault(delta)
		return
	if health <= 0.0 or not enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		velocity = Vector3.ZERO
		return
	if is_hidden():
		velocity = Vector3.ZERO
		stamina = minf(max_stamina, stamina + 12 * delta * recovery())
		return
	var direction := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var moving := direction.length() > 0.0
	var quiet := Input.is_physical_key_pressed(KEY_CTRL)
	var wants_crouch := Input.is_physical_key_pressed(KEY_C)
	if slide_time > 0.0:
		_tick_slide(delta)
		return
	if wants_crouch and not crouching and was_running and is_on_floor() and stamina >= SLIDE_STAMINA and Vector2(velocity.x, velocity.z).length() > SLIDE_FROM:
		_start_slide()
		return
	if wants_crouch != crouching and is_on_floor():
		set_crouching(wants_crouch)
	if stamina <= 1:
		sprint_exhausted = true
	if stamina > 22:
		sprint_exhausted = false
	var running := Input.is_physical_key_pressed(KEY_SHIFT) and moving and not quiet and not crouching and not sprint_exhausted
	var regained := 0.0 if running else minf(15.0 * (1 - fear * 0.005) * recovery() * delta, max_stamina - stamina)
	stamina = clampf(stamina + (-SPRINT_DRAIN * stamina_care * delta if running else regained), 0.0, max_stamina)
	_tick_fatigue(delta, regained)
	was_running = running
	var target := transform.basis * Vector3(direction.x, 0, direction.y).normalized()
	_tick_lean(delta)
	var speed := CROUCH_SPEED if crouching else (1.35 if quiet else (RUN_SPEED if running else WALK_SPEED))
	if absf(lean) > 0.2: speed = minf(speed, CROUCH_SPEED)
	speed *= test_speed_multiplier()
	velocity.x = move_toward(velocity.x, target.x * speed, delta * 18.0)
	velocity.z = move_toward(velocity.z, target.z * speed, delta * 18.0)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	var jump_pressed := Input.is_physical_key_pressed(KEY_SPACE)
	# Space holds the breath while the guard searches the stalls, so it must not jump too.
	var breath_beat: bool = get_parent().get("progression") != null and get_parent().progression.guard_part != null and get_parent().progression.guard_part.blocks_jump()
	if jump_pressed and not jump_held and is_on_floor() and not crouching and not breath_beat and _try_vault():
		jump_held = true
		return
	if jump_pressed and not jump_held and is_on_floor() and not crouching and stamina >= JUMP_STAMINA and not breath_beat:
		velocity.y = JUMP_VELOCITY
		stamina -= JUMP_STAMINA
	jump_held = jump_pressed
	move_and_slide()
	if is_on_floor():
		# A real landing (not a stair step) is heard like a short sprint.
		if airborne_time > 0.2:
			get_parent().emit_noise(global_position, LANDING_NOISE, "steps")
			get_parent().soundscape.at("footstep", global_position, -20)
		airborne_time = 0.0
	else:
		airborne_time += delta
	noise_clock -= delta
	if moving and noise_clock <= 0:
		noise_clock = 0.28 if running else 0.5
		get_parent().emit_noise(global_position, movement_noise(running, quiet or crouching), "steps")
		if is_on_floor():
			get_parent().soundscape.at("footstep", global_position, -30 if quiet or crouching else (-18 if running else -25))
	step_time += delta * (10.0 if running else 6.0) if moving else 0.0
	crouch_blend = move_toward(crouch_blend, 1.0 if crouching else 0.0, delta * 6.0)
	# Follow actual ground speed so the bob fades in and out instead of snapping,
	# and stops in the air or when pressed against a wall.
	var bob_target := clampf(Vector2(velocity.x, velocity.z).length() / RUN_SPEED, 0.0, 1.0) if is_on_floor() else 0.0
	bob_amount = move_toward(bob_amount, bob_target, delta * 4.0)
	camera.position.y = lerpf(STAND_EYE, CROUCH_EYE, crouch_blend) - absf(sin(step_time)) * BOB_HEIGHT * bob_amount
	startle = maxf(0, startle - delta * 1.7)
	camera.position.x = sin(startle * 51) * startle * 0.015 + sin(step_time) * BOB_SWAY * bob_amount + lean_offset + LOOK_BACK_SHIFT * look_back_eased
	camera.rotation.z = -sin(step_time) * BOB_ROLL * bob_amount - lean * LEAN_ROLL + sin(look_back_eased * PI) * LOOK_BACK_ROLL
	camera.fov = lerpf(camera.fov, ((79.0 if running else 73.0) + startle * 4) / (phone_zoom if _zooming() else 1.0), delta * (12.0 if _zooming() else 5.0))

func recovery() -> float:
	return 1.0 - fatigue * FATIGUE_GRIP

func _being_chased() -> bool:
	var hunt = get_parent().get("hunt")
	var hunter = hunt.hunter if hunt != null else null
	return hunter != null and hunter.target == self and hunter.state in [hunter.State.CHASE, hunter.State.STRIKE]

func _tick_fatigue(delta: float, regained: float) -> void:
	# Fatigue was there to end the rings run round the yards; a night on the game server has none.
	if get_parent().get("online_play") != null:
		return
	if _being_chased():
		unchased = 0.0
		fatigue = minf(1.0, fatigue + delta * FATIGUE_PER_SECOND + regained * FATIGUE_PER_STAMINA)
	else:
		unchased += delta
		if unchased > FATIGUE_SHAKEN:
			fatigue = maxf(0.0, fatigue - delta * 0.5)

func _start_slide() -> void:
	slide_dir = Vector3(velocity.x, 0, velocity.z).normalized()
	slide_time = SLIDE_SECONDS
	stamina -= SLIDE_STAMINA
	set_crouching(true, true)
	crouch_blend = 0.6
	get_parent().emit_noise(global_position, 9.0, "slide")
	get_parent().soundscape.at("footstep", global_position, -16)

func _tick_slide(delta: float) -> void:
	slide_time = maxf(0.0, slide_time - delta)
	var t := 1.0 - slide_time / SLIDE_SECONDS
	var speed := lerpf(SLIDE_SPEED, CROUCH_SPEED, t * t)
	velocity.x = slide_dir.x * speed
	velocity.z = slide_dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	# Boards across a low gap: a slide smashes through them, at a cost. Too weak to take it,
	# the slide just stops against them.
	var course := preload("res://scripts/kiting_course.gd")
	var boarded: Node3D = course.boarded_ahead(get_parent(), global_position, slide_dir, 0.7)
	if boarded != null:
		if health > course.BREAK_COST:
			get_parent().kiting.unboard(boarded)
			invulnerable_time = 0.0
			take_damage(course.BREAK_COST)
			get_parent().notify("Phá ván · mất 25% sức khỏe")
		else:
			slide_time = 0.0
			get_parent().notify("Không đủ sức phá ván · Giữ E để gỡ")
	move_and_slide()
	# A wall ends it early.
	if Vector2(velocity.x, velocity.z).length() < speed * 0.4:
		slide_time = 0.0
	crouch_blend = move_toward(crouch_blend, 1.0, delta * 8.0)
	camera.position.y = lerpf(STAND_EYE, CROUCH_EYE, crouch_blend) - 0.12
	camera.rotation.z = lerpf(camera.rotation.z, 0.07, delta * 10.0)
	camera.fov = lerpf(camera.fov, 84.0, delta * 8.0)
	if slide_time <= 0.0:
		was_running = false
		camera.rotation.z = 0.0

# SPACE at a low window: over it in one quick move, louder than a footstep. The guard takes
# three times as long over the same sill.
func _try_vault() -> bool:
	var course := preload("res://scripts/kiting_course.gd")
	var window: Node3D = course.vault_near(get_parent(), global_position, 1.4)
	if window == null or stamina < VAULT_STAMINA:
		return false
	var across: Vector3 = course.far_side(window, global_position) - global_position
	across.y = 0.0
	if across.length() < 0.2 or (-global_basis.z).dot(across.normalized()) < 0.2:
		return false
	vault_from = global_position
	vault_to = global_position + across
	vault_time = VAULT_SECONDS
	stamina -= VAULT_STAMINA
	lean = 0.0
	lean_offset = 0.0
	get_parent().emit_noise(global_position, VAULT_NOISE, "vault")
	get_parent().soundscape.at("footstep", global_position, -14)
	return true

# 0.2 s into a climb the guard can no longer grab them.
const GRAB_WINDOW := 0.2
func past_grab() -> bool:
	return vault_time > 0.0 and VAULT_SECONDS - vault_time > GRAB_WINDOW

func _tick_vault(delta: float) -> void:
	vault_time = maxf(0.0, vault_time - delta)
	var t := 1.0 - vault_time / VAULT_SECONDS
	global_position = vault_from.lerp(vault_to, smoothstep(0.0, 1.0, t)) + Vector3.UP * sin(t * PI) * 0.95
	velocity = Vector3.ZERO
	camera.rotation.z = sin(t * PI) * 0.06
	camera.position.y = STAND_EYE - sin(t * PI) * 0.25
	if vault_time <= 0.0:
		var forward := (vault_to - vault_from).normalized()
		velocity = forward * RUN_SPEED * 0.8
		camera.rotation.z = 0.0

func _process(delta: float) -> void:
	var parent := get_parent()
	var wants: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and selected_item() != "camera" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and enabled and health > 0 and not is_hidden() and not (parent.get("progression") != null and parent.progression.controls_player())
	look_back = move_toward(look_back, 1.0 if wants else 0.0, delta / LOOK_BACK_SECONDS)
	_pose_look_back()

# Ease in and out, like a neck: slow to start, quick through the middle, slow to settle.
# Only while the head is round (or coming back) does it own the camera's yaw: cutscenes
# aim the camera themselves the rest of the time.
func _pose_look_back() -> void:
	var was := look_back_eased
	look_back_eased = smoothstep(0.0, 1.0, look_back)
	if look_back_eased > 0.0 or was > 0.0:
		camera.rotation.y = LOOK_BACK_YAW * look_back_eased

# Crouch or stand. Standing up needs headroom unless `force` (scripted moves).
func set_crouching(value: bool, force := false) -> bool:
	if not value and not force and not can_fit(global_position, STAND_HEIGHT):
		return false
	crouching = value
	var height := CROUCH_HEIGHT if value else STAND_HEIGHT
	$Collision.shape.height = height
	$Collision.position.y = height * 0.5 + 0.025
	if force:
		crouch_blend = 1.0 if value else 0.0
	return true

# Where the guard looks to see the player: the chest, lower while crouched. Leaning out round
# cover, only the head shows, so that is what has to be seen.
func sight_point() -> Vector3:
	if absf(lean_offset) > 0.15:
		return camera.global_position - Vector3.UP * 0.08
	return global_position + Vector3.UP * (CROUCH_SIGHT if crouching else STAND_SIGHT)

func _tick_lean(delta: float) -> void:
	var wanted := 0.0
	if is_on_floor() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		wanted = float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
	lean = move_toward(lean, wanted, delta * LEAN_SPEED)
	var reach := LEAN_REACH
	if absf(lean) > 0.01:
		# Never put the head through a wall.
		var from := global_position + Vector3.UP * (camera.position.y - 0.05)
		var query := PhysicsRayQueryParameters3D.create(from, from + global_basis.x * signf(lean) * (LEAN_REACH + 0.25), 1)
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty(): reach = maxf(0.0, from.distance_to(hit.position) - 0.25)
	lean_offset = move_toward(lean_offset, lean * reach, delta * 3.0)

func is_hidden() -> bool:
	return is_instance_valid(hidden_spot)

func movement_noise(running: bool, quiet: bool) -> float:
	return 2.0 if quiet else (18.0 if running else 6.0)

func tick_survival(delta: float, wants_hold: bool, by_mic := false) -> void:
	crank_kick = maxf(0.0, crank_kick - delta * 6.0)
	if selected_item() == "crank":
		_tick_crank(delta)
	elif flashlight.visible and not get_parent().progression.runner.active:
		flashlight.light_energy = TORCH_ENERGY
		battery = maxf(0, battery - delta * FLASHLIGHT_DRAIN)
		if battery <= 0:
			flashlight.hide()
			get_parent().notify("Đèn pin hết pin. Tìm pin dự phòng; tường và chỗ nấp vẫn nhìn được bằng ánh trăng.")
	if by_mic:
		# Silence into the mic can be kept as long as the player likes; a real sound is heard.
		breath = 100.0
		breath_exhausted = false
		holding_breath = wants_hold
		breathing_clock -= delta
		if not holding_breath and breathing_clock <= 0:
			breathing_clock = 0.75
			get_parent().emit_noise(global_position, lerpf(5.0, 14.0, GameShell.mic.excess()), "breath")
		return
	if breath > 40:
		breath_exhausted = false
	holding_breath = is_hidden() and wants_hold and not breath_exhausted
	breath = clampf(breath + (-24.0 if holding_breath else 17.0) * delta, 0, 100)
	breathing_clock -= delta
	if holding_breath and breath <= 0:
		breath_exhausted = true
		holding_breath = false
		get_parent().emit_noise(global_position, 13, "cough")
		get_parent().survival.warn("Hết hơi · ho có thể lộ chỗ nấp. Thả SPACE để hồi hơi.", 3)
	elif is_hidden() and not holding_breath and fear > 35 and breathing_clock <= 0:
		breathing_clock = 1.25
		get_parent().emit_noise(global_position, 5 + fear * 0.045, "breath")

func _tick_crank(delta: float) -> void:
	if not flashlight.visible:
		return
	crank_charge = maxf(0.0, crank_charge - delta * CRANK_DRAIN)
	# A dying dynamo browns out before it quits, which is the cue to squeeze again.
	var strength := 1.0 if crank_charge >= CRANK_LOW else lerpf(0.35, 1.0, crank_charge / CRANK_LOW) * randf_range(0.8, 1.0)
	flashlight.light_energy = CRANK_ENERGY * strength
	if crank_charge <= 0.0:
		flashlight.hide()

func chalk_charge_fraction() -> float:
	return clampf(chalk_charge_time / CHALK_CHARGE_SECONDS, 0, 1)

func cancel_chalk_charge() -> void:
	chalk_charging = false
	chalk_charge_time = 0
	chalk_charge_source = ""

func begin_chalk_charge(source: String) -> bool:
	if get_parent().progression != null and get_parent().progression.tutorial_active():
		return false
	if chalk_charging or not selected_item() in THROWN or not can_use_item() or is_hidden() or not throwing_allowed():
		return false
	chalk_charging = true
	chalk_charge_source = source
	chalk_charge_time = 0
	return true

func tick_chalk_charge(delta: float) -> void:
	if not chalk_charging:
		return
	if not selected_item() in THROWN or not can_use_item() or is_hidden() or not throwing_allowed():
		cancel_chalk_charge()
		return
	chalk_charge_time = minf(CHALK_CHARGE_SECONDS, chalk_charge_time + delta)

func release_chalk_charge(source: String) -> bool:
	if not chalk_charging or source != chalk_charge_source:
		return false
	var charge := chalk_charge_fraction()
	cancel_chalk_charge()
	return throw_chalk(charge)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_chalk_charge()

func throw_chalk(charge := 0.0) -> bool:
	if get_parent().progression != null and get_parent().progression.tutorial_active():
		return false
	var kind: String = selected_item() if selected_item() in THROWN else "chalk"
	if not inventory.has(kind) or is_hidden() or not throwing_allowed() or not can_use_item():
		return false
	var decoy: CharacterBody3D = preload("res://scripts/chalk_decoy.gd").new()
	decoy.world = get_parent()
	decoy.kind = kind
	# Start at the camera; continuous motion resolves the first wall impact.
	decoy.position = camera.global_position
	var initial := -camera.global_basis.z * 10 + Vector3.UP * 2
	var multiplier := lerpf(1, CHALK_MAX_RANGE_MULTIPLIER, clampf(charge, 0, 1))
	# Keep the vertical arc/airtime at a given aim; horizontal reach grows up to 5x.
	decoy.velocity = Vector3(initial.x * multiplier, initial.y, initial.z * multiplier)
	get_parent().survival.add_child(decoy)
	var slot := selected_slot if selected_item() == kind else inventory.find(kind)
	inventory[slot] = ""
	cancel_chalk_charge()
	return true

# Night 1's hunt, and Night 2 (cement chapter) for its empty cans.
func throwing_allowed() -> bool:
	return get_parent().night_hunt() or get_parent().get("cement_night") != null

func reset_survival() -> void:
	cancel_chalk_charge()
	if is_hidden():
		hidden_spot.release()
		hidden_spot = null
	global_position = Vector3(0, 0.05, 64)
	rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	camera.position = Vector3(0, 1.62, 0)
	camera.fov = 73
	startle = 0
	set_crouching(false, true)
	jump_held = false
	airborne_time = 0.0
	bob_amount = 0.0
	velocity = Vector3.ZERO
	recover()
	max_stamina = MAX_STAMINA
	stamina = MAX_STAMINA
	look_back = 0.0
	fatigue = 0.0
	slide_time = 0.0
	captive = false
	vault_time = 0.0
	battery = 100
	crank_charge = 100.0
	crank_on = false
	flashlight.light_energy = TORCH_ENERGY
	fear = 0
	breath = 100
	inventory.assign(["torch", "camera", "chalk", "chalk", "chalk", ""])
	camera_is_phone = false
	reserved_slot = -1
	seized = false
	selected_slot = 0
	saved_flashlight = false
	camera_aiming = false
	get_parent().camera_flash.reset()
	breath_exhausted = false
	sprint_exhausted = false
	holding_breath = false
	breathing_clock = 0
	noise_clock = 0
	flashlight.show()
	invulnerable_time = 3

func can_fit(feet: Vector3, height := 1.75) -> bool:
	var capsule: CapsuleShape3D = $Collision.shape.duplicate()
	capsule.height = height - 0.04
	capsule.radius = 0.265
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 7
	query.exclude = [get_rid()]
	query.transform = Transform3D(Basis(), feet + Vector3(0, 0.36 if height < 1 else 0.9, 0))
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func begin_hide(spot: Node3D) -> void:
	cancel_chalk_charge()
	lean = 0.0
	lean_offset = 0.0
	hidden_spot = spot
	camera_aiming = false
	# The spot sets its own capsule and eye height; leave the hiding place standing.
	crouching = false
	crouch_blend = 0.0
	bob_amount = 0.0
	saved_flashlight = flashlight.visible
	flashlight.hide()
	global_position = spot.hide_position()
	rotation.y = spot.rotation.y + PI
	camera.rotation = Vector3.ZERO
	camera.position = Vector3(0, spot.eye_height(), 0)
	camera.fov = 66
	$Collision.shape.height = spot.body_height()
	$Collision.position.y = 0.36 if spot.body_height() < 1.0 else 0.9
	velocity = Vector3.ZERO
	get_parent().soundscape.cue("paper", -26)

func end_hide() -> bool:
	if not is_hidden():
		return false
	for candidate in hidden_spot.exit_candidates():
		if not can_fit(candidate):
			continue
		global_position = candidate
		$Collision.shape.height = 1.75
		$Collision.position.y = 0.9
		camera.position = Vector3(0, 1.62, 0)
		camera.fov = 73
		flashlight.visible = saved_flashlight and (battery > 0 and selected_item() == "torch" or crank_charge > 0 and selected_item() == "crank")
		hidden_spot.release()
		hidden_spot = null
		velocity = Vector3.ZERO
		return true
	get_parent().notify("Lối ra đang bị chắn. Chờ một chút rồi nhấn E.")
	return false

func take_damage(amount: float, _attacker: CharacterBody3D = null) -> bool:
	if test_invincible() or health <= 0 or invulnerable_time > 0:
		return false
	health = maxf(0, health - amount)
	invulnerable_time = 0.75
	damaged.emit(amount)
	if health <= 0:
		cancel_chalk_charge()
		enabled = false
		velocity = Vector3.ZERO
		died.emit()
	return true

func recover() -> void:
	health = 100.0
	invulnerable_time = 0.0
	enabled = true

func test_invincible() -> bool:
	var cheats: Node = get_parent().get("test_cheats")
	return cheats != null and cheats.enabled

func test_speed_multiplier() -> float:
	return 3.0 if test_invincible() else 1.0
