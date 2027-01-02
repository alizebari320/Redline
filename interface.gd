extends Control
## Menu engine: layout, navigation, rows, lists, dialogs, story lines and shared
## drawing. Every screen is a script in ui/pages/, listed in ui/pages.gd.
##
## Positions use a 1280×720 safe area. The scene and scrim continue beyond its
## bounds on ultrawide and 4:3 displays.

const Badini = preload("res://core/badini.gd")
const P = preload("res://profile.gd")
const WHITE = Color("fcfbf6")
const MUTE = Color("b8c5d5")
const RED = Color("f94332")
const SELECTED = Color("d12e23")
const ICE = Color("7ff4ee")
const GOLD = Color("ffcd72")
const INK = Color("080f1e")
const Settings = preload("res://core/settings.gd")
const Registry = preload("res://missions/registry.gd")
const Actions = preload("res://core/input_actions.gd")
const Pages = preload("res://ui/pages.gd")
const Drivers = preload("res://missions/drivers.gd")
const Portrait = preload("res://ui/portrait.gd")
const Platform = preload("res://mobile/platform.gd")
const Fingers = preload("res://ui/fingers.gd")
## The A7 logo, cut by scripts/make-icon.py.
const Emblem = preload("res://ui/brand/emblem.png")
const Logo = preload("res://ui/brand/logo.png")
## The same roles in other colors, for the palettes in the accessibility settings.
const PALETTES = {
	"ice": [Color("7ff4ee"), Color("63b3ff"), Color("8ff0a4")],
	"gold": [Color("ffcd72"), Color("fff0a8"), Color("ffa3d1")],
	"red": [Color("f94332"), Color("ff9a3c"), Color("ff4b3e")],
	"selected": [Color("d12e23"), Color("b85a00"), Color("d12e23")],
	"green": [Color("5fe39a"), Color("63b3ff"), Color("8ff0a4")],
	"bronze": [Color("d08a57"), Color("c09a70"), Color("d08a57")],
	"silver": [Color("d3dde8"), Color("d3dde8"), Color("d3dde8")],
}
const REPEAT_FIRST = 0.38
const REPEAT_NEXT = 0.11
## Rows on a phone, and a finger's tremble before a touch becomes a drag.
const ROW_TOUCH = 52.0
const SLACK = 14.0

var app
var page = "loading"
var progress = 0.0
var stage = "Starting up"
var panel: Array = []
var focus = 0
var unit = 1.0
var inset = Vector2.ZERO
var display: Font
var condensed: Font
var bold: Font
var body: Font
var vignette: GradientTexture1D
var stick_neutral = [true, true]
## The screen that a chain of pages was opened from: "menu" or "pause".
var root_page = "menu"
## While set, every drawn text is recorded as [text, rect] for the layout tests.
var audit = null
## A phone or tablet: larger rows, inside the safe area of the screen.
var phone = false
## The player's last input was a finger: buttons instead of key names.
var touch = false

var _pages = {}
var _list = Vector2.ZERO # top and bottom of the scrolling part
var _listing = false
var _scroll = 0.0
var _hints: Array = [] # [rect, key]
var _dialog = {}
var _story = {}
var _age = 1.0
var _growing = true # texts follow the text size
var _held = 0 # key code repeated while a pad button stays down
var _held_time = 0.0
var _tabs: Array = []
var _press = {} # the finger on the screen: at, last, moved, step (held arrow), scroll
var _fling = 0.0 # list speed after a flick, units per second
var _typing = {} # label, shown, alive: the field being typed into
var _typed_at = -10.0
var _fingers = Fingers.new()
var _look_in = 0.0
var _slide = 0.0 # pixels that a new page still has to travel
var _mirror = false # what the next shape is drawn in

func _face(path: String, heavy: bool, italic: bool) -> Font:
	if ResourceLoader.exists(path):
		var font = load(path)
		if font is Font: return Badini.support(font)
	var fallback = SystemFont.new()
	fallback.font_names = PackedStringArray(["DejaVu Sans","Liberation Sans"])
	fallback.font_weight = 800 if heavy else 500
	fallback.font_italic = italic
	return fallback

func setup(game) -> void:
	app = game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	display = _face("res://fonts/barlow/Barlow-BlackItalic.ttf",true,true)
	condensed = _face("res://fonts/barlowcondensed/BarlowCondensed-ExtraBoldItalic.ttf",true,true)
	bold = _face("res://fonts/barlow/Barlow-Bold.ttf",true,false)
	body = _face("res://fonts/barlow/Barlow-Medium.ttf",false,false)
	var colors = Gradient.new()
	colors.offsets = PackedFloat32Array([0,.24,.47,.72,1])
	colors.colors = PackedColorArray([Color("060e1cfb"),Color("071123e8"),Color("0c16276b"),Color("1011210a"),Color("11101a05")])
	vignette = GradientTexture1D.new()
	vignette.gradient = colors
	_layout()
	touch = phone
	resized.connect(_layout)

func _notification(what: int) -> void:
	# A phone may lose the release event when a call or the app switcher takes focus.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_held = 0
		_press = {}
		_fling = 0.0
		_fingers = Fingers.new()
		if _pages.has(page): _pages[page].let_go()
		queue_redraw()

func _layout() -> void:
	phone = Platform.mobile()
	var safe = Platform.safe_rect(size) if phone else Rect2(Vector2.ZERO,size)
	if Badini.enabled: safe = safe.intersection(Rect2(size.x-safe.end.x,safe.position.y,safe.size.x,safe.size.y)) # for the mirror
	unit = minf(safe.size.x/1280,safe.size.y/720)
	inset = safe.position+(safe.size-Vector2(1280,720)*unit)*.5
	if unit <= 0: unit = 1.0

## Remember what the player is using. Called with every event before anything else.
func note(event: InputEvent) -> void:
	var now = touch
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: now = true
	elif event is InputEventMouseButton or event is InputEventJoypadButton: now = false
	elif event is InputEventJoypadMotion: now = touch and absf(event.axis_value) < .5
	elif event is InputEventKey and event.pressed:
		# The keyboard on the screen sends keys as well, and so does the back button.
		if _typing.is_empty() and Time.get_ticks_msec()*.001-_typed_at > 1.0 and event.keycode not in [KEY_NONE,KEY_BACK,KEY_VOLUMEUP,KEY_VOLUMEDOWN,KEY_VOLUMEMUTE]: now = false
	if now == touch: return
	touch = now
	_press = {}
	if touch: app.using_pad = false
	if visible and world_page(): _refresh_page()

func world_page() -> bool:
	return app.world_ready and custom() != null

## What to press for an action: a key, a pad button or a button on the screen.
func action_name(action: String) -> String:
	if touch: return {"throttle":"GAS","brake":"BRAKE","steer_left":"LEFT","steer_right":"RIGHT","handbrake":"DRIFT","nitro":"NITRO","shift_up":"+",
		"shift_down":"-","reset":"RESET","repair":"REPAIR","map":"MINIMAP","interact":"USE","radio":"RADIO","pause":"PAUSE","camera":"CAMERA"}.get(action,Actions.TABLE[action][0].to_upper())
	var bindings: Dictionary = app.profile.record("bindings")
	return Badini.key(Actions.pad_name(action,bindings) if app.using_pad else Actions.key_name(action,bindings))

func has_page(key: String) -> bool:
	return Pages.TABLE.has(key)

## The page object for the current screen, or null while loading and in photo mode.
func custom():
	return _page(page)


func _page(id: String):
	if not Pages.TABLE.has(id): return null
	if not _pages.has(id):
		_pages[id] = load(Pages.TABLE[id]).new()
		_pages[id].ui = self
		_pages[id].game = app
	return _pages[id]


## Load the pages that open during a drive before it begins. Reading one stops the
## picture for a moment.
func prepare() -> void:
	for id: String in ["map", "pause", "result", "settings"]: _page(id)

func page_input(event: InputEvent) -> bool:
	note(event)
	if not visible: return false
	if _type_input(event): return true
	if _gesture(event): return true
	if not _dialog.is_empty() or not _story.is_empty(): return false
	# Buttons of the menu come before anything a page does with the same place.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _on_button(spot(event.position)): return false
	if not visible or not _dialog.is_empty() or not _story.is_empty(): return false
	var screen = custom()
	return screen != null and screen.input(event)

func show_screen(next: String, slot: int=0) -> void:
	if page != next and custom(): custom().closed()
	var fresh = page != next
	page = next
	_dialog = {}
	_story = {}
	_held = 0
	_press = {}
	_fling = 0.0
	end_typing()
	if next in ["menu","pause"]: root_page = next
	if fresh:
		_age = 0.0
		_scroll = 0.0
		if custom(): custom().opened()
	focus = slot
	_build()
	queue_redraw()

func option(key: String) -> int:
	return int(app.profile.settings.get(key,0))

func tone(role: String) -> Color:
	var set_colors: Array = PALETTES.get(role,[WHITE,WHITE,WHITE])
	return set_colors[clampi(option("colors"),0,2)]

func medal_tone(medal: int) -> Color:
	return [Color("5b6b80"),tone("bronze"),tone("silver"),tone("gold")][clampi(medal,0,3)]

# --- Rows -------------------------------------------------------------------

## Add a row. The returned dictionary takes extras: "medal" (0..3), "locked",
## "badge" (short text on the right), "swatch" (color), "level" (0..3 stages), "small".
func _add(key: String, title: String, y: int, height: int=45, width: int=365, adjustable: bool=false, subtitle: String="") -> Dictionary:
	var row = {"key":key,"title":title,"rect":Rect2(70,y,width,height),"adjustable":adjustable,"subtitle":subtitle,"list":_listing}
	panel.append(row)
	return row

## Rows added until end_list() scroll together between two heights.
func begin_list(top: float, bottom: float) -> void:
	_list = Vector2(top,bottom)
	_listing = true

func end_list() -> void:
	_listing = false

func _build() -> void:
	panel.clear()
	_tabs = []
	_list = Vector2.ZERO
	_listing = false
	var screen = custom()
	if screen: screen.build()
	_listing = false
	if phone and screen: _enlarge(screen)
	if not panel.is_empty(): focus = clampi(focus,0,panel.size()-1)
	_reveal()

## Rows for fingers: at least 52 high, in the same order, scrolling when they do
## not fit. Rows marked "pin" stay below the list. The footer has the way back.
func _enlarge(screen) -> void:
	if not screen.reflow: return
	if panel.size() > 1: panel = panel.filter(func(row): return row.key != "back")
	if panel.is_empty(): return
	var top: float = screen.touch_top
	if top <= 0.0: top = panel.reduce(func(best,row): return minf(best,row.rect.position.y),720.0)
	var bottom: float = screen.touch_bottom
	var pinned = _lines(panel.filter(func(row): return row.has("pin")))
	bottom -= pinned.size()*(ROW_TOUCH+6)
	for i in pinned.size(): _put(pinned[i],bottom+6+i*(ROW_TOUCH+6),ROW_TOUCH)
	var rows = panel.filter(func(row): return not row.has("pin"))
	var lines = _lines(rows)
	_list = Vector2.ZERO
	for row in rows: row.list = false
	if screen.touch_columns and lines.size()*(ROW_TOUCH+6) > bottom-top+6:
		var half = ceili(rows.size()*.5)
		var each = minf(68,(bottom-top+6)/half)
		for i in rows.size(): rows[i].rect = Rect2(70+(i/half)*(screen.touch_columns+10),top+(i%half)*each,screen.touch_columns,each-6)
		return
	var room = clampf((bottom-top+6)/maxi(1,lines.size())-6,ROW_TOUCH,58.0)
	var y = top
	for line in lines:
		var h = maxf(room,58.0 if line[0].subtitle else 0.0)
		_put(line,y,h)
		y += h+6
	if y-6 > bottom+1:
		_list = Vector2(top,bottom)
		for row in rows: row.list = true

func _put(line: Array, y: float, height: float) -> void:
	for row in line: row.rect = Rect2(row.rect.position.x,y,row.rect.size.x,height)

## Rows side by side belong to one line.
func _lines(rows: Array) -> Array:
	var by = {}
	for row in rows:
		if not by.has(row.rect.position.y): by[row.rect.position.y] = []
		by[row.rect.position.y].append(row)
	var at = by.keys()
	at.sort()
	return at.map(func(y): return by[y])

func _content_end() -> float:
	var out = 0.0
	for row in panel:
		if row.list: out = maxf(out,row.rect.end.y)
	return out

## Scroll just far enough that the selected row is completely visible.
func _reveal() -> void:
	if _list == Vector2.ZERO or panel.is_empty(): return
	var last = maxf(0.0,_content_end()-_list.y)
	if panel[focus].list:
		var area: Rect2 = panel[focus].rect
		_scroll = clampf(_scroll,area.end.y-_list.y,area.position.y-_list.x)
	_scroll = clampf(_scroll,0.0,last)

func row_rect(row: Dictionary) -> Rect2:
	return Rect2(row.rect.position-Vector2(0,_scroll),row.rect.size) if row.list else row.rect

func row_shown(row: Dictionary) -> bool:
	if not row.list: return true
	var area = row_rect(row)
	return area.position.y >= _list.x-1.0 and area.end.y <= _list.y+1.0

## A list moved by a finger can stop between two rows.
func row_partly(row: Dictionary) -> bool:
	var area = row_rect(row)
	return row.list and area.end.y > _list.x+4.0 and area.position.y < _list.y-4.0

## Left and right end of the arrows of an adjustable row on a phone, and their width.
func _stepper(row: Dictionary) -> Vector3:
	var w: float = row.rect.size.x
	var arrow = 56.0 if w >= 400 else 42.0
	return Vector3(row.rect.end.x-arrow*2-minf(190.0,w*.36),row.rect.end.x,arrow)

# --- Right to left ----------------------------------------------------------

## Badini pages are drawn in a mirror, with the letters turned back: rows begin on the
## right. Pages keep their positions from left to right. What shows real places stays.
func mirrored() -> bool:
	return Badini.enabled and page not in ["map","touch_layout","photo"]

## The place on the page under a point of the window, and the other way around.
func spot(point: Vector2) -> Vector2:
	var at: Vector2 = (point-inset)/unit
	return Vector2(1280-at.x,at.y) if mirrored() else at

func point_of(at: Vector2) -> Vector2:
	return inset+(Vector2(1280-at.x,at.y) if mirrored() else at)*unit

## Draw as in a mirror, or as it is from here on.
func mirror(on: bool) -> void:
	_mirror = on
	draw_set_transform(inset+Vector2(1280*unit-_slide if on else (-_slide if mirrored() else _slide),0),0,Vector2(-unit if on else unit,unit))

## A picture that must not be turned around, such as a map, is drawn between upright()
## and mirror(mirrored()). Returns where its area is meanwhile.
func upright(area: Rect2) -> Rect2:
	if not _mirror: return area
	mirror(false)
	return Rect2(1280-area.end.x,area.position.y,area.size.x,area.size.y)

# --- Text -------------------------------------------------------------------

## Text never leaves its width: it shrinks a little first, then ends in dots.
func _text(f: Font, text: String, x: float, y: float, px: int=20, color: Color=WHITE, align: int=HORIZONTAL_ALIGNMENT_LEFT, width: float=-1) -> void:
	text = Badini.localize(text)
	# Larger text where a width keeps it from running into its neighbour.
	if width > 0 and _growing: px = roundi(px*_growth(px))
	var font_size = px
	var measured = f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	if width > 0 and measured > width:
		font_size = clampi(floori(px*width/measured),mini(px,maxi(13,roundi(px*0.72))),px)
		measured = f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		if measured > width:
			var room = width-f.get_string_size("…",HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
			while text.length() > 1 and f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > room:
				text = text.left(-1)
			text = text.strip_edges(false)+"…"
			measured = f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var turned = _mirror
	if turned:
		x = 1280-x-(width if width > 0 else measured)
		if align == HORIZONTAL_ALIGNMENT_LEFT: align = HORIZONTAL_ALIGNMENT_RIGHT if width > 0 else align
		elif align == HORIZONTAL_ALIGNMENT_RIGHT: align = HORIZONTAL_ALIGNMENT_LEFT
		mirror(false)
	if audit != null:
		var left = x
		if align == HORIZONTAL_ALIGNMENT_RIGHT and width > 0: left = x+width-measured
		elif align == HORIZONTAL_ALIGNMENT_CENTER and width > 0: left = x+(width-measured)*.5
		audit.append([text,Rect2(left,y-font_size*.72,measured,font_size*.74)])
	draw_string(f,Vector2(x,y),text,align,width,font_size,color,3,TextServer.DIRECTION_AUTO if Badini.enabled else TextServer.DIRECTION_LTR)
	if turned: mirror(true)

func _right(f: Font, text: String, x: float, y: float, px: int, color: Color=WHITE, width: float=400) -> void:
	_text(f,text,x-width,y,px,color,HORIZONTAL_ALIGNMENT_RIGHT,width)

## The text size from the accessibility settings. Titles are large enough already.
func _growth(px: int) -> float:
	return [1.0,1.12,1.25][option("text_size")] if px <= 24 and app and app.world_ready else 1.0

## A block of larger text may use the free lines below it, but no more height than it has.
func _para_large(f: Font, text: String, x: float, y: float, px: int, color: Color, width: float, lines: int) -> float:
	var words = Badini.localize(text).split(" ",false)
	var large = roundi(px*_growth(px))
	while large > px:
		var rows = 0
		var line = ""
		for word in words:
			var longer = word if line.is_empty() else line+" "+word
			if line.is_empty() or f.get_string_size(longer,HORIZONTAL_ALIGNMENT_LEFT,-1,large).x > width:
				rows += 1
				longer = word
			line = longer
		if rows*large <= lines*px: break
		large -= 1
	_growing = false
	var end = _para(f,text,x,y,large,color,width,lines)
	_growing = true
	return end

## Wrapped text. Returns the baseline below the last line.
func _para(f: Font, text: String, x: float, y: float, px: int, color: Color, width: float, lines: int=6) -> float:
	if _growing and _growth(px) > 1.0: return _para_large(f,text,x,y,px,color,width,lines)
	text = Badini.localize(text)
	var side = HORIZONTAL_ALIGNMENT_RIGHT if Badini.rtl(text) and not _mirror else HORIZONTAL_ALIGNMENT_LEFT
	var line = ""
	var used = 0
	for word in text.split(" ",false):
		var longer = word if line.is_empty() else line+" "+word
		if f.get_string_size(longer,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x <= width or line.is_empty():
			line = longer
			continue
		used += 1
		if used == lines:
			_text(f,Badini.piece(line+" …"),x,y,px,color,side,width)
			return y+px*1.38
		_text(f,Badini.piece(line),x,y,px,color,side,width)
		y += px*1.38
		line = word
	if not line.is_empty():
		_text(f,Badini.piece(line),x,y,px,color,side,width)
		y += px*1.38
	return y

# --- Shapes -----------------------------------------------------------------

func _stripe(x: float,y: float,w: float,h: float,color: Color,slope: float=9.0) -> void:
	if w < .05 or h < .05: return
	draw_colored_polygon(PackedVector2Array([Vector2(x+slope,y),Vector2(x+w+slope,y),Vector2(x+w,y+h),Vector2(x,y+h)]),color)

## A quiet dark card with an accent edge.
func _card(area: Rect2, accent: String="ice") -> void:
	draw_rect(area,Color("050b16fa") if option("contrast") else Color("081223e4"))
	draw_rect(Rect2(area.position,Vector2(3,area.size.y)),tone(accent))

func _meter(x: float,y: float,w: float,h: float,share: float,color: Color) -> void:
	_stripe(x,y,w,h,Color("ffffff24"),h*.4)
	_stripe(x,y,w*clampf(share,0.0,1.0),h,color,h*.4)

func _medal(at: Vector2, radius: float, medal: int) -> void:
	var color = medal_tone(medal)
	if medal <= 0:
		draw_arc(at,radius-1.0,0,TAU,28,color,2.0,true)
		return
	draw_circle(at,radius,color,true,-1.0,true)
	draw_circle(at,radius*.72,color.darkened(.28),true,-1.0,true)
	# One to three bars, so the medal reads without its color.
	for i in medal:
		_stripe(at.x-(medal*radius*.34)*.5+i*radius*.34,at.y-radius*.34,radius*.2,radius*.68,color.lightened(.35),radius*.14)

func _lock(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at+Vector2(-6,-1),Vector2(12,9)),color)
	draw_arc(at+Vector2(0,-1),4.2,PI,TAU,12,color,2.0,true)

func _logo(x: float,y: float) -> void:
	x = upright(Rect2(x,y,540,120)).position.x
	draw_texture_rect(Emblem,Rect2(x-4,y+14,116,74),false)
	_text(display,"ALPHA GO",x+120,y+85,94,WHITE,HORIZONTAL_ALIGNMENT_LEFT,405)
	_text(bold,"P  O  R  T      A  Z  U  R  E",x+128,y+118,20,WHITE)
	_stripe(x+410,y+105,75,3,Color("ff8a00"),2)
	mirror(mirrored())

## Clickable tabs across the page. Q and E, or LB and RB, call the page's tab().
func tabs(names: Array, index: int, y: float=146.0, width: float=1140.0) -> void:
	_tabs = [names.map(Badini.localize),index,y,width]

func _tab_rects() -> Array:
	var out: Array = []
	var x = 70.0
	var total = 0.0
	for title in _tabs[0]: total += bold.get_string_size(title.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	var pad = minf(38.0,(_tabs[3]-total)/_tabs[0].size())
	for title in _tabs[0]:
		var w = bold.get_string_size(title.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+pad
		out.append(Rect2(x,_tabs[2]-8,w,46) if phone else Rect2(x,_tabs[2],w,34))
		x += w
	return out

func _draw_tabs() -> void:
	if _tabs.is_empty(): return
	var rects = _tab_rects()
	# The sky behind can be as bright as the letters.
	draw_rect(Rect2(70,rects[0].position.y,rects[-1].end.x-70,rects[0].size.y),Color("0b182a9c"))
	draw_line(Vector2(70,_tabs[2]+34),Vector2(70+_tabs[3],_tabs[2]+34),Color("718ea64a"),1)
	for i in rects.size():
		var area: Rect2 = rects[i]
		var active = i == _tabs[1]
		if active:
			draw_rect(area,Color("0b182af0"))
			draw_rect(Rect2(area.position.x,area.end.y-3,area.size.x,3),tone("red"))
		_text(bold,_tabs[0][i].to_upper(),area.position.x+2,area.get_center().y+6,17,WHITE if active else MUTE,HORIZONTAL_ALIGNMENT_CENTER,area.size.x-4)

# --- Drawing ----------------------------------------------------------------

func _process(dt: float) -> void:
	if app == null or not visible: return
	_age += dt
	_look_in -= dt
	if phone and _look_in <= 0.0: # turning the phone around moves the camera cutout
		_look_in = 1.0
		_layout()
	_finger_frame(dt)
	if _held:
		_held_time -= dt
		if _held_time <= 0.0:
			_held_time = REPEAT_NEXT
			_code(_held)
	# Pages reached from the main menu keep the showroom camera alive.
	if app.world_ready and root_page == "menu" and app.activity == null and page not in ["menu","garage","events","career","settings","controls","photo","map"]:
		app.camera.showroom(dt)

func _draw() -> void:
	if app == null: return
	if audit != null: audit.clear()
	# Map gestures and the close target must line up from the very first frame.
	var ease_in = 1.0 if page == "map" or option("reduced_motion") else clampf(_age/.14,0.0,1.0)
	_slide = 0.0
	mirror(mirrored())
	var extent = Rect2(-inset/unit,size/unit)
	_hints.clear()
	if page == "loading":
		draw_rect(extent,INK)
		draw_texture_rect(Logo,Rect2(400,20,480,480),false)
		_text(display,"ALPHA GO",414,548,64,WHITE,HORIZONTAL_ALIGNMENT_LEFT,451)
		draw_rect(Rect2(414,571,451,4),Color("323c52"))
		draw_rect(Rect2(414,571,451*progress,4),Color("ff8a00"))
		_text(bold,stage.to_upper(),415,607,16,MUTE)
		_right(bold,"%d%%" % roundi(progress*100),865,607,16)
		return
	if page == "photo":
		if not app.photo_info or app.saving_photo: return
		if touch: return # replay/photo_panel.gd draws buttons
		_footer([["DRAG","LS","Orbit",""],["SCROLL","LT RT","Zoom",""],["H","Y","Hide interface",""],["ENTER","A","Save photo",""],["P","B","Exit","back"]],"")
		_notice()
		return
	var screen = custom()
	if screen == null: return
	if not screen.scenic: draw_rect(extent,Color("08121af4"))
	else:
		draw_texture_rect(vignette,extent,false)
		if page != "menu": draw_rect(extent,Color("07132866") if option("contrast") else Color("07132830"))
	_slide = (1.0-ease_in)*(1.0-ease_in)*-22.0*unit
	mirror(mirrored())
	if page == "menu": _logo(66,34)
	else:
		var badge = upright(Rect2(64,26,61,39)) # the logo is never turned around
		draw_texture_rect(Emblem,badge,false)
		mirror(mirrored())
		_text(bold,"ALPHA GO     /     PORT AZURE",138,58,15,MUTE)
		# Arabic letters reach further below the line.
		_text(condensed,screen.title,68,113 if Badini.enabled else 125,50 if Badini.enabled else 68,WHITE,HORIZONTAL_ALIGNMENT_LEFT,820)
	if screen.show_level: _driver_level()
	_draw_tabs()
	screen.draw()
	for i in panel.size():
		if row_shown(panel[i]) or (phone or touch) and row_partly(panel[i]): _row(i,panel[i])
	_scrollbar()
	_slide = 0.0
	mirror(mirrored())
	if touch and screen.footer != " ": _buttons(screen.touch_buttons(),screen.touch_note) # " " keeps the bottom free
	else: _footer(screen.hints if not screen.hints.is_empty() else ([] if not screen.footer.is_empty() else _default_hints()),screen.footer)
	_notice()
	if not _story.is_empty(): _draw_story(extent)
	if not _dialog.is_empty(): _draw_dialog(extent)
	if touch and not _typing.is_empty(): _draw_typing()

func _default_hints() -> Array:
	var out = [["ENTER","A","Select",""],["ESC","B","Back","back"]]
	if page == "menu": out = [["ENTER","A","Select",""],["F11","","Fullscreen","fullscreen"]]
	return out

## Level progress and lifetime XP.
func _driver_level() -> void:
	var p = app.profile
	_stripe(928,41,274,44,Color("050b16fa") if option("contrast") else Color("081120dd"))
	_stripe(1199,41,4,44,tone("ice"))
	var level = p.level()
	var base = 250.0*level*(level-1)
	_text(bold,"LEVEL %d" % level,952,60,14,MUTE)
	_meter(952,67,84,6,(p.xp-base)/(500.0*level),tone("ice"))
	_right(display,"%d XP" % p.xp,1186,71,23,WHITE,140)

func _scrollbar() -> void:
	if _list == Vector2.ZERO: return
	var content = _content_end()-_list.x
	var view = _list.y-_list.x
	if content <= view+1.0: return
	var x = 60.0
	draw_rect(Rect2(x,_list.x,3,view),Color("ffffff22"))
	draw_rect(Rect2(x,_list.x+view*_scroll/content,3,view*view/content),tone("ice"))

func _notice() -> void:
	if app.message_time <= 0: return
	# Between the title and the level, where no page puts anything.
	var w = minf(410.0 if page == "menu" else 556.0,bold.get_string_size(Badini.localize(app.message),HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+46.0)
	_stripe(906-w,45,w,36,Color("071326f4"))
	_stripe(906-w,45,4,36,tone("red"))
	_right(bold,app.message,888,70,18,tone("ice"),w-34)

## Hints are [keyboard, gamepad, label, action when clicked]. A plain string still works.
func _footer(list: Array, text: String) -> void:
	draw_rect(Rect2(-inset.x/unit,660,size.x/unit,(size.y-inset.y)/unit-656),Color("060e1cef"))
	draw_line(Vector2(70,660),Vector2(1210,660),Color("718ea64a"),1)
	if not text.strip_edges().is_empty():
		_text(bold,text,70,696,16,MUTE,HORIZONTAL_ALIGNMENT_LEFT,975)
	var x = 70.0
	for hint in list:
		var key: String = hint[1] if app.using_pad else hint[0]
		if key.is_empty(): continue
		var start = x
		x += _keycap(key,x,696)+9
		_text(bold,hint[2],x,696,16,MUTE)
		x += bold.get_string_size(Badini.localize(hint[2]),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		if hint.size() > 3 and not hint[3].is_empty(): _hints.append([Rect2(start-6,672,x-start+12,34),hint[3]])
		x += 30
	if text != " ": _right(bold,"PORT AZURE",1210,696,15,MUTE,161) # " " keeps the bottom free

## The footer for fingers: [label, row key] as buttons, the way back first.
func _buttons(list: Array, note_text: String="") -> void:
	draw_rect(Rect2(-inset.x/unit,656,size.x/unit,(size.y-inset.y)/unit-652),Color("060e1cef"))
	draw_line(Vector2(70,656),Vector2(1210,656),Color("718ea64a"),1)
	var pad = 48.0
	var total = 0.0
	for item in list: total += bold.get_string_size(Badini.localize(item[0]),HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+10
	pad = clampf((1140.0-total)/maxi(1,list.size()),16.0,pad)
	var x = 70.0
	for item in list:
		var w = maxf(76.0,bold.get_string_size(Badini.localize(item[0]),HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+pad)
		var area = Rect2(x,663,w,48)
		var back: bool = item[1] in ["back","story_skip"]
		draw_rect(area,Color("1c2b44"))
		draw_rect(Rect2(x,663,3,48),tone("red") if back else tone("ice"))
		_text(bold,item[0],x+8,693,18,WHITE,HORIZONTAL_ALIGNMENT_CENTER,w-14)
		_hints.append([area,item[1]])
		x += w+10
	if not note_text.is_empty() and x < 1100: _right(bold,note_text,1210,693,16,MUTE,1190-x)

## A key or pad button. Returns its width.
func _keycap(key: String, x: float, y: float) -> float:
	var shown = Badini.localize(key) if key.length() > 1 else Badini.raw(key)
	var w = bold.get_string_size(shown,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16
	if app.using_pad and key in ["A","B","X","Y"]:
		var color = {"A":Color("4cc26a"),"B":Color("e0524a"),"X":Color("4b8fe6"),"Y":Color("e6b43c")}[key]
		draw_circle(Vector2(x+12,y-5.5),12,color.darkened(.35),true,-1.0,true)
		_text(bold,shown,x,y,15,WHITE,HORIZONTAL_ALIGNMENT_CENTER,24)
		return 24.0
	draw_rect(Rect2(x,y-17,w,23),Color("1c2b44"))
	draw_rect(Rect2(x,y+4,w,2),Color("3d5273"))
	_text(bold,shown,x,y-1,14,WHITE,HORIZONTAL_ALIGNMENT_CENTER,w)
	return w

func _value(key: String) -> String:
	var screen = custom()
	return screen.value(key) if screen else ""

func _row(i: int, row: Dictionary) -> void:
	var active = i == focus and _dialog.is_empty()
	var area = row_rect(row)
	var x = area.position.x
	var y = area.position.y
	var w = area.size.x
	var h = area.size.y
	var value = _value(row.key)
	var title: String = Badini.localize(row.title)
	var locked: bool = row.get("locked",false)
	var tint_back = tone("selected") if active else (Color("040a14f8") if option("contrast") else Color("0b182ae6"))
	if not row_shown(row): # cut at the edge of the list
		var from = maxf(y,_list.x)
		_stripe(x,from,w,minf(y+h,_list.y)-from,tint_back)
		var half = 28.0 if row.subtitle else 16.0
		if y+h*.5-half < _list.x or y+h*.5+half > _list.y: return
	else: _stripe(x,y,w,h,tint_back)
	if active and row_shown(row):
		_stripe(x-7,y,4,h,WHITE)
		_stripe(x+w+3,y,3,h,tone("red"))
	var large = custom() != null and custom().large and not row.get("small",false)
	var left = x+23
	var right = x+w-20
	if phone and row.adjustable: _arrows(row,area)
	if row.has("medal"):
		_medal(Vector2(x+31,y+h*.5),11,row.medal)
		left += 30
	if locked:
		_lock(Vector2(right-8,y+h*.5),WHITE if active else MUTE)
		right -= 26
	if row.has("badge"):
		var badge: String = Badini.localize(row.badge)
		_right(bold,badge,right,y+h*.5+6,16,WHITE if active else tone("ice"),150)
		right -= minf(150.0,bold.get_string_size(badge,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)+12
	var py = y+h*.5-3 if row.subtitle else y+h*.5+(9 if large else 7)
	var tint = WHITE if active else (MUTE if locked else Color("dfebf6"))
	var room = right-left-24
	if value: room = minf(room,w*.53)
	if phone and row.adjustable: room = _stepper(row).x-left-8
	if row.has("level"): room = minf(room,134) # up to the three steps
	_text(condensed if large else bold,title.to_upper() if large else title,left,py,mini(28,int(h*.62)) if large else (22 if h >= 50 and not row.subtitle and room > 150 else (20 if h >= 38 else 18)),tint,HORIZONTAL_ALIGNMENT_RIGHT if Badini.rtl(title) and not _mirror else HORIZONTAL_ALIGNMENT_LEFT,room)
	if row.subtitle: _text(body,row.subtitle,left,y+h*.5+18,16,WHITE if active else MUTE,HORIZONTAL_ALIGNMENT_LEFT,right-left-24)
	if row.has("level"):
		for k in 3:
			var empty = INK if active else Color("7790a8")
			_stripe(x+165+k*17,y+h*.5-4,12,8,tone("ice") if row.level>k else empty,2)
	if value and phone and row.adjustable:
		var step = _stepper(row)
		var middle = step.y-step.x-step.z*2
		if row.has("swatch"): draw_circle(Vector2(step.x+step.z+14,y+h*.5),10,row.swatch,true,-1.0,true)
		_text(bold,value,step.x+step.z+(26 if row.has("swatch") else 3),y+h*.5+7,19,WHITE if active else tone("ice"),HORIZONTAL_ALIGNMENT_CENTER,middle-(28 if row.has("swatch") else 6))
	elif value:
		if row.has("swatch"): draw_circle(Vector2(x+w-192,y+h*.5),8.5,row.swatch,true,-1.0,true)
		_right(bold,value,x+w-(36 if row.adjustable else 20),y+h*.5+6,19 if h >= 38 else 17,WHITE if active else tone("ice"),156 if row.has("swatch") else 176)
	if phone and row.adjustable: return
	if row.adjustable or (active and not value and not locked and not row.has("badge")):
		var at = Vector2(x+w-19,y+h*.5)
		draw_polyline(PackedVector2Array([at+Vector2(-4,-5),at+Vector2(1,0),at+Vector2(-5,5)]),WHITE,2.4,true)
		if row.adjustable:
			at.x = x+w-215
			draw_polyline(PackedVector2Array([at+Vector2(4,-5),at+Vector2(-1,0),at+Vector2(4,5)]),WHITE,2.4,true)

func _arrows(row: Dictionary, area: Rect2) -> void:
	var step = _stepper(row)
	var mid = area.get_center().y
	for i in 2:
		var x = step.x if i == 0 else step.y-step.z
		draw_rect(Rect2(x,area.position.y+4,step.z-4,area.size.y-8),Color("ffffff30") if _press.get("step",0) == i*2-1 and _press.get("key","") == row.key else Color("ffffff16"))
		var c = Vector2(x+step.z*.5-2,mid)
		var d = 5.0*(i*2-1)
		draw_polyline(PackedVector2Array([c+Vector2(-d,-9),c+Vector2(d,0),c+Vector2(-d,9)]),WHITE,3.0,true)

func vehicle_caption() -> void:
	var id: int = app.profile.active
	_stripe(827,550,378,78,Color("081223cf"),15)
	_right(condensed,P.NAMES[id].to_upper(),1187,595,43,WHITE,330)
	_right(bold,P.STYLES[id]+"    /    PORT AZURE",1184,616,15,tone("ice"),330)

# --- Dialogs and story lines ------------------------------------------------

## Ask before something that cannot be undone. The safe answer is selected.
func confirm(title: String, text: String, yes: String, action: Callable) -> void:
	_dialog = {"title":title,"text":text,"yes":yes,"action":action,"choice":0}
	app.effects.cue("tick")
	queue_redraw()

## Close without choosing.
func close_dialog() -> void:
	_dialog = {}
	queue_redraw()

func dialog_text(text: String) -> void:
	_dialog.text = text

func dialog_open() -> bool:
	return not _dialog.is_empty()

func _dialog_rects() -> Array:
	return [Rect2(400,404,230,60),Rect2(650,404,230,60)] if phone else [Rect2(400,404,230,48),Rect2(650,404,230,48)]

func _draw_dialog(extent: Rect2) -> void:
	draw_rect(extent,Color("02060dc8"))
	draw_rect(Rect2(370,238,540,244),Color("0a1626"))
	draw_rect(Rect2(370,238,540,4),tone("red"))
	_text(condensed,_dialog.title.to_upper(),400,292,36,WHITE,HORIZONTAL_ALIGNMENT_LEFT,480)
	_para(body,_dialog.text,400,326,19,MUTE,480,3)
	var rects = _dialog_rects()
	for i in 2:
		var active = _dialog.choice == i
		_stripe(rects[i].position.x,rects[i].position.y,rects[i].size.x-9,rects[i].size.y,tone("selected") if active else Color("16263d"))
		_text(bold,["Cancel",_dialog.yes][i],rects[i].position.x+8,rects[i].get_center().y+7,20,WHITE,HORIZONTAL_ALIGNMENT_CENTER,rects[i].size.x-16)

func _close_dialog(accept: bool) -> void:
	var action: Callable = _dialog.action
	_dialog = {}
	app.effects.cue("select")
	if accept: action.call()
	queue_redraw()

## Show spoken lines, one at a time, then call "done". Esc skips the rest.
func story(lines: Array, done: Callable) -> void:
	if lines.is_empty():
		done.call()
		return
	_story = {"lines":lines,"index":0,"done":done,"since":_age}
	queue_redraw()

func story_open() -> bool:
	return not _story.is_empty()

func _draw_story(extent: Rect2) -> void:
	draw_rect(extent,Color("030813d0"))
	var line: Array = _story.lines[_story.index]
	var person: Dictionary = Drivers.TABLE.get(line[0],{})
	draw_rect(Rect2(extent.position.x,398,extent.size.x,262),Color("08121ff6"))
	draw_rect(Rect2(extent.position.x,398,extent.size.x,3),tone("red"))
	Portrait.draw(self,line[0],Rect2(110,300,250,300))
	_text(condensed,person.get("name",line[0]).to_upper(),400,452,38,WHITE,HORIZONTAL_ALIGNMENT_LEFT,500)
	_text(bold,person.get("crew","").to_upper(),402,476,15,tone("ice"),HORIZONTAL_ALIGNMENT_LEFT,500)
	# The line types itself out, unless motion is reduced.
	var text: String = Badini.localize(line[1])
	if not option("reduced_motion") and audit == null: text = text.left(int((_age-_story.since)*65.0)+1)
	_para(body,text,402,520,24,WHITE,760,4)
	_right(bold,"%d / %d" % [_story.index+1,_story.lines.size()],1170,452,16,MUTE,100)
	_hints.clear()
	if touch: _buttons([["Continue","story_next"],["Skip","story_skip"]])
	else: _footer([["ENTER","A","Continue","story_next"],["ESC","B","Skip","story_skip"]],"")

func _advance_story(skip: bool) -> void:
	var line: Array = _story.lines[_story.index]
	if not skip and not option("reduced_motion") and (_age-_story.since)*65.0 < Badini.localize(line[1]).length():
		_story.since = -1000.0 # first press completes the line
		return
	_story.index += 1
	_story.since = _age
	app.effects.cue("tick")
	if skip or _story.index >= _story.lines.size():
		var done: Callable = _story.done
		_story = {}
		done.call()

# --- Input ------------------------------------------------------------------

func _activate(key: String, delta: int = 1) -> void:
	if key == "choose": # a button for what is selected
		if panel.is_empty(): return
		key = panel[focus].key
		if _choose(key): return
	if key.begins_with("extra_"):
		if custom(): custom().extra(key.trim_prefix("extra_"))
		return
	if key == "back" and custom() and custom().back(): return
	if custom() and custom().activate(key,delta):
		app.effects.cue("select")
		_refresh_page()
		return
	if key == "fullscreen": app.change_setting("fullscreen",1)
	else:
		var before = page
		app.command(key,delta)
		if page == before: _refresh_page()

## What Enter does on a row that the arrows only step through.
func _choose(key: String) -> bool:
	if not custom() or not custom().choose(key): return false
	app.effects.cue("select")
	_refresh_page()
	return true

## Rebuild rows after a page changed its data, keeping the selection.
func _refresh_page() -> void:
	if not custom(): return
	var key = panel[focus].key if focus < panel.size() else ""
	_build()
	for i in panel.size():
		if panel[i].key == key: focus = i
	_reveal()

func _move(idx: int) -> void:
	if idx == focus or panel.is_empty(): return
	focus = posmod(idx,panel.size())
	_reveal()
	app.effects.cue("tick")

func _pointer(event: InputEventMouse) -> void:
	var at: Vector2 = spot(event.position)
	var clicked = event is InputEventMouseButton and event.pressed
	var left = clicked and event.button_index == MOUSE_BUTTON_LEFT
	if touch:
		_finger(event,at)
		return
	_click(event,at,clicked,left)

func _click(event: InputEventMouse, at: Vector2, clicked: bool, left: bool) -> void:
	if left:
		for hint in _hints:
			if hint[0].has_point(at):
				match hint[1]:
					"story_next": _advance_story(false)
					"story_skip": _advance_story(true)
					_: _activate(hint[1])
				return
	if not _story.is_empty():
		if left: _advance_story(false)
		return
	if not _dialog.is_empty():
		var rects = _dialog_rects()
		for i in 2:
			if rects[i].has_point(at):
				_dialog.choice = i
				if left: _close_dialog(i == 1)
				return
		return
	if clicked and event.button_index == MOUSE_BUTTON_RIGHT:
		_activate("back")
		return
	if clicked and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_move(clampi(focus+(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,panel.size()-1)))
		return
	if left and not _tabs.is_empty():
		var rects = _tab_rects()
		for i in rects.size():
			if rects[i].has_point(at):
				if i != _tabs[1]: _tab(i-_tabs[1])
				return
	if not left and not event is InputEventMouseMotion: return
	if touch:
		_tap_row(at)
		return
	for i in panel.size():
		var row = panel[i]
		if row_shown(row) and row_rect(row).has_point(at):
			_move(i)
			if left: _activate(row.key,-1 if row.adjustable and at.x < row.rect.end.x-154 else 1)
			return

func _on_button(at: Vector2) -> bool:
	return _hints.any(func(hint): return hint[0].has_point(at)) or not _tabs.is_empty() and _tab_rects().any(func(area): return area.has_point(at))

func _row_at(at: Vector2) -> int:
	for i in panel.size():
		if row_shown(panel[i]) or row_partly(panel[i]):
			if row_rect(panel[i]).has_point(at) and (not panel[i].list or at.y > _list.x and at.y < _list.y): return i
	return -1

## A finger acts when it is lifted, so that dragging a list presses nothing.
func _finger(event: InputEventMouse, at: Vector2) -> void:
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT: return
		if event.pressed:
			_press = {"at":at,"last":at,"moved":_fling != 0.0 and _row_at(at) >= 0, # a touch stops the list
				"time":_age,"step":0,"key":"","fired":false}
			_fling = 0.0
			var i = _row_at(at) if _dialog.is_empty() and _story.is_empty() else -1
			if i >= 0 and panel[i].adjustable and not _press.moved:
				_press.step = _side_of(panel[i],at)
				_press.key = panel[i].key
			return
		var press = _press
		_press = {}
		if press.is_empty() or press.fired or event.is_canceled(): return
		if press.moved:
			if absf(press.get("speed",0.0)) > 120.0 and _age-press.time < .08: _fling = clampf(press.speed,-3200.0,3200.0)
			return
		_click(event,press.at,true,true)
	elif not _press.is_empty():
		if not _press.moved and at.distance_to(_press.at) > SLACK:
			_press.moved = true
			_press.step = 0
			_press.last = at
		if not _press.moved or not _dialog.is_empty() or not _story.is_empty(): return
		if _list == Vector2.ZERO or _press.at.y < _list.x or _press.at.y > _list.y or _press.at.x > _list_end(): return
		var dy = at.y-_press.last.y
		_scroll_by(-dy)
		var dt = maxf(.004,_age-_press.time)
		_press.speed = lerpf(_press.get("speed",0.0),-dy/dt,.5)
		_press.time = _age
		_press.last = at

func _list_end() -> float:
	var out = 0.0
	for row in panel:
		if row.list: out = maxf(out,row.rect.end.x+20)
	return out

func _scroll_by(amount: float) -> void:
	_scroll = clampf(_scroll+amount,0.0,maxf(0.0,_content_end()-_list.y))

## Held arrows repeat, and a flicked list runs out.
func _finger_frame(dt: float) -> void:
	if _press.get("step",0) and _dialog.is_empty() and not _press.moved:
		if not _press.has("next"): _press.next = REPEAT_FIRST
		_press.next -= dt
		if _press.next <= 0.0:
			_press.next = REPEAT_NEXT
			_press.fired = true
			var press = _press
			for i in panel.size():
				if panel[i].key == press.key: _move(i)
			_activate(press.key,press.step)
			_press = press if page != "loading" and _dialog.is_empty() else {}
	if _fling != 0.0:
		var before = _scroll
		_scroll_by(_fling*dt)
		_fling *= exp(-dt*3.2)
		if absf(_fling) < 40.0 or _scroll == before: _fling = 0.0
	if not _typing.is_empty() and not _typing.alive.call(): end_typing()

## -1 or 1 on the arrows of an adjustable row, 0 on its name.
func _side_of(row: Dictionary, at: Vector2) -> int:
	var step = _stepper(row) if phone else Vector3(row.rect.end.x-230,row.rect.end.x,0)
	return 0 if at.x < step.x else (-1 if at.x < (step.x+step.y)*.5 else 1)

func _tap_row(at: Vector2) -> void:
	var i = _row_at(at)
	if i < 0: return
	var row = panel[i]
	var chosen = i == focus
	_move(i)
	_reveal()
	if row.adjustable:
		var step = _side_of(row,at)
		if step: _activate(row.key,step)
		elif chosen: _choose(row.key)
	elif chosen or not custom().previews(row.key):
		if not _choose(row.key): _activate(row.key)

## Pinching zooms what the page shows. While two fingers are down the first one
## is no mouse.
func _gesture(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed: _fingers.pressed()
	var was = _fingers.busy
	var moved = _fingers.feed(event)
	if _fingers.busy and not was:
		_press = {}
		if custom(): custom().let_go()
	if moved and _fingers.busy and custom() and _dialog.is_empty() and _story.is_empty():
		custom().pinch(spot(_fingers.center),_fingers.pinch,_fingers.slide/unit)
	return event is InputEventScreenTouch or event is InputEventScreenDrag or _fingers.busy and event is InputEventMouse

# --- Typing -----------------------------------------------------------------

## A page starts reading keys. On a phone the keyboard slides up and covers the lower
## half, so the text is shown at the top with buttons to finish. "shown" returns the
## text to draw and "alive" is false once the page has stopped reading.
func type_into(label: String, text: String, limit: int, shown: Callable, alive: Callable, kind: int=DisplayServer.KEYBOARD_TYPE_DEFAULT) -> void:
	_typing = {"label":label,"shown":shown,"alive":alive,"open":func(): _keyboard(shown.call().trim_suffix("_") if kind != DisplayServer.KEYBOARD_TYPE_PASSWORD else "",limit,kind)}
	_keyboard(text,limit,kind)

func _keyboard(text: String, limit: int, kind: int) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_show(text,Rect2(),kind,limit,text.length(),text.length())

func end_typing() -> void:
	if _typing.is_empty(): return
	_typing = {}
	_typed_at = Time.get_ticks_msec()*.001
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()

func typing_rects() -> Array:
	return [Rect2(906,34,140,60),Rect2(1056,34,140,60)]

func _draw_typing() -> void:
	draw_rect(Rect2(-inset/unit,Vector2(size.x/unit,112+inset.y/unit)),Color("060e1cfa"))
	draw_rect(Rect2(-inset.x/unit,112,size.x/unit,3),tone("ice"))
	_text(bold,_typing.label.to_upper(),84,40,15,tone("ice"),HORIZONTAL_ALIGNMENT_LEFT,780)
	draw_rect(Rect2(76,50,810,50),Color("16263d"))
	# The end of a long line is what is being typed.
	var line: String = _typing.shown.call()
	while line.length() > 1 and body.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x > 780: line = line.right(-1)
	_text(body,Badini.raw(line),88,84,26,WHITE,HORIZONTAL_ALIGNMENT_LEFT,790)
	var rects = typing_rects()
	for i in 2:
		draw_rect(rects[i],tone("selected") if i else Color("16263d"))
		_text(bold,["Cancel","Done"][i],rects[i].position.x,rects[i].get_center().y+7,20,WHITE,HORIZONTAL_ALIGNMENT_CENTER,rects[i].size.x)

## Taps while typing by touch. The page hears Enter or Escape, as from a keyboard.
func _type_input(event: InputEvent) -> bool:
	if _typing.is_empty() or not touch or not event is InputEventMouse: return false
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return true
	var at: Vector2 = spot(event.position)
	var rects = typing_rects()
	for i in 2:
		if rects[i].has_point(at):
			var press = InputEventKey.new()
			press.keycode = KEY_ENTER if i else KEY_ESCAPE
			press.physical_keycode = press.keycode
			press.pressed = true
			if custom(): custom().input(press)
			end_typing()
			return true
	if at.y < 112: _typing.open.call() # after the keyboard was closed by hand
	return true

func _tab(step: int) -> void:
	if not custom().tab(step): return
	focus = 0
	_scroll = 0.0
	app.effects.cue("tick")
	_build()

func handle(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer(event)
		return
	var code = 0
	if event is InputEventKey and event.pressed:
		code = event.keycode
		if event.echo and code not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: return
	elif event is InputEventJoypadButton:
		if not event.pressed:
			_held = 0
			return
		code = {JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,
			JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_BACK:KEY_M,JOY_BUTTON_X:KEY_X,JOY_BUTTON_Y:KEY_Y,
			JOY_BUTTON_LEFT_SHOULDER:KEY_Q,JOY_BUTTON_RIGHT_SHOULDER:KEY_E}.get(event.button_index,0)
		_hold(code)
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		if absf(event.axis_value)>.72 and stick_neutral[event.axis]:
			stick_neutral[event.axis] = false
			if event.axis == JOY_AXIS_LEFT_X: code = KEY_RIGHT if event.axis_value>0 else KEY_LEFT
			else: code = KEY_DOWN if event.axis_value>0 else KEY_UP
			_hold(code)
		elif absf(event.axis_value)<.35 and _held in ([KEY_LEFT,KEY_RIGHT] if event.axis == JOY_AXIS_LEFT_X else [KEY_UP,KEY_DOWN]): _held = 0
	_code(code)

## Up and down repeat while a pad button is held, as a keyboard does by itself.
func _hold(code: int) -> void:
	_held = code if code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT] else 0
	_held_time = REPEAT_FIRST

func _code(code: int) -> void:
	if not _story.is_empty():
		if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]: _advance_story(false)
		elif code in [KEY_ESCAPE,KEY_BACKSPACE]: _advance_story(true)
		return
	if not _dialog.is_empty():
		match code:
			KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D,KEY_UP,KEY_DOWN: _dialog.choice = 1-_dialog.choice
			KEY_ESCAPE,KEY_BACKSPACE: _close_dialog(false)
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: _close_dialog(_dialog.choice == 1)
		return
	match code:
		KEY_ESCAPE,KEY_BACKSPACE: _activate("back")
		KEY_M:
			if page == "map": _activate("back")
		KEY_Q,KEY_E: if custom(): _tab(-1 if (code==KEY_Q) != mirrored() else 1)
	if panel.is_empty(): return
	match code:
		KEY_UP,KEY_W: _move(focus-1)
		KEY_DOWN,KEY_S: _move(focus+1)
		KEY_PAGEUP: _move(maxi(0,focus-6))
		KEY_PAGEDOWN: _move(mini(panel.size()-1,focus+6))
		KEY_HOME: _move(0)
		KEY_END: _move(panel.size()-1)
		KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D:
			var step = -1 if (code in [KEY_LEFT,KEY_A]) != mirrored() else 1
			if panel[focus].adjustable: _activate(panel[focus].key,step)
			elif custom(): custom().sideways(step)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if not (panel[focus].adjustable and _choose(panel[focus].key)): _activate(panel[focus].key)
		KEY_X,KEY_Y: if custom(): custom().extra("X" if code == KEY_X else "Y")
