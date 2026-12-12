extends SceneTree
## Capture menu, settings and live round screens for #6 on Linux/Xvfb.

const SIZES := [Vector2i(360, 800), Vector2i(800, 1280), Vector2i(1280, 720)]
const MENU_SCENE := "res://scenes/menu.tscn"
const ROUND_SCENE := "res://scenes/round.tscn"


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var output := OS.get_environment("KEEP_CLASH_CAPTURE_DIR")
	if output.is_empty() or not output.is_absolute_path():
		push_error("KEEP_CLASH_CAPTURE_DIR must be an absolute output path")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Cannot create output directory: " + output)
		quit(1)
		return
	var session: Node = root.get_node("GameSession")
	var profile := ProfileStore.new("user://closeout_ui_probe.json")
	session.set("profile", profile)
	if not profile.load_profile():
		push_error("Cannot load an isolated UI probe profile: " + profile.error_message)
		quit(1)
		return
	session.set("seats", SeatRouting.make_solo_seats(0, false))
	var settings: SettingsRuntime = session.get("settings")
	settings.apply(ProfileStore.default_settings())

	for size in SIZES:
		root.size = size
		DisplayServer.window_set_size(size)
		var menu_scene := load(MENU_SCENE) as PackedScene
		if menu_scene == null:
			push_error("Cannot load menu scene")
			quit(1)
			return
		var menu := menu_scene.instantiate()
		root.add_child(menu)
		await _settle()
		var baseline := _save_frame(output, "menu", size)
		if baseline.is_empty():
			quit(1)
			return
		if size == SIZES[0]:
			var settings_panel := SettingsPanel.new()
			menu.add_child(settings_panel)
			await _settle()
			if _save_frame(output, "settings", size).is_empty():
				quit(1)
				return
			settings_panel.queue_free()
			await process_frame
			var contrast: Dictionary = ProfileStore.default_settings()
			contrast["high_contrast"] = true
			settings.apply(contrast)
			await _settle()
			if not _save_changed_frame(output, "high-contrast", size, baseline):
				quit(1)
				return
			var scaled: Dictionary = ProfileStore.default_settings()
			scaled["hud_scale"] = 1.5
			settings.apply(scaled)
			await _settle()
			if not _save_changed_frame(output, "large-hud", size, baseline):
				quit(1)
				return
			settings.apply(ProfileStore.default_settings())
		menu.queue_free()
		await process_frame

		var round_scene := load(ROUND_SCENE) as PackedScene
		if round_scene == null:
			push_error("Cannot load round scene")
			quit(1)
			return
		var round := round_scene.instantiate()
		root.add_child(round)
		await _settle()
		if _save_frame(output, "round", size).is_empty():
			quit(1)
			return
		round.queue_free()
		await process_frame
	quit(0)


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _save_frame(output: String, screen: String, size: Vector2i) -> PackedByteArray:
	var image := root.get_texture().get_image()
	if image.get_size() != size:
		push_error("%s viewport is %s, expected %s" % [screen, image.get_size(), size])
		return PackedByteArray()
	var bytes := image.get_data()
	if bytes.is_empty():
		push_error("%s screenshot is empty at %s" % [screen, size])
		return PackedByteArray()
	var path := output.path_join("%s-%dx%d.png" % [screen, size.x, size.y])
	if image.save_png(path) != OK:
		push_error("Cannot save screenshot: " + path)
		return PackedByteArray()
	print("CAPTURE: %s (%s)" % [path, size])
	return bytes


func _save_changed_frame(output: String, screen: String, size: Vector2i, baseline: PackedByteArray) -> bool:
	var bytes := _save_frame(output, screen, size)
	if bytes.is_empty():
		return false
	if bytes == baseline:
		push_error("%s setting did not change the rendered menu" % screen)
		return false
	return true
