extends SceneTree
# End-to-end Night 1 co-op check with real processes:
#   host + guest game clients (headless) talk to a headless Godot game server over ENet.
# By default it starts the server locally on port 7803; set NEH_ONLINE_HOST (and NEH_ONLINE_PORT)
# to run the same two clients against the AWS game server instead.
#   godot --headless --path . --script tools/validate_online_play.gd
const SERVER_PORT := 7803

var failures := 0
var passed := 0

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
	print(("PASS  " if ok else "FAIL  ") + label)

func until(test: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call():
			return true
		await create_timer(0.2).timeout
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var project := ProjectSettings.globalize_path("res://")
	var godot := OS.get_executable_path()
	var remote_host := OS.get_environment("NEH_ONLINE_HOST").strip_edges()
	var host := remote_host if remote_host != "" else "127.0.0.1"
	var port := int(OS.get_environment("NEH_ONLINE_PORT")) if OS.get_environment("NEH_ONLINE_PORT") != "" else SERVER_PORT
	var tag := str(Time.get_ticks_msec())
	var server_pid := -1
	var server_log := "/tmp/neh_validate_server_%s.log" % tag
	var code_file := "/tmp/neh_validate_code_%s" % tag
	if FileAccess.file_exists(code_file):
		DirAccess.remove_absolute(code_file)
	if remote_host == "":
		var args := ["--headless", "--path", project, "--log-file", server_log, "--", "--server", "--port=%d" % port]
		server_pid = OS.create_process(godot, args)
		check(server_pid > 0, "started headless game server on UDP %d (pid %d)" % [port, server_pid])
		await create_timer(4.0).timeout
	else:
		print("Using remote game server %s:%d" % [host, port])

	var outs := ["/tmp/neh_validate_host_%s.json" % tag, "/tmp/neh_validate_guest_%s.json" % tag]
	var roles := ["host", "guest"]
	var logs := ["/tmp/neh_validate_host_%s.log" % tag, "/tmp/neh_validate_guest_%s.log" % tag]
	var pids := []
	for i in range(2):
		var args := [
			"--headless", "--path", project, "--log-file", logs[i],
			"--script", "res://tools/online_play_client.gd", "--",
			"--role=%s" % roles[i], "--host=%s" % host, "--port=%d" % port,
			"--out=%s" % outs[i], "--code-file=%s" % code_file,
		]
		var pid := OS.create_process(godot, args)
		pids.append(pid)
		check(pid > 0, "started %s client (pid %d)" % [roles[i], pid])

	var done: bool = await until(func() -> bool: return FileAccess.file_exists(outs[0]) and FileAccess.file_exists(outs[1]), 300.0)
	check(done, "both clients finished within the time limit")
	await create_timer(0.5).timeout
	for i in range(2):
		if not FileAccess.file_exists(outs[i]):
			check(false, "%s client wrote its result" % roles[i])
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(outs[i]))
		if not (parsed is Dictionary):
			check(false, "%s result JSON readable" % roles[i])
			continue
		var data: Dictionary = parsed
		print("--- %s: %d passed, %d failed" % [roles[i], int(data.get("passed", 0)), int(data.get("failed", 0))])
		for entry in data.get("details", []):
			if entry is Dictionary:
				print(("  PASS  " if bool(entry.get("ok", false)) else "  FAIL  ") + str(entry.get("label", "")))
		if data.has("errors") and not data["errors"].is_empty():
			print("  errors: ", data["errors"])
		check(int(data.get("failed", 1)) == 0 and int(data.get("passed", 0)) > 0, "%s client: all checks passed" % roles[i])
	for pid in pids:
		OS.kill(int(pid))
	if server_pid > 0:
		OS.kill(server_pid)
	if FileAccess.file_exists(code_file):
		DirAccess.remove_absolute(code_file)
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures > 0 else 0)
