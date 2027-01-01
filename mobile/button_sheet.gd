extends SubViewport
## The driving buttons as pictures, so that all of them together take one draw call
## instead of more than twenty each. Every button is drawn once at rest and once held, in
## the pixels of the screen, and again only when one of them gets another look.

const MARGIN := 14.0 # room around a button for its outline and the larger held look
const GAP := 2

var bakes := 0
var _look: Array = [] # what the pictures were made for
var _cells := {} # button -> [place on the screen, picture at rest, picture held]


func _init() -> void:
	transparent_bg = true
	disable_3d = true
	gui_disable_input = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # pictures are made at once
	render_target_update_mode = SubViewport.UPDATE_DISABLED


## Draw the buttons again if they look different now. "draw" gets a canvas item, the
## button, its area and whether it is held; "look" is everything else that it depends on.
func prepare(areas: Dictionary, pixels: float, look: Array, draw: Callable) -> void:
	var now := [pixels, areas, look]
	if now == _look: return
	_look = [pixels, areas.duplicate(), look]
	_cells.clear()
	bakes += 1
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var order := areas.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return areas[a].size.y > areas[b].size.y)
	var wide := 1024
	for key: String in order: wide = maxi(wide, ceili((areas[key].size.x + MARGIN * 2.0) * pixels) * 2 + GAP * 2)
	var at := Vector2i.ZERO
	var row := 0
	for key: String in order:
		var area: Rect2 = areas[key].grow(MARGIN)
		var from := Vector2i((area.position * pixels).floor())
		var extent := Vector2i((area.end * pixels).ceil()) - from
		var cell: Array = [Rect2(Vector2(from) / pixels, Vector2(extent) / pixels)]
		for held: bool in [false, true]:
			if at.x + extent.x > wide:
				at = Vector2i(0, at.y + row + GAP)
				row = 0
			row = maxi(row, extent.y)
			var picture := Node2D.new()
			picture.position = Vector2(at - from)
			picture.scale = Vector2.ONE * pixels
			picture.draw.connect(draw.bind(picture, key, areas[key], held))
			add_child(picture)
			cell.append(Rect2(at, extent))
			at.x += extent.x + GAP
		_cells[key] = cell
	size = Vector2i(wide, maxi(2, at.y + row))
	oversampling_override = pixels # letters as sharp as on the screen itself
	render_target_update_mode = SubViewport.UPDATE_ONCE


## The pictures may be lost while the app is in the background.
func forget() -> void:
	_look = []


func paint(on: CanvasItem, key: String, held: bool) -> void:
	var cell: Array = _cells[key]
	on.draw_texture_rect_region(get_texture(), cell[0], cell[2 if held else 1])
