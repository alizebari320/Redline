extends SceneTree
## Icon layers for Android from docs/brand/*.svg, see scripts/make-icon.py.
##   godot --headless --path . --script res://scripts/render-icon.gd [-- FOLDER for a proof sheet]


func _initialize() -> void:
	var back := _draw("res://docs/brand/back.svg", 1.0)
	var front := _draw("res://docs/brand/front.svg", 1.0)
	var main := _draw("res://icon.svg", 192.0 / 256.0)
	back.save_png("res://mobile/icons/back.png")
	front.save_png("res://mobile/icons/front.png")
	main.save_png("res://mobile/icons/main.png")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): _proof(back, front, main).save_png(args[0].path_join("icon-proof.png"))
	quit()


func _draw(path: String, scale: float) -> Image:
	var picture := Image.new()
	picture.load_svg_from_string(FileAccess.get_file_as_string(path), scale)
	picture.convert(Image.FORMAT_RGBA8)
	return picture


## The masks of launchers (circle, squircle, rounded square), large and at 48 and 36 pixels.
func _proof(back: Image, front: Image, main: Image) -> Image:
	var whole: Image = back.duplicate()
	whole.blend_rect(front, Rect2i(0, 0, 432, 432), Vector2i.ZERO)
	whole = whole.get_region(Rect2i(72, 72, 288, 288)) # what a launcher shows
	var sheet := Image.create_empty(1200, 420, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("8a93a5"))
	for kind in 3:
		var cut: Image = whole.duplicate()
		for y in 288:
			for x in 288:
				var p := (Vector2(x, y) + Vector2(0.5, 0.5) - Vector2(144, 144)).abs() / 144.0
				var inside := p.length() if kind == 0 else (pow(pow(p.x, 4) + pow(p.y, 4), 0.25) if kind == 1 else maxf(maxf(p.x, p.y), ((p - Vector2(0.7, 0.7)).max(Vector2.ZERO)).length() / 0.3))
				if inside > 1.0: cut.set_pixel(x, y, Color(0, 0, 0, 0))
		sheet.blend_rect(cut, Rect2i(0, 0, 288, 288), Vector2i(10 + kind * 298, 10))
		var left := 10 + kind * 298
		for size: int in [96, 48, 36]:
			var small: Image = cut.duplicate()
			small.resize(size, size, Image.INTERPOLATE_LANCZOS)
			sheet.blend_rect(small, Rect2i(0, 0, size, size), Vector2i(left, 308))
			left += size + 10
	sheet.blend_rect(main, Rect2i(0, 0, 192, 192), Vector2i(930, 10))
	return sheet
