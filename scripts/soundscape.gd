extends Node
var world: Node3D
var music: AudioStreamPlayer
var voice: AudioStreamPlayer
var pool: Array[AudioStreamPlayer3D] = []
var sounds := {}
var next_voice := 0
func setup(school: Node3D) -> void:
	world = school
	music = AudioStreamPlayer.new()
	var stream: AudioStreamOggVorbis = preload("res://assets/music/lost.ogg").duplicate()
	stream.loop = true
	music.stream = stream
	music.volume_db = -30
	add_child(music)
	music.play()
	voice = AudioStreamPlayer.new()
	add_child(voice)
	for title in ["footstep", "torch", "door", "door_bang", "lock", "pickup", "paper", "hurt", "memory", "camera", "chair_impact", "floor_thud"]:
		sounds[title] = load("res://assets/audio/%s.wav" % title)
	for i in range(4):
		var sound := AudioStreamPlayer3D.new()
		sound.max_distance = 24
		sound.unit_size = 4
		add_child(sound)
		pool.append(sound)
	sounds["crank"] = load("res://assets/audio/crank.wav")
	# Night 2's cameras (scripts/cement/camera_system.gd): a thrown can, the alarm clock, the
	# main switch, the server smashed and the beep of a camera that has seen someone.
	sounds["can_clatter"] = load("res://assets/audio/kitchen/can_on_table.ogg")
	sounds["alarm"] = load("res://assets/audio/phone_buzz.wav")
	sounds["breaker"] = load("res://assets/audio/lamp_pop.wav")
	sounds["smash"] = load("res://assets/audio/mirror_crash.wav")
	sounds["beep"] = load("res://assets/audio/phone_ding.wav")
	sounds["footstep"] = variations("step_0", 6)
	sounds["torch"] = variations("switch_0", 2)

static func variations(prefix: String, count: int) -> AudioStreamRandomizer:
	var group := AudioStreamRandomizer.new()
	group.random_pitch = 1.08
	group.random_volume_offset_db = 1.5
	for index in range(1, count + 1):
		group.add_stream(-1, load("res://assets/audio/steps/%s%d.ogg" % [prefix, index]))
	return group

func cue(title: String, volume := -18.0) -> void:
	voice.stream = sounds[title]
	voice.volume_db = volume
	voice.pitch_scale = 1
	voice.play()
func at(title: String, location: Vector3, volume := -18.0) -> void:
	var sound := pool[next_voice]
	next_voice = (next_voice + 1) % pool.size()
	sound.position = location
	sound.stream = sounds[title]
	sound.volume_db = volume
	sound.pitch_scale = randf_range(0.93, 1.07)
	sound.play()
func _process(delta: float) -> void:
	if world == null:
		return
	var target := -30.0
	if world.survival.phase == world.survival.Phase.NIGHT:
		target = -25 + world.threat * 4
	if world.progression != null and world.progression.tutorial_active():
		target = -65
	music.volume_db = move_toward(music.volume_db, target, delta * 3)
	music.stream_paused = world.paused_by_user
	voice.stream_paused = world.paused_by_user
	for sound in pool:
		sound.stream_paused = world.paused_by_user
	world.threat_audio.stream_paused = world.paused_by_user

func _exit_tree() -> void:
	if music != null:
		music.stop()
	if voice != null:
		voice.stop()
	for sound in pool:
		sound.stop()
