extends CanvasLayer

const U = preload("res://scripts/util.gd")
const Joy = preload("res://scripts/joystick.gd")
const MiniMap = preload("res://scripts/minimap.gd")

var main: Node
var root: Control
var chat_box: RichTextLabel
var money_lbl: Label
var clock_lbl: Label
var hp_bar: ProgressBar
var food_bar: ProgressBar
var hint_lbl: Label
var speed_lbl: Label
var job_lbl: Label
var notify_lbl: Label
var notify_t := 0.0
var joystick: Control
var minimap: Control
var menu_btn: Button
var buttons := {}
var btn_labels := {}
var dialog: PanelContainer
var dialog_open := false
var start_screen: Control
var chat_lines := []

func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 22
	root.theme = th
	add_child(root)

	chat_box = RichTextLabel.new()
	chat_box.bbcode_enabled = true
	chat_box.scroll_active = false
	chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_box.position = Vector2(60, 12)
	chat_box.size = Vector2(560, 210)
	chat_box.clip_contents = true
	chat_box.add_theme_font_size_override("normal_font_size", 17)
	chat_box.add_theme_constant_override("outline_size", 5)
	chat_box.add_theme_color_override("font_outline_color", Color.BLACK)
	root.add_child(chat_box)

	money_lbl = _label(34, Color(0.3, 0.95, 0.4))
	clock_lbl = _label(22, Color.WHITE)
	hp_bar = _bar(Color(0.85, 0.15, 0.15))
	food_bar = _bar(Color(0.95, 0.6, 0.1))
	job_lbl = _label(18, Color(1, 0.9, 0.5))
	hint_lbl = _label(24, Color.WHITE)
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_lbl = _label(40, Color.WHITE)
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	notify_lbl = _label(44, Color(1, 0.85, 0.2))
	notify_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	minimap = MiniMap.new()
	minimap.main = main
	minimap.size = Vector2(190, 190)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(minimap)

	joystick = Joy.new()
	joystick.size = Vector2(230, 230)
	root.add_child(joystick)

	_touch_btn("enter", "СЕСТЬ", Color(0.2, 0.55, 0.95, 0.75))
	_touch_btn("action", "ДЕЙСТВ.", Color(0.95, 0.75, 0.15, 0.75))
	_touch_btn("jump", "ПРЫЖОК", Color(0.3, 0.3, 0.3, 0.7))
	_touch_btn("run", "БЕГ", Color(0.3, 0.75, 0.35, 0.75))

	menu_btn = Button.new()
	menu_btn.text = "  МЕНЮ  "
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.add_theme_font_size_override("font_size", 22)
	menu_btn.pressed.connect(func(): main.open_menu())
	root.add_child(menu_btn)

	get_viewport().size_changed.connect(_layout)
	_layout()

func _label(fs: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

func _bar(c: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(190, 14)
	b.size = Vector2(190, 14)
	var fg := StyleBoxFlat.new()
	fg.bg_color = c
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.border_color = Color.BLACK
	bg.set_border_width_all(2)
	b.add_theme_stylebox_override("fill", fg)
	b.add_theme_stylebox_override("background", bg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(b)
	return b

func _touch_btn(action: String, text: String, c: Color) -> void:
	var b := TouchScreenButton.new()
	b.texture_normal = U.circle_tex(58, c, Color(1, 1, 1, 0.8))
	b.texture_pressed = U.circle_tex(58, c.lightened(0.35), Color.WHITE)
	b.action = action
	var l := Label.new()
	l.text = text
	l.size = Vector2(116, 116)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	b.add_child(l)
	root.add_child(b)
	buttons[action] = b
	btn_labels[action] = l

func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	var m := 60.0
	money_lbl.position = Vector2(vs.x - m - 300, 8)
	money_lbl.size = Vector2(300, 44)
	money_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.position = Vector2(vs.x - m - 300, 50)
	clock_lbl.size = Vector2(300, 30)
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_bar.position = Vector2(vs.x - m - 190, 86)
	food_bar.position = Vector2(vs.x - m - 190, 106)
	minimap.position = Vector2(vs.x - m - 190, 130)
	job_lbl.position = Vector2(vs.x - m - 400, 326)
	job_lbl.size = Vector2(400, 60)
	job_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	joystick.position = Vector2(m - 10, vs.y - 260)
	var bx := vs.x - m - 116
	var by := vs.y - 140
	buttons["enter"].position = Vector2(bx, by - 135)
	buttons["jump"].position = Vector2(bx, by)
	buttons["action"].position = Vector2(bx - 135, by)
	buttons["run"].position = Vector2(bx - 135, by - 135)
	speed_lbl.position = Vector2(bx - 420, vs.y - 80)
	speed_lbl.size = Vector2(260, 60)
	hint_lbl.position = Vector2(vs.x / 2 - 400, vs.y - 120)
	hint_lbl.size = Vector2(800, 40)
	notify_lbl.position = Vector2(vs.x / 2 - 400, vs.y * 0.3)
	notify_lbl.size = Vector2(800, 60)
	menu_btn.position = Vector2(vs.x - m - 450, 12)
	if dialog:
		_center_dialog()

func point_on_button(p: Vector2) -> bool:
	for k in buttons:
		var b: TouchScreenButton = buttons[k]
		if b.visible and Rect2(b.position, Vector2(116, 116)).has_point(p):
			return true
	if menu_btn.get_global_rect().has_point(p):
		return true
	return false

func chat(text: String, color: String = "ffffff") -> void:
	chat_lines.append("[color=#%s]%s[/color]" % [color, text])
	while chat_lines.size() > 7:
		chat_lines.pop_front()
	chat_box.text = "\n".join(chat_lines)

func notify(text: String) -> void:
	notify_lbl.text = text
	notify_t = 2.5

func set_hint(text: String) -> void:
	hint_lbl.text = text

func update_stats(money: int, hp: float, food: float, minutes: float, car, job_text: String) -> void:
	money_lbl.text = "$ " + _fmt(money)
	var hh := int(minutes / 60.0) % 24
	var mm := int(minutes) % 60
	clock_lbl.text = "%02d:%02d" % [hh, mm]
	hp_bar.value = hp
	food_bar.value = food
	job_lbl.text = job_text
	if car:
		speed_lbl.text = "%d км/ч" % int(abs(car.speed) * 3.6)
		btn_labels["enter"].text = "ВЫЙТИ"
		btn_labels["jump"].text = "ТОРМОЗ"
	else:
		speed_lbl.text = ""
		btn_labels["enter"].text = "СЕСТЬ"
		btn_labels["jump"].text = "ПРЫЖОК"
	buttons["run"].visible = car == null and not dialog_open
	for k in ["enter", "jump", "action"]:
		buttons[k].visible = not dialog_open

func _process(dt: float) -> void:
	if notify_t > 0.0:
		notify_t -= dt
		notify_lbl.modulate.a = clamp(notify_t, 0.0, 1.0)

static func _fmt(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

# ------------- SAMP-style dialog -------------
func show_dialog(title: String, items: Array, cb: Callable, close_text: String = "Закрыть") -> void:
	close_dialog()
	dialog_open = true
	joystick.visible = false
	dialog = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.08, 0.93)
	sb.border_color = Color(0.9, 0.7, 0.1)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	dialog.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	dialog.add_child(vb)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color(1, 0.8, 0.2))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, min(items.size() * 58, 380))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in items.size():
		var b := Button.new()
		b.text = str(items[i])
		b.custom_minimum_size = Vector2(0, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		b.pressed.connect(func():
			close_dialog()
			cb.call(idx))
		list.add_child(b)
	var close := Button.new()
	close.text = close_text
	close.custom_minimum_size = Vector2(0, 52)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_dialog)
	vb.add_child(close)
	root.add_child(dialog)
	_center_dialog.call_deferred()

func show_message(title: String, text: String) -> void:
	show_dialog(title, [], func(_i): pass, "OK")
	var vb: VBoxContainer = dialog.get_child(0)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	vb.add_child(l)
	vb.move_child(l, 1)
	_center_dialog.call_deferred()

func _center_dialog() -> void:
	if dialog == null:
		return
	dialog.reset_size()
	var vs := get_viewport().get_visible_rect().size
	dialog.position = (vs - dialog.size) / 2.0

func close_dialog() -> void:
	if dialog:
		dialog.queue_free()
		dialog = null
	dialog_open = false
	joystick.visible = true

# ------------- start screen -------------
func show_start(saved_nick: String, cb: Callable) -> void:
	start_screen = ColorRect.new()
	start_screen.color = Color(0.04, 0.04, 0.07, 0.96)
	start_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(start_screen)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_screen.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)
	var title := Label.new()
	title.text = "PROVINCE RP"
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.95, 0.15, 0.15))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.text = "Ролевая игра • Город Заречный"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	var err := Label.new()
	err.add_theme_color_override("font_color", Color(1, 0.4, 0.4))
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit := LineEdit.new()
	edit.placeholder_text = "Имя_Фамилия (например Иван_Петров)"
	edit.custom_minimum_size = Vector2(520, 56)
	edit.text = saved_nick
	edit.max_length = 24
	vb.add_child(edit)
	vb.add_child(err)
	var play := Button.new()
	play.text = "ПРОДОЛЖИТЬ" if saved_nick != "" else "ИГРАТЬ"
	play.custom_minimum_size = Vector2(520, 64)
	play.add_theme_font_size_override("font_size", 28)
	vb.add_child(play)
	var re := RegEx.new()
	re.compile("^[A-ZА-ЯЁ][a-zа-яё]{1,11}_[A-ZА-ЯЁ][a-zа-яё]{1,11}$")
	play.pressed.connect(func():
		var n := edit.text.strip_edges()
		if re.search(n) == null:
			err.text = "Ник должен быть в формате Имя_Фамилия"
			return
		start_screen.queue_free()
		start_screen = null
		cb.call(n))
