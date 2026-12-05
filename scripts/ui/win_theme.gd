class_name WinTheme
extends RefCounted
## The "PANES 96" look: an original homage to mid-90s desktop UIs, drawn procedurally
## (bevels, icons, cursors) with our own pixel font. No third-party art.

const FACE := Color8(192, 192, 192)
const LIGHT := Color8(255, 255, 255)
const LIGHT2 := Color8(223, 223, 223)
const SHADOW := Color8(128, 128, 128)
const DARK := Color8(0, 0, 0)
const NAVY := Color8(0, 0, 128)
const TEAL := Color8(0, 128, 128)
const TIP := Color8(255, 255, 225)

static var _theme: Theme
static var _fonts := {}
static var _icons := {}


static func font(kind := "ui") -> FontFile:
	if not _fonts.has(kind):
		var f: FontFile = load("res://assets/fonts/%s.fnt" % kind)
		f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.hinting = TextServer.HINTING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_fonts[kind] = f
	return _fonts[kind]


## 2-pixel bevel texture. style: raised | sunken | window | flat_sunken | field
static func bevel_tex(style: String, face := FACE) -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(face)
	var tl_o: Color
	var tl_i: Color
	var br_o: Color
	var br_i: Color
	match style:
		"raised":
			tl_o = LIGHT; tl_i = LIGHT2; br_o = DARK; br_i = SHADOW
		"window":
			tl_o = LIGHT2; tl_i = LIGHT; br_o = DARK; br_i = SHADOW
		"sunken", "field":
			tl_o = SHADOW; tl_i = DARK; br_o = LIGHT; br_i = LIGHT2
		"thin_sunken":
			tl_o = SHADOW; tl_i = face; br_o = LIGHT; br_i = face
		"thin_raised":
			tl_o = LIGHT; tl_i = face; br_o = SHADOW; br_i = face
		_:
			tl_o = face; tl_i = face; br_o = face; br_i = face
	for i in 8:
		img.set_pixel(i, 7, br_o); img.set_pixel(7, i, br_o)
		img.set_pixel(i, 0, tl_o); img.set_pixel(0, i, tl_o)
	for i in range(1, 7):
		img.set_pixel(i, 6, br_i); img.set_pixel(6, i, br_i)
		img.set_pixel(i, 1, tl_i); img.set_pixel(1, i, tl_i)
	img.set_pixel(0, 7, br_o if style != "window" else br_o)
	img.set_pixel(7, 0, br_o)
	return ImageTexture.create_from_image(img)


static func box(style: String, face := FACE, margin := 4) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = bevel_tex(style, face)
	for s in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sb.set_texture_margin(s, 2)
		sb.set_content_margin(s, margin)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


static func flat(c: Color, margin := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_content_margin_all(margin)
	return sb


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("ui")
	t.default_font_size = 11
	for c in ["Label", "Button", "CheckBox", "LineEdit", "ItemList", "PopupMenu", "RichTextLabel",
			"TextEdit", "OptionButton", "CheckButton", "TooltipLabel", "MenuButton"]:
		t.set_color("font_color", c, DARK)
		t.set_font("font", c, font("ui"))
		t.set_font_size("font_size", c, 11)
	t.set_color("default_color", "RichTextLabel", DARK)
	t.set_font("normal_font", "RichTextLabel", font("ui"))
	t.set_font("bold_font", "RichTextLabel", font("ui_bold"))
	t.set_font("mono_font", "RichTextLabel", font("mono"))
	t.set_font_size("normal_font_size", "RichTextLabel", 11)
	t.set_font_size("bold_font_size", "RichTextLabel", 11)
	t.set_font_size("mono_font_size", "RichTextLabel", 11)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	for c in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, box("raised", FACE, 4))
		t.set_stylebox("hover", c, box("raised", FACE, 4))
		t.set_stylebox("pressed", c, box("sunken", FACE, 4))
		t.set_stylebox("hover_pressed", c, box("sunken", FACE, 4))
		t.set_stylebox("disabled", c, box("raised", FACE, 4))
		var fc := StyleBoxFlat.new()   # keyboard/gamepad focus ring, drawn inside the bevel
		fc.draw_center = false
		fc.set_border_width_all(1)
		fc.border_color = DARK
		fc.set_expand_margin_all(-4)
		t.set_stylebox("focus", c, fc)
		t.set_color("font_hover_color", c, DARK)
		t.set_color("font_pressed_color", c, DARK)
		t.set_color("font_focus_color", c, DARK)
		t.set_color("font_hover_pressed_color", c, DARK)
		t.set_color("font_disabled_color", c, SHADOW)
	t.set_stylebox("normal", "LineEdit", box("field", LIGHT, 4))
	t.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	t.set_stylebox("read_only", "LineEdit", box("field", FACE, 4))
	t.set_color("caret_color", "LineEdit", DARK)
	t.set_color("selection_color", "LineEdit", NAVY)
	t.set_color("font_selected_color", "LineEdit", LIGHT)
	t.set_font("font", "LineEdit", font("mono"))
	t.set_stylebox("panel", "Panel", box("window"))
	t.set_stylebox("panel", "PanelContainer", box("window"))
	t.set_stylebox("panel", "ItemList", box("field", LIGHT, 3))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", flat(NAVY))
	t.set_stylebox("selected_focus", "ItemList", flat(NAVY))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("hovered", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "ItemList", LIGHT)
	t.set_color("font_hovered_color", "ItemList", DARK)
	t.set_constant("v_separation", "ItemList", 1)
	t.set_stylebox("panel", "PopupMenu", box("window", FACE, 3))
	t.set_stylebox("hover", "PopupMenu", flat(NAVY))
	t.set_color("font_hover_color", "PopupMenu", LIGHT)
	t.set_stylebox("panel", "TooltipPanel", flat(TIP, 3))
	t.set_color("font_color", "TooltipLabel", DARK)
	# scrollbars
	for sc in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sc, box("thin_sunken", Color8(220, 220, 220), 0))
		t.set_stylebox("grabber", sc, box("raised", FACE, 0))
		t.set_stylebox("grabber_highlight", sc, box("raised", FACE, 0))
		t.set_stylebox("grabber_pressed", sc, box("raised", FACE, 0))
	# checkboxes & sliders
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false))
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_hover_color", "CheckBox", DARK)
	t.set_color("font_pressed_color", "CheckBox", DARK)
	t.set_color("font_hover_pressed_color", "CheckBox", DARK)
	t.set_color("font_focus_color", "CheckBox", DARK)
	t.set_stylebox("slider", "HSlider", box("sunken", LIGHT, 2))
	t.set_icon("grabber", "HSlider", _slider_grabber())
	t.set_icon("grabber_highlight", "HSlider", _slider_grabber())
	t.set_stylebox("grabber_area", "HSlider", StyleBoxEmpty.new())
	t.set_stylebox("grabber_area_highlight", "HSlider", StyleBoxEmpty.new())
	_theme = t
	return t


static func _check_icon(on: bool) -> ImageTexture:
	var img := Image.create(13, 13, false, Image.FORMAT_RGBA8)
	img.fill(LIGHT)
	for i in 13:
		img.set_pixel(i, 0, SHADOW); img.set_pixel(0, i, SHADOW)
		img.set_pixel(i, 12, LIGHT); img.set_pixel(12, i, LIGHT)
	for i in range(1, 12):
		img.set_pixel(i, 1, DARK); img.set_pixel(1, i, DARK)
		img.set_pixel(i, 11, LIGHT2); img.set_pixel(11, i, LIGHT2)
	if on:
		for p in [Vector2i(3, 5), Vector2i(3, 6), Vector2i(3, 7), Vector2i(4, 6), Vector2i(4, 7), Vector2i(4, 8),
				Vector2i(5, 7), Vector2i(5, 8), Vector2i(5, 9), Vector2i(6, 6), Vector2i(6, 7), Vector2i(6, 8),
				Vector2i(7, 5), Vector2i(7, 6), Vector2i(7, 7), Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6),
				Vector2i(9, 3), Vector2i(9, 4), Vector2i(9, 5)]:
			img.set_pixelv(p, DARK)
	return ImageTexture.create_from_image(img)


static func _slider_grabber() -> ImageTexture:
	var img := Image.create(11, 19, false, Image.FORMAT_RGBA8)
	img.fill(FACE)
	for y in 19:
		img.set_pixel(0, y, LIGHT); img.set_pixel(10, y, DARK); img.set_pixel(9, y, SHADOW)
	for x in 11:
		img.set_pixel(x, 0, LIGHT); img.set_pixel(x, 18, DARK)
	return ImageTexture.create_from_image(img)


## Pixel-art icons from character maps. Palette keys below.
const ICON_PAL := {
	".": Color(0, 0, 0, 0), "k": Color8(0, 0, 0), "w": Color8(255, 255, 255), "g": Color8(192, 192, 192),
	"d": Color8(128, 128, 128), "n": Color8(0, 0, 128), "b": Color8(0, 0, 255), "t": Color8(0, 128, 128),
	"c": Color8(0, 255, 255), "y": Color8(255, 255, 0), "o": Color8(128, 128, 0), "r": Color8(255, 0, 0),
	"m": Color8(128, 0, 0), "e": Color8(0, 128, 0), "l": Color8(0, 255, 0), "p": Color8(128, 0, 128),
	"s": Color8(200, 160, 100), "u": Color8(120, 80, 40), "f": Color8(255, 220, 160),
}
const ICONS := {
	"ide": [
		"................",
		".kkkkkkkkkkkkkk.",
		".kggggggggggggk.",
		".kgkkkkkkkkkkgk.",
		".kgklllk.....gk.",
		".kgk..lllk...gk.",
		".kgkllk.rrr..gk.",
		".kgk...r.r.r.gk.",
		".kgkll..rrr..gk.",
		".kgkkkkkkkkkkgk.",
		".kggggggggggggk.",
		".kkkkkkkkkkkkkk.",
		"......kggk......",
		"....kkkkkkkk....",
		"...kgggggggggk..",
		"...kkkkkkkkkkk..",
	],
	"mail": [
		"................",
		"................",
		"..kkkkkkkkkkkk..",
		"..kwwwwwwwwwwk..",
		"..kkwwwwwwwwkk..",
		"..kwkwwwwwwkwk..",
		"..kwwkwwwwkwwk..",
		"..kwwwkwwkwwwk..",
		"..kwwwwkkwwwwk..",
		"..kwwwwwwwwwwk..",
		"..kwwwwwwwwwwk..",
		"..kkkkkkkkkkkk..",
		"............rr..",
		"...........rrrr.",
		"............rr..",
		"................",
	],
	"bug": [
		"................",
		"....k......k....",
		".....k....k.....",
		"......kkkk......",
		".....krrrrk.....",
		"..kk.krrkrk.kk..",
		"....kkrrrrkk....",
		"...k.krkrrk.k...",
		"..k..krrrkrk.k..",
		".....krrrrrk....",
		"...kkkrkrrrkkk..",
		"..k..krrrrrk..k.",
		"......kkkkk.....",
		"................",
		"................",
		"................",
	],
	"bin": [
		"................",
		".....kkkkkk.....",
		"...kkggggggkk...",
		"..kwwwwwwwwwwk..",
		"..kkkkkkkkkkkk..",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"...kgwgdgwgdk...",
		"....kgwgdgwk....",
		"....kkkkkkkk....",
		"................",
		"................",
	],
	"coffee": [
		"................",
		"....d..d........",
		".....d..d.......",
		"....d..d........",
		"................",
		"..kkkkkkkkk.....",
		"..kwwwwwwwkkk...",
		"..kwuuuuuwk.k...",
		"..kwwwwwwwk.k...",
		"..kwwwwwwwkkk...",
		"..kwwwwwwwk.....",
		"...kwwwwwk......",
		"....kkkkk.......",
		"................",
		"................",
		"................",
	],
	"error": [
		"................",
		".....kkkkkk.....",
		"...kkrrrrrrkk...",
		"..krrrrrrrrrrk..",
		".krrwwrrrrwwrrk.",
		".krrrwwrrwwrrrk.",
		"krrrrrwwwwrrrrrk",
		"krrrrrrwwrrrrrrk",
		"krrrrrwwwwrrrrrk",
		".krrrwwrrwwrrrk.",
		".krrwwrrrrwwrrk.",
		"..krrrrrrrrrrk..",
		"...kkrrrrrrkk...",
		".....kkkkkk.....",
		"................",
		"................",
	],
	"info": [
		"................",
		".....kkkkkk.....",
		"...kkwwwwwwkk...",
		"..kwwwwbbwwwwk..",
		".kwwwwwbbwwwwwk.",
		".kwwwwwwwwwwwwk.",
		"kwwwwwbbbwwwwwwk",
		"kwwwwwwbbwwwwwwk",
		"kwwwwwwbbwwwwwwk",
		".kwwwwwbbwwwwwk.",
		".kwwwwbbbbwwwwk.",
		"..kwwwwwwwwwwk..",
		"...kkwwwwwwkk...",
		".....kkkkkk.....",
		"................",
		"................",
	],
	"warn": [
		"................",
		".......kk.......",
		"......kyyk......",
		"......kyyk......",
		".....kyyyyk.....",
		".....kykkyk.....",
		"....kyykkyyk....",
		"....kyykkyyk....",
		"...kyyykkyyyk...",
		"...kyyyyyyyyk...",
		"..kyyyykkyyyyk..",
		"..kyyyykkyyyyk..",
		".kyyyyyyyyyyyyk.",
		".kkkkkkkkkkkkkk.",
		"................",
		"................",
	],
	"duck": [
		"................",
		".......kkk......",
		"......kyyyk.....",
		"......kykyyk....",
		"......kyyyyooo..",
		"......kyyyk.....",
		"..k...kyyk......",
		"..kykkyyyyk.....",
		"..kyyyyyyyyk....",
		"...kyyyyyyyk....",
		"....kyyyyyk.....",
		".....kkkkk......",
		"................",
		"................",
		"................",
		"................",
	],
	"floppy": [
		"................",
		".nnnnnnnnnnnnn..",
		".nnggggggggnnnn.",
		".nnggggkgggnnnn.",
		".nnggggkgggnnnn.",
		".nnggggggggnnnn.",
		".nnnnnnnnnnnnnn.",
		".nnwwwwwwwwwwnn.",
		".nnwkkkkkkkkwnn.",
		".nnwwwwwwwwwwnn.",
		".nnwkkkkkkwwwnn.",
		".nnwwwwwwwwwwnn.",
		".nnnnnnnnnnnnnn.",
		"................",
		"................",
		"................",
	],
	"star": [
		"................",
		".......kk.......",
		"......kyyk......",
		"......kyyk......",
		".kkkkkkyykkkkkk.",
		".kyyyyyyyyyyyyk.",
		"..kyyyyyyyyyyk..",
		"...kyyyyyyyyk...",
		"....kyyyyyyk....",
		"...kyyyyyyyyk...",
		"...kyyykkyyyk...",
		"..kyyk....kyyk..",
		"..kkk......kkk..",
		"................",
		"................",
		"................",
	],
	"page": [
		"................",
		"..kkkkkkkkk.....",
		"..kwwwwwwwkk....",
		"..kwkkkkwwkwk...",
		"..kwwwwwwwkkkk..",
		"..kwkkkkkkwwwk..",
		"..kwwwwwwwwwwk..",
		"..kwkkkkkkkwwk..",
		"..kwwwwwwwwwwk..",
		"..kwkkkkkwwwwk..",
		"..kwwwwwwwwwwk..",
		"..kwkkrrkkkwwk..",
		"..kwwwwwwwwwwk..",
		"..kkkkkkkkkkkk..",
		"................",
		"................",
	],
	"computer": [
		"................",
		"..kkkkkkkkkkkk..",
		"..kggggggggggk..",
		"..kgttttttttgk..",
		"..kgttttttttgk..",
		"..kgttttttttgk..",
		"..kgttttttttgk..",
		"..kggggggggggk..",
		"..kkkkkkkkkkkk..",
		"......kggk......",
		"..kkkkkkkkkkkk..",
		".kgggggggggggdk.",
		".kgdgdgdgdgdgdk.",
		".kkkkkkkkkkkkkk.",
		"................",
		"................",
	],
	"paint": [
		"................",
		"..kkkkkkkkkkkk..",
		"..kwwwwwwwwwwk..",
		"..kwrrryybbwwk..",
		"..kwrrryybbwwk..",
		"..kwlleeppwwwwk.",
		"..kwlleeppwwwwk.",
		"..kwwwwwwwwwwk..",
		"..kkkkkkkkkkkk..",
		"..........su....",
		".........suu....",
		"........suuu....",
		".......suukk....",
		"......suk.......",
		".....ssk........",
		"................",
	],
	"stack": [
		"................",
		".k............k.",
		".k.....yyy....k.",
		".k......y.....k.",
		".k............k.",
		".k............k.",
		".k.rr.........k.",
		".k.rr.....bb..k.",
		".k.rrcc...bb..k.",
		".k.ttcc..bbbb.k.",
		".k.ttccyy.bbb.k.",
		".k.ttttyyyyyy.k.",
		".kkkkkkkkkkkkkk.",
		"................",
		"................",
		"................",
	],
	"pinball": [
		"................",
		"...nnnnnnnnnn...",
		"..nccccyccccn...",
		".nc.........cn..",
		".nc..rrr..r..cn.",
		".nc.rrrrr.r..cn.",
		".nc..rrr.....cn.",
		".nc....yyy...cn.",
		".nc...yyyyy..cn.",
		".nc....yyy...cn.",
		".nc..........cn.",
		".ncyyyyy..yyyyn.",
		"..nccccccccccn..",
		"...nnnnnnnnnn...",
		"................",
		"................",
	],
}


static func icon(icon_name: String, scale := 1) -> ImageTexture:
	var key := "%s@%d" % [icon_name, scale]
	if _icons.has(key):
		return _icons[key]
	var rows: Array = ICONS.get(icon_name, ICONS["info"])
	var img := Image.create(16 * scale, 16 * scale, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var c: Color = ICON_PAL.get(rows[y][x], Color(0, 0, 0, 0))
			for sy in scale:
				for sx in scale:
					img.set_pixel(x * scale + sx, y * scale + sy, c)
	var tex := ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex


## Software cursors (arrow / hourglass) as textures.
static func cursor(kind: String) -> ImageTexture:
	var key := "cursor_" + kind
	if _icons.has(key):
		return _icons[key]
	var rows: Array
	if kind == "wait":
		rows = [
			"kkkkkkkkkkk", "kwwwwwwwwwk", "kkkkkkkkkkk", ".kwwwwwwwk.", ".kwyyyyywk.", ".kwwyyywwk.",
			"..kwwywwk..", "...kwwwk...", "...kwywk...", "..kwwywwk..", ".kwwwywwwk.", ".kwwyyywwk.",
			".kwyyyyywk.", "kkkkkkkkkkk", "kwwwwwwwwwk", "kkkkkkkkkkk",
		]
	else:
		rows = [
			"k..........", "kk.........", "kwk........", "kwwk.......", "kwwwk......", "kwwwwk.....",
			"kwwwwwk....", "kwwwwwwk...", "kwwwwwwwk..", "kwwwwwwwwk.", "kwwwwwkkkkk", "kwwkwwk....",
			"kwk.kwwk...", "kk..kwwk...", "k....kwwk..", ".....kwwk..", "......kk...",
		]
	var img := Image.create(11, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in 11:
			img.set_pixel(x, y, ICON_PAL.get(rows[y][x], Color(0, 0, 0, 0)))
	var tex := ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex


static func label(text: String, kind := "ui", color := DARK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", color)
	return l
