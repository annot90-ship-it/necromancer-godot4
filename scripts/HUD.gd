extends CanvasLayer
class_name GameHUD

signal ability_triggered(ability_id: String)
signal talent_allocated(id: String)
signal talents_respec_requested
signal teleport_zone_requested(zone_level: int)
signal equip_or_use_item_requested(inv_idx: int)
signal unequip_gear_requested(slot_id: String)
signal unequip_bag_requested(bag_idx: int)
signal sell_item_requested(inv_idx: int)
signal discard_item_requested(inv_idx: int)
signal auto_loot_toggled(enabled: bool)
signal loot_nearby_requested
signal graphics_settings_changed(preset: String, render_dist: float, shadows_on: bool, fps_limit: int)
signal audio_settings_changed(music_vol: float, sfx_vol: float, is_muted: bool)

class ActionSlotBtn extends Button:
	signal slot_swapped(from_idx: int, to_idx: int)

	var slot_index: int = 0
	var ability_id: String = ""
	var key_label: Label
	var cost_label: Label
	var glyph_label: Label
	var name_label: Label
	var cd_overlay: ColorRect
	var cd_label: Label
	var accent_bar: ColorRect

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if ability_id == "":
			return null
		var preview: PanelContainer = PanelContainer.new()
		preview.custom_minimum_size = Vector2(62, 62)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.11, 0.18, 0.94)
		sb.border_color = Color(0.86, 0.68, 0.28)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		preview.add_theme_stylebox_override("panel", sb)

		var lbl: Label = Label.new()
		lbl.text = "%s\n%s" % [glyph_label.text, name_label.text]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
		preview.add_child(lbl)
		set_drag_preview(preview)
		return {"type": "action_slot", "from_idx": slot_index}

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if data is Dictionary:
			var d: Dictionary = data as Dictionary
			return str(d.get("type", "")) == "action_slot" and int(d.get("from_idx", -1)) != slot_index
		return false

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if data is Dictionary:
			var d: Dictionary = data as Dictionary
			if str(d.get("type", "")) == "action_slot":
				slot_swapped.emit(int(d.get("from_idx", 0)), slot_index)

const ACTION_DEFS: Dictionary = {
	"summon_minion": {
		"short": "Скелет",
		"full": "Призыв скелета",
		"glyph": "СК",
		"cost": "12",
		"cd_key": "",
		"color": Color(0.18, 0.83, 0.75),
		"desc": "Призывает скелетов-воинов ближнего боя до лимита отряда."
	},
	"summon_tank": {
		"short": "Танк",
		"full": "Костяной страж",
		"glyph": "ТН",
		"cost": "18",
		"cd_key": "",
		"color": Color(0.22, 0.74, 0.97),
		"desc": "Призывает бронированного танка (открывается в талантах)."
	},
	"summon_mage": {
		"short": "Маг",
		"full": "Маг Плети",
		"glyph": "МГ",
		"cost": "16",
		"cd_key": "",
		"color": Color(0.75, 0.52, 0.99),
		"desc": "Призывает скелета-мага дальнего боя (открывается в талантах)."
	},
	"summon_crossbow": {
		"short": "Арбалет",
		"full": "Костяной стрелок",
		"glyph": "АР",
		"cost": "16",
		"cd_key": "",
		"color": Color(0.20, 0.83, 0.60),
		"desc": "Призывает арбалетчика (открывается в талантах)."
	},
	"summon_squad": {
		"short": "Отряд",
		"full": "Восстановить строй",
		"glyph": "ЛГ",
		"cost": "0",
		"cd_key": "",
		"color": Color(0.08, 0.72, 0.65),
		"desc": "Мгновенно восполняет всю армию нежити до текущих лимитов."
	},
	"blue_skull": {
		"short": "Череп",
		"full": "Синий череп",
		"glyph": "ЧР",
		"cost": "12",
		"cd_key": "blue_skull",
		"color": Color(0.22, 0.74, 0.97),
		"desc": "Выпускает череп ледяного пламени в ближайшую цель."
	},
	"bone_blast": {
		"short": "Взрыв",
		"full": "Костяной взрыв",
		"glyph": "ВЗ",
		"cost": "26",
		"cd_key": "bone_blast",
		"color": Color(0.51, 0.55, 0.97),
		"desc": "Кольцо костяных шипов: наносит урон по области и замедляет."
	},
	"bone_shield": {
		"short": "Щит",
		"full": "Костяной щит",
		"glyph": "ЩТ",
		"cost": "18",
		"cd_key": "bone_shield",
		"color": Color(0.80, 0.84, 0.90),
		"desc": "Снижает входящий урон и ускоряет бег (нужен талант)."
	},
	"dark_heal": {
		"short": "Лечение",
		"full": "Тёмное лечение",
		"glyph": "ЛЧ",
		"cost": "22",
		"cd_key": "dark_heal",
		"color": Color(0.29, 0.87, 0.50),
		"desc": "Исцеляет некроманта и всю армию нежити."
	},
	"recall_sanctuary": {
		"short": "Портал",
		"full": "Возврат в Святилище",
		"glyph": "ПР",
		"cost": "0",
		"cd_key": "recall_sanctuary",
		"color": Color(0.96, 0.72, 0.24),
		"desc": "Переносит некроманта и армию обратно в Святилище."
	}
}

const DEFAULT_SLOT_ORDER: Array[String] = [
	"summon_minion",
	"summon_tank",
	"summon_mage",
	"summon_crossbow",
	"summon_squad",
	"blue_skull",
	"bone_blast",
	"bone_shield",
	"dark_heal",
	"recall_sanctuary"
]

var slot_abilities: Array[String] = []
var slot_buttons: Array[ActionSlotBtn] = []
var keybinds: Dictionary = {}
var keybind_buttons: Dictionary = {}
var rebinding_action: String = ""

var hp_bar: ProgressBar
var hp_text: Label
var mana_bar: ProgressBar
var mana_text: Label
var xp_bar: ProgressBar
var xp_text: Label
var level_label: Label
var gold_label: Label
var army_label: Label
var squad_detail_label: Label
var stats_line_label: Label
var zone_label: Label
var toast_label: Label
var toast_timer: float = 0.0

var minimap_ctrl: MinimapControl
var world_map_ctrl: MinimapControl
var talent_panel: PanelContainer
var talent_header_label: Label
var talent_grid: HBoxContainer
var world_map_panel: PanelContainer

var inventory_panel: PanelContainer
var inv_gold_label: Label
var inv_cap_label: Label
var auto_loot_chk: CheckButton
var equip_grid: GridContainer
var char_stats_label: Label
var bag_row: HBoxContainer
var inv_grid: GridContainer
var inspector_title: Label
var inspector_sub: Label
var inspector_stats: Label
var inspector_equip_btn: Button
var inspector_sell_btn: Button
var inspector_drop_btn: Button

var tooltip_panel: PanelContainer
var tooltip_title: Label
var tooltip_sub: Label
var tooltip_stats: Label
var tooltip_hint: Label

var settings_panel: PanelContainer
var render_dist_slider: HSlider
var render_dist_val_label: Label
var shadows_chk: CheckButton
var fps_opt: OptionButton
var mute_chk: CheckButton
var music_slider: HSlider
var music_val_label: Label
var sfx_slider: HSlider
var sfx_val_label: Label
var keybind_list_box: VBoxContainer

var current_gfx_preset: String = "medium"
var current_render_dist: float = 95.0
var current_shadows_on: bool = false
var current_fps_limit: int = 60
var current_music_vol: float = 0.45
var current_sfx_vol: float = 0.70
var current_muted: bool = false
var updating_settings_ui: bool = false

var selected_source: String = ""
var selected_inv_idx: int = -1
var selected_slot_id: String = ""
var selected_bag_idx: int = -1

var current_state: Dictionary = {}
var minimap_timer: float = 0.2
var last_talent_sig: String = ""
var last_inventory_sig: String = ""

func _ready() -> void:
	slot_abilities = DEFAULT_SLOT_ORDER.duplicate()
	_reset_default_keybinds()
	_build_ui()
	_refresh_action_bar_visuals()

func _reset_default_keybinds() -> void:
	keybinds = {
		"slot_0": KEY_1,
		"slot_1": KEY_2,
		"slot_2": KEY_3,
		"slot_3": KEY_4,
		"slot_4": KEY_5,
		"slot_5": KEY_6,
		"slot_6": KEY_7,
		"slot_7": KEY_8,
		"slot_8": KEY_9,
		"slot_9": KEY_0,
		"ui_inventory": KEY_B,
		"ui_talents": KEY_N,
		"ui_map": KEY_M,
		"ui_loot": KEY_G
	}

func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and toast_label != null:
			toast_label.visible = false

	minimap_timer += delta
	if minimap_timer >= 0.2:
		minimap_timer = 0.0
		_refresh_minimap_from_state()

	if tooltip_panel != null and tooltip_panel.visible:
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var m_pos: Vector2 = get_viewport().get_mouse_position() + Vector2(18.0, 18.0)
		var t_size: Vector2 = tooltip_panel.size
		if m_pos.x + t_size.x > vp_size.x - 10.0:
			m_pos.x = maxf(10.0, get_viewport().get_mouse_position().x - t_size.x - 14.0)
		if m_pos.y + t_size.y > vp_size.y - 10.0:
			m_pos.y = maxf(10.0, vp_size.y - t_size.y - 10.0)
		tooltip_panel.position = m_pos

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
	bg_sb.bg_color = Color(0.05, 0.07, 0.11, 0.92)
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
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.11, 0.17, 0.94), accent, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.14, 0.19, 0.27, 0.98), accent.lightened(0.25), 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.05, 0.07, 0.11, 0.98), accent, 6))
	btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.05, 0.06, 0.09, 0.72), Color(0.25, 0.28, 0.34), 6))
	btn.pressed.connect(callback)
	return btn

func _key_short_label(kc: int) -> String:
	if kc == KEY_NONE:
		return "-"
	var s: String = OS.get_keycode_string(kc as Key)
	if s.length() > 4:
		return s.substr(0, 4)
	return s

func _build_ui() -> void:
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left WoW-style character & army panel
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.position = Vector2(16, 16)
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.90), Color(0.45, 0.50, 0.58), 10))
	root.add_child(top_panel)

	var top_vbox: VBoxContainer = VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 5)
	top_panel.add_child(top_vbox)

	var header_hbox: HBoxContainer = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 12)
	top_vbox.add_child(header_hbox)

	level_label = Label.new()
	level_label.text = "Некромант · Ур. 1"
	level_label.add_theme_font_size_override("font_size", 15)
	level_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.38))
	header_hbox.add_child(level_label)

	gold_label = Label.new()
	gold_label.text = "Золото: 25"
	gold_label.add_theme_font_size_override("font_size", 14)
	gold_label.add_theme_color_override("font_color", Color(0.99, 0.85, 0.32))
	header_hbox.add_child(gold_label)

	army_label = Label.new()
	army_label.text = "Армия: 1 / 1 (макс. 18)"
	army_label.add_theme_font_size_override("font_size", 14)
	army_label.add_theme_color_override("font_color", Color(0.18, 0.83, 0.75))
	header_hbox.add_child(army_label)

	hp_bar = _make_bar(Color(0.76, 0.16, 0.20), Vector2(340, 21))
	hp_text = Label.new()
	hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_text.add_theme_font_size_override("font_size", 12)
	hp_bar.add_child(hp_text)
	top_vbox.add_child(hp_bar)

	mana_bar = _make_bar(Color(0.14, 0.44, 0.88), Vector2(340, 19))
	mana_text = Label.new()
	mana_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mana_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mana_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mana_text.add_theme_font_size_override("font_size", 12)
	mana_bar.add_child(mana_text)
	top_vbox.add_child(mana_bar)

	xp_bar = _make_bar(Color(0.62, 0.32, 0.85), Vector2(340, 13))
	xp_text = Label.new()
	xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xp_text.add_theme_font_size_override("font_size", 10)
	xp_bar.add_child(xp_text)
	top_vbox.add_child(xp_bar)

	squad_detail_label = Label.new()
	squad_detail_label.text = "Скелеты: 1 · Танки: 0/2 · Маги: 0/5 · Арбалеты: 0/5"
	squad_detail_label.add_theme_font_size_override("font_size", 11)
	squad_detail_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	top_vbox.add_child(squad_detail_label)

	stats_line_label = Label.new()
	stats_line_label.text = "Инт: 10 · Вын: 12 · Магия: 48 · Броня: 8"
	stats_line_label.add_theme_font_size_override("font_size", 11)
	stats_line_label.add_theme_color_override("font_color", Color(0.68, 0.82, 0.94))
	top_vbox.add_child(stats_line_label)

	var help_label: Label = Label.new()
	help_label.text = "W/S — ход · A/D — поворот (ПКМ+A/D — стрейф) · Shift — бег · ЛКМ по трофею или [G] — сбор · [Esc] — настройки"
	help_label.position = Vector2(18, 202)
	help_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_label.add_theme_font_size_override("font_size", 11)
	help_label.add_theme_color_override("font_color", Color(0.92, 0.90, 0.78, 0.90))
	root.add_child(help_label)

	# Top-right circular minimap (updated on 0.2s timer)
	var map_box: VBoxContainer = VBoxContainer.new()
	map_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_box.offset_left = -204
	map_box.offset_right = -16
	map_box.offset_top = 16
	map_box.offset_bottom = 248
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
	zoom_row.add_theme_constant_override("separation", 5)
	map_box.add_child(zoom_row)
	zoom_row.add_child(_make_button("+", Vector2(28, 26), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor + 0.5)
	))
	zoom_row.add_child(_make_button("-", Vector2(28, 26), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor - 0.5)
	))
	zoom_row.add_child(_make_button("Карта", Vector2(74, 26), Color(0.18, 0.83, 0.75), _toggle_world_map))
	zoom_row.add_child(_make_button("⚙", Vector2(30, 26), Color(0.65, 0.72, 0.82), _toggle_settings))

	zone_label = Label.new()
	zone_label.text = "Безопасная зона (Святилище)"
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.add_theme_font_size_override("font_size", 12)
	zone_label.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96))
	map_box.add_child(zone_label)

	# Toast banner
	toast_label = Label.new()
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -300
	toast_label.offset_right = 300
	toast_label.offset_top = 66
	toast_label.offset_bottom = 100
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.add_theme_font_size_override("font_size", 16)
	toast_label.add_theme_color_override("font_color", Color(0.99, 0.86, 0.38))
	toast_label.visible = false
	root.add_child(toast_label)

	_build_bottom_action_bar(root)
	_build_talent_modal(root)
	_build_world_map_modal(root)
	_build_inventory_modal(root)
	_build_settings_modal(root)
	_build_item_tooltip(root)

func _build_bottom_action_bar(root: Control) -> void:
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_hbox.offset_left = -520
	bottom_hbox.offset_right = 520
	bottom_hbox.offset_top = -94
	bottom_hbox.offset_bottom = -12
	bottom_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_hbox.add_theme_constant_override("separation", 10)
	bottom_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_hbox)

	var action_panel: PanelContainer = PanelContainer.new()
	action_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.93), Color(0.54, 0.48, 0.34), 10))
	bottom_hbox.add_child(action_panel)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 5)
	action_panel.add_child(bar)

	slot_buttons.clear()
	for i: int in range(10):
		var slot_btn: ActionSlotBtn = ActionSlotBtn.new()
		slot_btn.slot_index = i
		slot_btn.custom_minimum_size = Vector2(64, 64)
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(_on_action_slot_pressed.bind(i))
		slot_btn.slot_swapped.connect(_on_action_slots_swapped)

		var accent_bar: ColorRect = ColorRect.new()
		accent_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		accent_bar.offset_bottom = 4
		accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(accent_bar)
		slot_btn.accent_bar = accent_bar

		var key_lbl: Label = Label.new()
		key_lbl.position = Vector2(4, 4)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_lbl.add_theme_font_size_override("font_size", 10)
		key_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.56))
		slot_btn.add_child(key_lbl)
		slot_btn.key_label = key_lbl

		var cost_lbl: Label = Label.new()
		cost_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		cost_lbl.offset_left = -28
		cost_lbl.offset_right = -4
		cost_lbl.offset_top = 4
		cost_lbl.offset_bottom = 18
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.add_theme_font_size_override("font_size", 10)
		cost_lbl.add_theme_color_override("font_color", Color(0.38, 0.78, 1.0))
		slot_btn.add_child(cost_lbl)
		slot_btn.cost_label = cost_lbl

		var glyph_lbl: Label = Label.new()
		glyph_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		glyph_lbl.offset_left = -26
		glyph_lbl.offset_right = 26
		glyph_lbl.offset_top = -14
		glyph_lbl.offset_bottom = 12
		glyph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph_lbl.add_theme_font_size_override("font_size", 17)
		slot_btn.add_child(glyph_lbl)
		slot_btn.glyph_label = glyph_lbl

		var name_lbl: Label = Label.new()
		name_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_top = -18
		name_lbl.offset_bottom = -2
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
		slot_btn.add_child(name_lbl)
		slot_btn.name_label = name_lbl

		var cd_rect: ColorRect = ColorRect.new()
		cd_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cd_rect.color = Color(0.02, 0.03, 0.06, 0.72)
		cd_rect.visible = false
		cd_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(cd_rect)
		slot_btn.cd_overlay = cd_rect

		var cd_lbl: Label = Label.new()
		cd_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_lbl.add_theme_font_size_override("font_size", 15)
		cd_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.35))
		cd_rect.add_child(cd_lbl)
		slot_btn.cd_label = cd_lbl

		bar.add_child(slot_btn)
		slot_buttons.append(slot_btn)

	# Micro-menu panel beside action bar
	var micro_panel: PanelContainer = PanelContainer.new()
	micro_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.93), Color(0.45, 0.50, 0.58), 10))
	bottom_hbox.add_child(micro_panel)

	var micro_grid: GridContainer = GridContainer.new()
	micro_grid.columns = 2
	micro_grid.add_theme_constant_override("h_separation", 5)
	micro_grid.add_theme_constant_override("v_separation", 4)
	micro_panel.add_child(micro_grid)

	micro_grid.add_child(_make_button("Сумки [B]", Vector2(96, 29), Color(0.82, 0.64, 0.25), _toggle_inventory))
	micro_grid.add_child(_make_button("Таланты [N]", Vector2(98, 29), Color(0.96, 0.62, 0.04), _toggle_talents))
	micro_grid.add_child(_make_button("Сбор [G]", Vector2(96, 29), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	micro_grid.add_child(_make_button("Опции [Esc]", Vector2(98, 29), Color(0.55, 0.64, 0.78), _toggle_settings))

func _on_action_slot_pressed(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= slot_abilities.size():
		return
	var ability_id: String = slot_abilities[slot_idx]
	ability_triggered.emit(ability_id)

func _on_action_slots_swapped(from_idx: int, to_idx: int) -> void:
	if from_idx < 0 or from_idx >= slot_abilities.size() or to_idx < 0 or to_idx >= slot_abilities.size():
		return
	var tmp: String = slot_abilities[from_idx]
	slot_abilities[from_idx] = slot_abilities[to_idx]
	slot_abilities[to_idx] = tmp
	_refresh_action_bar_visuals()
	if settings_panel != null and settings_panel.visible:
		_rebuild_keybinds_ui()

func _refresh_action_bar_visuals() -> void:
	var cooldowns: Dictionary = current_state.get("cooldowns", {}) as Dictionary
	var caps: Dictionary = current_state.get("caps", {}) as Dictionary
	var shield_unlocked: bool = bool(current_state.get("bone_shield_unlocked", false))

	for i: int in range(mini(slot_buttons.size(), slot_abilities.size())):
		var btn: ActionSlotBtn = slot_buttons[i]
		var ab_id: String = slot_abilities[i]
		var def: Dictionary = ACTION_DEFS.get(ab_id, {}) as Dictionary
		var accent: Color = def.get("color", Color(0.45, 0.55, 0.68)) as Color
		var kc: int = int(keybinds.get("slot_%d" % i, KEY_NONE))

		btn.ability_id = ab_id
		btn.key_label.text = _key_short_label(kc)
		btn.cost_label.text = str(def.get("cost", ""))
		btn.glyph_label.text = str(def.get("glyph", "?"))
		btn.glyph_label.add_theme_color_override("font_color", accent.lightened(0.22))
		btn.name_label.text = str(def.get("short", ab_id))
		btn.accent_bar.color = accent
		btn.tooltip_text = "%s\n%s\nПеретащите иконку мышкой для перестановки слотов." % [str(def.get("full", ab_id)), str(def.get("desc", ""))]

		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.07, 0.10, 0.16, 0.95), accent.darkened(0.25), 6))
		btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.13, 0.18, 0.27, 0.98), accent.lightened(0.20), 6))
		btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.04, 0.06, 0.10, 0.98), accent, 6))

		var locked: bool = false
		if ab_id == "summon_tank" and int(caps.get("tank", 0)) <= 0:
			locked = true
		elif ab_id == "summon_mage" and int(caps.get("mage", 0)) <= 0:
			locked = true
		elif ab_id == "summon_crossbow" and int(caps.get("crossbow", 0)) <= 0:
			locked = true
		elif ab_id == "bone_shield" and not shield_unlocked:
			locked = true

		var cd_key: String = str(def.get("cd_key", ""))
		var cd_val: float = float(cooldowns.get(cd_key, 0.0)) if cd_key != "" else 0.0

		if cd_val > 0.05:
			btn.cd_overlay.visible = true
			btn.cd_label.text = "%.1f" % cd_val if cd_val < 1.0 else "%d" % ceili(cd_val)
		elif locked:
			btn.cd_overlay.visible = true
			btn.cd_label.text = "🔒"
		else:
			btn.cd_overlay.visible = false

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

func _build_inventory_modal(root: Control) -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.visible = false
	inventory_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	inventory_panel.offset_left = -495
	inventory_panel.offset_right = 495
	inventory_panel.offset_top = -305
	inventory_panel.offset_bottom = 305
	inventory_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.97), Color(0.82, 0.64, 0.25), 12))
	root.add_child(inventory_panel)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	inventory_panel.add_child(main_vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Экипировка и Сумки (30 + 8 слотов)"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	header.add_child(title_lbl)

	inv_gold_label = Label.new()
	inv_gold_label.text = "Золото: 25"
	inv_gold_label.add_theme_font_size_override("font_size", 14)
	inv_gold_label.add_theme_color_override("font_color", Color(0.99, 0.85, 0.32))
	header.add_child(inv_gold_label)

	auto_loot_chk = CheckButton.new()
	auto_loot_chk.text = "Автолут"
	auto_loot_chk.focus_mode = Control.FOCUS_NONE
	auto_loot_chk.toggled.connect(func(pressed: bool) -> void:
		auto_loot_toggled.emit(pressed)
	)
	header.add_child(auto_loot_chk)

	header.add_child(_make_button("Собрать [G]", Vector2(106, 30), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	header.add_child(_make_button("Закрыть [B]", Vector2(106, 30), Color(0.94, 0.27, 0.27), _toggle_inventory))

	# Body
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main_vbox.add_child(body)

	# Left column: Equipment (12 slots) + Character Stats
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(310, 0)
	left_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.06, 0.10, 0.92), Color(0.32, 0.38, 0.48), 8))
	body.add_child(left_panel)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	var eq_title: Label = Label.new()
	eq_title.text = "Снаряжение (ПКМ — снять)"
	eq_title.add_theme_font_size_override("font_size", 14)
	eq_title.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96))
	left_vbox.add_child(eq_title)

	equip_grid = GridContainer.new()
	equip_grid.columns = 2
	equip_grid.add_theme_constant_override("h_separation", 6)
	equip_grid.add_theme_constant_override("v_separation", 6)
	left_vbox.add_child(equip_grid)

	var stats_box: PanelContainer = PanelContainer.new()
	stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.92), Color(0.24, 0.30, 0.40), 6))
	left_vbox.add_child(stats_box)

	char_stats_label = Label.new()
	char_stats_label.text = "Характеристики"
	char_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_stats_label.add_theme_font_size_override("font_size", 12)
	char_stats_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.95))
	stats_box.add_child(char_stats_label)

	# Right column: 8 Extra Bag Slots + 30..N Inventory Grid + Item Inspector
	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 8)
	body.add_child(right_vbox)

	var bag_header: HBoxContainer = HBoxContainer.new()
	right_vbox.add_child(bag_header)
	var bag_lbl: Label = Label.new()
	bag_lbl.text = "Доп. слоты сумок (8 ячеек, падают с боссов):"
	bag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_lbl.add_theme_font_size_override("font_size", 12)
	bag_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.96))
	bag_header.add_child(bag_lbl)

	inv_cap_label = Label.new()
	inv_cap_label.text = "0 / 30"
	inv_cap_label.add_theme_font_size_override("font_size", 12)
	inv_cap_label.add_theme_color_override("font_color", Color(0.18, 0.83, 0.75))
	bag_header.add_child(inv_cap_label)

	bag_row = HBoxContainer.new()
	bag_row.add_theme_constant_override("separation", 5)
	right_vbox.add_child(bag_row)

	var inv_panel_box: PanelContainer = PanelContainer.new()
	inv_panel_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.06, 0.10, 0.92), Color(0.32, 0.38, 0.48), 8))
	right_vbox.add_child(inv_panel_box)

	var inv_scroll: ScrollContainer = ScrollContainer.new()
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel_box.add_child(inv_scroll)

	inv_grid = GridContainer.new()
	inv_grid.columns = 6
	inv_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_grid.add_theme_constant_override("h_separation", 6)
	inv_grid.add_theme_constant_override("v_separation", 6)
	inv_scroll.add_child(inv_grid)

	# Bottom Inspector panel for selected item
	var insp_panel: PanelContainer = PanelContainer.new()
	insp_panel.custom_minimum_size = Vector2(0, 114)
	insp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.09, 0.15, 0.95), Color(0.45, 0.50, 0.62), 8))
	right_vbox.add_child(insp_panel)

	var insp_hbox: HBoxContainer = HBoxContainer.new()
	insp_hbox.add_theme_constant_override("separation", 12)
	insp_panel.add_child(insp_hbox)

	var insp_info: VBoxContainer = VBoxContainer.new()
	insp_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_info.add_theme_constant_override("separation", 3)
	insp_hbox.add_child(insp_info)

	inspector_title = Label.new()
	inspector_title.text = "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть/снять)"
	inspector_title.add_theme_font_size_override("font_size", 14)
	inspector_title.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
	insp_info.add_child(inspector_title)

	inspector_sub = Label.new()
	inspector_sub.text = ""
	inspector_sub.add_theme_font_size_override("font_size", 11)
	inspector_sub.add_theme_color_override("font_color", Color(0.70, 0.76, 0.84))
	insp_info.add_child(inspector_sub)

	inspector_stats = Label.new()
	inspector_stats.text = ""
	inspector_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector_stats.add_theme_font_size_override("font_size", 12)
	inspector_stats.add_theme_color_override("font_color", Color(0.34, 0.88, 0.55))
	insp_info.add_child(inspector_stats)

	var insp_btns: VBoxContainer = VBoxContainer.new()
	insp_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	insp_btns.add_theme_constant_override("separation", 5)
	insp_hbox.add_child(insp_btns)

	inspector_equip_btn = _make_button("Надеть", Vector2(150, 28), Color(0.22, 0.74, 0.97), _on_inspector_equip_pressed)
	inspector_sell_btn = _make_button("Продать", Vector2(150, 28), Color(0.96, 0.72, 0.24), _on_inspector_sell_pressed)
	inspector_drop_btn = _make_button("Выбросить", Vector2(150, 26), Color(0.94, 0.30, 0.30), _on_inspector_drop_pressed)
	insp_btns.add_child(inspector_equip_btn)
	insp_btns.add_child(inspector_sell_btn)
	insp_btns.add_child(inspector_drop_btn)
	_refresh_inspector_panel()

func _compute_inventory_signature() -> String:
	var gold: int = int(current_state.get("gold", 0))
	var al: bool = bool(current_state.get("auto_loot", false))
	var cap: int = int(current_state.get("inv_capacity", 30))
	var hp_m: int = roundi(float(current_state.get("max_hp", 280.0)))
	var mp_m: int = roundi(float(current_state.get("max_mana", 140.0)))
	var parts: PackedStringArray = PackedStringArray([str(gold), str(al), str(cap), str(hp_m), str(mp_m)])

	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		if item_raw is Dictionary:
			parts.append("%s:%s" % [slot_id, str((item_raw as Dictionary).get("uid", ""))])
		else:
			parts.append("%s:_" % slot_id)

	var bags_raw: Variant = current_state.get("bag_slots", [])
	var bags: Array = bags_raw as Array if bags_raw is Array else []
	for b_raw in bags:
		if b_raw is Dictionary:
			parts.append(str((b_raw as Dictionary).get("uid", "")))
		else:
			parts.append("_")

	var inv_raw: Variant = current_state.get("inventory", [])
	var inv: Array = inv_raw as Array if inv_raw is Array else []
	for item_raw in inv:
		if item_raw is Dictionary:
			parts.append(str((item_raw as Dictionary).get("uid", "")))
		else:
			parts.append("_")

	return "|".join(parts)

func _rebuild_inventory_ui() -> void:
	if inventory_panel == null or equip_grid == null or bag_row == null or inv_grid == null:
		return
	last_inventory_sig = _compute_inventory_signature()
	_hide_item_tooltip()

	var gold: int = int(current_state.get("gold", 0))
	var auto_l: bool = bool(current_state.get("auto_loot", false))
	var cap: int = int(current_state.get("inv_capacity", 30))
	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	var bags_raw: Variant = current_state.get("bag_slots", [])
	var bags: Array = bags_raw as Array if bags_raw is Array else []
	var inv_raw: Variant = current_state.get("inventory", [])
	var inv: Array = inv_raw as Array if inv_raw is Array else []

	inv_gold_label.text = "Золото: %d" % gold
	auto_loot_chk.set_pressed_no_signal(auto_l)

	var used_count: int = 0
	for item_raw in inv:
		if item_raw is Dictionary:
			used_count += 1
	inv_cap_label.text = "Занято: %d / %d яч." % [used_count, cap]

	# Stats box
	var st: Dictionary = current_state.get("stats", {}) as Dictionary
	var max_hp_v: int = roundi(float(current_state.get("max_hp", 280.0)))
	var max_mp_v: int = roundi(float(current_state.get("max_mana", 140.0)))
	char_stats_label.text = (
		"Интеллект: %d\nВыносливость: %d\nСила магии: %d\nБроня: %d\nМакс. ОЗ: %d · Мана: %d\nБонус миньонов: +%d" % [
			int(st.get("intellect", 10)),
			int(st.get("stamina", 12)),
			roundi(float(st.get("spell_power", 40.0))),
			int(st.get("armor", 0)),
			max_hp_v,
			max_mp_v,
			int(st.get("max_minions_bonus", 0))
		]
	)

	# 12 Equipment slots
	for ch in equip_grid.get_children():
		ch.queue_free()
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		var slot_title: String = LootSystem.get_slot_label(slot_id)
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(138, 44)
		btn.focus_mode = Control.FOCUS_NONE
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 11)

		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			var rarity: String = str(item.get("rarity", "common"))
			var r_col: Color = LootSystem.get_rarity_color(rarity)
			var r_bg: Color = LootSystem.get_rarity_bg(rarity)
			btn.text = "%s:\n%s" % [slot_title, str(item.get("name", ""))]
			btn.add_theme_color_override("font_color", r_col)
			btn.add_theme_stylebox_override("normal", _make_panel_style(r_bg, r_col, 5))
			btn.add_theme_stylebox_override("hover", _make_panel_style(r_bg.lightened(0.12), r_col.lightened(0.2), 5))
			btn.add_theme_stylebox_override("pressed", _make_panel_style(r_bg, r_col, 5))
			btn.pressed.connect(_select_equip_slot.bind(slot_id))
			btn.gui_input.connect(_on_equip_slot_gui_input.bind(slot_id))
			btn.mouse_entered.connect(_show_item_tooltip.bind(item, "equip"))
			btn.mouse_exited.connect(_hide_item_tooltip)
		else:
			btn.text = "%s\n— пусто —" % slot_title
			btn.add_theme_color_override("font_color", Color(0.48, 0.54, 0.62))
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.05, 0.07, 0.11, 0.85), Color(0.22, 0.26, 0.34), 5))
			btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.07, 0.09, 0.14, 0.90), Color(0.32, 0.38, 0.48), 5))
		equip_grid.add_child(btn)

	# 8 Bag slots
	for ch in bag_row.get_children():
		ch.queue_free()
	for i: int in range(8):
		var bag_raw: Variant = bags[i] if i < bags.size() else null
		var b_btn: Button = Button.new()
		b_btn.custom_minimum_size = Vector2(72, 42)
		b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_btn.focus_mode = Control.FOCUS_NONE
		b_btn.add_theme_font_size_override("font_size", 11)
		if bag_raw is Dictionary:
			var bag_item: Dictionary = bag_raw as Dictionary
			var r_col: Color = LootSystem.get_rarity_color(str(bag_item.get("rarity", "epic")))
			var r_bg: Color = LootSystem.get_rarity_bg(str(bag_item.get("rarity", "epic")))
			b_btn.text = "+%d яч." % int(bag_item.get("bag_capacity", 12))
			b_btn.add_theme_color_override("font_color", r_col)
			b_btn.add_theme_stylebox_override("normal", _make_panel_style(r_bg, r_col, 5))
			b_btn.add_theme_stylebox_override("hover", _make_panel_style(r_bg.lightened(0.14), r_col.lightened(0.2), 5))
			b_btn.pressed.connect(_select_bag_slot.bind(i))
			b_btn.gui_input.connect(_on_bag_slot_gui_input.bind(i))
			b_btn.mouse_entered.connect(_show_item_tooltip.bind(bag_item, "bag"))
			b_btn.mouse_exited.connect(_hide_item_tooltip)
		else:
			b_btn.text = "Сумка %d" % (i + 1)
			b_btn.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
			b_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.05, 0.07, 0.11, 0.85), Color(0.22, 0.26, 0.34), 5))
			b_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.08, 0.10, 0.15, 0.90), Color(0.32, 0.38, 0.48), 5))
		bag_row.add_child(b_btn)

	# Inventory Grid (30 + extra bags)
	for ch in inv_grid.get_children():
		ch.queue_free()
	for i: int in range(cap):
		var item_raw: Variant = inv[i] if i < inv.size() else null
		var cell: Button = Button.new()
		cell.custom_minimum_size = Vector2(92, 54)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.focus_mode = Control.FOCUS_NONE
		cell.clip_text = true
		cell.add_theme_font_size_override("font_size", 10)

		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			var rarity: String = str(item.get("rarity", "common"))
			var r_col: Color = LootSystem.get_rarity_color(rarity)
			var r_bg: Color = LootSystem.get_rarity_bg(rarity)
			var kind: String = str(item.get("kind", "equipment"))
			var badge: String = ""
			if kind == "bag":
				badge = "[+%d] " % int(item.get("bag_capacity", 12))
			else:
				var slot_id: String = str(item.get("slot", ""))
				var cur_eq: Variant = eq.get(slot_id, null)
				if LootSystem.get_item_score(item) > LootSystem.get_item_score(cur_eq):
					badge = "▲ "
			var is_sel: bool = selected_source == "inv" and selected_inv_idx == i
			var border_c: Color = Color(0.99, 0.86, 0.32) if is_sel else r_col
			cell.text = "%s%s\n%s · %d" % [badge, str(item.get("name", "Вещь")), LootSystem.get_slot_label(str(item.get("slot", ""))), int(item.get("item_level", 1))]
			cell.add_theme_color_override("font_color", r_col.lightened(0.08))
			cell.add_theme_stylebox_override("normal", _make_panel_style(r_bg, border_c, 5))
			cell.add_theme_stylebox_override("hover", _make_panel_style(r_bg.lightened(0.14), border_c.lightened(0.2), 5))
			cell.add_theme_stylebox_override("pressed", _make_panel_style(r_bg, border_c, 5))
			cell.pressed.connect(_select_inv_slot.bind(i))
			cell.gui_input.connect(_on_inv_slot_gui_input.bind(i))
			cell.mouse_entered.connect(_show_item_tooltip.bind(item, "inv"))
			cell.mouse_exited.connect(_hide_item_tooltip)
		else:
			cell.text = "%d" % (i + 1)
			cell.add_theme_color_override("font_color", Color(0.32, 0.37, 0.45))
			cell.add_theme_stylebox_override("normal", _make_panel_style(Color(0.05, 0.07, 0.11, 0.82), Color(0.18, 0.22, 0.28), 5))
			cell.add_theme_stylebox_override("hover", _make_panel_style(Color(0.07, 0.10, 0.14, 0.88), Color(0.28, 0.34, 0.42), 5))
		inv_grid.add_child(cell)

	_refresh_inspector_panel()

func _select_inv_slot(idx: int) -> void:
	selected_source = "inv"
	selected_inv_idx = idx
	selected_slot_id = ""
	selected_bag_idx = -1
	_refresh_inspector_panel()

func _select_equip_slot(slot_id: String) -> void:
	selected_source = "equip"
	selected_slot_id = slot_id
	selected_inv_idx = -1
	selected_bag_idx = -1
	_refresh_inspector_panel()

func _select_bag_slot(bag_idx: int) -> void:
	selected_source = "bag"
	selected_bag_idx = bag_idx
	selected_inv_idx = -1
	selected_slot_id = ""
	_refresh_inspector_panel()

func _on_inv_slot_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			equip_or_use_item_requested.emit(idx)

func _on_equip_slot_gui_input(event: InputEvent, slot_id: String) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			unequip_gear_requested.emit(slot_id)

func _on_bag_slot_gui_input(event: InputEvent, bag_idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			unequip_bag_requested.emit(bag_idx)

func _get_selected_item_dict() -> Variant:
	if selected_source == "inv":
		var inv_raw: Variant = current_state.get("inventory", [])
		var inv: Array = inv_raw as Array if inv_raw is Array else []
		if selected_inv_idx >= 0 and selected_inv_idx < inv.size() and inv[selected_inv_idx] is Dictionary:
			return inv[selected_inv_idx]
	elif selected_source == "equip":
		var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
		var item_raw: Variant = eq.get(selected_slot_id, null)
		if item_raw is Dictionary:
			return item_raw
	elif selected_source == "bag":
		var bags_raw: Variant = current_state.get("bag_slots", [])
		var bags: Array = bags_raw as Array if bags_raw is Array else []
		if selected_bag_idx >= 0 and selected_bag_idx < bags.size() and bags[selected_bag_idx] is Dictionary:
			return bags[selected_bag_idx]
	return null

func _refresh_inspector_panel() -> void:
	if inspector_title == null:
		return
	var item_raw: Variant = _get_selected_item_dict()
	if not (item_raw is Dictionary):
		inspector_title.text = "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть/снять)"
		inspector_title.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92))
		inspector_sub.text = "Наведите курсор на предмет для подробной подсказки и сравнения."
		inspector_stats.text = ""
		inspector_equip_btn.disabled = true
		inspector_sell_btn.disabled = true
		inspector_drop_btn.disabled = true
		inspector_equip_btn.text = "Надеть"
		inspector_sell_btn.text = "Продать"
		return

	var item: Dictionary = item_raw as Dictionary
	var rarity: String = str(item.get("rarity", "common"))
	var r_col: Color = LootSystem.get_rarity_color(rarity)
	var r_lbl: String = LootSystem.get_rarity_label(rarity)
	var slot_lbl: String = LootSystem.get_slot_label(str(item.get("slot", "")))
	var ilvl: int = int(item.get("item_level", 1))
	var gval: int = int(item.get("gold_value", 3))

	inspector_title.text = str(item.get("name", "Предмет"))
	inspector_title.add_theme_color_override("font_color", r_col)
	inspector_sub.text = "%s · %s · Ур. предмета %d · Цена: %d зол." % [r_lbl, slot_lbl, ilvl, gval]
	inspector_stats.text = LootSystem.format_item_stats(item).replace("\n", " · ")

	inspector_equip_btn.disabled = false
	if selected_source == "inv":
		inspector_equip_btn.text = "Надеть сумку" if str(item.get("kind", "equipment")) == "bag" else "Надеть"
		inspector_sell_btn.disabled = false
		inspector_sell_btn.text = "Продать (+%d)" % gval
		inspector_drop_btn.disabled = false
	else:
		inspector_equip_btn.text = "Снять в сумку"
		inspector_sell_btn.disabled = true
		inspector_sell_btn.text = "Продать"
		inspector_drop_btn.disabled = true

func _on_inspector_equip_pressed() -> void:
	if selected_source == "inv" and selected_inv_idx >= 0:
		equip_or_use_item_requested.emit(selected_inv_idx)
	elif selected_source == "equip" and selected_slot_id != "":
		unequip_gear_requested.emit(selected_slot_id)
	elif selected_source == "bag" and selected_bag_idx >= 0:
		unequip_bag_requested.emit(selected_bag_idx)

func _on_inspector_sell_pressed() -> void:
	if selected_source == "inv" and selected_inv_idx >= 0:
		sell_item_requested.emit(selected_inv_idx)

func _on_inspector_drop_pressed() -> void:
	if selected_source == "inv" and selected_inv_idx >= 0:
		discard_item_requested.emit(selected_inv_idx)

func _build_item_tooltip(root: Control) -> void:
	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_panel.custom_minimum_size = Vector2(250, 0)
	tooltip_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.05, 0.09, 0.98), Color(0.75, 0.62, 0.28), 8))
	root.add_child(tooltip_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	tooltip_panel.add_child(vbox)

	tooltip_title = Label.new()
	tooltip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(tooltip_title)

	tooltip_sub = Label.new()
	tooltip_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_sub.add_theme_font_size_override("font_size", 11)
	tooltip_sub.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
	vbox.add_child(tooltip_sub)

	tooltip_stats = Label.new()
	tooltip_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_stats.add_theme_font_size_override("font_size", 12)
	tooltip_stats.add_theme_color_override("font_color", Color(0.32, 0.90, 0.54))
	vbox.add_child(tooltip_stats)

	tooltip_hint = Label.new()
	tooltip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_hint.add_theme_font_size_override("font_size", 10)
	tooltip_hint.add_theme_color_override("font_color", Color(0.95, 0.82, 0.40))
	vbox.add_child(tooltip_hint)

func _show_item_tooltip(item: Dictionary, source_kind: String) -> void:
	if tooltip_panel == null:
		return
	var rarity: String = str(item.get("rarity", "common"))
	var r_col: Color = LootSystem.get_rarity_color(rarity)
	tooltip_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.05, 0.09, 0.98), r_col, 8))

	tooltip_title.text = str(item.get("name", "Вещь"))
	tooltip_title.add_theme_color_override("font_color", r_col)
	tooltip_sub.text = "%s · %s · Ур. %d · Цена: %d зол." % [
		LootSystem.get_rarity_label(rarity),
		LootSystem.get_slot_label(str(item.get("slot", ""))),
		int(item.get("item_level", 1)),
		int(item.get("gold_value", 3))
	]
	tooltip_stats.text = LootSystem.format_item_stats(item)

	var hint_text: String = "ПКМ — снять в сумку" if source_kind != "inv" else "ПКМ — надеть · ЛКМ — выбрать"
	if source_kind == "inv" and str(item.get("kind", "equipment")) == "equipment":
		var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
		var cur_raw: Variant = eq.get(str(item.get("slot", "")), null)
		var delta_sc: float = LootSystem.get_item_score(item) - LootSystem.get_item_score(cur_raw)
		if delta_sc > 0.5:
			hint_text = "▲ Улучшение (+%d силы)\n%s" % [roundi(delta_sc), hint_text]
		elif delta_sc < -0.5:
			hint_text = "▼ Слабее надетого (%d)\n%s" % [roundi(delta_sc), hint_text]
	tooltip_hint.text = hint_text
	tooltip_panel.visible = true

func _hide_item_tooltip() -> void:
	if tooltip_panel != null:
		tooltip_panel.visible = false

func _build_settings_modal(root: Control) -> void:
	settings_panel = PanelContainer.new()
	settings_panel.visible = false
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -330
	settings_panel.offset_right = 330
	settings_panel.offset_top = -250
	settings_panel.offset_bottom = 250
	settings_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.97), Color(0.55, 0.64, 0.78), 12))
	root.add_child(settings_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	settings_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	vbox.add_child(header)
	var title: Label = Label.new()
	title.text = "Настройки игры"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.95, 0.90, 0.72))
	header.add_child(title)
	header.add_child(_make_button("Закрыть [Esc]", Vector2(120, 32), Color(0.94, 0.27, 0.27), _toggle_settings))

	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)

	# Tab 1: Графика
	var gfx_tab: VBoxContainer = VBoxContainer.new()
	gfx_tab.name = "Графика"
	gfx_tab.add_theme_constant_override("separation", 12)
	tabs.add_child(gfx_tab)

	var preset_lbl: Label = Label.new()
	preset_lbl.text = "Пресет качества (для 60 FPS рекомендуется Среднее или Низкое):"
	preset_lbl.add_theme_font_size_override("font_size", 13)
	gfx_tab.add_child(preset_lbl)

	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	gfx_tab.add_child(preset_row)
	preset_row.add_child(_make_button("Низкое (Макс. FPS)", Vector2(170, 34), Color(0.28, 0.84, 0.50), _apply_graphics_preset.bind("low")))
	preset_row.add_child(_make_button("Среднее (Баланс)", Vector2(170, 34), Color(0.22, 0.74, 0.97), _apply_graphics_preset.bind("medium")))
	preset_row.add_child(_make_button("Высокое (Красота)", Vector2(170, 34), Color(0.96, 0.62, 0.04), _apply_graphics_preset.bind("high")))

	var dist_row: HBoxContainer = HBoxContainer.new()
	dist_row.add_theme_constant_override("separation", 10)
	gfx_tab.add_child(dist_row)
	var dist_lbl: Label = Label.new()
	dist_lbl.text = "Дальность прорисовки:"
	dist_lbl.custom_minimum_size = Vector2(200, 0)
	dist_row.add_child(dist_lbl)

	render_dist_slider = HSlider.new()
	render_dist_slider.min_value = 55.0
	render_dist_slider.max_value = 160.0
	render_dist_slider.step = 5.0
	render_dist_slider.value = current_render_dist
	render_dist_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_dist_slider.value_changed.connect(_on_render_dist_changed)
	dist_row.add_child(render_dist_slider)

	render_dist_val_label = Label.new()
	render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	render_dist_val_label.custom_minimum_size = Vector2(54, 0)
	dist_row.add_child(render_dist_val_label)

	shadows_chk = CheckButton.new()
	shadows_chk.text = "Включить динамические тени (снижает FPS)"
	shadows_chk.button_pressed = current_shadows_on
	shadows_chk.focus_mode = Control.FOCUS_NONE
	shadows_chk.toggled.connect(_on_shadows_toggled)
	gfx_tab.add_child(shadows_chk)

	var fps_row: HBoxContainer = HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", 10)
	gfx_tab.add_child(fps_row)
	var fps_lbl: Label = Label.new()
	fps_lbl.text = "Ограничение FPS:"
	fps_lbl.custom_minimum_size = Vector2(200, 0)
	fps_row.add_child(fps_lbl)

	fps_opt = OptionButton.new()
	fps_opt.focus_mode = Control.FOCUS_NONE
	fps_opt.add_item("30 FPS", 30)
	fps_opt.add_item("60 FPS", 60)
	fps_opt.add_item("120 FPS", 120)
	fps_opt.add_item("Без лимита", 0)
	fps_opt.selected = 1
	fps_opt.item_selected.connect(_on_fps_limit_selected)
	fps_row.add_child(fps_opt)

	# Tab 2: Звук
	var snd_tab: VBoxContainer = VBoxContainer.new()
	snd_tab.name = "Звук"
	snd_tab.add_theme_constant_override("separation", 14)
	tabs.add_child(snd_tab)

	mute_chk = CheckButton.new()
	mute_chk.text = "Отключить весь звук (Mute)"
	mute_chk.button_pressed = current_muted
	mute_chk.focus_mode = Control.FOCUS_NONE
	mute_chk.toggled.connect(_on_mute_toggled)
	snd_tab.add_child(mute_chk)

	var mus_row: HBoxContainer = HBoxContainer.new()
	mus_row.add_theme_constant_override("separation", 10)
	snd_tab.add_child(mus_row)
	var mus_lbl: Label = Label.new()
	mus_lbl.text = "Громкость музыки:"
	mus_lbl.custom_minimum_size = Vector2(180, 0)
	mus_row.add_child(mus_lbl)

	music_slider = HSlider.new()
	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.05
	music_slider.value = current_music_vol
	music_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music_slider.value_changed.connect(_on_music_slider_changed)
	mus_row.add_child(music_slider)

	music_val_label = Label.new()
	music_val_label.text = "%d%%" % roundi(current_music_vol * 100.0)
	music_val_label.custom_minimum_size = Vector2(54, 0)
	mus_row.add_child(music_val_label)

	var sfx_row: HBoxContainer = HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 10)
	snd_tab.add_child(sfx_row)
	var sfx_lbl: Label = Label.new()
	sfx_lbl.text = "Громкость эффектов:"
	sfx_lbl.custom_minimum_size = Vector2(180, 0)
	sfx_row.add_child(sfx_lbl)

	sfx_slider = HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 1.0
	sfx_slider.step = 0.05
	sfx_slider.value = current_sfx_vol
	sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	sfx_row.add_child(sfx_slider)

	sfx_val_label = Label.new()
	sfx_val_label.text = "%d%%" % roundi(current_sfx_vol * 100.0)
	sfx_val_label.custom_minimum_size = Vector2(54, 0)
	sfx_row.add_child(sfx_val_label)

	# Tab 3: Назначение клавиш
	var kb_tab: VBoxContainer = VBoxContainer.new()
	kb_tab.name = "Назначение клавиш"
	kb_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(kb_tab)

	var kb_scroll: ScrollContainer = ScrollContainer.new()
	kb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kb_tab.add_child(kb_scroll)

	keybind_list_box = VBoxContainer.new()
	keybind_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keybind_list_box.add_theme_constant_override("separation", 5)
	kb_scroll.add_child(keybind_list_box)

	var kb_footer: HBoxContainer = HBoxContainer.new()
	kb_footer.alignment = BoxContainer.ALIGNMENT_END
	kb_tab.add_child(kb_footer)
	kb_footer.add_child(_make_button("Сбросить по умолчанию", Vector2(190, 30), Color(0.82, 0.64, 0.25), func() -> void:
		rebinding_action = ""
		_reset_default_keybinds()
		_rebuild_keybinds_ui()
		_refresh_action_bar_visuals()
		show_toast("Клавиши сброшены по умолчанию")
	))

	_rebuild_keybinds_ui()

func _apply_graphics_preset(preset: String) -> void:
	current_gfx_preset = preset
	if preset == "low":
		current_render_dist = 65.0
		current_shadows_on = false
		current_fps_limit = 30
	elif preset == "high":
		current_render_dist = 145.0
		current_shadows_on = true
		current_fps_limit = 120
	else:
		current_render_dist = 95.0
		current_shadows_on = false
		current_fps_limit = 60

	updating_settings_ui = true
	render_dist_slider.value = current_render_dist
	render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	shadows_chk.button_pressed = current_shadows_on
	for idx: int in range(fps_opt.item_count):
		if fps_opt.get_item_id(idx) == current_fps_limit:
			fps_opt.selected = idx
			break
	updating_settings_ui = false
	graphics_settings_changed.emit(current_gfx_preset, current_render_dist, current_shadows_on, current_fps_limit)

func _on_render_dist_changed(val: float) -> void:
	current_render_dist = val
	if render_dist_val_label != null:
		render_dist_val_label.text = "%d м" % roundi(val)
	if not updating_settings_ui:
		current_gfx_preset = "custom"
		graphics_settings_changed.emit(current_gfx_preset, current_render_dist, current_shadows_on, current_fps_limit)

func _on_shadows_toggled(pressed: bool) -> void:
	current_shadows_on = pressed
	if not updating_settings_ui:
		current_gfx_preset = "custom"
		graphics_settings_changed.emit(current_gfx_preset, current_render_dist, current_shadows_on, current_fps_limit)

func _on_fps_limit_selected(idx: int) -> void:
	current_fps_limit = fps_opt.get_item_id(idx)
	if not updating_settings_ui:
		current_gfx_preset = "custom"
		graphics_settings_changed.emit(current_gfx_preset, current_render_dist, current_shadows_on, current_fps_limit)

func _on_mute_toggled(pressed: bool) -> void:
	current_muted = pressed
	audio_settings_changed.emit(current_music_vol, current_sfx_vol, current_muted)

func _on_music_slider_changed(val: float) -> void:
	current_music_vol = val
	if music_val_label != null:
		music_val_label.text = "%d%%" % roundi(val * 100.0)
	audio_settings_changed.emit(current_music_vol, current_sfx_vol, current_muted)

func _on_sfx_slider_changed(val: float) -> void:
	current_sfx_vol = val
	if sfx_val_label != null:
		sfx_val_label.text = "%d%%" % roundi(val * 100.0)
	audio_settings_changed.emit(current_music_vol, current_sfx_vol, current_muted)

func _rebuild_keybinds_ui() -> void:
	if keybind_list_box == null:
		return
	for ch in keybind_list_box.get_children():
		ch.queue_free()
	keybind_buttons.clear()

	var rows: Array = []
	for i: int in range(10):
		var ab_id: String = slot_abilities[i] if i < slot_abilities.size() else ""
		var ab_def: Dictionary = ACTION_DEFS.get(ab_id, {}) as Dictionary
		var ab_title: String = str(ab_def.get("full", ab_id))
		rows.append({"action": "slot_%d" % i, "label": "Слот %d (%s)" % [i + 1, ab_title]})
	rows.append({"action": "ui_inventory", "label": "Окно инвентаря и сумок"})
	rows.append({"action": "ui_talents", "label": "Окно талантов"})
	rows.append({"action": "ui_map", "label": "Карта мира"})
	rows.append({"action": "ui_loot", "label": "Сбор трофеев рядом"})

	for r_raw in rows:
		var r: Dictionary = r_raw as Dictionary
		var action_id: String = str(r["action"])
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		keybind_list_box.add_child(row)

		var lbl: Label = Label.new()
		lbl.text = str(r["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		row.add_child(lbl)

		var kc: int = int(keybinds.get(action_id, KEY_NONE))
		var btn_txt: String = "Нажмите клавишу..." if rebinding_action == action_id else OS.get_keycode_string(kc as Key)
		var btn: Button = _make_button(btn_txt, Vector2(150, 28), Color(0.22, 0.74, 0.97), _start_rebind.bind(action_id))
		row.add_child(btn)
		keybind_buttons[action_id] = btn

func _start_rebind(action_id: String) -> void:
	rebinding_action = action_id
	_rebuild_keybinds_ui()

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
	var gold: int = int(state.get("gold", 0))
	var army_cnt: int = int(state.get("army_count", 0))
	var army_cap: int = int(state.get("army_cap", 1))
	var caps: Dictionary = state.get("caps", {}) as Dictionary
	var stats_d: Dictionary = state.get("stats", {}) as Dictionary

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
	gold_label.text = "Золото: %d" % gold
	army_label.text = "Армия: %d / %d (макс. 18)" % [army_cnt, army_cap]
	squad_detail_label.text = "Скелеты: %d · Танки: %d/2 · Маги: %d/5 · Арбалеты: %d/5" % [
		int(caps.get("minion", 1)),
		int(caps.get("tank", 0)),
		int(caps.get("mage", 0)),
		int(caps.get("crossbow", 0))
	]
	stats_line_label.text = "Инт: %d · Вын: %d · Магия: %d · Броня: %d" % [
		int(stats_d.get("intellect", 10)),
		int(stats_d.get("stamina", 12)),
		roundi(float(stats_d.get("spell_power", 40.0))),
		int(stats_d.get("armor", 0))
	]
	zone_label.text = str(state.get("zone_name", "Святилище"))

	_refresh_action_bar_visuals()

	if talent_panel != null and talent_panel.visible:
		var t_sig: String = _compute_talent_signature()
		if t_sig != last_talent_sig:
			_rebuild_talent_tree()

	if inventory_panel != null and inventory_panel.visible:
		var i_sig: String = _compute_inventory_signature()
		if i_sig != last_inventory_sig:
			_rebuild_inventory_ui()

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

func _close_other_modals(keep_node: PanelContainer) -> void:
	var modals: Array[PanelContainer] = [talent_panel, world_map_panel, inventory_panel, settings_panel]
	for m: PanelContainer in modals:
		if m != null and m != keep_node:
			m.visible = false
	_hide_item_tooltip()

func _toggle_talents() -> void:
	if talent_panel == null:
		return
	talent_panel.visible = not talent_panel.visible
	if talent_panel.visible:
		_release_player_mouse()
		_close_other_modals(talent_panel)
		_rebuild_talent_tree()

func _toggle_world_map() -> void:
	if world_map_panel == null:
		return
	world_map_panel.visible = not world_map_panel.visible
	if world_map_panel.visible:
		_release_player_mouse()
		_close_other_modals(world_map_panel)
		if world_map_ctrl != null:
			var px: float = float(current_state.get("player_x", 0.0))
			var pz: float = float(current_state.get("player_z", 0.0))
			var pyaw: float = float(current_state.get("player_yaw", 0.0))
			var raw_ents: Variant = current_state.get("minimap_entities", [])
			var ents: Array = raw_ents as Array if raw_ents is Array else []
			world_map_ctrl.update_data(px, pz, pyaw, ents)

func _toggle_inventory() -> void:
	if inventory_panel == null:
		return
	inventory_panel.visible = not inventory_panel.visible
	if inventory_panel.visible:
		_release_player_mouse()
		_close_other_modals(inventory_panel)
		_rebuild_inventory_ui()
	else:
		_hide_item_tooltip()

func _toggle_settings() -> void:
	if settings_panel == null:
		return
	settings_panel.visible = not settings_panel.visible
	if settings_panel.visible:
		_release_player_mouse()
		_close_other_modals(settings_panel)
		_rebuild_keybinds_ui()
	else:
		rebinding_action = ""

func _input(event: InputEvent) -> void:
	if rebinding_action != "" and event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			get_viewport().set_input_as_handled()
			if kev.physical_keycode == KEY_ESCAPE:
				rebinding_action = ""
				_rebuild_keybinds_ui()
				return
			var new_kc: int = int(kev.physical_keycode)
			for act_raw in keybinds.keys():
				var act: String = str(act_raw)
				if act != rebinding_action and int(keybinds[act]) == new_kc:
					keybinds[act] = keybinds.get(rebinding_action, KEY_NONE)
					break
			keybinds[rebinding_action] = new_kc
			rebinding_action = ""
			_rebuild_keybinds_ui()
			_refresh_action_bar_visuals()

func _is_key_bound_anywhere(kc: int) -> bool:
	for act_raw in keybinds.keys():
		if int(keybinds[act_raw]) == kc:
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if rebinding_action != "":
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		var kc: int = int(key_ev.physical_keycode)

		if kc == KEY_ESCAPE:
			if talent_panel != null and talent_panel.visible:
				talent_panel.visible = false
			elif world_map_panel != null and world_map_panel.visible:
				world_map_panel.visible = false
			elif inventory_panel != null and inventory_panel.visible:
				inventory_panel.visible = false
				_hide_item_tooltip()
			elif settings_panel != null and settings_panel.visible:
				settings_panel.visible = false
			else:
				_toggle_settings()
			_release_player_mouse()
			return

		for i: int in range(10):
			if int(keybinds.get("slot_%d" % i, KEY_NONE)) == kc:
				_on_action_slot_pressed(i)
				return

		if int(keybinds.get("ui_inventory", KEY_B)) == kc or (kc == KEY_I and not _is_key_bound_anywhere(KEY_I)):
			_toggle_inventory()
		elif int(keybinds.get("ui_talents", KEY_N)) == kc:
			_toggle_talents()
		elif int(keybinds.get("ui_map", KEY_M)) == kc:
			_toggle_world_map()
		elif int(keybinds.get("ui_loot", KEY_G)) == kc:
			loot_nearby_requested.emit()
