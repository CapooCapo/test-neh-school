extends Node
# Listens to the player's microphone while they hide, so keeping quiet in the room is what keeps
# them hidden. Only the loudness is measured; nothing is recorded or kept.
# Scenes call want() every frame they need it; the mic stops on its own once they stop asking.
const Settings := preload("res://scripts/game_settings.gd")
const BUS := "MicInput"
const CALIBRATE_SECONDS := 1.0
const IDLE_STOP_SECONDS := 0.5
# Once the room is known, only this long is skipped at each start (climbing in, the key's click).
const SETTLE_SECONDS := 0.3
# How long a mic that is starting up counts as silence before SPACE takes over.
const START_SECONDS := 1.5
const DEFAULT_DEVICE := "Default"
# Sensitivity 0..1 maps to the loudness (dB of peak) that counts as a sound.
const THRESHOLD_LOUD_DB := -6.0
const THRESHOLD_SOFT_DB := -36.0
# Above the room's own hiss, how much louder a sound must be to count.
const FLOOR_MARGIN_DB := 8.0
var player: AudioStreamPlayer
var capture: AudioEffectCapture
var asked := 0.0
var calibrate_left := 0.0
var floor_db := -80.0
var level_db := -80.0
# A mic that only ever gives silence (unplugged, or blocked in Windows privacy settings).
var heard_anything := false
# The room's hiss has been measured (kept between hides), and the levels it is measured from.
var calibrated := false
var room_levels: Array[float] = []
var start_left := 0.0
# The last start gave only silence: no more waiting for it, SPACE holds the breath at once.
var dead := false
# Cached: Settings.read loads the file, too slow for every frame.
var enabled := true
var sensitivity := 0.5
# A test drives it with a level in dB instead of a real capture (NAN: the real mic).
var test_level := NAN

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, BUS)
	# Muted: the capture effect still reads it, but the player never hears themselves.
	AudioServer.set_bus_mute(bus, true)
	capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus, capture)
	player = AudioStreamPlayer.new()
	player.stream = AudioStreamMicrophone.new()
	player.bus = BUS
	add_child(player)
	refresh_settings()

func refresh_settings() -> void:
	calibrated = false
	dead = false
	_pick_device(Settings.read("mic_device"))
	enabled = Settings.read("mic_enabled")
	sensitivity = Settings.read("mic_sensitivity")
	if not enabled:
		player.stop()

# A saved mic that is no longer plugged in falls back to the system's own choice.
func _pick_device(device: String) -> void:
	var wanted := device if device in AudioServer.get_input_device_list() else DEFAULT_DEVICE
	if AudioServer.input_device == wanted:
		return
	player.stop()
	AudioServer.input_device = wanted

func want() -> void:
	if not enabled or not is_nan(test_level):
		return
	asked = IDLE_STOP_SECONDS
	if not player.playing:
		capture.clear_buffer()
		player.play()
		calibrate_left = SETTLE_SECONDS if calibrated else CALIBRATE_SECONDS
		start_left = 0.0 if dead else START_SECONDS
		if not calibrated:
			floor_db = -80.0
			room_levels.clear()
		level_db = -80.0
		heard_anything = false

# Just switched on and not measured yet: nobody is given away for that.
func starting() -> bool:
	return player.playing and start_left > 0.0 and (calibrate_left > 0.0 or not heard_anything)

# Whether the mic decides this moment: on, and either starting up or actually hearing something.
func active() -> bool:
	if not enabled:
		return false
	if not is_nan(test_level):
		return true
	return starting() or player.playing and calibrate_left <= 0.0 and heard_anything

func threshold_db() -> float:
	var base := lerpf(THRESHOLD_LOUD_DB, THRESHOLD_SOFT_DB, sensitivity)
	# A noisy room raises the bar, but never so far that shouting would pass.
	return maxf(base, minf(floor_db + FLOOR_MARGIN_DB, base + 12.0))

func quiet() -> bool:
	if not is_nan(test_level):
		return test_level < threshold_db()
	return starting() or level_db < threshold_db()

# 0 at the threshold, 1 at 20 dB over it.
func excess() -> float:
	return clampf((_level() - threshold_db()) / 20.0, 0.0, 1.0)

func _level() -> float:
	return level_db if is_nan(test_level) else test_level

# For the HUD: 0 silent, 1 at the threshold, beyond that clipped.
func loudness() -> float:
	return clampf(db_to_linear(_level()) / db_to_linear(threshold_db()), 0.0, 1.5)

# Bar colour for the noise: green when silent, through yellow, to red at the threshold.
func noise_color() -> Color:
	return Color.from_hsv(lerpf(0.33, 0.0, minf(loudness(), 1.0)), 0.8, 0.9)

func _process(delta: float) -> void:
	if not player.playing:
		return
	asked -= delta
	if asked <= 0.0:
		player.stop()
		return
	start_left = maxf(0.0, start_left - delta)
	if start_left <= 0.0:
		dead = not heard_anything
	var frames := capture.get_frames_available()
	if frames == 0:
		return
	var peak := 0.0
	for sample in capture.get_buffer(frames):
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	measure(peak, delta)

# One frame's loudest sample (0..1).
func measure(peak: float, delta: float) -> void:
	heard_anything = heard_anything or peak > 0.0
	var db := linear_to_db(maxf(peak, 0.0001))
	# Fast to rise, slow to fall: a single word counts, and does not vanish between syllables.
	level_db = db if db > level_db else lerpf(level_db, db, 1.0 - exp(-4.0 * delta))
	if calibrate_left > 0.0:
		calibrate_left -= delta
		if not calibrated and peak > 0.0:
			room_levels.append(level_db)
		if calibrate_left <= 0.0 and not calibrated and not room_levels.is_empty():
			# The middle level, so one knock while climbing in does not pass for the room's hiss.
			room_levels.sort()
			floor_db = room_levels[room_levels.size() / 2]
			calibrated = true
