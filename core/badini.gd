extends RefCounted
## Arabic-script Northern Kurdish (Badini). Every visible text passes through
## localize(), which finds its words in core/badini_text.gd; see that file for how
## to add some. Text that a player typed goes through raw() and is never translated.

const Words = preload("res://core/badini_text.gd")
const FACE = preload("res://fonts/badini/NotoSansArabic-Bold.ttf")
## Invisible marks. MARK starts a translated text that does not begin with an Arabic
## letter, so that it still runs from right to left and is known to be finished. Latin words and figures with signs are isolated between FROM and
## TO; what a player typed between ALIEN and TO, where it decides its own direction.
const MARK := "\u200f"
const FROM := "\u2066"
const ALIEN := "\u2068"
const TO := "\u2069"
## While a text is looked up, each figure and each typed text is one private character.
const FIGURE := 0xE000
const TYPED := 0xE800
const MOST := 800

static var enabled := false
## While set to a dictionary, every text that is shown is collected in it: {text: shown}.
static var heard: Variant = null

static var _done := {} # source text: finished text
static var _forms := {} # text without its figures: translation without its figures
static var _patterns: Array = [] # [regex, translation, [name of each group], only for a whole text, across parts]
static var _names := {} # names that stay in Latin letters
static var _atom: RegEx
static var _letters: RegEx
static var _gaps: Array[RegEx] = []
static var _run: RegEx
static var _kurdish: RegEx


static func support(font: Font) -> Font:
	if not font.fallbacks.has(FACE):
		font.fallbacks = [FACE]
	return font


## Is this text read from right to left?
static func rtl(value: String) -> bool:
	if value.is_empty(): return false
	var first := value.unicode_at(0)
	return first == 0x200f or first >= 0x600 and first < 0x700


## Something a player typed (names, chat, rooms, plates) or a key: shown as it is.
static func raw(value: String) -> String:
	return ALIEN + value + TO if enabled and not value.is_empty() else value


## Names of keys and gamepad buttons stay as they are printed on them; directions do not.
static func key(name: String) -> String:
	if not enabled: return name
	var out := PackedStringArray()
	for part in name.split(" / "):
		var words := localize(part) if part.contains(" ") or part in ["Up", "Down", "Left", "Right"] else part
		out.append(raw(part) if words == part else words)
	return " / ".join(out)


## The unit alone, as it is written behind a figure: "S" is a unit here and a key elsewhere.
static func unit(name: String) -> String:
	return Words.TEXT.get("# " + name.to_lower(), name).trim_prefix("# ") if enabled and name in ["S", "M", "KG"] else name


## The size in which a finished text fits on a button.
static func fit(font: Font, text: String, px: int, width: float) -> int:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return px if wide <= width else maxi(11, floori(px * width / wide))


## A piece of an already translated text, for callers that break lines themselves.
static func piece(value: String) -> String:
	return MARK + value if enabled and not rtl(value) else value


static func localize(value: String) -> String:
	if not enabled: return _apart(value)
	if rtl(value) or value.is_empty(): return value
	var text: Variant = _done.get(value)
	if text == null:
		if _done.size() >= MOST: _done.clear()
		text = _translate(value)
		_done[value] = text
	if heard != null: heard[value] = text
	return text


## In English, a Kurdish name must not turn the figures beside it around ("+60 XP").
static func _apart(value: String) -> String:
	if _kurdish == null: _kurdish = RegEx.create_from_string("[\\x{0600}-\\x{06ff}](?:[\\x{0600}-\\x{06ff} ]*[\\x{0600}-\\x{06ff}])?")
	var hit := _kurdish.search(value)
	if hit == null or hit.get_string().length() == value.length() or value.contains(ALIEN): return value
	return _kurdish.sub(value, ALIEN + "$0" + TO, true)


static func _translate(value: String) -> String:
	if _patterns.is_empty(): _prepare()
	if Words.TEXT.has(value): return piece(_finish(Words.TEXT[value], [])) # exactly these capitals
	if Words.TEXT.has(value.to_lower()): # with its figures
		return piece(_finish(Words.TEXT[value.to_lower()], []))
	# What was typed comes out first, so that no rule below ever sees it.
	var atoms: Array[String] = []
	var form := ""
	var from := 0
	for hit in _atom.search_all(value):
		form += value.substr(from, hit.get_start() - from) + String.chr((TYPED if hit.get_string().begins_with(ALIEN) else FIGURE) + atoms.size())
		atoms.append(hit.get_string())
		from = hit.get_end()
	form += value.substr(from)
	if _letters.search(form) == null: # nothing to translate, or Badini already
		return piece(value) if _arabic(form) else value
	var out: Variant = _forms.get(form)
	if out == null:
		if _forms.size() >= MOST: _forms.clear()
		out = _phrase(form, true)
		_forms[form] = out
	if out == form and not _arabic(out): return value
	return piece(_finish(out, atoms))


## The translation of a text or part of one. "" when unknown, or with "partly" the
## text itself, with the parts that are known translated.
static func _phrase(form: String, partly := false) -> String:
	var trimmed := form.strip_edges()
	if trimmed.is_empty() or _letters.search(trimmed) == null: return form
	if trimmed != form:
		var inner := _phrase(trimmed, partly)
		return form.replace(trimmed, inner) if not inner.is_empty() else ""
	# 1. Word for word
	var key := ""
	var order: Array[String] = []
	for i in form.length():
		var c := form.unicode_at(i)
		if c >= FIGURE and c < TYPED + 256:
			key += "#" if c < TYPED else "@"
			order.append(form[i])
		else: key += form[i]
	if Words.TEXT.has(key): return _fill(Words.TEXT[key], order)
	key = key.to_lower()
	if Words.TEXT.has(key): return _fill(Words.TEXT[key], order)
	if _names.has(key): return form
	# 2. A sentence with names in it
	var out := _sentence(form, partly, true)
	if not out.is_empty(): return out
	# 3. Parts side by side: "A   /   B", and then "A     B"
	for gap in _gaps:
		var gaps := gap.search_all(form)
		if gaps.is_empty(): continue
		var from := 0
		for hit in gaps:
			out += _part(form.substr(from, hit.get_start() - from), partly) + hit.get_string()
			from = hit.get_end()
		return out + _part(form.substr(from), partly)
	out = _sentence(form, partly, false)
	if not out.is_empty(): return out
	# 4. Lists and "label: value"
	for mark: Array in [[", ", "، "], [": ", ": "]]:
		if not form.contains(mark[0]): continue
		var parts := PackedStringArray()
		for part in form.split(mark[0]): parts.append(_phrase(part))
		if "" not in parts: return mark[1].join(parts)
	return form if partly else ""


## A text with other texts in it. wide: only those that go across parts side by side.
static func _sentence(form: String, whole: bool, wide: bool) -> String:
	for pattern: Array in _patterns:
		if pattern[4] != wide or pattern[3] and not whole: continue
		var hit: RegExMatch = pattern[0].search(form)
		if hit == null: continue
		var out: String = pattern[1]
		for name: String in pattern[2]:
			var inner := hit.get_string("g" + name.trim_prefix("="))
			inner = ALIEN + inner + TO if name.begins_with("=") else _phrase(inner)
			if inner.is_empty():
				out = ""
				break
			out = out.replace("{" + name + "}", inner)
		if out.is_empty(): continue
		var order: Array[String] = []
		for i in range(1, hit.get_group_count() + 1):
			if hit.names.find_key(i) == null: order.append(hit.get_string(i))
		return _fill(out, order)
	return ""


static func _part(form: String, partly: bool) -> String:
	var out := _phrase(form, partly)
	return form if out.is_empty() else out


## Put figures and typed texts back in place of # and @, in order or by number (#2).
static func _fill(text: String, order: Array[String]) -> String:
	if order.is_empty(): return text
	var out := ""
	var next := 0
	var i := 0
	while i < text.length():
		if text[i] in ["#", "@"]:
			var at := next
			if i + 1 < text.length() and text.unicode_at(i + 1) >= 49 and text.unicode_at(i + 1) <= 57:
				at = text.unicode_at(i + 1) - 49
				i += 1
			else: next += 1
			if at < order.size(): out += order[at]
		else: out += text[i]
		i += 1
	return out


static func _finish(text: String, atoms: Array[String]) -> String:
	for i in atoms.size():
		text = text.replace(String.chr(FIGURE + i), atoms[i])
	# Isolate everything that is read from left to right.
	var out := ""
	var from := 0
	for hit in _run.search_all(text):
		var run := hit.get_string()
		out += text.substr(from, hit.get_start() - from)
		out += run if run.begins_with(ALIEN) or run.is_valid_float() and run[0] not in ["+", "-"] else FROM + run + TO
		from = hit.get_end()
	out += text.substr(from)
	for i in atoms.size():
		out = out.replace(String.chr(TYPED + i), atoms[i])
	return out


static func _arabic(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= 0x600 and c < 0x700: return true
	return false


static func _prepare() -> void:
	_atom = RegEx.create_from_string("\\x{2068}[^\\x{2069}]*\\x{2069}?|(?<![A-Za-z\\d_/.])[+\\-]?[x×]?\\d+(?:[.,:]\\d+)*(?: ?/ ?\\d+(?:[.,:]\\d+)*)?(?:%|°|x(?![A-Za-z]))?(?![A-Za-z\\d])")
	_letters = RegEx.create_from_string("[A-Za-z]")
	_gaps = [RegEx.create_from_string(" {2,}[/|] *| *[/|] {2,}| *[•·] *"), RegEx.create_from_string(" {2,}")]
	_run = RegEx.create_from_string("\\x{2068}[^\\x{2069}]*\\x{2069}|(?<![{A-Za-z0-9_])[+\\-×#]?[A-Za-z0-9](?:[A-Za-z0-9%°×²+\\-/.,:'&_]| (?=[A-Za-z0-9+/×']))*(?<![,:.'/])")
	for name: String in Words.KEEP: _names[name.to_lower()] = true
	# Cars and songs keep the names they have, also those added later.
	for car: Dictionary in load("res://vehicles/catalog.gd").DATA:
		for name: String in [car.title, car.get("maker", car.title)]: _names[name.to_lower()] = true
	for station: Dictionary in load("res://audio/composer.gd").STATIONS:
		for first: String in station.words[0]:
			for second: String in station.words[1]: _names[(first + " " + second).to_lower()] = true
	var slot := RegEx.create_from_string("\\{(=?\\d)\\}")
	var list := Words.TEXT.keys().filter(func(key: String): return slot.search(key) != null)
	# The longest first, and last those that begin with a name: they match the most.
	list.sort_custom(func(a: String, b: String): return a.length() - 1000 * int(a.begins_with("{=")) > b.length() - 1000 * int(b.begins_with("{=")))
	for key: String in list:
		var source := "(?i)^"
		var names: Array = []
		var from := 0
		for hit in slot.search_all(key):
			source += _escape(key.substr(from, hit.get_start() - from)) + "(?<g%s>.+?)" % hit.get_string(1).trim_prefix("=")
			names.append(hit.get_string(1))
			from = hit.get_end()
		_patterns.append([RegEx.create_from_string(source + _escape(key.substr(from)) + "$"), Words.TEXT[key], names, key.begins_with("{="), key.contains("  ")])


static func _escape(text: String) -> String:
	for c in ["\\", ".", "+", "*", "?", "(", ")", "[", "]", "|", "^", "$"]: text = text.replace(c, "\\" + c)
	return text.replace("#", "([\\x{E000}-\\x{E0FF}])").replace("@", "([\\x{E800}-\\x{E8FF}])")
