extends RefCounted
## UI building blocks for the pixel layer: the theme, metal panels, buttons with sound, labels.

const Pal := preload("res://v2/ui/pal.gd")

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Pal.theme().duplicate()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.078, 0.106, 0.118, 0.97)
	panel.border_color = Pal.BRASS
	panel.set_border_width_all(1)
	panel.set_content_margin_all(6)
	panel.shadow_color = Color(0, 0, 0, 0.5)
	panel.shadow_size = 4
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_color("font_color", "Label", Pal.TEXT)
	t.set_font_size("font_size", "Label", 10)
	var n: StyleBoxFlat = t.get_stylebox("normal", "Button").duplicate()
	n.bg_color = Color(0.13, 0.17, 0.18)
	n.border_color = Color(0.85, 0.55, 0.28, 0.55)
	n.set_content_margin_all(3)
	n.content_margin_left = 6
	n.content_margin_right = 6
	var h: StyleBoxFlat = t.get_stylebox("hover", "Button").duplicate()
	h.content_margin_left = 6
	h.content_margin_right = 6
	h.border_color = Pal.AMBER
	h.bg_color = Color(0.2, 0.25, 0.26)
	var p: StyleBoxFlat = t.get_stylebox("pressed", "Button").duplicate()
	p.bg_color = Pal.BRASS
	p.content_margin_left = 6
	p.content_margin_right = 6
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(0.1, 0.1, 0.1)
	d.border_color = Pal.METAL_D
	t.set_stylebox("normal", "Button", n)
	t.set_stylebox("hover", "Button", h)
	t.set_stylebox("pressed", "Button", p)
	t.set_stylebox("disabled", "Button", d)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_disabled_color", "Button", Pal.DIM.darkened(0.3))
	# Sliders and toggles.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.05, 0.055)
	track.border_color = Pal.METAL_D
	track.set_border_width_all(1)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = Pal.BRASS.darkened(0.2)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := _grabber()
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	t.set_color("font_color", "CheckButton", Pal.TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	t.set_icon("checked", "CheckButton", _toggle(true))
	t.set_icon("unchecked", "CheckButton", _toggle(false))
	t.set_constant("separation", "VBoxContainer", 3)
	t.set_constant("separation", "HBoxContainer", 4)
	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(0.1, 0.13, 0.14)
	sc_track.content_margin_left = 3
	sc_track.content_margin_right = 3
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(0.85, 0.55, 0.28, 0.6)
	var sc_hot := sc_grab.duplicate() as StyleBoxFlat
	sc_hot.bg_color = Pal.BRASS
	t.set_stylebox("scroll", "VScrollBar", sc_track)
	t.set_stylebox("grabber", "VScrollBar", sc_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sc_hot)
	t.set_stylebox("grabber_pressed", "VScrollBar", sc_hot)
	var sep := StyleBoxLine.new()
	sep.color = Pal.METAL_D
	t.set_stylebox("separator", "HSeparator", sep)
	_theme = t
	return t


static func _grabber() -> ImageTexture:
	var img := Image.create(5, 9, false, Image.FORMAT_RGBA8)
	img.fill(Pal.BRASS)
	for y in 9:
		img.set_pixel(0, y, Pal.BRASS.lightened(0.3))
		img.set_pixel(4, y, Pal.BRASS.darkened(0.4))
	return ImageTexture.create_from_image(img)


static func _toggle(on: bool) -> ImageTexture:
	var img := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.03, 0.03, 0.035))
	for x in 16:
		img.set_pixel(x, 0, Pal.METAL_D)
		img.set_pixel(x, 7, Pal.METAL_L)
	var x0 := 9 if on else 1
	for y in range(1, 7):
		for x in range(x0, x0 + 6):
			img.set_pixel(x, y, Pal.GREEN if on else Pal.METAL)
	return ImageTexture.create_from_image(img)


## A centred metal panel with a title. Returns the content VBox. The panel itself is the VBox's grandparent.
static func panel(parent: Control, title: String, min_size := Vector2(180, 0)) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	center.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	if title != "":
		v.add_child(title_tag(title))
		v.add_child(HSeparator.new())
	return v


## Face-lift F8: a sheet of ivory paper for news, results and reports (ink text, a copper rule on top).
## It settles in with a small drop and fade.
static func paper(parent: Control, title: String, min_size := Vector2(200, 0)) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Pal.IVORY
	sb.border_color = Pal.COPPER
	sb.border_width_top = 3
	sb.set_content_margin_all(10)
	sb.content_margin_top = 8
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(2, 3)
	pc.add_theme_stylebox_override("panel", sb)
	center.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	if title != "":
		v.add_child(label(title.to_upper(), Pal.INK, 12))
		var rule := ColorRect.new()
		rule.color = Color(Pal.INK, 0.35)
		rule.custom_minimum_size = Vector2(0, 1)
		v.add_child(rule)
	pc.modulate = Color(1, 1, 1, 0)
	pc.resized.connect(func() -> void: pc.pivot_offset = pc.size * 0.5, CONNECT_ONE_SHOT)
	pc.scale = Vector2(0.97, 0.97)
	var tw := pc.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "modulate", Color.WHITE, 0.16)
	tw.tween_property(pc, "scale", Vector2.ONE, 0.2)
	return v


## A button that reads on paper: ink outline, copper fill when it's the main one.
static func paper_button(text: String, cb: Callable, game: Node = null, main := true) -> Button:
	var b := button(text, cb, game)
	var n := StyleBoxFlat.new()
	n.bg_color = Pal.COPPER if main else Color(Pal.INK, 0.06)
	n.border_color = Color(Pal.INK, 0.6)
	n.set_border_width_all(1)
	n.set_content_margin_all(3)
	n.content_margin_left = 10
	n.content_margin_right = 10
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Pal.COPPER.lightened(0.12) if main else Color(Pal.INK, 0.14)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", Pal.NIGHT if main else Pal.INK)
	b.add_theme_color_override("font_hover_color", Pal.NIGHT if main else Pal.INK)
	b.add_theme_color_override("font_pressed_color", Pal.NIGHT if main else Pal.INK)
	return b


## A boxed caps title (the sheets' "DESK" / "GEAR BENCH" tags).
static func title_tag(text: String, size := 11) -> Control:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.13, 0.14)
	sb.border_color = Pal.BRASS
	sb.set_border_width_all(1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pc.add_child(label(text.to_upper(), Pal.TEXT, size))
	return pc


## A section heading: amber caps.
static func heading(text: String) -> Label:
	return label(text.to_upper(), Pal.BRASS, 9)


static func label(text: String, col := Pal.TEXT, size := 10, wrap_width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", size)
	if wrap_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wrap_width
	return l


static func button(text: String, cb: Callable, game: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func() -> void:
		if game and not b.disabled:
			game.hover()
		if not b.disabled:
			_pop(b, 1.03, Color(1.12, 1.08, 1.0)))
	b.mouse_exited.connect(func() -> void: _pop(b, 1.0, Color.WHITE))
	b.button_down.connect(func() -> void: _pop(b, 0.96, Color(1.2, 1.1, 0.95)))
	b.pressed.connect(func() -> void:
		if game:
			game.click()
		cb.call())
	return b


## Face-lift juice: a button grows a touch and warms when the mouse is on it, dips when pressed.
static func _pop(b: Control, sc: float, mod: Color) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2(sc, sc), 0.12)
	tw.tween_property(b, "modulate", mod, 0.12)


static func row(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	return h


## Dark full-screen backdrop that eats clicks.
static func dim(parent: Control, alpha := 0.55) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.02, 0.03, 0.035, alpha)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(r)
	return r
