class_name FcKit
extends Object
## The look of an interface: a theme, fonts, colors, and functions that build controls.
##
## Set [method theme] on your topmost control. Sizes are in canvas units and grow with the player's
## text size. After a change of text size or contrast, [method restyle] updates everything on the
## screen.

const TEXT_SIZES: Array[float] = [0.8, 1.0, 1.25, 1.5, 2.0] ## Text sizes a player can choose from.
const BODY := 15                    ## Font size of normal text, the smallest one, for a window 900 units high.
const ITEM := 16                    ## Font size of the entries of a list.
const READING := 18                 ## Font size of important values.
const NAME := 20                    ## Font size of the name on a card.
const HEADING := 22                 ## Font size of a heading.
const SUM := 25                     ## Font size of the most important number on a card.
const TITLE := 28                   ## Font size of a title.
const GAME := 74.0                  ## Font size of the name of the game.
const CAPITAL := 0.69               ## Height of a capital letter in the font Saira, as a share of the font size.
const MARGIN := 23.0                ## Distance between panels and the edge of the window, at any text size.
const GAP := 3.0                    ## Distance between two panels.
const PLATE := 40.0                 ## Height of a button at the edge of a page.
const FRAMED := &"framed"           ## Group of the controls that have an [method outline].
const TELLS := &"tells"             ## Group of the controls that [method tells] has given a description.

static var text_scale := 1.0        ## Size of all text, set by the player.
static var high_contrast := false   ## If [code]true[/code], lines and colors are stronger. Set by the player.
static var color_set := &"standard" ## Colors for friend and foe, set by the player.

static var ink: Color               ## Color of the background, and of text on a light [member bar].
static var plate: Color             ## Color of raised parts, such as buttons.
static var lit: Color               ## Color of the highlighted row or button.
static var line: Color              ## Color of thin lines.
static var edge: Color              ## Color of the outline of a panel.
static var glass: Color             ## Color of a panel that covers the scene.
static var bar: Color               ## Color of a light bar, for the most important thing.
static var bone: Color              ## Color of normal text.
static var quiet: Color             ## Color of labels and units.
static var dim: Color               ## Color of what cannot be used now.
static var ours: Color              ## Color of the player's own ship and choices.
static var good: Color              ## Color of friends and gains.
static var bad: Color               ## Color of enemies and losses.
static var mark: Color              ## Color of missions and warnings.

## Width of a thin line. Set it to 2 if the window makes the canvas smaller than 900 lines.
static var hair := 1
## If [code]true[/code], the text is too large for two columns. Your game sets it. A
## [method picture] is then half as high.
static var tight := false
static var regular: Font            ## Font of sentences and lists.
static var strong: Font             ## Bold font.
static var wide: Font               ## Font of names, numbers and short labels in capitals.
static var _theme: Theme


## Returns the theme. Set it on your topmost control.
static func theme() -> Theme:
	if not _theme:
		_theme = Theme.new()
		restyle()
	return _theme


## Returns the color to use on a light [member bar] in place of [param color], because bright colors
## cannot be read there.
static func on_bar(color: Color) -> Color:
	return Color.from_ok_hsl(color.ok_hsl_h, 0.95, 0.4) if color in [good, bad] else ink


## Gives these labels the same width, that of the longest text, so that what follows them lines up.
## The width is at least [param least] and at most [param most].
static func align(labels: Array[Label], least := 0.0, most := INF) -> void:
	var wide := least
	for each in labels:
		wide = maxf(wide, span(each.text, each.theme_type_variation if each.theme_type_variation else &"Label"))
	for each in labels:
		each.custom_minimum_size.x = minf(wide, most)


## Returns the width of a text in the label style [param kind].
static func span(text: String, kind: StringName) -> float:
	return theme().get_font(&"font", kind).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, theme().get_font_size(&"font_size", kind)).x + 1.0


## Returns a length that grows with the text size, in multiples of the size of normal text.
static func em(count: float) -> float:
	return roundf(count * BODY * text_scale)


## Returns a length that grows with the text size, in canvas units.
static func px(length: float) -> float:
	return roundf(length * text_scale)


## Updates the theme after a change of [member text_scale], [member high_contrast] or
## [member color_set]. Controls that use the theme follow by themselves.
static func restyle() -> void:
	if not _theme:
		_theme = Theme.new()
	_colors()
	_fonts()
	_theme.default_font = regular
	_theme.default_font_size = _size(BODY)
	_labels()
	_buttons()
	_fields()
	_bars()
	_panels()


static func _size(base: int) -> int:
	return roundi(base * text_scale)


static func _colors() -> void:
	ink = Color("0b1015")
	plate = Color("16202a")
	lit = Color("263543")
	line = Color("33424f")
	bar = Color("a9c0c9")
	bone = Color("eef4f8")
	quiet = Color("9fb2c1")
	dim = Color("7f91a0")
	ours = Color("7fd4ff")
	good = Color("6fe0b0")
	bad = Color("ff6f59")
	mark = Color("ffc24a")
	match color_set:
		&"red_green":
			good = Color("8fb4ff")
			bad = Color("ff8f2e")
			mark = Color("f7e463")
		&"blue_yellow":
			ours = Color("e2ecf2")
			good = Color("5fd9c6")
			bad = Color("ff5f78")
			mark = Color.WHITE
	if high_contrast:
		ink = Color.BLACK
		plate = Color.BLACK
		lit = Color("2f4354")
		line = Color("a9c0c9")
		bar = Color.WHITE
		bone = Color.WHITE
		quiet = Color("dfe8ee")
		dim = Color("a9b8c4")
	edge = line if high_contrast else Color(bar, 0.55)
	glass = Color(ink.lerp(plate, 0.28), 1.0 if high_contrast else 0.92)


static func _fonts() -> void:
	if regular:
		return
	regular = load("res://addons/fulcrum/ui/kit/fonts/IBMPlexSansCondensed-Regular.ttf")
	strong = load("res://addons/fulcrum/ui/kit/fonts/IBMPlexSansCondensed-SemiBold.ttf")
	wide = face(600)


## Returns the font Saira with this weight. [param width] is 50 to 125, where 100 is normal, and
## [param spaced] adds space between the letters. All digits are equally wide, and there is no
## kerning.
static func face(weight: int, width := 100, spaced := 0) -> Font:
	var cut := FontVariation.new()
	cut.base_font = load("res://addons/fulcrum/ui/kit/fonts/Saira.ttf")
	var server := TextServerManager.get_primary_interface()
	cut.variation_opentype = {server.name_to_tag("wght"): weight, server.name_to_tag("wdth"): width}
	cut.opentype_features = {server.name_to_tag("tnum"): 1, server.name_to_tag("kern"): 0}
	cut.spacing_glyph = spaced
	return cut


static func _labels() -> void:
	_theme.set_color(&"font_color", &"Label", bone)
	_theme.set_constant(&"line_spacing", &"Label", roundi(4 * text_scale))
	_kind(&"Title", wide, TITLE, bone)
	_kind(&"Heading", wide, HEADING, bone)
	_kind(&"Name", wide, NAME, bone)
	_theme.set_constant(&"line_spacing", &"Name", -roundi(px(8)))      # as close as lines of capitals can stand
	_kind(&"Sum", wide, SUM, bone)
	_kind(&"Reading", face(500), READING, bone)
	_kind(&"Figure", wide, READING, bone)
	_kind(&"Caps", face(600, 100, roundi(px(0.8))), BODY, quiet)
	_kind(&"Command", face(600, 100, roundi(px(0.6))), BODY, bone)
	_kind(&"Entry", face(600, 100, roundi(px(0.8))), READING, bone)
	_kind(&"Number", face(500), BODY, bone)
	_kind(&"Count", wide, BODY, bone)
	_kind(&"Strong", strong, BODY, bone)
	_kind(&"Item", regular, ITEM, bone)
	_kind(&"Quiet", regular, BODY, quiet)
	_kind(&"Dim", regular, BODY, dim)
	_theme.set_color(&"default_color", &"RichTextLabel", bone)
	_theme.set_font_size(&"normal_font_size", &"RichTextLabel", _size(BODY))
	_theme.set_constant(&"line_separation", &"RichTextLabel", roundi(5 * text_scale))


static func _kind(name: StringName, font: Font, size: int, color: Color) -> void:
	_theme.set_type_variation(name, &"Label")
	_theme.set_font(&"font", name, font)
	_theme.set_font_size(&"font_size", name, _size(size))
	_theme.set_color(&"font_color", name, color)


## Returns a flat background. [param edges] is the width of its border, and [param pad_x] and
## [param pad_y] are its padding in multiples of the size of normal text.
static func box(fill: Color, edge := Color.TRANSPARENT, edges := 0, pad_x := 0.7, pad_y := 0.38) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(edges * hair)
	style.content_margin_left = em(pad_x)
	style.content_margin_right = em(pad_x)
	style.content_margin_top = em(pad_y)
	style.content_margin_bottom = em(pad_y)
	style.anti_aliasing = false
	return style


## Returns the background of a panel that covers the scene, or of a raised part in it.
static func sheet(is_raised := false, pad_x := 0.8, pad_y := 0.7) -> StyleBoxFlat:
	return box(Color(plate, 1.0 if high_contrast else 0.94) if is_raised else glass, line, 0, pad_x, pad_y)


static func _buttons() -> void:
	var edge := 1 if high_contrast else 0
	for kind: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
		_theme.set_stylebox(&"normal", kind, box(plate, line, edge))
		_theme.set_stylebox(&"hover", kind, box(lit, line, edge))
		for state: StringName in [&"pressed", &"hover_pressed"]:
			var down := box(lit, bone)
			down.border_width_bottom = 2 * hair
			_theme.set_stylebox(state, kind, down)
		_theme.set_stylebox(&"disabled", kind, box(plate, line, edge))
		_theme.set_stylebox(&"focus", kind, box(lit, bone, 2))
		for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color",
				&"font_focus_color", &"font_hover_pressed_color"]:
			_theme.set_color(state, kind, bone)
		_theme.set_color(&"font_disabled_color", kind, dim)
	_theme.set_stylebox(&"panel", &"TooltipPanel", box(plate, line, 1, 0.6, 0.35))
	_theme.set_color(&"font_color", &"TooltipLabel", bone)
	_theme.set_font_size(&"font_size", &"TooltipLabel", _size(BODY))


static func _fields() -> void:
	_theme.set_stylebox(&"normal", &"LineEdit", box(plate, line, 1, 0.6))
	_theme.set_stylebox(&"read_only", &"LineEdit", box(Color.TRANSPARENT, line, 1, 0.6))
	var focus := box(plate, bone, 2, 0.6)
	focus.draw_center = false
	_theme.set_stylebox(&"focus", &"LineEdit", focus)
	_theme.set_color(&"font_color", &"LineEdit", bone)
	_theme.set_color(&"font_placeholder_color", &"LineEdit", dim)
	_theme.set_color(&"caret_color", &"LineEdit", bone)
	_theme.set_color(&"selection_color", &"LineEdit", Color(bone, 0.25))
	_theme.set_constant(&"separation", &"HBoxContainer", roundi(em(0.6)))
	_theme.set_constant(&"separation", &"VBoxContainer", roundi(em(0.3)))
	_theme.set_constant(&"h_separation", &"HFlowContainer", roundi(em(0.5)))
	_theme.set_constant(&"v_separation", &"HFlowContainer", roundi(em(0.4)))
	_theme.set_constant(&"h_separation", &"GridContainer", roundi(em(1.2)))
	_theme.set_constant(&"v_separation", &"GridContainer", roundi(em(0.25)))


static func _bars() -> void:
	for kind: StringName in [&"VScrollBar", &"HScrollBar"]:
		var track := box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0.18, 0.18)
		_theme.set_stylebox(&"scroll", kind, track)
		_theme.set_stylebox(&"scroll_focus", kind, track)
		_theme.set_stylebox(&"grabber", kind, box(line, line, 0, 0.18, 0.18))
		_theme.set_stylebox(&"grabber_highlight", kind, box(quiet, quiet, 0, 0.18, 0.18))
		_theme.set_stylebox(&"grabber_pressed", kind, box(bone, bone, 0, 0.18, 0.18))
	_theme.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	_theme.set_stylebox(&"focus", &"ScrollContainer", StyleBoxEmpty.new())
	_theme.set_stylebox(&"background", &"ProgressBar", box(plate, line, 1, 0, 0))
	_theme.set_stylebox(&"fill", &"ProgressBar", box(quiet, quiet, 0, 0, 0))
	_theme.set_color(&"font_color", &"ProgressBar", bone)


static func _panels() -> void:
	_theme.set_stylebox(&"panel", &"PanelContainer", StyleBoxEmpty.new())
	_theme.set_type_variation(&"Page", &"PanelContainer")
	_theme.set_stylebox(&"panel", &"Page", box(Color.BLACK, Color.BLACK, 0, 0.0, 0.0))
	_theme.set_type_variation(&"Box", &"PanelContainer")
	_theme.set_stylebox(&"panel", &"Box", box(Color(ink, 0.85), line, 0, 0.0, 0.0))
	# Without a background, so that the scene shows through.
	_theme.set_type_variation(&"Open", &"PanelContainer")
	var open := StyleBoxEmpty.new()
	open.set_content_margin_all(MARGIN)
	_theme.set_stylebox(&"panel", &"Open", open)
	for kind: StringName in [&"Glass", &"Raised"]:
		_theme.set_type_variation(kind, &"PanelContainer")
		_theme.set_stylebox(&"panel", kind, sheet(kind == &"Raised"))
	_theme.set_type_variation(&"List", &"PanelContainer")
	_theme.set_stylebox(&"panel", &"List", sheet(false, 0.0, 0.0))
	# A key cap that can be pressed to change it.
	_theme.set_type_variation(&"Key", &"Button")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		_theme.set_stylebox(state, &"Key", box(ink, line, 1, 0.4, 0.2))
	_theme.set_stylebox(&"disabled", &"Key", box(Color.TRANSPARENT, line, 0, 0.4, 0.2))
	_theme.set_stylebox(&"focus", &"Key", box(bar, bar, 0, 0.4, 0.2))
	_theme.set_font(&"font", &"Key", wide)
	_theme.set_font_size(&"font_size", &"Key", _size(BODY))
	_theme.set_color(&"font_focus_color", &"Key", ink)
	# Godot's own dialogs in the style of the kit.
	for kind: StringName in [&"AcceptDialog", &"FileDialog", &"PopupMenu", &"PopupPanel"]:
		_theme.set_stylebox(&"panel", kind, box(ink, line, 1, 0.8, 0.6))
	for kind: StringName in [&"Tree", &"ItemList"]:
		_theme.set_stylebox(&"panel", kind, box(plate, line, 1, 0.4, 0.3))
	for state: StringName in [&"embedded_border", &"embedded_unfocused_border"]:
		var border := box(ink, quiet, 1)
		border.set_expand_margin_all(em(0.4))
		border.expand_margin_top = em(2.0)
		_theme.set_stylebox(state, &"Window", border)
	var rule := StyleBoxLine.new()
	rule.color = line
	rule.thickness = hair
	_theme.set_stylebox(&"separator", &"HSeparator", rule)


# Builders


## Returns a label. [param kind] is a style of the theme, such as [code]Title[/code],
## [code]Heading[/code], [code]Reading[/code] or [code]Quiet[/code]. With [param wrap], long text is
## broken into lines.
static func label(text: String, kind := &"Label", wrap := false) -> Label:
	var made := Label.new()
	made.text = text
	made.uppercase = kind in [&"Caps", &"Command", &"Entry", &"Name"]
	if kind != &"Label":
		made.theme_type_variation = kind
	if wrap:
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


## Colors a label and returns it.
static func tint(control: Label, color: Color) -> Label:
	control.add_theme_color_override(&"font_color", color)
	return control


## Returns the controls stacked from top to bottom. [param gap] is the space between them, in
## multiples of the size of normal text.
static func column(children: Array = [], gap := -1.0) -> VBoxContainer:
	return _stack(VBoxContainer.new(), children, gap)


## Returns the controls side by side. [param gap] is the space between them, in multiples of the
## size of normal text.
static func row(children: Array = [], gap := -1.0) -> HBoxContainer:
	return _stack(HBoxContainer.new(), children, gap)


static func _stack(into: BoxContainer, children: Array, gap: float) -> BoxContainer:
	if gap >= 0.0:
		into.add_theme_constant_override(&"separation", roundi(em(gap)))
	for child: Control in children:
		into.add_child(child)
	return into


## Returns a panel with a control in it. [param kind] is a style of the theme, such as
## [code]Glass[/code], [code]Raised[/code] or [code]Box[/code].
static func panel(kind: StringName, child: Control) -> PanelContainer:
	var made := PanelContainer.new()
	made.theme_type_variation = kind
	made.add_child(child)
	return made


## Draws an [method outline] around a control and returns it. [param bars] returns the filled bars
## that touch a side of the control, each as [code][Rect2, Color][/code] in its coordinates.
static func framed(alone: Control, bars := Callable()) -> Control:
	alone.draw.connect(func() -> void:
		var stripes: Array[Array] = []
		if bars.is_valid():
			stripes.assign(bars.call())
		outline(alone, Rect2(Vector2.ZERO, alone.size), stripes))
	keep_framed(alone)
	return alone


## Redraws a control whenever the focus moves. Call it for a control that draws an [method outline]
## itself.
static func keep_framed(panel_drawn: Control) -> void:
	panel_drawn.add_to_group(FRAMED)
	panel_drawn.ready.connect(func() -> void: panel_drawn.get_viewport().gui_focus_changed.connect(panel_drawn.queue_redraw.unbind(1)))


## Draws a line around a panel, one pixel of the window wide, to set it apart from a busy scene.
## Call it while [param on] is drawn. Each of the [param stripes], filled bars with their area and
## color, takes the place of the line on the sides it touches, and so does the highlighted control.
static func outline(on: CanvasItem, area: Rect2, stripes: Array[Array] = []) -> void:
	var to_window := on.get_viewport().get_final_transform() * on.get_global_transform_with_canvas()
	var back := to_window.affine_inverse()
	var thin := maxf(1.0, roundf(to_window.get_scale().x))
	var inside := _on_pixels(to_window * area)
	var outside := inside.grow(thin)
	on.draw_rect(back * Rect2(outside.position, Vector2(outside.size.x, thin)), edge)
	on.draw_rect(back * Rect2(outside.position.x, inside.end.y, outside.size.x, thin), edge)
	on.draw_rect(back * Rect2(outside.position.x, inside.position.y, thin, inside.size.y), edge)
	on.draw_rect(back * Rect2(inside.end.x, inside.position.y, thin, inside.size.y), edge)
	var held := on.get_viewport().gui_get_focus_owner()
	if held and on.is_ancestor_of(held):
		if not held.item_rect_changed.is_connected(on.queue_redraw):
			held.item_rect_changed.connect(on.queue_redraw)
		_outline_highlight(on, held, inside, thin)
		# The layout may still move a control that has just got the focus. Draw again in the next frame then.
		var there := held.get_global_rect()
		if on.get_meta(&"lit", Rect2()) != there:
			on.set_meta(&"lit", there)
			if not on.get_tree().process_frame.is_connected(on.queue_redraw):
				on.get_tree().process_frame.connect(on.queue_redraw, CONNECT_ONE_SHOT)
	for stripe in stripes:              # last, because a filled bar covers the highlighted row
		var side := _on_pixels(to_window * (stripe[0] as Rect2))
		if not side.has_area() or not side.intersects(inside):
			continue
		var reach := side
		var sides: Array[Side] = []
		for s: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var off := side.position[s] - inside.position[s] if s < SIDE_RIGHT else inside.end[s - 2] - side.end[s - 2]
			if off <= 0.5 and off >= -thin:
				reach = reach.grow_side(s, thin + off)
				sides.append(s)
		for s in sides:                 # only the outer rim, so text already drawn inside is never covered
			var rim := Rect2(reach.position.x, reach.position.y, inside.position.x - reach.position.x, reach.size.y) if s == SIDE_LEFT \
					else Rect2(inside.end.x, reach.position.y, reach.end.x - inside.end.x, reach.size.y) if s == SIDE_RIGHT \
					else Rect2(reach.position.x, reach.position.y, reach.size.x, inside.position.y - reach.position.y) if s == SIDE_TOP \
					else Rect2(reach.position.x, inside.end.y, reach.size.x, reach.end.y - inside.end.y)
			if rim.has_area():
				on.draw_rect(back * rim, stripe[1])


## Lights up the sides that the highlighted control touches.
static func _outline_highlight(on: CanvasItem, held: Control, inside: Rect2, thin: float) -> void:
	var look := held.get_theme_stylebox(&"focus" if held is Button else &"panel") as StyleBoxFlat
	if not look or look.bg_color not in [bar, bone, quiet] and look.get_border_width_min() == 0:
		return
	var seen := held.get_global_rect().grow_side(SIDE_RIGHT, look.expand_margin_right)
	if held.has_method(&"lit_from"):        # a row whose picture is not highlighted
		seen = seen.grow_side(SIDE_LEFT, -float(held.call(&"lit_from")))
	var above := held.get_parent()
	while above != on:
		if above is ScrollContainer:
			seen = seen.intersection(above.get_global_rect())
		above = above.get_parent()
	var to_window := on.get_viewport().get_final_transform() * on.get_canvas_transform()
	var lit_part := _on_pixels(to_window * seen)
	if not lit_part.has_area() or not lit_part.intersects(inside):
		return
	var reach := lit_part
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var off := lit_part.position[side] - inside.position[side] if side < SIDE_RIGHT else inside.end[side - 2] - lit_part.end[side - 2]
		if off <= 0.5 and off >= -thin:
			reach = reach.grow_side(side, thin + off)
	if reach != lit_part:
		var there := on.get_global_transform().affine_inverse() * (to_window.affine_inverse() * reach)
		on.draw_style_box(look, there.grow_side(SIDE_RIGHT, -look.expand_margin_right))


static func _on_pixels(area: Rect2) -> Rect2:
	return Rect2(area.position.round(), area.end.round() - area.position.round())


## Gives a control that is not a button a description, shown as its tooltip. The control can then
## get the focus, so that keyboard and gamepad reach it too.
static func tells(part: Control, words: String) -> Control:
	part.tooltip_text = words
	part.focus_mode = Control.FOCUS_ALL
	part.mouse_filter = Control.MOUSE_FILTER_PASS
	part.add_to_group(TELLS)
	part.draw.connect(line_of_focus.bind(part))
	part.focus_entered.connect(part.queue_redraw)
	part.focus_exited.connect(part.queue_redraw)
	return part


## Draws a frame around a control if it has the focus. Call it while the control is drawn.
static func line_of_focus(on: Control) -> void:
	if on.has_focus():
		on.draw_rect(Rect2(Vector2.ZERO, on.size).grow(-hair), bone, false, 2.0 * hair)


## Returns the control with a margin, in line with the rows of a list. [param above] is the space
## above it, in multiples of the size of normal text.
static func inset(control: Control, above: float) -> MarginContainer:
	var margin := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right", &"margin_bottom"]:
		margin.add_theme_constant_override(side, int(em(0.8)))
	margin.add_theme_constant_override(&"margin_top", int(em(above)))
	margin.add_child(control)
	return margin


## Returns a thin horizontal line.
static func rule() -> HSeparator:
	return HSeparator.new()


## Returns an empty square space. [param ems] is its size, in multiples of the size of normal text.
static func gap(ems := 0.6) -> Control:
	var space := Control.new()
	space.custom_minimum_size = Vector2(em(ems), em(ems))
	return space


## Makes a control take the space that its neighbors leave, and returns it. [param share] is its
## stretch ratio.
static func grow(control: Control, share := 1.0) -> Control:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio = share
	return control


## Makes a control fill its parent and returns it.
static func fill(control: Control) -> Control:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return control


## Returns a scrolling area with the control in it.
static func scroll(child: Control) -> ScrollContainer:
	var pane := ScrollContainer.new()
	pane.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.add_child(child)
	pane.get_v_scroll_bar().value_changed.connect(func(_to: float) -> void:
		if pane.is_inside_tree():
			pane.get_tree().call_group(FRAMED, &"queue_redraw"))
	return grow(pane)


## Returns a picture that is never cut off, [param height_ems] high in multiples of the size of
## normal text. It is not enlarged beyond [param most] times its own size.
static func picture(image: Texture2D, height_ems: float, most := 1.25) -> Control:
	var shown := TextureRect.new()
	shown.texture = image
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var aspect := image.get_width() / float(image.get_height())
	var high := em(height_ems * (0.5 if tight else 1.0))
	var held := FcMeasure.new(shown, high * aspect)
	held.aspect = aspect
	held.most_pixels = image.get_width() * most
	return held


## Removes all children of a node at once, so that new ones can take their place in the same frame.
static func clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


## Returns a rounded number with commas between the thousands.
static func number(value: float) -> String:
	var digits := str(absi(roundi(value)))
	var grouped := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			grouped += ","
		grouped += digits[i]
	return "−" + grouped if roundi(value) < 0 else grouped


## Returns a number with one decimal, or without if it is whole or at least 100.
static func figure(value: float) -> String:
	return number(value) if is_equal_approx(value, roundf(value)) or absf(value) >= 100.0 \
			else ("%.1f" % value).replace("-", "−")


## Returns a number like [method figure], with a plus or minus sign.
static func signed(value: float) -> String:
	if is_zero_approx(value):
		return "0"
	return "+" + figure(value) if value > 0.0 else "−" + figure(absf(value))


## Returns an amount of money, such as [code]1,200 cr[/code].
static func credits(value: int) -> String:
	return "%s cr" % number(value)


## Returns a weight, such as [code]3 tons[/code].
static func tons(value: int) -> String:
	return "1 ton" if value == 1 else "%s tons" % number(value)


## Returns a weight in short form, such as [code]3 t[/code].
static func tons_short(value: int) -> String:
	return "%s t" % number(value)


## Returns a count with the right word, such as [code]1 ship[/code] or [code]3 ships[/code].
static func count(value: int, one: String, many: String) -> String:
	return "%s %s" % [number(value), one if value == 1 else many]
