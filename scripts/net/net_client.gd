extends Node
## Persistent owner of the ENet connection to the NEH game server (lobby + Night 1 co-op).
## Lives at /root/NetClient with NetRpc as its child on both the game client and the server, so
## the RPC node path (/root/NetClient/NetRpc) is the same on both ends.

# How long the other end may be silent (ms: least, most) before the line counts as dead. Both ends
# stop dead while they load the school, and over a fast line ENet would give up after 5 s of that.
const LOADING_PATIENCE := Vector2i(60000, 90000)
const PLAYING_PATIENCE := Vector2i(8000, 20000)

signal connected()
signal connect_failed(message: String)
signal disconnected(reason: String)

var net_rpc: Node
var peer: ENetMultiplayerPeer
var is_server := false
var session := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if net_rpc == null:
		net_rpc = preload("res://scripts/net/net_rpc.gd").new()
		net_rpc.name = "NetRpc"
		add_child(net_rpc)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.peer_connected.connect(func(peer_id: int): be_patient(peer_id, true))

func start_server(port: int, max_peers := 16) -> bool:
	is_server = true
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_peers)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	net_rpc.mode = "server"
	net_rpc.server_started()
	return true

func connect_to(host: String, port: int) -> void:
	close()
	session += 1
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		connect_failed.emit("Không mở được kết nối tới %s:%d." % [host, port])
		return
	multiplayer.multiplayer_peer = peer
	net_rpc.mode = "client"

func is_connected_to_server() -> bool:
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func be_patient(peer_id: int, loading: bool) -> void:
	if peer == null or not multiplayer.get_peers().has(peer_id):
		return
	var line := peer.get_peer(peer_id)
	if line != null:
		var span := LOADING_PATIENCE if loading else PLAYING_PATIENCE
		line.set_timeout(32, span.x, span.y)

func close() -> void:
	if peer != null:
		peer.close()
		peer = null
	if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if net_rpc != null:
		net_rpc.mode = "client"

func _on_connected() -> void:
	if not is_server:
		connected.emit()

func _on_failed() -> void:
	if not is_server:
		connect_failed.emit("Không kết nối được tới máy chủ sảnh.")

func _on_disconnected() -> void:
	if is_server:
		return
	disconnected.emit("Mất kết nối tới máy chủ sảnh.")

func _on_peer_left(peer_id: int) -> void:
	if is_server and net_rpc != null:
		net_rpc.server_peer_left(peer_id)
