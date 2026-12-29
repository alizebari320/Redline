extends Control

# All positions below use a 1280×720 safe area. The scene and scrim continue
# beyond its bounds on ultrawide and 16:10 displays.
const P = preload("res://profile.gd")
const WHITE = Color("fcfbf6")
const MUTE = Color("b8c5d5")
const RED = Color("f94332")
const SELECTED = Color("d12e23")
const ICE = Color("7ff4ee")
const INK = Color("080f1e")
const Settings = preload("res://core/settings.gd")
const Registry = preload("res://missions/registry.gd")
const Actions = preload("res://core/input_actions.gd")
const Pages = preload("res://ui/pages.gd")
const EVENT_KEYS = ["race","drag","time","drift","pursuit"]
const PLACES = ["Harborfront", "City center", "North pass", "East end", "South coast"]
## Rows of the controls summary: text, then the actions it covers.
const HELP = [["Accelerate","throttle"],["Brake / reverse","brake"],["Steer","steer_left","steer_right"],["Drift / handbrake","handbrake"],
	["Nitro","nitro"],["Shift gears","shift_down","shift_up"],["Camera / look back","camera","look_back"],["Return to road","reset"],
	["Map","map"],["Headlights / horn","lights","horn"],["Photo mode","photo"],["Pause","pause"]]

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
var map_origin = Vector2.ZERO
var map_unit = 1.0
var map_bounds = Rect2(515,105,680,510)
var stick_neutral = [true, true]
var _pages = {}
var settings_tab = "graphics"

func _face(path: String, heavy: bool, italic: bool) -> Font:
	if ResourceLoader.exists(path):
		var font = load(path)
		if font is Font: return font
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
	resized.connect(_layout)

func _layout() -> void:
	unit = minf(size.x/1280,size.y/720)
	inset = (size-Vector2(1280,720)*unit)*.5
	if unit <= 0: unit = 1.0

func has_page(key: String) -> bool:
	return Pages.TABLE.has(key)

## The page object for the current screen, or null for the built-in ones.
func custom():
	if not Pages.TABLE.has(page): return null
	if not _pages.has(page):
		_pages[page] = load(Pages.TABLE[page]).new()
		_pages[page].ui = self
		_pages[page].game = app
	return _pages[page]

func page_input(event: InputEvent) -> bool:
	var screen = custom()
	return screen != null and visible and screen.input(event)

func show_screen(next: String, slot: int=0) -> void:
	if page != next and custom(): custom().closed()
	var fresh = page != next
	page = next
	if fresh and custom(): custom().opened()
	focus = slot
	_build()
	queue_redraw()

func _add(key: String, title: String, y: int, height: int=45, width: int=365, adjustable: bool=false, subtitle: String="") -> void:
	panel.append({"key":key,"title":title,"rect":Rect2(70,y,width,height),"adjustable":adjustable,"subtitle":subtitle})

func _build() -> void:
	panel.clear()
	var p = app.profile
	if custom(): custom().build()
	match page:
		"menu":
			_add("free","Continue drive" if p.saved_pos.is_finite() else "Free drive",219)
			_add("events","Events",273)
			_add("career","Career",327)
			_add("garage","Garage",381)
			_add("settings","Settings",435)
			_add("controls","Controls",489)
			_add("quit","Quit game",543)
		"pause":
			_add("resume","Resume",166)
			_add("restart","Restart event" if app.mode != "free" else "Return to harbor",220)
			_add("map","Map",274)
			_add("photo","Photo mode",328)
			_add("settings","Settings",382)
			_add("controls","Controls",436)
			_add("menu","Save and exit to menu",490)
			_add("quit","Quit game",544)
		"events":
			for i in EVENT_KEYS.size():
				var key = EVENT_KEYS[i]
				_add(key,Registry.title(key),159+i*80,71,467,false,Registry.TABLE[key].about)
			_add("back","Back",566,45,467)
		"career":
			_add("contract","Start next event" if p.career < 5 else "Replay events",506,48,424)
			_add("back","Back",562,44,424)
		"settings":
			_add("category","Category",146,38,492,true)
			var keys = Settings.on_page(settings_tab)
			for i in keys.size(): _add(keys[i],Settings.label(keys[i]),196+i*43,38,492,true)
			if settings_tab == "controls": _add("page:bindings","Change controls",196+keys.size()*43,38,492)
			_add("back","Done",585,43,492)
		"controls":
			_add("back","Back",604,43,290)
			_add("page:bindings","Change controls",604,43,290)
			panel[-1].rect.position.x = 390
		"garage":
			_add("car","Vehicle",151,50,477,true)
			_add("buy","",208,48,477)
			_add("paint","Paint",275,41,477,true)
			_add("wheel","Wheels",322,41,477,true)
			_add("wing","Rear wing",369,41,477,true)
			for i in 3: _add(["engine","tires","nitro"][i],["Engine","Tires","Nitro"][i],430+i*46,40,477)
			_add("back","Done",580,44,477)
		"result":
			if app.career_mode and app.result.won and p.career < 5: _add("contract","Next career event",342,48,405)
			_add("restart","Retry",398,48,405)
			_add("free","Free drive",454,48,405)
			_add("menu","Main menu",510,48,405)
		"map":
			if app.mode == "free":
				for i in PLACES.size(): _add("place%d" % i, PLACES[i],195+i*49,43,350)
				_add("clear","Clear destination",452,43,350)
			_add("back","Back",560,47,350)
	if not panel.is_empty(): focus = clampi(focus,0,panel.size()-1)

func _text(f: Font, text: String, x: float, y: float, px: int=20, color: Color=WHITE, align: int=HORIZONTAL_ALIGNMENT_LEFT, width: float=-1) -> void:
	var font_size = px
	if width > 0:
		var measured = f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		if measured > width: font_size = maxi(12,floori(px*width/measured))
	draw_string(f,Vector2(x,y),text,align,width,font_size,color)

func _right(f: Font, text: String, x: float, y: float, px: int, color: Color=WHITE, width: float=400) -> void:
	_text(f,text,x-width,y,px,color,HORIZONTAL_ALIGNMENT_RIGHT,width)

func _stripe(x: float,y: float,w: float,h: float,color: Color,slope: float=9.0) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x+slope,y),Vector2(x+w+slope,y),Vector2(x+w,y+h),Vector2(x,y+h)]),color)

func _logo(x: float,y: float) -> void:
	for i in 3: _stripe(x+i*16,y+20,12-i*2,65,RED,16)
	_text(display,"REDLINE",x+54,y+85,94,WHITE,HORIZONTAL_ALIGNMENT_LEFT,405)
	_text(bold,"M  I  D  N  I  G  H  T      R  U  S  H",x+62,y+118,20,WHITE)
	_stripe(x+344,y+105,75,3,RED,2)

func _draw() -> void:
	if app == null: return
	draw_set_transform(inset,0,Vector2(unit,unit))
	var extent = Rect2(-inset/unit,size/unit)
	if page == "loading":
		draw_rect(extent,INK)
		_logo(405,245)
		draw_rect(Rect2(414,441,451,4),Color("323c52"))
		draw_rect(Rect2(414,441,451*progress,4),RED)
		_text(bold,stage.to_upper(),415,477,16,MUTE)
		_right(bold,"%d%%" % roundi(progress*100),865,477,16)
		return
	if page == "photo":
		if not app.photo_info or app.saving_photo: return
		if app.using_pad:
			_footer("LEFT STICK   Orbit      /      LT & RT   Zoom      /      Y   Hide UI      /      A   Save photo      /      B   Exit")
		else:
			_footer("DRAG   Orbit      /      SCROLL   Zoom      /      H   Hide UI      /      ENTER   Save photo      /      P   Exit")
		_notice()
		return
	var screen = custom()
	if page in ["controls","map"] or (screen and not screen.scenic): draw_rect(extent,Color("08121af0"))
	else:
		draw_texture_rect(vignette,extent,false)
		if screen or page in ["pause","result","settings","garage","events"]: draw_rect(extent,Color("07132830"))
	if page == "menu": _logo(66,41)
	else:
		_stripe(70,49,32,5,RED,3)
		_text(bold,"REDLINE     /     MIDNIGHT RUSH",116,58,15,MUTE)
		var title = {"pause":"PAUSED","events":"EVENTS","garage":"GARAGE","controls":"CONTROLS","career":"COASTAL SERIES","settings":"SETTINGS","map":"PORT AZURE","result":"EVENT COMPLETE"}.get(page,screen.title if screen else "")
		if page == "result": title = "VICTORY" if app.result.won else "TRY AGAIN"
		_text(condensed,title,68,125,68)
	if page not in ["controls","map"] and not (screen and not screen.scenic):
		_stripe(1008,41,194,44,Color("081120dd"))
		_stripe(1199,41,4,44,ICE)
		_right(display,P.money(app.profile.credits),1186,71,23,WHITE,162)
	match page:
		"menu": _vehicle_caption()
		"garage": _garage()
		"events": _event_details()
		"career": _career()
		"result": _result()
		"controls": _controls()
		"map": _map()
		"pause": _vehicle_caption()
	if screen: screen.draw()
	for i in panel.size(): _row(i,panel[i])
	var footer = "UP / DOWN    Select          ENTER    Confirm          ESC    Back"
	if page == "menu": footer = "ENTER    Select          /          F11    Fullscreen"
	if page == "settings": footer = "LEFT / RIGHT    Adjust          /          Q / E    Category          /          ESC    Save and return"
	if page == "garage": footer = "Q / E    Change car          /          LEFT / RIGHT    Customize          /          ENTER    Select          /          ESC    Back"
	if page == "map": footer = "CLICK ROAD    Set waypoint          /          M    Close map" if app.mode == "free" else "M    Close map"
	if screen and not screen.footer.is_empty(): footer = screen.footer
	if app.using_pad: footer = "D-PAD    Navigate & adjust          /          A    Select          /          B    Back"
	_footer(footer)
	_notice()

func _notice() -> void:
	if app.message_time <= 0: return
	var y = 53 if page == "map" else 104
	_stripe(612,y,592,36,Color("071326ea"))
	_right(bold,app.message,1186,y+25,18,ICE,550)

func _footer(text: String) -> void:
	draw_rect(Rect2(-inset.x/unit,660,size.x/unit,64+inset.y/unit),Color("060e1cef"))
	draw_line(Vector2(70,660),Vector2(1210,660),Color("718ea64a"),1)
	_text(bold,text,70,696,16,MUTE,HORIZONTAL_ALIGNMENT_LEFT,975)
	_right(bold,"V1.0.0     /     LINUX",1210,696,15,MUTE,161)

func _value(key: String) -> String:
	var p = app.profile
	if custom(): return custom().value(key)
	if key == "category": return Settings.PAGE_TITLES[settings_tab]
	if page == "settings" and Settings.TABLE.has(key): return Settings.text(key,p.settings[key])
	if page == "garage":
		var id = app.garage_id
		var custom = p.cars[id]
		match key:
			"car": return P.NAMES[id]
			"wheel": return ["Titanium", "Bronze", "Graphite", "Silver"][custom.wheel]
			"paint": return P.PAINT_NAMES[custom.paint]
			"wing": return "Fitted" if custom.wing else "Stock"
			"engine", "nitro", "tires":
				if custom[key] == 3: return "MAX"
				return "Stage %d    /    %s" % [custom[key]+1,P.money(p.price(id,key))]
	return ""

func _row(i: int, row: Dictionary) -> void:
	var active = i == focus
	var area: Rect2 = row.rect
	var x = area.position.x
	var y = area.position.y
	var w = area.size.x
	var h = area.size.y
	var value = _value(row.key)
	var title = row.title
	if row.key == "buy":
		var id: int = app.garage_id
		title = "Buy     /     "+P.money(P.PRICES[id])
		if app.profile.cars[id].owned: title = "Equipped" if app.profile.active==id else "Equip car"
	_stripe(x,y,w,h,SELECTED if active else Color("0b182ae6"))
	if active:
		_stripe(x-7,y,4,h,WHITE)
		_stripe(x+w+3,y,3,h,RED)
	var large = page in ["menu","pause","events","result","career"]
	var py = y+31 if row.subtitle else y+h*.5+(8 if large else 7)
	_text(condensed if large else bold,title.to_upper() if large else title, x+23,py,28 if large else 20,WHITE if active else Color("dfebf6"),HORIZONTAL_ALIGNMENT_LEFT,w*.53 if value else w-62)
	if row.subtitle: _text(body,row.subtitle,x+23,y+55,17,WHITE if active else MUTE,HORIZONTAL_ALIGNMENT_LEFT,w-45)
	if value:
		if row.key=="paint": draw_circle(Vector2(x+w-192,y+h*.5),8.5,app.profile.paint(app.garage_id))
		if page == "garage" and row.key in ["engine","tires","nitro"]:
			var level = app.profile.cars[app.garage_id][row.key]
			for k in 3:
				var empty = INK if active else Color("7790a8")
				_stripe(x+165+k*17,y+h*.5-4,12,8,ICE if level>k else empty,2)
		_right(bold,value,x+w-(36 if row.adjustable else 20),y+h*.5+6,19,WHITE if active else ICE,176)
	if row.adjustable or (active and not value):
		var at = Vector2(x+w-19,y+h*.5)
		draw_polyline(PackedVector2Array([at+Vector2(-4,-5),at+Vector2(1,0),at+Vector2(-5,5)]),WHITE,2.4,true)
		if row.adjustable:
			at.x = x+w-215
			draw_polyline(PackedVector2Array([at+Vector2(4,-5),at+Vector2(-1,0),at+Vector2(4,5)]),WHITE,2.4,true)

func _vehicle_caption() -> void:
	var id: int = app.profile.active
	_stripe(827,550,378,78,Color("081223cf"),15)
	_right(condensed,P.NAMES[id].to_upper(),1187,595,43)
	_right(bold,P.STYLES[id]+"    /    PORT AZURE",1184,616,15,ICE)

func _garage() -> void:
	var id = app.garage_id
	var custom = app.profile.cars[id]
	_stripe(605,523,597,105,Color("081223ea"),21)
	_text(condensed,P.NAMES[id].to_upper(),641,565,38)
	_right(bold,P.STYLES[id],1176,561,16,MUTE)
	var info = ["%d KM/H" % roundi(app.stats.top*(1.0+custom.engine*.025)),"%.1f M/S²" % (app.stats.accel*(1.0+custom.engine*.065)),"%d GRIP" % (app.stats.grip+custom.tires*5)]
	for i in info.size():
		_text(display,info[i],640+187*i,606,23,ICE)

func _event_details() -> void:
	if focus >= EVENT_KEYS.size(): return
	var key = EVENT_KEYS[focus]
	var reward = Registry.TABLE[key].payout
	var best = app.profile.best.get(key, 0.0)
	_stripe(783,529,422,82,Color("081223e8"),16)
	_text(bold,"WIN PRIZE",820,556,15,MUTE)
	_text(display,P.money(reward),818,590,26,ICE)
	_right(bold,"PERSONAL BEST",1178,556,15,MUTE)
	_right(display,"%.2f S" % best if best > 0 else "--",1178,590,26)

func _career() -> void:
	var p = app.profile
	_text(bold,"%d / 5 WON     •     +3,500 CR FIRST FOUR     •     +12,500 CR FINAL" % p.career,70,170,17,ICE,HORIZONTAL_ALIGNMENT_LEFT,490)
	for i in P.TOURS.size():
		var y = 213+i*51
		var tint = ICE if i < p.career else (WHITE if i==p.career else MUTE)
		_text(display,"0%d" % (i+1),70,y+13,21,tint)
		_text(condensed,Registry.title(P.TOURS[i]).to_upper(),127,y+13,26,tint)
		_right(bold,"WON" if i < p.career else ("NEXT" if i == p.career else "LOCKED"),483,y+11,15,tint)
		draw_line(Vector2(70,y+28),Vector2(491,y+28),Color("98accc55"))
	_stripe(621,564,580,64,Color("081628e5"))
	_right(display,"%.1f KM     /     %d WINS     /     %d KM/H BEST" % [p.distance/1000,p.wins,roundi(p.max_speed)],1178,604,21,WHITE,525)

func _result() -> void:
	var r = app.result
	_text(bold,Registry.title(app.mode).to_upper()+"    /    %.2f SEC" % r.time,71,174,19,ICE)
	if r.record: _text(bold,"PERSONAL BEST",400,174,17,ICE)
	_text(body,r.detail,70,214,23,WHITE,HORIZONTAL_ALIGNMENT_LEFT,535)
	_text(display,"+ "+P.money(r.payout+r.bonus),70,280,46)
	if r.bonus: _text(bold,"INCLUDES "+P.money(r.bonus)+" CAREER BONUS",71,315,17,ICE)

func _controls() -> void:
	_text(bold,"ACTION",75,171,16,ICE)
	_text(bold,"KEYBOARD",518,171,16,ICE)
	_text(bold,"GAMEPAD",916,171,16,ICE)
	var bindings = app.profile.record("bindings")
	for i in HELP.size():
		var row = HELP[i]
		var y = 206+i*34
		draw_line(Vector2(72,y-24),Vector2(1206,y-24),Color("9faccc33"))
		var keys = []
		var pads = []
		for k in range(1,row.size()):
			keys.append(Actions.key_name(row[k],bindings))
			pads.append(Actions.pad_name(row[k],bindings))
		_text(body,row[0],75,y,20)
		_text(bold,"     ".join(keys),518,y,19,WHITE,HORIZONTAL_ALIGNMENT_LEFT,380)
		_text(bold,"     ".join(pads),916,y,19,MUTE,HORIZONTAL_ALIGNMENT_LEFT,290)

func _point(p: Vector2) -> Vector2:
	return map_origin + p*map_unit

func _map() -> void:
	var network = app.roads
	var bounds = Rect2(-535,-530,1070,1060)
	for node in network.nodes: bounds = bounds.expand(node)
	map_unit = minf((map_bounds.size.x-66)/bounds.size.x,(map_bounds.size.y-44)/bounds.size.y)
	map_origin = map_bounds.get_center()-bounds.get_center()*map_unit
	draw_rect(map_bounds,Color("0b2541"))
	draw_rect(Rect2(_point(Vector2(-498,-492)),Vector2(991,988)*map_unit),Color("182a38"))
	for edge in network.edges:
		draw_line(_point(network.nodes[edge.x]),_point(network.nodes[edge.y]),Color("8394a7"),4,true)
	var racing = app.activity != null
	var route = app.activity.route if racing else app.nav.route
	var target = app.activity.target if racing else app.nav.target
	for i in range(1,route.size()): draw_line(_point(route[i-1]),_point(route[i]),ICE,5,true)
	if target.is_finite():
		draw_circle(_point(target),9,ICE)
		draw_circle(_point(target),4,INK)
	var car = _point(app.player.pos)
	var dir = Vector2(-sin(app.player.yaw),-cos(app.player.yaw))
	var right = Vector2(-dir.y,dir.x)
	draw_circle(car,13,RED)
	draw_colored_polygon(PackedVector2Array([car+dir*10,car-dir*7+right*7,car-dir*4,car-dir*7-right*7]),WHITE)
	_text(display,"N",map_bounds.end.x-42,map_bounds.position.y+36,20)
	_text(bold,network.district(app.player.pos).to_upper(),70,160,20,ICE)
	if app.mode != "free": _text(body,"GPS destinations are available in Free drive.",70,215,19,MUTE)
	elif target.is_finite(): _text(body,"Route active",72,532,18,ICE)

func _activate(key: String, delta: int = 1) -> void:
	if custom() and custom().activate(key,delta):
		_refresh_page()
		return
	if key == "category":
		settings_tab = Settings.PAGES[posmod(Settings.PAGES.find(settings_tab)+delta,Settings.PAGES.size())]
		app.effects.cue("tick")
		_build()
		return
	if key.begins_with("place"):
		var high = Vector2(0, app.roads.bridge_z)
		app.set_destination([Vector2(-480,240),Vector2.ZERO,high,Vector2(480,0),Vector2(0,480)][int(key.right(1))])
	elif key == "clear": app.set_destination(Vector2.INF)
	else: app.command(key,delta)

## Rebuild rows after a page changed its data, keeping the selection.
func _refresh_page() -> void:
	if not custom(): return
	var key = panel[focus].key if focus < panel.size() else ""
	_build()
	for i in panel.size():
		if panel[i].key == key: focus = i

func _move(idx: int) -> void:
	if idx == focus or panel.is_empty(): return
	focus = posmod(idx,panel.size())
	app.effects.cue("tick")

func handle(event: InputEvent) -> void:
	if panel.is_empty(): return
	if event is InputEventMouse:
		var at: Vector2 = (event.position-inset)/unit
		var clicked = event is InputEventMouseButton and event.pressed
		if clicked and event.button_index == MOUSE_BUTTON_RIGHT:
			_activate("back")
			return
		if clicked and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_move(focus+(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
			return
		if page=="map" and app.mode=="free" and clicked and map_bounds.has_point(at): app.set_destination((at-map_origin)/map_unit)
		for i in panel.size():
			var row = panel[i]
			if row.rect.has_point(at):
				_move(i)
				if clicked and event.button_index == MOUSE_BUTTON_LEFT:
					_activate(row.key,-1 if row.adjustable and at.x < row.rect.end.x-154 else 1)
				return
		return
	var code = 0
	if event is InputEventKey and event.pressed:
		code = event.keycode
		if event.echo and code not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: return
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,
			JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_BACK:KEY_M,
			JOY_BUTTON_LEFT_SHOULDER:KEY_Q,JOY_BUTTON_RIGHT_SHOULDER:KEY_E}.get(event.button_index,0)
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		if absf(event.axis_value)>.72 and stick_neutral[event.axis]:
			stick_neutral[event.axis] = false
			if event.axis == JOY_AXIS_LEFT_X: code = KEY_RIGHT if event.axis_value>0 else KEY_LEFT
			else: code = KEY_DOWN if event.axis_value>0 else KEY_UP
	match code:
		KEY_ESCAPE,KEY_BACKSPACE: _activate("back")
		KEY_M:
			if page == "map": _activate("back")
		KEY_UP,KEY_W: _move(focus-1)
		KEY_DOWN,KEY_S: _move(focus+1)
		KEY_Q,KEY_E:
			if page=="garage": _activate("car",-1 if code==KEY_Q else 1)
			elif page=="settings":
				focus = 0
				_activate("category",-1 if code==KEY_Q else 1)
		KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D:
			if panel[focus].adjustable: _activate(panel[focus].key,-1 if code in [KEY_LEFT,KEY_A] else 1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: _activate(panel[focus].key)
