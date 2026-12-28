extends SceneTree

# Use the exact editor build's bundled license and third-party attributions.
func _initialize() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if file == null:
		printerr("Cannot write license notices: ", FileAccess.get_open_error())
		quit(1)
		return
	file.store_line("Godot Engine — https://godotengine.org/license")
	file.store_line(Engine.get_license_text())
	file.store_line("\nThird-party components")
	for component in Engine.get_copyright_info():
		file.store_line("\n" + component.name)
		for part in component.parts:
			file.store_line("Files: " + ", ".join(part.files))
			file.store_line("Copyright: " + "\n".join(part.copyright))
			file.store_line("License: " + part.license)
	var licenses := Engine.get_license_info()
	for key in licenses:
		file.store_line("\n" + key + "\n" + licenses[key])
	file.close()
	quit()
