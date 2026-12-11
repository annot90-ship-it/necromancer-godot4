extends CanvasLayer
class_name GameHUD

signal summon_requested(kind: String)
signal summon_squad_requested
signal skull_requested
signal nova_requested
signal shield_requested
signal heal_requested
signal talent_allocated(id: String)
signal talents_respec_requested
signal teleport_zone_requested(zone_level: int)

var hp_bar: ProgressBar
var hp_text: Label
var mana_bar: ProgressBar
var mana_text: Label
var xp_bar: ProgressBar
var xp_text: Label
var level_label: Label
var army_label: Label
var squad_detail_label: Label
var zone_label: Label
var toast_label: Label
var toast_timer: float = 0.0

var minimap_ctrl: MinimapControl
var world_map_ctrl: MinimapControl
var talent_panel: PanelContainer
var talent_header_label: Label
var talent_grid: HBoxContainer
var world_map_panel: PanelContainer

var current_state: Dictionary = {}
var minimap_timer: float = 0.2
var last_talent_sig: String = ""

func _ready() -> void:
	_build_ui()

func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and toast_label != null:
			toast_label.visible = false

	minimap_timer += delta
	if minimap_timer >= 0.2:
		minimap_timer = 0.0
		_refresh_minimap_from_state()

func _make_panel_style(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_bar(fill_color: Color, size_v: Vector2) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = size_v
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false

	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	bg_sb.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg_sb)

	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = fill_color
	fill_sb.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill_sb)
	return bar

func _make_button(caption: String, min_size: Vector2, accent: Color, callback: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = caption
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.09, 0.12, 0.18, 0.92), accent, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.15, 0.20, 0.28, 0.96), accent.lightened(0.25), 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.06, 0.08, 0.12, 0.96), accent, 6))
	btn.pressed.connect(callback)
	return btn

func _build_ui() -> void:
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left character & army panel
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.position = Vector2(16, 16)
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.88), Color(0.32, 0.36, 0.44), 10))
	root.add_child(top_panel)

	var top_vbox: VBoxContainer = VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 6)
	top_panel.add_child(top_vbox)

	var header_hbox: HBoxContainer = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 12)
	top_vbox.add_child(header_hbox)

	level_label = Label.new()
	level_label.text = "Некромант · Ур. 1"
	level_label.add_theme_font_size_override("font_size", 16)
	level_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.38))
	header_hbox.add_child(level_label)

	army_label = Label.new()
	army_label.text = "Армия: 1 / 1 (макс. 18)"
	army_label.add_theme_font_size_override("font_size", 15)
	army_label.add_theme_color_override("font_color", Color(0.18, 0.83, 0.75))
	header_hbox.add_child(army_label)

	hp_bar = _make_bar(Color(0.76, 0.16, 0.20), Vector2(300, 22))
	hp_text = Label.new()
	hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_text.add_theme_font_size_override("font_size", 12)
	hp_bar.add_child(hp_text)
	top_vbox.add_child(hp_bar)

	mana_bar = _make_bar(Color(0.14, 0.44, 0.88), Vector2(300, 20))
	mana_text = Label.new()
	mana_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mana_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mana_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mana_text.add_theme_font_size_override("font_size", 12)
	mana_bar.add_child(mana_text)
	top_vbox.add_child(mana_bar)

	xp_bar = _make_bar(Color(0.62, 0.32, 0.85), Vector2(300, 14))
	xp_text = Label.new()
	xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xp_text.add_theme_font_size_override("font_size", 10)
	xp_bar.add_child(xp_text)
	top_vbox.add_child(xp_bar)

	squad_detail_label = Label.new()
	squad_detail_label.text = "Скелеты: 1 · Танки: 0/2 · Маги: 0/5 · Арбалеты: 0/5"
	squad_detail_label.add_theme_font_size_override("font_size", 12)
	squad_detail_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))
	top_vbox.add_child(squad_detail_label)

	var help_label: Label = Label.new()
	help_label.text = "W/S — ход · A/D — поворот (ПКМ+A/D — стрейф) · Shift — бег · Space — прыжок · Колесо — зум"
	help_label.position = Vector2(18, 178)
	help_label.add_theme_font_size_override("font_size", 12)
	help_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
	root.add_child(help_label)

	# Top-right circular minimap
	var map_box: VBoxContainer = VBoxContainer.new()
	map_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_box.offset_left = -200
	map_box.offset_right = -16
	map_box.offset_top = 16
	map_box.offset_bottom = 240
	map_box.add_theme_constant_override("separation", 6)
	root.add_child(map_box)

	var radar_frame: Panel = Panel.new()
	radar_frame.custom_minimum_size = Vector2(172, 172)
	radar_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var radar_sb: StyleBoxFlat = StyleBoxFlat.new()
	radar_sb.bg_color = Color(0.05, 0.08, 0.12)
	radar_sb.border_color = Color(0.82, 0.64, 0.25)
	radar_sb.set_border_width_all(3)
	radar_sb.set_corner_radius_all(86)
	radar_frame.add_theme_stylebox_override("panel", radar_sb)
	map_box.add_child(radar_frame)

	minimap_ctrl = MinimapControl.new()
	minimap_ctrl.custom_minimum_size = Vector2(172, 172)
	minimap_ctrl.size = Vector2(172, 172)
	radar_frame.add_child(minimap_ctrl)

	var zoom_row: HBoxContainer = HBoxContainer.new()
	zoom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	zoom_row.add_theme_constant_override("separation", 6)
	map_box.add_child(zoom_row)
	zoom_row.add_child(_make_button("+", Vector2(32, 26), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor + 0.5)
	))
	zoom_row.add_child(_make_button("-", Vector2(32, 26), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor - 0.5)
	))
	zoom_row.add_child(_make_button("Карта [M]", Vector2(92, 26), Color(0.18, 0.83, 0.75), _toggle_world_map))

	zone_label = Label.new()
	zone_label.text = "Безопасная зона (Святилище)"
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.add_theme_font_size_override("font_size", 12)
	zone_label.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96))
	map_box.add_child(zone_label)

	# Toast banner
	toast_label = Label.new()
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -260
	toast_label.offset_right = 260
	toast_label.offset_top = 80
	toast_label.offset_bottom = 114
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 16)
	toast_label.add_theme_color_override("font_color", Color(0.99, 0.86, 0.38))
	toast_label.visible = false
	root.add_child(toast_label)

	# Bottom action bar
	var action_panel: PanelContainer = PanelContainer.new()
	action_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	action_panel.offset_left = 120
	action_panel.offset_right = -120
	action_panel.offset_top = -78
	action_panel.offset_bottom = -14
	action_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.90), Color(0.32, 0.36, 0.44), 10))
	root.add_child(action_panel)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	action_panel.add_child(bar)

	bar.add_child(_make_button("Скелет [1]", Vector2(98, 44), Color(0.18, 0.83, 0.75), func() -> void: summon_requested.emit("minion")))
	bar.add_child(_make_button("Танк [2]", Vector2(88, 44), Color(0.22, 0.74, 0.97), func() -> void: summon_requested.emit("tank")))
	bar.add_child(_make_button("Маг [3]", Vector2(86, 44), Color(0.75, 0.52, 0.99), func() -> void: summon_requested.emit("mage")))
	bar.add_child(_make_button("Арбалет [4]", Vector2(102, 44), Color(0.20, 0.83, 0.60), func() -> void: summon_requested.emit("crossbow")))
	bar.add_child(_make_button("Отряд [5]", Vector2(92, 44), Color(0.08, 0.72, 0.65), func() -> void: summon_squad_requested.emit()))
	bar.add_child(_make_button("Синий череп [Q]", Vector2(126, 44), Color(0.22, 0.74, 0.97), func() -> void: skull_requested.emit()))
	bar.add_child(_make_button("Кост. взрыв [E]", Vector2(128, 44), Color(0.51, 0.55, 0.97), func() -> void: nova_requested.emit()))
	bar.add_child(_make_button("Кост. щит [R]", Vector2(114, 44), Color(0.80, 0.84, 0.90), func() -> void: shield_requested.emit()))
	bar.add_child(_make_button("Лечение [F]", Vector2(104, 44), Color(0.29, 0.87, 0.50), func() -> void: heal_requested.emit()))
	bar.add_child(_make_button("Таланты [N]", Vector2(108, 44), Color(0.96, 0.62, 0.04), _toggle_talents))

	_build_talent_modal(root)
	_build_world_map_modal(root)

func _build_talent_modal(root: Control) -> void:
	talent_panel = PanelContainer.new()
	talent_panel.visible = false
	talent_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	talent_panel.offset_left = -470
	talent_panel.offset_right = 470
	talent_panel.offset_top = -290
	talent_panel.offset_bottom = 290
	talent_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.96), Color(0.96, 0.62, 0.04), 12))
	root.add_child(talent_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	talent_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	talent_header_label = Label.new()
	talent_header_label.text = "Дерево талантов некроманта"
	talent_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talent_header_label.add_theme_font_size_override("font_size", 20)
	talent_header_label.add_theme_color_override("font_color", Color(0.99, 0.85, 0.45))
	header.add_child(talent_header_label)

	header.add_child(_make_button("Сбросить", Vector2(110, 34), Color(0.64, 0.68, 0.75), func() -> void:
		talents_respec_requested.emit()
	))
	header.add_child(_make_button("Закрыть [N]", Vector2(110, 34), Color(0.94, 0.27, 0.27), _toggle_talents))

	talent_grid = HBoxContainer.new()
	talent_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	talent_grid.add_theme_constant_override("separation", 12)
	vbox.add_child(talent_grid)

func _compute_talent_signature() -> String:
	var p_level: int = int(current_state.get("level", 1))
	var pts: int = int(current_state.get("talent_points", 0))
	var army_cnt: int = int(current_state.get("army_count", 0))
	var army_cap: int = int(current_state.get("army_cap", 1))
	var ranks: Dictionary = current_state.get("talent_ranks", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray([str(p_level), str(pts), str(army_cnt), str(army_cap)])
	var keys: Array = ranks.keys()
	keys.sort()
	for k_raw in keys:
		var k: String = str(k_raw)
		parts.append("%s:%d" % [k, int(ranks[k])])
	return "|".join(parts)

func _rebuild_talent_tree() -> void:
	if talent_grid == null:
		return
	last_talent_sig = _compute_talent_signature()
	for child in talent_grid.get_children():
		child.queue_free()

	var p_level: int = int(current_state.get("level", 1))
	var pts: int = int(current_state.get("talent_points", 0))
	var ranks: Dictionary = current_state.get("talent_ranks", {}) as Dictionary
	var army_cnt: int = int(current_state.get("army_count", 0))
	var army_cap: int = int(current_state.get("army_cap", 1))

	talent_header_label.text = "Дерево талантов (Ур. %d) · Свободно очков: %d · Отряд: %d/%d (макс. 18)" % [p_level, pts, army_cnt, army_cap]

	var branches: Array = [
		{"key": "army", "title": "Ветка I: Легион Нежити", "color": Color(0.18, 0.83, 0.75)},
		{"key": "joint", "title": "Ветка II: Совместная", "color": Color(0.96, 0.62, 0.04)},
		{"key": "magic", "title": "Ветка III: Тёмная магия", "color": Color(0.22, 0.74, 0.97)}
	]
	var defs: Array = WorldData.get_talent_defs()

	for b_raw in branches:
		var b: Dictionary = b_raw as Dictionary
		var b_key: String = str(b["key"])
		var b_col: Color = b["color"] as Color

		var col_panel: PanelContainer = PanelContainer.new()
		col_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.06, 0.10, 0.92), b_col, 8))
		talent_grid.add_child(col_panel)

		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col_panel.add_child(scroll)

		var list: VBoxContainer = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 8)
		scroll.add_child(list)

		var b_title: Label = Label.new()
		b_title.text = str(b["title"])
		b_title.add_theme_font_size_override("font_size", 15)
		b_title.add_theme_color_override("font_color", b_col)
		list.add_child(b_title)

		for d_raw in defs:
			var d: Dictionary = d_raw as Dictionary
			if str(d["branch"]) != b_key:
				continue
			var id: String = str(d["id"])
			var cur: int = int(ranks.get(id, 0))
			var max_r: int = int(d["max_rank"])
			var min_lvl: int = int(d["min_level"])
			var req_id: String = str(d["req_id"])
			var req_r: int = int(d["req_rank"])
			var can_learn: bool = pts > 0 and cur < max_r and p_level >= min_lvl and (req_id == "" or int(ranks.get(req_id, 0)) >= req_r)

			var card_border: Color = Color(0.96, 0.62, 0.04) if cur >= max_r else (b_col if cur > 0 else Color(0.28, 0.32, 0.38))
			var card: PanelContainer = PanelContainer.new()
			card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.11, 0.17, 0.95), card_border, 6))
			list.add_child(card)

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)

			var info: VBoxContainer = VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)

			var title_lbl: Label = Label.new()
			title_lbl.text = "%s  [%d / %d]" % [str(d["name"]), cur, max_r]
			title_lbl.add_theme_font_size_override("font_size", 13)
			title_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
			info.add_child(title_lbl)

			var desc_lbl: Label = Label.new()
			desc_lbl.text = str(d["desc"])
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_lbl.add_theme_font_size_override("font_size", 11)
			desc_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86))
			info.add_child(desc_lbl)

			if p_level < min_lvl:
				var lock_lbl: Label = Label.new()
				lock_lbl.text = "Требуется ур. %d" % min_lvl
				lock_lbl.add_theme_font_size_override("font_size", 10)
				lock_lbl.add_theme_color_override("font_color", Color(0.96, 0.62, 0.04))
				info.add_child(lock_lbl)

			var learn_btn: Button = _make_button("Макс." if cur >= max_r else "+1", Vector2(58, 36), b_col, _on_learn_talent_pressed.bind(id))
			learn_btn.disabled = not can_learn
			row.add_child(learn_btn)

func _on_learn_talent_pressed(id: String) -> void:
	talent_allocated.emit(id)

func _build_world_map_modal(root: Control) -> void:
	world_map_panel = PanelContainer.new()
	world_map_panel.visible = false
	world_map_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	world_map_panel.offset_left = -380
	world_map_panel.offset_right = 380
	world_map_panel.offset_top = -270
	world_map_panel.offset_bottom = 270
	world_map_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.96), Color(0.18, 0.83, 0.75), 12))
	root.add_child(world_map_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	world_map_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	vbox.add_child(header)
	var title: Label = Label.new()
	title.text = "Карта острова (7 биомов и Святилище)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.18, 0.83, 0.75))
	header.add_child(title)
	header.add_child(_make_button("Закрыть [M]", Vector2(110, 32), Color(0.94, 0.27, 0.27), _toggle_world_map))

	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	vbox.add_child(body)

	world_map_ctrl = MinimapControl.new()
	world_map_ctrl.is_world_map = true
	world_map_ctrl.custom_minimum_size = Vector2(450, 450)
	body.add_child(world_map_ctrl)

	var tp_col: VBoxContainer = VBoxContainer.new()
	tp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tp_col.add_theme_constant_override("separation", 6)
	body.add_child(tp_col)

	var tp_title: Label = Label.new()
	tp_title.text = "Быстрый переход:"
	tp_title.add_theme_font_size_override("font_size", 14)
	tp_col.add_child(tp_title)

	tp_col.add_child(_make_button("0. Святилище (Безопасно)", Vector2(230, 34), Color(0.18, 0.83, 0.75), _on_teleport_pressed.bind(0)))
	var specs: Array = WorldData.get_zone_specs()
	for spec_raw in specs:
		var spec: Dictionary = spec_raw as Dictionary
		var z_lvl: int = int(spec["level"])
		var b_name: String = str(spec["biome_name"])
		tp_col.add_child(_make_button("%d. %s" % [z_lvl, b_name], Vector2(230, 34), spec["accent"] as Color, _on_teleport_pressed.bind(z_lvl)))
	tp_col.add_child(_make_button("7. Пляж острова (Боссы)", Vector2(230, 34), Color(0.96, 0.62, 0.04), _on_teleport_pressed.bind(7)))

func _on_teleport_pressed(zone_level: int) -> void:
	teleport_zone_requested.emit(zone_level)
	if world_map_panel != null:
		world_map_panel.visible = false

func show_toast(msg: String) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.visible = true
	toast_timer = 3.2

func update_hud_state(state: Dictionary) -> void:
	current_state = state

	var hp_val: float = float(state.get("hp", 280.0))
	var max_hp_val: float = float(state.get("max_hp", 280.0))
	var mana_val: float = float(state.get("mana", 140.0))
	var max_mana_val: float = float(state.get("max_mana", 140.0))
	var xp_val: int = int(state.get("xp", 0))
	var xp_next: int = int(state.get("xp_next", 55))
	var lvl: int = int(state.get("level", 1))
	var kills: int = int(state.get("kills", 0))
	var army_cnt: int = int(state.get("army_count", 0))
	var army_cap: int = int(state.get("army_cap", 1))
	var caps: Dictionary = state.get("caps", {}) as Dictionary

	hp_bar.max_value = max_hp_val
	hp_bar.value = hp_val
	hp_text.text = "ОЗ: %d / %d" % [roundi(hp_val), roundi(max_hp_val)]

	mana_bar.max_value = max_mana_val
	mana_bar.value = mana_val
	mana_text.text = "Мана: %d / %d" % [roundi(mana_val), roundi(max_mana_val)]

	xp_bar.max_value = float(maxi(1, xp_next))
	xp_bar.value = float(xp_val)
	xp_text.text = "Опыт: %d / %d" % [xp_val, xp_next]

	level_label.text = "Некромант · Ур. %d · Убито: %d" % [lvl, kills]
	army_label.text = "Армия: %d / %d (макс. 18)" % [army_cnt, army_cap]
	squad_detail_label.text = "Скелеты: %d · Танки: %d/2 · Маги: %d/5 · Арбалеты: %d/5" % [
		int(caps.get("minion", 1)),
		int(caps.get("tank", 0)),
		int(caps.get("mage", 0)),
		int(caps.get("crossbow", 0))
	]
	zone_label.text = str(state.get("zone_name", "Святилище"))

	if talent_panel != null and talent_panel.visible:
		var sig: String = _compute_talent_signature()
		if sig != last_talent_sig:
			_rebuild_talent_tree()

func _refresh_minimap_from_state() -> void:
	if current_state.is_empty():
		return
	var px: float = float(current_state.get("player_x", 0.0))
	var pz: float = float(current_state.get("player_z", 0.0))
	var pyaw: float = float(current_state.get("player_yaw", 0.0))
	var raw_ents: Variant = current_state.get("minimap_entities", [])
	var ents: Array = raw_ents as Array if raw_ents is Array else []
	if minimap_ctrl != null:
		minimap_ctrl.update_data(px, pz, pyaw, ents)
	if world_map_ctrl != null and world_map_panel != null and world_map_panel.visible:
		world_map_ctrl.update_data(px, pz, pyaw, ents)

func _release_player_mouse() -> void:
	var player_node: Node = get_tree().get_first_node_in_group("player")
	if player_node != null and player_node.has_method("release_mouse_look"):
		player_node.release_mouse_look()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_talents() -> void:
	if talent_panel == null:
		return
	talent_panel.visible = not talent_panel.visible
	if talent_panel.visible:
		_release_player_mouse()
		if world_map_panel != null:
			world_map_panel.visible = false
		_rebuild_talent_tree()

func _toggle_world_map() -> void:
	if world_map_panel == null:
		return
	world_map_panel.visible = not world_map_panel.visible
	if world_map_panel.visible:
		_release_player_mouse()
		if talent_panel != null:
			talent_panel.visible = false
		if world_map_ctrl != null:
			var px: float = float(current_state.get("player_x", 0.0))
			var pz: float = float(current_state.get("player_z", 0.0))
			var pyaw: float = float(current_state.get("player_yaw", 0.0))
			var raw_ents: Variant = current_state.get("minimap_entities", [])
			var ents: Array = raw_ents as Array if raw_ents is Array else []
			world_map_ctrl.update_data(px, pz, pyaw, ents)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			match key_ev.physical_keycode:
				KEY_ESCAPE:
					if talent_panel != null and talent_panel.visible:
						talent_panel.visible = false
					elif world_map_panel != null and world_map_panel.visible:
						world_map_panel.visible = false
					_release_player_mouse()
				KEY_1:
					summon_requested.emit("minion")
				KEY_2:
					summon_requested.emit("tank")
				KEY_3:
					summon_requested.emit("mage")
				KEY_4:
					summon_requested.emit("crossbow")
				KEY_5:
					summon_squad_requested.emit()
				KEY_Q:
					skull_requested.emit()
				KEY_E:
					nova_requested.emit()
				KEY_R:
					shield_requested.emit()
				KEY_F:
					heal_requested.emit()
				KEY_N:
					_toggle_talents()
				KEY_M:
					_toggle_world_map()
