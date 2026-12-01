extends Node3D

enum CameraMode { FPP, TPP }
enum LightMode { CRICKETS, LANTERN }

var camera_mode: CameraMode = CameraMode.FPP
var light_mode: LightMode = LightMode.CRICKETS
var depth_meters: float = 184.0
var rubble_percent: int = 20
var time_acc: float = 0.0
var started: bool = false

@onready var camera: Camera3D = $Camera3D
@onready var dwarf_rig: Node3D = $DwarfRig
@onready var dwarf_body: Node3D = $DwarfRig/DwarfBody
@onready var main_light: OmniLight3D = $DwarfRig/MainLight
@onready var face_wall: Node3D = $CaveGeometry/FaceWall

var ui_layer: CanvasLayer
var start_overlay: Control
var hud_root: Control
var left_panel: PanelContainer
var right_panel: PanelContainer
var depth_label: Label
var status_label: Label
var mode_button: Button
var light_button: Button

func _ready() -> void:
	_build_ui()
	_apply_light_mode()
	_update_layout()
	get_viewport().size_changed.connect(_update_layout)

func _process(delta: float) -> void:
	time_acc += delta
	# Soft living pulse on the light source (sleeping crickets vs oil flame)
	var base_energy := 2.2 if light_mode == LightMode.CRICKETS else 2.8
	var pulse := sin(time_acc * 2.1) * 0.12 + sin(time_acc * 5.7) * 0.05
	main_light.light_energy = base_energy + pulse

	# Smooth camera transition between FPP and TPP
	var target_pos: Vector3
	var target_rot_x: float
	if camera_mode == CameraMode.FPP:
		target_pos = dwarf_rig.position + Vector3(0.0, 1.38, -0.15)
		target_rot_x = deg_to_rad(-4.0)
	else:
		target_pos = dwarf_rig.position + Vector3(0.55, 1.85, 2.25)
		target_rot_x = deg_to_rad(-14.0)

	camera.position = camera.position.lerp(target_pos, clampf(delta * 5.5, 0.0, 1.0))
	camera.rotation.x = lerp_angle(camera.rotation.x, target_rot_x, clampf(delta * 5.5, 0.0, 1.0))
	dwarf_rig.visible = (camera_mode == CameraMode.TPP)

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# 1. Start Overlay
	start_overlay = Control.new()
	start_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(start_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.035, 0.045, 0.72)
	start_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_overlay.add_child(center)

	var card := _make_brass_panel()
	card.custom_minimum_size = Vector2(320, 0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var subtitle := Label.new()
	subtitle.text = "ХРОНИКА ПОДГОРНОГО ЦАРСТВА"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color(0.73, 0.61, 0.40))
	vbox.add_child(subtitle)

	var title := Label.new()
	title.text = "ЧЕРТОГИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.94, 0.88, 0.74))
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = "Сырой известняк, клетка с канарейкой\nи шкатулка со спящими сверчками."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 14)
	desc.add_theme_color_override("font_color", Color(0.78, 0.74, 0.66))
	vbox.add_child(desc)

	var enter_btn := _make_action_button("Спуститься в штрек")
	enter_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(enter_btn)

	# 2. Main HUD Root
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	ui_layer.add_child(hud_root)

	# Top Bar
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 16)
	top_margin.add_theme_constant_override("margin_right", 16)
	top_margin.add_theme_constant_override("margin_top", 20)
	hud_root.add_child(top_margin)

	var top_panel := _make_brass_panel()
	top_margin.add_child(top_panel)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_row)

	depth_label = Label.new()
	depth_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	depth_label.add_theme_font_size_override("font_size", 15)
	depth_label.add_theme_color_override("font_color", Color(0.94, 0.88, 0.74))
	top_row.add_child(depth_label)

	mode_button = _make_action_button("Вид: FPP")
	mode_button.pressed.connect(_toggle_camera)
	top_row.add_child(mode_button)

	# Landscape-only Side Panels (Left: Backpack, Right: Journal)
	left_panel = _make_brass_panel()
	left_panel.position = Vector2(16, 110)
	left_panel.custom_minimum_size = Vector2(210, 260)
	hud_root.add_child(left_panel)

	var lbox := VBoxContainer.new()
	left_panel.add_child(lbox)
	var ltitle := Label.new()
	ltitle.text = "РАНЕЦ РУДОКОПА\n\n• Кайло кованое (88%)\n• Сланцевая руда x6\n• Самородок золота x1\n• Хлеб, сыр, фляга\n• Мох для сверчков"
	ltitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ltitle.add_theme_font_size_override("font_size", 13)
	ltitle.add_theme_color_override("font_color", Color(0.84, 0.78, 0.67))
	lbox.add_child(ltitle)

	right_panel = _make_brass_panel()
	right_panel.custom_minimum_size = Vector2(220, 260)
	hud_root.add_child(right_panel)

	var rbox := VBoxContainer.new()
	right_panel.add_child(rbox)
	var rtitle := Label.new()
	rtitle.text = "ДНЕВНИК ШТРЕКА\n\nЗа ночь пройдено 0,7 м.\nКанарейка спокойна.\nВпереди слабая трещина — возможна полость."
	rtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtitle.add_theme_font_size_override("font_size", 13)
	rtitle.add_theme_color_override("font_color", Color(0.84, 0.78, 0.67))
	rbox.add_child(rtitle)

	# Bottom One-Handed Bar
	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_margin.add_theme_constant_override("margin_left", 16)
	bot_margin.add_theme_constant_override("margin_right", 16)
	bot_margin.add_theme_constant_override("margin_bottom", 24)
	hud_root.add_child(bot_margin)

	var bot_vbox := VBoxContainer.new()
	bot_vbox.add_theme_constant_override("separation", 10)
	bot_margin.add_child(bot_vbox)

	var status_panel := _make_brass_panel()
	bot_vbox.add_child(status_panel)
	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(0.86, 0.80, 0.67))
	status_panel.add_child(status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	bot_vbox.add_child(btn_row)

	var dig_btn := _make_action_button("Удар киркой")
	dig_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dig_btn.pressed.connect(_on_dig_pressed)
	btn_row.add_child(dig_btn)

	var wall_btn := _make_action_button("Отвал / Кладка")
	wall_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wall_btn.pressed.connect(_on_rubble_pressed)
	btn_row.add_child(wall_btn)

	light_button = _make_action_button("Сверчки")
	light_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	light_button.pressed.connect(_toggle_light)
	btn_row.add_child(light_button)

	_refresh_labels()

func _make_brass_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.075, 0.07, 0.90)
	sb.border_color = Color(0.58, 0.46, 0.26, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	return panel

func _make_action_button(text_str: String) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.custom_minimum_size = Vector2(0, 44)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color(0.95, 0.89, 0.75))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.19, 0.12, 0.95)
	sb.border_color = Color(0.64, 0.51, 0.28, 1.0)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	btn.add_theme_stylebox_override("normal", sb)
	return btn

func _on_start_pressed() -> void:
	started = true
	start_overlay.visible = false
	hud_root.visible = true

func _toggle_camera() -> void:
	camera_mode = CameraMode.TPP if camera_mode == CameraMode.FPP else CameraMode.FPP
	mode_button.text = "Вид: FPP" if camera_mode == CameraMode.FPP else "Вид: TPP"

func _toggle_light() -> void:
	light_mode = LightMode.LANTERN if light_mode == LightMode.CRICKETS else LightMode.CRICKETS
	_apply_light_mode()
	_refresh_labels()

func _apply_light_mode() -> void:
	if light_mode == LightMode.CRICKETS:
		main_light.light_color = Color(0.62, 0.89, 0.42)
		main_light.omni_range = 7.5
		if light_button:
			light_button.text = "Сверчки"
	else:
		main_light.light_color = Color(1.0, 0.68, 0.30)
		main_light.omni_range = 10.0
		if light_button:
			light_button.text = "Фонарь"

func _on_dig_pressed() -> void:
	depth_meters += 0.1
	rubble_percent = mini(100, rubble_percent + 8)
	dwarf_rig.position.z -= 0.1
	face_wall.position.z -= 0.1
	_refresh_labels()

func _on_rubble_pressed() -> void:
	rubble_percent = maxi(0, rubble_percent - 25)
	_refresh_labels()

func _refresh_labels() -> void:
	depth_label.text = "Глубина: %.1f м · Известняк" % depth_meters
	var light_desc := "Сверчки спят (тихо)" if light_mode == LightMode.CRICKETS else "Масляный фонарь"
	status_label.text = "Канарейка спокойна · %s · Отвал: %d%%" % [light_desc, rubble_percent]

func _update_layout() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var is_landscape := vp_size.x > vp_size.y
	left_panel.visible = is_landscape
	right_panel.visible = is_landscape
	if is_landscape:
		right_panel.position = Vector2(vp_size.x - right_panel.custom_minimum_size.x - 16, 110)
