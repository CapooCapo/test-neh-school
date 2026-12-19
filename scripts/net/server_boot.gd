extends Node
## Boot scene for the dedicated Night 1 co-op server (headless Godot on EC2):
##   godot --headless --path . -- --server [--port 7777]
## Listens with ENet, verifies players against the Cognito-backed API, runs the lobby and one
## active Night 1 match at a time. The machine is auto-stopped when no one is connected.
const NetClientScript := preload("res://scripts/net/net_client.gd")
const NetConfig := preload("res://scripts/online/skins.gd")

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("NEH School Online Server")
	var port := 7777
	for arg in OS.get_cmdline_user_args():
		if str(arg).begins_with("--port="):
			port = int(str(arg).split("=")[1])
	var net: Node = get_tree().root.get_node_or_null("NetClient")
	if net == null:
		net = NetClientScript.new()
		net.name = "NetClient"
		get_tree().root.add_child(net)
	if not net.start_server(port):
		push_error("Không mở được cổng UDP %d cho máy chủ sảnh." % port)
		get_tree().quit(1)
		return
	net.net_rpc.api_base = OS.get_environment("NEH_CLOUD_API").strip_edges()
	if net.net_rpc.api_base == "":
		net.net_rpc.api_base = NetConfig.API
	print("NEH game server listening on UDP %d (api %s)" % [port, net.net_rpc.api_base])
	# A stable 60 Hz so the guard and the night clock run the same everywhere.
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 60
