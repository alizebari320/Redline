extends RefCounted
## Which renderer is running, the player's choice for the next start, and the way back
## when Vulkan does not work.
##
## Godot itself falls back to OpenGL when Vulkan is missing (fallback_to_opengl3). A
## driver that starts and then dies while the city loads is caught here: after two such
## starts in a row the game switches itself to Compatibility and restarts.

const Platform = preload("res://mobile/platform.gd")
const OVERRIDE := "user://renderer.cfg" # project setting application/config/project_settings_override
const TRIAL := "user://forward-plus.trial"
const METHODS := ["forward_plus", "gl_compatibility"]


static func method() -> String:
	return RenderingServer.get_current_rendering_method()


## Forward+ features: screen-space reflections, volumetric fog, indirect light, FSR, SMAA, TAA.
static func advanced() -> bool:
	return method() == "forward_plus" and DisplayServer.get_name() != "headless"


## Index into core/settings.gd "renderer" that the next start will use.
static func chosen() -> int:
	var file := ConfigFile.new()
	if file.load(OVERRIDE) != OK:
		return 0
	return maxi(0, METHODS.find(file.get_value("rendering", "renderer/rendering_method", METHODS[0])))


static func choose(index: int) -> void:
	if Platform.mobile() or index == chosen():
		return # a phone always runs Compatibility, see project.godot
	var file := ConfigFile.new()
	file.set_value("rendering", "renderer/rendering_method", METHODS[index])
	file.save(OVERRIDE)


## Call first thing. Returns true if the game is about to restart in Compatibility.
static func guard(tree: SceneTree) -> bool:
	if Platform.mobile() or not advanced():
		return false
	var failures := 0
	if FileAccess.file_exists(TRIAL):
		failures = FileAccess.get_file_as_string(TRIAL).to_int()
	if failures >= 2:
		DirAccess.remove_absolute(TRIAL)
		choose(1)
		var args := PackedStringArray(["--rendering-method", METHODS[1]])
		if OS.has_feature("editor"): args.append_array(["--path", ProjectSettings.globalize_path("res://")])
		OS.set_restart_on_exit(true, args)
		tree.quit()
		return true
	var file := FileAccess.open(TRIAL, FileAccess.WRITE)
	if file: file.store_string(str(failures + 1))
	return false


## The city has been drawn for a while, so this renderer works here.
static func confirm() -> void:
	if FileAccess.file_exists(TRIAL):
		DirAccess.remove_absolute(TRIAL)
