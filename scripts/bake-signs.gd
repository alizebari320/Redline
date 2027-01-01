extends SceneTree
## Draws every text of world/signs.gd into one picture. Run through bake-signs.py.

const Signs = preload("res://world/signs.gd")
const Typeface = preload("res://fonts/badini/NotoSansArabic-Bold.ttf")
const SIZE := 150 # font size the texts are drawn at, before scaling down
const SHEET := Vector2i(2600, 360)
const CELL := Vector2i(512, 64)
const EDGE := 3 # clear pixels round each text


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = SHEET
	view.transparent_bg = false
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	root.add_child(view)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = SHEET
	view.add_child(back)
	var label := Label.new()
	label.add_theme_font_override("font", Typeface)
	label.add_theme_font_size_override("font_size", SIZE)
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.language = "ckb"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = SHEET
	view.add_child(label)
	var drawn: Array[Image] = []
	var band := Rect2i()
	for key: String in Signs.TABLE:
		for letter: String in Signs.text(key):
			if letter != " " and not Typeface.has_char(letter.unicode_at(0)):
				printerr("ERROR: no glyph for ", letter, " in ", key)
		label.text = Signs.text(key)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image.convert(Image.FORMAT_L8)
		drawn.append(image)
		var ink := _ink(image)
		band = ink if band.size == Vector2i.ZERO else band.merge(ink)
	# One height for all, so that letters keep the same size from sign to sign.
	var atlas := Image.create(CELL.x * Signs.COLUMNS, CELL.y * Signs.ROWS, false, Image.FORMAT_L8)
	var wide := PackedStringArray()
	for i in drawn.size():
		var ink := _ink(drawn[i])
		var part := drawn[i].get_region(Rect2i(ink.position.x, band.position.y, ink.size.x, band.size.y))
		wide.append("%.3f" % (float(ink.size.x) / band.size.y))
		part.resize(CELL.x - EDGE * 2, CELL.y - EDGE * 2, Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(i % Signs.COLUMNS, i / Signs.COLUMNS) * CELL + Vector2i(EDGE, EDGE))
	atlas.save_png(OS.get_cmdline_user_args()[0] + "/signs.png") # only to look at
	atlas.generate_mipmaps()
	ResourceSaver.save(atlas, OS.get_cmdline_user_args()[0] + "/signs.res", ResourceSaver.FLAG_COMPRESS)
	var file := FileAccess.open(OS.get_cmdline_user_args()[0] + "/sign_metrics.gd", FileAccess.WRITE)
	file.store_string("extends RefCounted\n## Written by scripts/bake-signs.py together with signs.res. Do not edit.\n\nconst STAMP := \"%s\"\nconst WIDE: PackedFloat32Array = [%s]\n" % [Signs.stamp(), ", ".join(wide)])
	file.close()
	print("BAKED %d texts, band %s" % [drawn.size(), band])
	quit()


func _ink(image: Image) -> Rect2i:
	var data := image.get_data()
	var low := SHEET
	var high := Vector2i.ZERO
	for y in SHEET.y:
		for x in SHEET.x:
			if data[y * SHEET.x + x] > 40:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x + 1), maxi(high.y, y + 1))
	return Rect2i(low, high - low)
