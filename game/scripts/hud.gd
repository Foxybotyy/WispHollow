extends CanvasLayer
## Loading screen, crosshair, interaction prompt, journal toasts, field journal, pause menu.

const INK := Color(0.96, 0.93, 0.86)
const INK_DIM := Color(0.96, 0.93, 0.86, 0.66)
const PANEL := Color(0.07, 0.10, 0.09, 0.78)
const ACCENT := Color(1.0, 0.76, 0.45)

var display_font: FontFile
var ui_font: FontFile
var loading: Control
var loading_status: Label
var crosshair: Control
var prompt: Label
var toast_label: Label
var toast_t := 0.0
var hint: Label
var hint_t := 14.0
var journal: PanelContainer
var journal_list: VBoxContainer
var pause_menu: Control
var sens_slider: HSlider
var fov_slider: HSlider
var focused := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	display_font = load("res://assets/fonts/IMFellEnglish-Italic.ttf")
	ui_font = load("res://assets/fonts/Figtree.ttf")
	_build_hud()
	_build_journal()
	_build_pause()
	_build_loading()
	Game.journal_found.connect(_on_found)
	Game.toast.connect(func(t): show_toast(t))


func _label(text: String, size: int, font: Font, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


func _panel_style(radius := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(18)
	sb.border_color = Color(1, 1, 1, 0.08)
	sb.set_border_width_all(1)
	return sb


func _build_hud() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.draw.connect(func():
		var r := 5.0 if focused else 2.2
		var c := Color(1, 1, 1, 0.9 if focused else 0.55)
		if focused:
			crosshair.draw_arc(Vector2.ZERO, r, 0, TAU, 32, c, 1.6, true)
		else:
			crosshair.draw_circle(Vector2.ZERO, r, c))
	add_child(crosshair)
	prompt = _label("", 22, ui_font)
	prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.position = Vector2(-400, -150)
	prompt.size = Vector2(800, 40)
	add_child(prompt)
	toast_label = _label("", 30, display_font)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.position = Vector2(-500, 46)
	toast_label.size = Vector2(1000, 50)
	toast_label.modulate.a = 0.0
	add_child(toast_label)
	hint = _label("WASD walk  ·  Mouse look  ·  Shift run  ·  E / click use  ·  F lantern  ·  J journal  ·  Esc menu", 18, ui_font, INK_DIM)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-600, -60)
	hint.size = Vector2(1200, 30)
	add_child(hint)


func _build_journal() -> void:
	journal = PanelContainer.new()
	journal.add_theme_stylebox_override("panel", _panel_style())
	journal.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	journal.offset_left = -430
	journal.offset_right = -30
	journal.offset_top = 60
	journal.offset_bottom = -60
	journal.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	journal.add_child(v)
	v.add_child(_label("Field journal", 36, display_font))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	journal_list = VBoxContainer.new()
	journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_list.add_theme_constant_override("separation", 12)
	sc.add_child(journal_list)
	add_child(journal)


func _refresh_journal() -> void:
	for c in journal_list.get_children():
		c.queue_free()
	for j in Game.JOURNAL:
		var done := Game.found.has(j[0])
		var row := VBoxContainer.new()
		var t := _label(("✦  " if done else "·  ") + j[1], 21, ui_font, ACCENT if done else INK)
		row.add_child(t)
		var h := _label("Found." if done else j[2], 16, ui_font, INK_DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size = Vector2(340, 0)
		row.add_child(h)
		journal_list.add_child(row)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", ui_font)
	b.add_theme_font_size_override("font_size", 20)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(1, 1, 1, 0.06)
	n.set_corner_radius_all(10)
	n.set_content_margin_all(10)
	var hv := n.duplicate()
	hv.bg_color = Color(1, 0.8, 0.5, 0.22)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", hv)
	b.add_theme_color_override("font_color", INK)
	b.pressed.connect(cb)
	return b


func _row(label_text: String, items: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := _label(label_text, 18, ui_font, INK_DIM)
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	for it in items:
		h.add_child(it)
	return h


func _build_pause() -> void:
	pause_menu = Control.new()
	pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_menu.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_menu.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(18))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 0)
	panel.position = Vector2(-320, -280)
	pause_menu.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	v.add_child(_label("Wisp Hollow", 54, display_font))
	v.add_child(_button("Back to the hollow", func(): set_paused(false)))
	var times := []
	for t in [["Dawn", 6.2], ["Day", 12.5], ["Golden hour", 17.6], ["Dusk", 19.4], ["Night", 23.0]]:
		var tt: float = t[1]
		times.append(_button(t[0], func(): Game.time_of_day = tt))
	v.add_child(_row("Time of day", times))
	var weathers := []
	for w in [["Clear", "clear"], ["Mist", "mist"], ["Rain", "rain"]]:
		var ww: String = w[1]
		weathers.append(_button(w[0], func(): Game.choose_weather(ww)))
	v.add_child(_row("Weather", weathers))
	sens_slider = HSlider.new()
	sens_slider.min_value = 0.03
	sens_slider.max_value = 0.4
	sens_slider.step = 0.01
	sens_slider.value = Game.settings["mouse_sensitivity"]
	sens_slider.custom_minimum_size = Vector2(320, 24)
	sens_slider.value_changed.connect(func(x): Game.settings["mouse_sensitivity"] = x)
	v.add_child(_row("Mouse", [sens_slider]))
	fov_slider = HSlider.new()
	fov_slider.min_value = 55
	fov_slider.max_value = 100
	fov_slider.step = 1
	fov_slider.value = Game.settings["fov"]
	fov_slider.custom_minimum_size = Vector2(320, 24)
	fov_slider.value_changed.connect(func(x):
		Game.settings["fov"] = x
		if Game.player:
			Game.player.camera.fov = x)
	v.add_child(_row("Field of view", [fov_slider]))
	v.add_child(_row("Display", [_button("Toggle fullscreen", _toggle_fullscreen)]))
	v.add_child(_button("Quit to desktop", func(): get_tree().quit()))
	add_child(pause_menu)


func _build_loading() -> void:
	loading = ColorRect.new()
	(loading as ColorRect).color = Color(0.04, 0.06, 0.055)
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-300, -60)
	v.custom_minimum_size = Vector2(600, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := _label("Wisp Hollow", 72, display_font)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	loading_status = _label("Growing the moss…", 20, ui_font, INK_DIM)
	loading_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(loading_status)
	loading.add_child(v)
	add_child(loading)


func set_loading(text: String) -> void:
	loading_status.text = text


func hide_loading() -> void:
	var tw := create_tween()
	tw.tween_property(loading, "modulate:a", 0.0, 1.6)
	tw.tween_callback(func(): loading.visible = false)


func show_toast(text: String) -> void:
	toast_label.text = text
	toast_t = 4.0


func _on_found(_id: String, title: String) -> void:
	show_toast("✦  " + title)
	if journal.visible:
		_refresh_journal()


func set_prompt(text: String) -> void:
	prompt.text = text
	focused = text != ""
	crosshair.queue_redraw()


func set_paused(p: bool) -> void:
	pause_menu.visible = p
	get_tree().paused = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED


func _toggle_fullscreen() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN or w.mode == Window.MODE_FULLSCREEN else Window.MODE_EXCLUSIVE_FULLSCREEN


func _unhandled_input(event: InputEvent) -> void:
	if Game.is_capturing():
		return
	if event.is_action_pressed("pause"):
		if journal.visible:
			journal.visible = false
		else:
			set_paused(not pause_menu.visible)
	elif event.is_action_pressed("journal") and not pause_menu.visible:
		journal.visible = not journal.visible
		if journal.visible:
			_refresh_journal()
	elif event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
	elif event.is_action_pressed("photo"):
		var img := get_viewport().get_texture().get_image()
		var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES) + "/Wisp Hollow"
		DirAccess.make_dir_recursive_absolute(dir)
		var path := dir + "/hollow_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
		img.save_png(path)
		show_toast("Photo saved to Pictures/Wisp Hollow")
	elif event is InputEventMouseButton and event.pressed and not pause_menu.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if toast_t > 0.0:
		toast_t -= delta
		toast_label.modulate.a = clampf(minf(toast_t, 4.0 - toast_t) * 2.0, 0.0, 1.0)
	if Game.is_capturing():
		hint.visible = false
		pause_menu.visible = false
	if hint_t > 0.0:
		hint_t -= delta
		hint.modulate.a = clampf(hint_t / 3.0, 0.0, 1.0)
