extends Node
# Keeps the game linked to the local web stack; the game plays the same without it.
const SESSION_FILE := ".config/neh-school/hub.json"
const RETRY_SECONDS := 2.0
const SYNC_SECONDS := 0.5
var world: Node3D
var socket: WebSocketPeer
var linked := false
var last_state := ""
var clock := 0.0
var bang: AudioStreamPlayer
# Whether a phone is paired with the hub over the LAN channel (hub/web/phone.js).
var phone_paired := false
# The web store's questions (store-nehschool.com/skins), answered with the cloud shop.
var store: Node

func _ready() -> void:
	# NEH_STORE_DEMO=1 (store_demo_cloud.gd): pretend orders get boxes of their own, never mixed
	# with the player's real deliveries.
	if preload("res://scripts/online/store_demo_cloud.gd").wanted():
		preload("res://scripts/online/store_deliveries.gd").path = "user://store_deliveries_demo.cfg"
		preload("res://scripts/online/skins.gd").worn_path = "user://worn_skin_demo.cfg"
	# The courier with what was bought on the web store, in the house and the town.
	var where: String = preload("res://scripts/online/store_delivery.gd").mode_of(world)
	if where != "":
		var delivery: Node = preload("res://scripts/online/store_delivery.gd").new()
		add_child(delivery)
		delivery.setup(world, where)
	bang = AudioStreamPlayer.new()
	bang.stream = load("res://assets/audio/door_bang.wav")
	add_child(bang)
	set_process(not OS.get_cmdline_args().has("--script"))

func _process(delta: float) -> void:
	clock -= delta
	if socket == null:
		if clock <= 0.0:
			clock = RETRY_SECONDS
			_connect()
		return
	socket.poll()
	match socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not linked:
				linked = true
				last_state = ""
			while socket.get_available_packet_count() > 0:
				_receive(socket.get_packet().get_string_from_utf8())
			if clock <= 0.0:
				clock = SYNC_SECONDS
				_send_state()
		WebSocketPeer.STATE_CLOSED:
			socket = null
			linked = false
			phone_paired = false
			clock = RETRY_SECONDS

func _connect() -> void:
	var path := OS.get_environment("NEH_HUB_SESSION")
	if path.is_empty():
		var home := OS.get_environment("USERPROFILE") if OS.has_feature("windows") else OS.get_environment("HOME")
		path = home.path_join(SESSION_FILE)
	if not FileAccess.file_exists(path):
		return
	var session = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not session is Dictionary or not session.has("port") or not session.has("token"):
		return
	var peer := WebSocketPeer.new()
	peer.outbound_buffer_size = 1 << 20
	if peer.connect_to_url("ws://127.0.0.1:%d/game?token=%s" % [int(session.port), session.token]) == OK:
		socket = peer

func _send_state() -> void:
	var state := JSON.stringify(_story_state())
	if state == last_state:
		return
	last_state = state
	socket.send_text(state)

func _story_state() -> Dictionary:
	if world.has_method("hub_state"):
		return {"type": "state"}.merged(world.hub_state())
	var story: Node3D = world.progression
	return {"type": "state", "evidence": story.evidence.keys(), "stage": story.Stage.keys()[story.stage]}

func _receive(text: String) -> void:
	var message = JSON.parse_string(text)
	if not message is Dictionary:
		return
	if message.get("type") == "door_bang":
		bang.play()
		if world.get("progression") != null:
			world.progression.fear.beat()
	if message.get("type") == "phone":
		phone_paired = message.get("on") == true
	if str(message.get("type", "")).begins_with("store_"):
		store_link()
		if store.handles(message):
			store.receive(message)
		return
	if world.has_method("on_hub_message"):
		world.on_hub_message(message)

# The store's link to the cloud shop, also used by the wardrobe at home (wardrobe.gd).
func store_link() -> Node:
	if store == null:
		store = preload("res://scripts/online/store_link.gd").new()
		store.name = "StoreLink"
		store.bridge = self
		add_child(store)
	return store

func send_text(text: String) -> void:
	if linked:
		socket.send_text(text)

