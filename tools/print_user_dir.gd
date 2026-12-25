extends SceneTree
# Prints where user:// is for this project (used by hub tests that hand the game a file).
func _initialize() -> void:
	print("USER ", OS.get_user_data_dir())
	quit()
