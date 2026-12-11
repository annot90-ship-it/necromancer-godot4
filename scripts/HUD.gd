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
signal buy_merchant_item_requested(stock_idx: int)
signal buy_consumable_requested(effect_id: String)
signal refresh_merchant_requested
signal upgrade_equipped_requested(slot_id: String)
signal sell_all_junk_requested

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
		preview.custom_minimum_size = Vector2(60, 60)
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

class TalentConnectorsControl extends Control:
	var edges: Array = []

	func _draw() -> void:
		for e_raw in edges:
			if not (e_raw is Dictionary):
				continue
			var e: Dictionary = e_raw as Dictionary
			var p0: Vector2 = e["from"] as Vector2
			var p1: Vector2 = e["to"] as Vector2
			var col: Color = e["color"] as Color
			if absf(p0.x - p1.x) < 2.0:
				draw_line(p0, p1, col, 3.0, true)
			else:
				var mid_y: float = lerpf(p0.y, p1.y, 0.48)
				draw_line(p0, Vector2(p0.x, mid_y), col, 3.0, true)
				draw_line(Vector2(p0.x, mid_y), Vector2(p1.x, mid_y), col, 3.0, true)
				draw_line(Vector2(p1.x, mid_y), p1, col, 3.0, true)
			var tip: Vector2 = p1
			var left_pt: Vector2 = p1 + Vector2(-5.0, -7.0)
			var right_pt: Vector2 = p1 + Vector2(5.0, -7.0)
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), col)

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

const NECROMANCER_GLTF_PATH: String = "res://assets/models/Necromancer.gltf"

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
var buffs_line_label: Label
var zone_label: Label
var toast_label: Label
var toast_timer: float = 0.0

var minimap_ctrl: MinimapControl
var world_map_ctrl: MinimapControl
var world_map_panel: PanelContainer

var talent_panel: PanelContainer
var talent_header_label: Label
var talent_respec_btn: Button
var talent_tabs: TabContainer
var talent_branch_canvases: Dictionary = {}

var inventory_panel: PanelContainer
var inv_gold_label: Label
var inv_cap_label: Label
var auto_loot_chk: CheckButton
var paperdoll_left_col: VBoxContainer
var paperdoll_right_col: VBoxContainer
var paperdoll_bottom_row: HBoxContainer
var paperdoll_viewport: SubViewport
var paperdoll_model: Node3D
var char_stats_label: Label
var bag_row: HBoxContainer
var inv_grid: GridContainer
var inspector_title: Label
var inspector_sub: Label
var inspector_stats: Label
var inspector_equip_btn: Button
var inspector_sell_btn: Button
var inspector_drop_btn: Button

var shop_panel: PanelContainer
var shop_gold_label: Label
var shop_stock_grid: GridContainer
var shop_consumables_grid: GridContainer
var shop_upgrade_list: VBoxContainer
var shop_sell_list: VBoxContainer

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
var last_bars_sig: String = ""
var last_action_sig: String = ""
var last_talent_sig: String = ""
var last_inventory_sig: String = ""
var last_shop_sig: String = ""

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
		"ui_shop": KEY_P,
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

	if inventory_panel != null and inventory_panel.visible and paperdoll_model != null:
		paperdoll_model.rotation.y += delta * 0.55

	if tooltip_panel != null and tooltip_panel.visible:
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var mouse_pos: Vector2 = get_viewport().get_mouse_position()
		var m_pos: Vector2 = mouse_pos + Vector2(18.0, 18.0)
		var t_size: Vector2 = tooltip_panel.size
		if m_pos.x + t_size.x > vp_size.x - 10.0:
			m_pos.x = maxf(10.0, mouse_pos.x - t_size.x - 14.0)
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

func _make_slot_style(bg: Color, border: Color, border_w: int = 2, radius: int = 6) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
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

func _set_modal_visible(panel: PanelContainer, is_open: bool) -> void:
	if panel == null:
		return
	panel.visible = is_open
	panel.process_mode = Node.PROCESS_MODE_INHERIT if is_open else Node.PROCESS_MODE_DISABLED
	if panel == inventory_panel and paperdoll_viewport != null:
		paperdoll_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_open else SubViewport.UPDATE_DISABLED

func _build_ui() -> void:
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left WoW-style unit frame
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.position = Vector2(16, 16)
	top_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.90), Color(0.45, 0.50, 0.58), 10))
	root.add_child(top_panel)

	var top_vbox: VBoxContainer = VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 4)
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

	hp_bar = _make_bar(Color(0.76, 0.16, 0.20), Vector2(345, 20))
	hp_text = Label.new()
	hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_text.add_theme_font_size_override("font_size", 12)
	hp_bar.add_child(hp_text)
	top_vbox.add_child(hp_bar)

	mana_bar = _make_bar(Color(0.14, 0.44, 0.88), Vector2(345, 18))
	mana_text = Label.new()
	mana_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mana_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mana_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mana_text.add_theme_font_size_override("font_size", 12)
	mana_bar.add_child(mana_text)
	top_vbox.add_child(mana_bar)

	xp_bar = _make_bar(Color(0.62, 0.32, 0.85), Vector2(345, 12))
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
	stats_line_label.text = "Инт: 10 · Вын: 12 · Магия: 48 · Броня: 8 · Крит: 5%"
	stats_line_label.add_theme_font_size_override("font_size", 11)
	stats_line_label.add_theme_color_override("font_color", Color(0.68, 0.82, 0.94))
	top_vbox.add_child(stats_line_label)

	buffs_line_label = Label.new()
	buffs_line_label.visible = false
	buffs_line_label.add_theme_font_size_override("font_size", 11)
	buffs_line_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.28))
	top_vbox.add_child(buffs_line_label)

	var help_label: Label = Label.new()
	help_label.text = "W/S — ход · A/D — поворот (ПКМ+A/D — стрейф) · [C/B] — герой и сумки · [N] — таланты · [P] — лавка"
	help_label.position = Vector2(18, 210)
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
	map_box.offset_bottom = 250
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
	toast_label.offset_left = -320
	toast_label.offset_right = 320
	toast_label.offset_top = 64
	toast_label.offset_bottom = 98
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
	_build_shop_modal(root)
	_build_settings_modal(root)
	_build_item_tooltip(root)

func _build_bottom_action_bar(root: Control) -> void:
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_hbox.offset_left = -560
	bottom_hbox.offset_right = 560
	bottom_hbox.offset_top = -92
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
		slot_btn.custom_minimum_size = Vector2(62, 62)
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
	micro_grid.columns = 3
	micro_grid.add_theme_constant_override("h_separation", 4)
	micro_grid.add_theme_constant_override("v_separation", 4)
	micro_panel.add_child(micro_grid)

	micro_grid.add_child(_make_button("Герой [C]", Vector2(88, 28), Color(0.82, 0.64, 0.25), _toggle_inventory))
	micro_grid.add_child(_make_button("Таланты [N]", Vector2(94, 28), Color(0.96, 0.62, 0.04), _toggle_talents))
	micro_grid.add_child(_make_button("Лавка [P]", Vector2(86, 28), Color(0.98, 0.78, 0.24), _toggle_shop))
	micro_grid.add_child(_make_button("Сбор [G]", Vector2(88, 28), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	micro_grid.add_child(_make_button("Карта [M]", Vector2(94, 28), Color(0.18, 0.83, 0.75), _toggle_world_map))
	micro_grid.add_child(_make_button("Опции [Esc]", Vector2(86, 28), Color(0.55, 0.64, 0.78), _toggle_settings))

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
	last_action_sig = ""
	_refresh_action_bar_visuals()
	if settings_panel != null and settings_panel.visible:
		_rebuild_keybinds_ui()

func _compute_action_bar_signature() -> String:
	var cooldowns: Dictionary = current_state.get("cooldowns", {}) as Dictionary
	var caps: Dictionary = current_state.get("caps", {}) as Dictionary
	var shield_unlocked: bool = bool(current_state.get("bone_shield_unlocked", false))
	var parts: PackedStringArray = PackedStringArray([
		str(int(caps.get("tank", 0))),
		str(int(caps.get("mage", 0))),
		str(int(caps.get("crossbow", 0))),
		str(shield_unlocked),
		"%.1f" % float(cooldowns.get("blue_skull", 0.0)),
		"%.1f" % float(cooldowns.get("bone_blast", 0.0)),
		"%.1f" % float(cooldowns.get("bone_shield", 0.0)),
		"%.1f" % float(cooldowns.get("dark_heal", 0.0)),
		"%.1f" % float(cooldowns.get("recall_sanctuary", 0.0))
	])
	for i: int in range(10):
		parts.append("%s:%d" % [slot_abilities[i], int(keybinds.get("slot_%d" % i, KEY_NONE))])
	return "|".join(parts)

func _refresh_action_bar_visuals() -> void:
	var sig: String = _compute_action_bar_signature()
	if sig == last_action_sig:
		return
	last_action_sig = sig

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

# ==============================================================================
# WoW 3.3.5a 3-Tab Talent Tree (Повелитель нежити / Тёмная магия / Кровь и Кость)
# ==============================================================================
func _build_talent_modal(root: Control) -> void:
	talent_panel = PanelContainer.new()
	talent_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	talent_panel.offset_left = -345
	talent_panel.offset_right = 345
	talent_panel.offset_top = -305
	talent_panel.offset_bottom = 305
	talent_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.97), Color(0.88, 0.68, 0.24), 12))
	root.add_child(talent_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	talent_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	talent_header_label = Label.new()
	talent_header_label.text = "Таланты Некроманта"
	talent_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talent_header_label.add_theme_font_size_override("font_size", 17)
	talent_header_label.add_theme_color_override("font_color", Color(0.99, 0.85, 0.45))
	header.add_child(talent_header_label)

	talent_respec_btn = _make_button("Сбросить (0 зол.)", Vector2(150, 32), Color(0.75, 0.62, 0.35), func() -> void:
		talents_respec_requested.emit()
	)
	header.add_child(talent_respec_btn)
	header.add_child(_make_button("Закрыть [N]", Vector2(106, 32), Color(0.94, 0.27, 0.27), _toggle_talents))

	talent_tabs = TabContainer.new()
	talent_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(talent_tabs)

	var branches: Array = [
		{"key": "army", "title": "Повелитель нежити", "color": Color(0.18, 0.83, 0.75)},
		{"key": "magic", "title": "Тёмная магия", "color": Color(0.22, 0.74, 0.97)},
		{"key": "blood", "title": "Кровь и Кость", "color": Color(0.90, 0.28, 0.36)}
	]

	for b_raw in branches:
		var b: Dictionary = b_raw as Dictionary
		var b_key: String = str(b["key"])
		var b_col: Color = b["color"] as Color

		var tab_bg: PanelContainer = PanelContainer.new()
		tab_bg.name = str(b["title"])
		tab_bg.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.05, 0.09, 0.94), b_col.darkened(0.35), 8))
		talent_tabs.add_child(tab_bg)

		var center_box: CenterContainer = CenterContainer.new()
		center_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tab_bg.add_child(center_box)

		var canvas: Control = Control.new()
		canvas.custom_minimum_size = Vector2(560, 465)
		center_box.add_child(canvas)
		talent_branch_canvases[b_key] = {"canvas": canvas, "color": b_col, "title": str(b["title"])}

	_set_modal_visible(talent_panel, false)

func _compute_talent_signature() -> String:
	var p_level: int = int(current_state.get("level", 1))
	var pts: int = int(current_state.get("talent_points", 0))
	var army_cnt: int = int(current_state.get("army_count", 0))
	var army_cap: int = int(current_state.get("army_cap", 1))
	var respec_c: int = int(current_state.get("respec_cost", 0))
	var ranks: Dictionary = current_state.get("talent_ranks", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray([str(p_level), str(pts), str(army_cnt), str(army_cap), str(respec_c)])
	var keys: Array = ranks.keys()
	keys.sort()
	for k_raw in keys:
		var k: String = str(k_raw)
		parts.append("%s:%d" % [k, int(ranks[k])])
	return "|".join(parts)

func _rebuild_talent_tree() -> void:
	if talent_tabs == null:
		return
	last_talent_sig = _compute_talent_signature()

	var p_level: int = int(current_state.get("level", 1))
	var pts: int = int(current_state.get("talent_points", 0))
	var ranks: Dictionary = current_state.get("talent_ranks", {}) as Dictionary
	var army_cnt: int = int(current_state.get("army_count", 0))
	var army_cap: int = int(current_state.get("army_cap", 1))
	var respec_cost: int = int(current_state.get("respec_cost", 0))

	talent_header_label.text = "Таланты (Ур. %d) · Свободно очков: %d · Армия: %d/%d" % [p_level, pts, army_cnt, army_cap]
	if talent_respec_btn != null:
		talent_respec_btn.text = "Сбросить (%d зол.)" % respec_cost if respec_cost > 0 else "Сбросить (бесплатно)"

	var defs: Array = WorldData.get_talent_defs()
	var by_id: Dictionary = {}
	for d_raw in defs:
		var d: Dictionary = d_raw as Dictionary
		by_id[str(d["id"])] = d

	var branches: Array[String] = ["army", "magic", "blood"]
	var node_w: float = 68.0
	var node_h: float = 68.0

	for b_idx: int in range(branches.size()):
		var b_key: String = branches[b_idx]
		var info: Dictionary = talent_branch_canvases[b_key] as Dictionary
		var canvas: Control = info["canvas"] as Control
		var b_col: Color = info["color"] as Color
		var b_title: String = str(info["title"])

		for ch in canvas.get_children():
			ch.queue_free()

		var spent_in_branch: int = 0
		var branch_defs: Array = []
		for d_raw in defs:
			var d: Dictionary = d_raw as Dictionary
			if str(d["branch"]) == b_key:
				branch_defs.append(d)
				spent_in_branch += int(ranks.get(str(d["id"]), 0))

		if talent_tabs.get_tab_count() > b_idx:
			talent_tabs.set_tab_title(b_idx, "%s (%d)" % [b_title, spent_in_branch])

		# Background arrow connector layer
		var arrows: TalentConnectorsControl = TalentConnectorsControl.new()
		arrows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var edges: Array = []

		for d_raw in branch_defs:
			var d: Dictionary = d_raw as Dictionary
			var req_id: String = str(d.get("req_id", ""))
			if req_id != "" and by_id.has(req_id):
				var parent_d: Dictionary = by_id[req_id] as Dictionary
				var p_col: int = int(parent_d.get("col", 1))
				var p_row: int = int(parent_d.get("row", 0))
				var c_col: int = int(d.get("col", 1))
				var c_row: int = int(d.get("row", 0))
				var p_pos: Vector2 = Vector2(72.0 + float(p_col) * 174.0 + node_w * 0.5, 16.0 + float(p_row) * 89.0 + node_h)
				var c_pos: Vector2 = Vector2(72.0 + float(c_col) * 174.0 + node_w * 0.5, 16.0 + float(c_row) * 89.0 - 2.0)
				var unlocked_edge: bool = int(ranks.get(req_id, 0)) >= int(d.get("req_rank", 1))
				var edge_col: Color = Color(0.95, 0.78, 0.24, 0.92) if unlocked_edge else Color(0.32, 0.36, 0.44, 0.75)
				edges.append({"from": p_pos, "to": c_pos, "color": edge_col})

		arrows.edges = edges
		canvas.add_child(arrows)

		# Talent nodes (5 rows x 3 cols)
		for d_raw in branch_defs:
			var d: Dictionary = d_raw as Dictionary
			var id: String = str(d["id"])
			var cur: int = int(ranks.get(id, 0))
			var max_r: int = int(d["max_rank"])
			var min_lvl: int = int(d["min_level"])
			var req_id: String = str(d["req_id"])
			var req_r: int = int(d["req_rank"])
			var col_idx: int = int(d.get("col", 1))
			var row_idx: int = int(d.get("row", 0))

			var req_met: bool = req_id == "" or int(ranks.get(req_id, 0)) >= req_r
			var lvl_met: bool = p_level >= min_lvl
			var can_learn: bool = pts > 0 and cur < max_r and lvl_met and req_met

			var border_c: Color = Color(0.32, 0.36, 0.44)
			var bg_c: Color = Color(0.06, 0.08, 0.12, 0.95)
			if cur >= max_r:
				border_c = Color(0.98, 0.78, 0.22)
				bg_c = Color(0.18, 0.14, 0.05, 0.96)
			elif can_learn:
				border_c = Color(0.22, 0.92, 0.50)
				bg_c = Color(0.07, 0.18, 0.12, 0.96)
			elif cur > 0:
				border_c = b_col
				bg_c = Color(0.08, 0.12, 0.20, 0.96)

			var node_x: float = 72.0 + float(col_idx) * 174.0
			var node_y: float = 16.0 + float(row_idx) * 89.0

			var btn: Button = Button.new()
			btn.position = Vector2(node_x, node_y)
			btn.size = Vector2(node_w, node_h)
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_stylebox_override("normal", _make_slot_style(bg_c, border_c, 2, 7))
			btn.add_theme_stylebox_override("hover", _make_slot_style(bg_c.lightened(0.15), border_c.lightened(0.20), 2, 7))
			btn.add_theme_stylebox_override("pressed", _make_slot_style(bg_c, border_c, 2, 7))
			btn.add_theme_stylebox_override("disabled", _make_slot_style(bg_c, border_c, 2, 7))
			btn.pressed.connect(_on_learn_talent_pressed.bind(id))
			btn.mouse_entered.connect(_show_talent_tooltip.bind(d, cur, can_learn, by_id))
			btn.mouse_exited.connect(_hide_item_tooltip)

			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.texture = ItemIcons.get_talent_icon(id, b_col)
			icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon_rect.offset_left = 5
			icon_rect.offset_top = 5
			icon_rect.offset_right = -5
			icon_rect.offset_bottom = -5
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if cur == 0 and not can_learn:
				icon_rect.modulate = Color(0.45, 0.48, 0.54, 0.85)
			btn.add_child(icon_rect)

			var rank_bg: PanelContainer = PanelContainer.new()
			rank_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			rank_bg.offset_left = -34
			rank_bg.offset_top = -19
			rank_bg.offset_right = -2
			rank_bg.offset_bottom = -2
			rank_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rank_bg.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.04, 0.07, 0.94), border_c, 1, 4))
			btn.add_child(rank_bg)

			var rank_lbl: Label = Label.new()
			rank_lbl.text = "%d/%d" % [cur, max_r]
			rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rank_lbl.add_theme_font_size_override("font_size", 10)
			rank_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.35) if cur >= max_r else (Color(0.32, 0.95, 0.56) if can_learn else Color(0.86, 0.90, 0.94)))
			rank_bg.add_child(rank_lbl)

			canvas.add_child(btn)

			var name_cap: Label = Label.new()
			name_cap.position = Vector2(node_x - 28.0, node_y + node_h + 1.0)
			name_cap.size = Vector2(node_w + 56.0, 18.0)
			name_cap.text = str(d["name"])
			name_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_cap.clip_text = true
			name_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_cap.add_theme_font_size_override("font_size", 10)
			name_cap.add_theme_color_override("font_color", border_c.lightened(0.20) if cur > 0 or can_learn else Color(0.62, 0.68, 0.76))
			canvas.add_child(name_cap)

func _show_talent_tooltip(d: Dictionary, cur: int, can_learn: bool, by_id: Dictionary) -> void:
	if tooltip_panel == null:
		return
	var max_r: int = int(d["max_rank"])
	var min_lvl: int = int(d["min_level"])
	var req_id: String = str(d.get("req_id", ""))
	var req_r: int = int(d.get("req_rank", 0))

	var border_c: Color = Color(0.98, 0.78, 0.22) if cur >= max_r else (Color(0.22, 0.92, 0.50) if can_learn else Color(0.45, 0.55, 0.68))
	tooltip_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.05, 0.09, 0.98), border_c, 8))

	tooltip_title.text = "%s (%d / %d)" % [str(d["name"]), cur, max_r]
	tooltip_title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.45))
	tooltip_sub.text = "Талант Некроманта · Мин. уровень: %d" % min_lvl

	var body_txt: String = str(d["desc"])
	var per_r: String = str(d.get("per_rank", ""))
	if per_r != "":
		if cur < max_r:
			body_txt += "\n\nСледующий ранг: %s" % per_r
		else:
			body_txt += "\n\nБонус за ранг: %s" % per_r
	tooltip_stats.text = body_txt

	var hint_lines: PackedStringArray = PackedStringArray()
	if req_id != "" and by_id.has(req_id):
		var p_def: Dictionary = by_id[req_id] as Dictionary
		hint_lines.append("Требуется: %s (%d ранг)" % [str(p_def["name"]), req_r])
	if cur >= max_r:
		hint_lines.append("Изучен максимальный ранг")
	elif can_learn:
		hint_lines.append("ЛКМ — вложить 1 очко таланта")
	else:
		hint_lines.append("Недоступно для изучения")
	tooltip_hint.text = "\n".join(hint_lines)
	tooltip_panel.visible = true

func _on_learn_talent_pressed(id: String) -> void:
	talent_allocated.emit(id)

# ==============================================================================
# World Map Modal
# ==============================================================================
func _build_world_map_modal(root: Control) -> void:
	world_map_panel = PanelContainer.new()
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

	_set_modal_visible(world_map_panel, false)

func _on_teleport_pressed(zone_level: int) -> void:
	teleport_zone_requested.emit(zone_level)
	_set_modal_visible(world_map_panel, false)

# ==============================================================================
# WoW 3.3.5a Character Paperdoll (3D SubViewport) + Bags Window
# ==============================================================================
func _build_inventory_modal(root: Control) -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	inventory_panel.offset_left = -530
	inventory_panel.offset_right = 530
	inventory_panel.offset_top = -312
	inventory_panel.offset_bottom = 312
	inventory_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.97), Color(0.82, 0.64, 0.25), 12))
	root.add_child(inventory_panel)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	inventory_panel.add_child(main_vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	main_vbox.add_child(header)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Персонаж, Снаряжение и Сумки"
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

	header.add_child(_make_button("Лавка [P]", Vector2(98, 30), Color(0.98, 0.78, 0.24), _toggle_shop))
	header.add_child(_make_button("Собрать [G]", Vector2(102, 30), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	header.add_child(_make_button("Закрыть [B]", Vector2(104, 30), Color(0.94, 0.27, 0.27), _toggle_inventory))

	# Body
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main_vbox.add_child(body)

	# Left Panel: WoW 3.3.5a Paperdoll (Left 5 + Center 3D Model + Right 5 + Bottom 2 + Stats)
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(360, 0)
	left_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.06, 0.10, 0.94), Color(0.42, 0.46, 0.56), 8))
	body.add_child(left_panel)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	var eq_title: Label = Label.new()
	eq_title.text = "Облик и экипировка (ПКМ — снять)"
	eq_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eq_title.add_theme_font_size_override("font_size", 13)
	eq_title.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	left_vbox.add_child(eq_title)

	var paperdoll_hbox: HBoxContainer = HBoxContainer.new()
	paperdoll_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_hbox.add_theme_constant_override("separation", 8)
	left_vbox.add_child(paperdoll_hbox)

	paperdoll_left_col = VBoxContainer.new()
	paperdoll_left_col.add_theme_constant_override("separation", 6)
	paperdoll_hbox.add_child(paperdoll_left_col)

	var center_col: VBoxContainer = VBoxContainer.new()
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_theme_constant_override("separation", 6)
	paperdoll_hbox.add_child(center_col)

	var vp_frame: PanelContainer = PanelContainer.new()
	vp_frame.custom_minimum_size = Vector2(210, 265)
	vp_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.05, 0.09), Color(0.32, 0.42, 0.56), 2, 8))
	center_col.add_child(vp_frame)

	var vp_container: SubViewportContainer = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.custom_minimum_size = Vector2(202, 257)
	vp_frame.add_child(vp_container)

	paperdoll_viewport = SubViewport.new()
	paperdoll_viewport.own_world_3d = true
	paperdoll_viewport.transparent_bg = false
	paperdoll_viewport.msaa_3d = Viewport.MSAA_DISABLED
	paperdoll_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp_container.add_child(paperdoll_viewport)
	_populate_paperdoll_scene(paperdoll_viewport)

	paperdoll_bottom_row = HBoxContainer.new()
	paperdoll_bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_bottom_row.add_theme_constant_override("separation", 14)
	center_col.add_child(paperdoll_bottom_row)

	paperdoll_right_col = VBoxContainer.new()
	paperdoll_right_col.add_theme_constant_override("separation", 6)
	paperdoll_hbox.add_child(paperdoll_right_col)

	var stats_box: PanelContainer = PanelContainer.new()
	stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.92), Color(0.24, 0.30, 0.40), 6))
	left_vbox.add_child(stats_box)

	char_stats_label = Label.new()
	char_stats_label.text = "Характеристики"
	char_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_stats_label.add_theme_font_size_override("font_size", 12)
	char_stats_label.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96))
	stats_box.add_child(char_stats_label)

	# Right Panel: 8 Bag Slots + Inventory Grid + Inspector
	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 8)
	body.add_child(right_vbox)

	var bag_header: HBoxContainer = HBoxContainer.new()
	right_vbox.add_child(bag_header)
	var bag_lbl: Label = Label.new()
	bag_lbl.text = "Доп. слоты сумок (8 ячеек):"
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
	inv_grid.columns = 7
	inv_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_grid.add_theme_constant_override("h_separation", 6)
	inv_grid.add_theme_constant_override("v_separation", 6)
	inv_scroll.add_child(inv_grid)

	# Bottom Inspector panel
	var insp_panel: PanelContainer = PanelContainer.new()
	insp_panel.custom_minimum_size = Vector2(0, 108)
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
	inspector_title.text = "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть/использовать)"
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
	insp_btns.add_theme_constant_override("separation", 4)
	insp_hbox.add_child(insp_btns)

	inspector_equip_btn = _make_button("Надеть", Vector2(150, 27), Color(0.22, 0.74, 0.97), _on_inspector_equip_pressed)
	inspector_sell_btn = _make_button("Продать", Vector2(150, 27), Color(0.96, 0.72, 0.24), _on_inspector_sell_pressed)
	inspector_drop_btn = _make_button("Выбросить", Vector2(150, 25), Color(0.94, 0.30, 0.30), _on_inspector_drop_pressed)
	insp_btns.add_child(inspector_equip_btn)
	insp_btns.add_child(inspector_sell_btn)
	insp_btns.add_child(inspector_drop_btn)
	_refresh_inspector_panel()
	_set_modal_visible(inventory_panel, false)

func _populate_paperdoll_scene(vp: SubViewport) -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 0.94)
	env.ambient_light_energy = 1.15
	we.environment = env
	vp.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 24.0, 0.0)
	key_light.light_energy = 1.45
	key_light.light_color = Color(0.95, 0.96, 1.0)
	key_light.shadow_enabled = false
	vp.add_child(key_light)

	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-16.0, -145.0, 0.0)
	rim_light.light_energy = 0.75
	rim_light.light_color = Color(0.22, 0.78, 0.98)
	rim_light.shadow_enabled = false
	vp.add_child(rim_light)

	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.15, 2.85)
	cam.fov = 38.0
	vp.add_child(cam)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)

	paperdoll_model = Node3D.new()
	vp.add_child(paperdoll_model)

	var packed: PackedScene = load(NECROMANCER_GLTF_PATH) as PackedScene
	if packed != null:
		var inst: Node = packed.instantiate()
		paperdoll_model.add_child(inst)
		var anim_p: AnimationPlayer = _find_anim_player_recursive(inst)
		if anim_p != null:
			var anim_name: String = ""
			if anim_p.has_animation("Idle_Weapon"):
				anim_name = "Idle_Weapon"
			elif anim_p.has_animation("Idle"):
				anim_name = "Idle"
			elif anim_p.get_animation_list().size() > 0:
				anim_name = anim_p.get_animation_list()[0]
			if anim_name != "":
				var a_res: Animation = anim_p.get_animation(anim_name)
				if a_res != null:
					a_res.loop_mode = Animation.LOOP_LINEAR
				anim_p.play(anim_name)

func _find_anim_player_recursive(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for ch in root.get_children():
		var res: AnimationPlayer = _find_anim_player_recursive(ch)
		if res != null:
			return res
	return null

func _compute_inventory_signature() -> String:
	var gold: int = int(current_state.get("gold", 0))
	var al: bool = bool(current_state.get("auto_loot", false))
	var cap: int = int(current_state.get("inv_capacity", 30))
	var hp_m: int = roundi(float(current_state.get("max_hp", 280.0)))
	var mp_m: int = roundi(float(current_state.get("max_mana", 140.0)))
	var st: Dictionary = current_state.get("stats", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray([
		str(gold), str(al), str(cap), str(hp_m), str(mp_m),
		str(int(st.get("spell_power", 0))), str(int(st.get("armor", 0))), str(int(st.get("crit_pct", 5)))
	])

	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		if item_raw is Dictionary:
			var it: Dictionary = item_raw as Dictionary
			parts.append("%s:%s:%d" % [slot_id, str(it.get("uid", "")), int(it.get("upgrade_level", 0))])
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
			var it: Dictionary = item_raw as Dictionary
			parts.append("%s:%d" % [str(it.get("uid", "")), int(it.get("count", 1))])
		else:
			parts.append("_")

	return "|".join(parts)

func _build_paperdoll_slot_button(slot_id: String, eq: Dictionary) -> Button:
	var item_raw: Variant = eq.get(slot_id, null)
	var slot_title: String = LootSystem.get_slot_label(slot_id)
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(54, 54)
	btn.focus_mode = Control.FOCUS_NONE

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 4
	icon_rect.offset_top = 4
	icon_rect.offset_right = -4
	icon_rect.offset_bottom = -4
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if item_raw is Dictionary:
		var item: Dictionary = item_raw as Dictionary
		var rarity: String = str(item.get("rarity", "common"))
		var r_col: Color = LootSystem.get_rarity_color(rarity)
		var r_bg: Color = LootSystem.get_rarity_bg(rarity)
		var upg: int = int(item.get("upgrade_level", 0))
		var is_sel: bool = selected_source == "equip" and selected_slot_id == slot_id
		var border_c: Color = Color(0.99, 0.86, 0.32) if is_sel else r_col

		icon_rect.texture = ItemIcons.get_item_icon(str(item.get("icon_key", slot_id)), r_col)
		btn.add_child(icon_rect)

		if upg > 0:
			var upg_lbl: Label = Label.new()
			upg_lbl.text = "+%d" % upg
			upg_lbl.position = Vector2(4, 2)
			upg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			upg_lbl.add_theme_font_size_override("font_size", 10)
			upg_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.30))
			btn.add_child(upg_lbl)

		btn.add_theme_stylebox_override("normal", _make_slot_style(r_bg, border_c, 2, 6))
		btn.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.14), border_c.lightened(0.20), 2, 6))
		btn.add_theme_stylebox_override("pressed", _make_slot_style(r_bg, border_c, 2, 6))
		btn.pressed.connect(_select_equip_slot.bind(slot_id))
		btn.gui_input.connect(_on_equip_slot_gui_input.bind(slot_id))
		btn.mouse_entered.connect(_show_item_tooltip.bind(item, "equip"))
		btn.mouse_exited.connect(_hide_item_tooltip)
	else:
		icon_rect.texture = ItemIcons.get_item_icon(slot_id, Color(0.32, 0.36, 0.44))
		icon_rect.modulate = Color(0.45, 0.48, 0.54, 0.32)
		btn.add_child(icon_rect)
		var empty_lbl: Label = Label.new()
		empty_lbl.text = slot_title.substr(0, 6)
		empty_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		empty_lbl.offset_top = -15
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_lbl.add_theme_font_size_override("font_size", 9)
		empty_lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.68))
		btn.add_child(empty_lbl)
		btn.tooltip_text = "%s (пусто)" % slot_title
		btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.88), Color(0.24, 0.28, 0.36), 2, 6))
		btn.add_theme_stylebox_override("hover", _make_slot_style(Color(0.08, 0.10, 0.16, 0.94), Color(0.36, 0.42, 0.52), 2, 6))

	return btn

func _rebuild_inventory_ui() -> void:
	if inventory_panel == null or paperdoll_left_col == null or bag_row == null or inv_grid == null:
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

	var st: Dictionary = current_state.get("stats", {}) as Dictionary
	var max_hp_v: int = roundi(float(current_state.get("max_hp", 280.0)))
	var max_mp_v: int = roundi(float(current_state.get("max_mana", 140.0)))
	var army_cap_v: int = int(current_state.get("army_cap", 1))
	char_stats_label.text = (
		"Интеллект: %d   ·   Выносливость: %d\nСила заклинаний: %d   ·   Броня: %d\nШанс крита: %d%%   ·   Макс. ОЗ: %d · Мана: %d\nМакс. армия: %d (бонус вещей: +%d)" % [
			int(st.get("intellect", 10)),
			int(st.get("stamina", 12)),
			roundi(float(st.get("spell_power", 40.0))),
			int(st.get("armor", 0)),
			int(st.get("crit_pct", 5)),
			max_hp_v,
			max_mp_v,
			army_cap_v,
			int(st.get("max_minions_bonus", 0))
		]
	)

	# Paperdoll 12 slots
	for ch in paperdoll_left_col.get_children():
		ch.queue_free()
	for slot_id: String in LootSystem.LEFT_PAPERDOLL_SLOTS:
		paperdoll_left_col.add_child(_build_paperdoll_slot_button(slot_id, eq))

	for ch in paperdoll_right_col.get_children():
		ch.queue_free()
	for slot_id: String in LootSystem.RIGHT_PAPERDOLL_SLOTS:
		paperdoll_right_col.add_child(_build_paperdoll_slot_button(slot_id, eq))

	for ch in paperdoll_bottom_row.get_children():
		ch.queue_free()
	for slot_id: String in LootSystem.BOTTOM_PAPERDOLL_SLOTS:
		paperdoll_bottom_row.add_child(_build_paperdoll_slot_button(slot_id, eq))

	# 8 Extra Bag slots
	for ch in bag_row.get_children():
		ch.queue_free()
	for i: int in range(8):
		var bag_raw: Variant = bags[i] if i < bags.size() else null
		var b_btn: Button = Button.new()
		b_btn.custom_minimum_size = Vector2(54, 44)
		b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_btn.focus_mode = Control.FOCUS_NONE
		if bag_raw is Dictionary:
			var bag_item: Dictionary = bag_raw as Dictionary
			var r_col: Color = LootSystem.get_rarity_color(str(bag_item.get("rarity", "epic")))
			var r_bg: Color = LootSystem.get_rarity_bg(str(bag_item.get("rarity", "epic")))

			var b_icon: TextureRect = TextureRect.new()
			b_icon.texture = ItemIcons.get_item_icon("bag", r_col)
			b_icon.position = Vector2(4, 5)
			b_icon.size = Vector2(28, 28)
			b_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			b_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			b_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b_btn.add_child(b_icon)

			var b_cap: Label = Label.new()
			b_cap.text = "+%d" % int(bag_item.get("bag_capacity", 12))
			b_cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			b_cap.offset_left = -30
			b_cap.offset_top = -18
			b_cap.offset_right = -3
			b_cap.offset_bottom = -2
			b_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b_cap.add_theme_font_size_override("font_size", 10)
			b_cap.add_theme_color_override("font_color", r_col)
			b_btn.add_child(b_cap)

			b_btn.add_theme_stylebox_override("normal", _make_slot_style(r_bg, r_col, 2, 5))
			b_btn.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.14), r_col.lightened(0.2), 2, 5))
			b_btn.pressed.connect(_select_bag_slot.bind(i))
			b_btn.gui_input.connect(_on_bag_slot_gui_input.bind(i))
			b_btn.mouse_entered.connect(_show_item_tooltip.bind(bag_item, "bag"))
			b_btn.mouse_exited.connect(_hide_item_tooltip)
		else:
			b_btn.text = "С%d" % (i + 1)
			b_btn.add_theme_font_size_override("font_size", 10)
			b_btn.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
			b_btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.85), Color(0.22, 0.26, 0.34), 2, 5))
			b_btn.add_theme_stylebox_override("hover", _make_slot_style(Color(0.08, 0.10, 0.15, 0.90), Color(0.32, 0.38, 0.48), 2, 5))
		bag_row.add_child(b_btn)

	# Inventory Grid (30 + extra bags) with procedural icons
	for ch in inv_grid.get_children():
		ch.queue_free()
	for i: int in range(cap):
		var item_raw: Variant = inv[i] if i < inv.size() else null
		var cell: Button = Button.new()
		cell.custom_minimum_size = Vector2(76, 56)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.focus_mode = Control.FOCUS_NONE

		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			var rarity: String = str(item.get("rarity", "common"))
			var r_col: Color = LootSystem.get_rarity_color(rarity)
			var r_bg: Color = LootSystem.get_rarity_bg(rarity)
			var kind: String = str(item.get("kind", "equipment"))
			var icon_key: String = str(item.get("icon_key", str(item.get("slot", "chest"))))
			var is_sel: bool = selected_source == "inv" and selected_inv_idx == i
			var border_c: Color = Color(0.99, 0.86, 0.32) if is_sel else r_col

			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.texture = ItemIcons.get_item_icon(icon_key, r_col)
			icon_rect.position = Vector2(5, 5)
			icon_rect.size = Vector2(36, 36)
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(icon_rect)

			var top_badge: String = ""
			var top_col: Color = Color(0.95, 0.90, 0.42)
			if kind == "consumable":
				top_badge = "x%d" % int(item.get("count", 1))
				top_col = Color(0.95, 0.96, 1.0)
			elif kind == "bag":
				top_badge = "+%d" % int(item.get("bag_capacity", 12))
			else:
				var upg: int = int(item.get("upgrade_level", 0))
				var slot_id: String = str(item.get("slot", ""))
				var cur_eq: Variant = eq.get(slot_id, null)
				if LootSystem.get_item_score(item) > LootSystem.get_item_score(cur_eq):
					top_badge = "▲"
					top_col = Color(0.28, 0.95, 0.52)
				elif upg > 0:
					top_badge = "+%d" % upg

			if top_badge != "":
				var b_lbl: Label = Label.new()
				b_lbl.text = top_badge
				b_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
				b_lbl.offset_left = -30
				b_lbl.offset_right = -4
				b_lbl.offset_top = 3
				b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b_lbl.add_theme_font_size_override("font_size", 10)
				b_lbl.add_theme_color_override("font_color", top_col)
				cell.add_child(b_lbl)

			var sub_lbl: Label = Label.new()
			sub_lbl.text = "%s" % LootSystem.get_slot_label(str(item.get("slot", "")))
			sub_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			sub_lbl.offset_top = -15
			sub_lbl.offset_bottom = -2
			sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sub_lbl.clip_text = true
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub_lbl.add_theme_font_size_override("font_size", 9)
			sub_lbl.add_theme_color_override("font_color", r_col.lightened(0.15))
			cell.add_child(sub_lbl)

			cell.add_theme_stylebox_override("normal", _make_slot_style(r_bg, border_c, 2, 5))
			cell.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.14), border_c.lightened(0.2), 2, 5))
			cell.add_theme_stylebox_override("pressed", _make_slot_style(r_bg, border_c, 2, 5))
			cell.pressed.connect(_select_inv_slot.bind(i))
			cell.gui_input.connect(_on_inv_slot_gui_input.bind(i))
			cell.mouse_entered.connect(_show_item_tooltip.bind(item, "inv"))
			cell.mouse_exited.connect(_hide_item_tooltip)
		else:
			cell.text = "%d" % (i + 1)
			cell.add_theme_font_size_override("font_size", 10)
			cell.add_theme_color_override("font_color", Color(0.32, 0.37, 0.45))
			cell.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.82), Color(0.18, 0.22, 0.28), 1, 5))
			cell.add_theme_stylebox_override("hover", _make_slot_style(Color(0.07, 0.10, 0.14, 0.88), Color(0.28, 0.34, 0.42), 1, 5))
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
		inspector_title.text = "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть/использовать)"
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
	var kind: String = str(item.get("kind", "equipment"))

	inspector_title.text = str(item.get("name", "Предмет"))
	inspector_title.add_theme_color_override("font_color", r_col)
	inspector_sub.text = "%s · %s · Ур. %d · Цена: %d зол." % [r_lbl, slot_lbl, ilvl, gval]
	inspector_stats.text = LootSystem.format_item_stats(item).replace("\n", " · ")

	inspector_equip_btn.disabled = false
	if selected_source == "inv":
		if kind == "consumable":
			inspector_equip_btn.text = "Использовать"
		elif kind == "bag":
			inspector_equip_btn.text = "Надеть сумку"
		else:
			inspector_equip_btn.text = "Надеть"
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

# ==============================================================================
# Quartermaster Shop & Enchanting Modal (Интендант Моргрейн)
# ==============================================================================
func open_shop_modal() -> void:
	if shop_panel == null:
		return
	_release_player_mouse()
	_close_other_modals(shop_panel)
	_set_modal_visible(shop_panel, true)
	_rebuild_shop_ui()

func _toggle_shop() -> void:
	if shop_panel == null:
		return
	var next_vis: bool = not shop_panel.visible
	_set_modal_visible(shop_panel, next_vis)
	if next_vis:
		_release_player_mouse()
		_close_other_modals(shop_panel)
		_rebuild_shop_ui()
	else:
		_hide_item_tooltip()

func _build_shop_modal(root: Control) -> void:
	shop_panel = PanelContainer.new()
	shop_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shop_panel.offset_left = -435
	shop_panel.offset_right = 435
	shop_panel.offset_top = -295
	shop_panel.offset_bottom = 295
	shop_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.12, 0.97), Color(0.96, 0.74, 0.22), 12))
	root.add_child(shop_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	shop_panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title: Label = Label.new()
	title.text = "Лавка Интенданта Моргрейна"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.99, 0.85, 0.42))
	header.add_child(title)

	shop_gold_label = Label.new()
	shop_gold_label.text = "Золото: 25"
	shop_gold_label.add_theme_font_size_override("font_size", 15)
	shop_gold_label.add_theme_color_override("font_color", Color(0.99, 0.86, 0.30))
	header.add_child(shop_gold_label)

	header.add_child(_make_button("Закрыть [P]", Vector2(106, 32), Color(0.94, 0.27, 0.27), _toggle_shop))

	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(tabs)

	# Tab 1: Товары (Редкое/Эпическое + Зелья и Свитки)
	var buy_tab: VBoxContainer = VBoxContainer.new()
	buy_tab.name = "Товары и зелья"
	buy_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(buy_tab)

	var gear_top: HBoxContainer = HBoxContainer.new()
	buy_tab.add_child(gear_top)
	var gear_hdr: Label = Label.new()
	gear_hdr.text = "Редкая и эпическая экипировка под ваш уровень:"
	gear_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_hdr.add_theme_font_size_override("font_size", 13)
	gear_hdr.add_theme_color_override("font_color", Color(0.76, 0.88, 0.98))
	gear_top.add_child(gear_hdr)
	gear_top.add_child(_make_button("Обновить (15 зол.)", Vector2(165, 28), Color(0.22, 0.74, 0.97), func() -> void:
		refresh_merchant_requested.emit()
	))

	shop_stock_grid = GridContainer.new()
	shop_stock_grid.columns = 2
	shop_stock_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_stock_grid.add_theme_constant_override("h_separation", 8)
	shop_stock_grid.add_theme_constant_override("v_separation", 6)
	buy_tab.add_child(shop_stock_grid)

	var cons_hdr: Label = Label.new()
	cons_hdr.text = "Зелья и свитки (усиления на 60 сек):"
	cons_hdr.add_theme_font_size_override("font_size", 13)
	cons_hdr.add_theme_color_override("font_color", Color(0.32, 0.90, 0.56))
	buy_tab.add_child(cons_hdr)

	shop_consumables_grid = GridContainer.new()
	shop_consumables_grid.columns = 2
	shop_consumables_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_consumables_grid.add_theme_constant_override("h_separation", 8)
	shop_consumables_grid.add_theme_constant_override("v_separation", 6)
	buy_tab.add_child(shop_consumables_grid)

	# Tab 2: Заточка (+1..+3)
	var upg_tab: VBoxContainer = VBoxContainer.new()
	upg_tab.name = "Заточка (+1..+3)"
	upg_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(upg_tab)

	var upg_hdr: Label = Label.new()
	upg_hdr.text = "Улучшение надетого снаряжения за золото (до +3, +26% характеристик за уровень):"
	upg_hdr.add_theme_font_size_override("font_size", 13)
	upg_hdr.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
	upg_tab.add_child(upg_hdr)

	var upg_scroll: ScrollContainer = ScrollContainer.new()
	upg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upg_tab.add_child(upg_scroll)

	shop_upgrade_list = VBoxContainer.new()
	shop_upgrade_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_upgrade_list.add_theme_constant_override("separation", 6)
	upg_scroll.add_child(shop_upgrade_list)

	# Tab 3: Продажа
	var sell_tab: VBoxContainer = VBoxContainer.new()
	sell_tab.name = "Продажа из сумок"
	sell_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(sell_tab)

	var sell_top: HBoxContainer = HBoxContainer.new()
	sell_tab.add_child(sell_top)
	var sell_hdr: Label = Label.new()
	sell_hdr.text = "Быстрая продажа предметов из сумок:"
	sell_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_hdr.add_theme_font_size_override("font_size", 13)
	sell_top.add_child(sell_hdr)
	sell_top.add_child(_make_button("Продать всё серое/белое", Vector2(215, 30), Color(0.96, 0.72, 0.24), func() -> void:
		sell_all_junk_requested.emit()
	))

	var sell_scroll: ScrollContainer = ScrollContainer.new()
	sell_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sell_tab.add_child(sell_scroll)

	shop_sell_list = VBoxContainer.new()
	shop_sell_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_sell_list.add_theme_constant_override("separation", 6)
	sell_scroll.add_child(shop_sell_list)

	_set_modal_visible(shop_panel, false)

func _compute_shop_signature() -> String:
	var gold: int = int(current_state.get("gold", 0))
	var parts: PackedStringArray = PackedStringArray([str(gold)])
	var stock_raw: Variant = current_state.get("merchant_stock", [])
	var stock: Array = stock_raw as Array if stock_raw is Array else []
	for s_raw in stock:
		if s_raw is Dictionary:
			parts.append(str((s_raw as Dictionary).get("uid", "")))
		else:
			parts.append("sold")
	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		if item_raw is Dictionary:
			var it: Dictionary = item_raw as Dictionary
			parts.append("%s:%s:%d" % [slot_id, str(it.get("uid", "")), int(it.get("upgrade_level", 0))])
		else:
			parts.append("%s:_" % slot_id)
	var inv_raw: Variant = current_state.get("inventory", [])
	var inv: Array = inv_raw as Array if inv_raw is Array else []
	for item_raw in inv:
		if item_raw is Dictionary:
			var it: Dictionary = item_raw as Dictionary
			parts.append("%s:%d" % [str(it.get("uid", "")), int(it.get("count", 1))])
		else:
			parts.append("_")
	return "|".join(parts)

func _rebuild_shop_ui() -> void:
	if shop_panel == null or shop_stock_grid == null:
		return
	last_shop_sig = _compute_shop_signature()

	var gold: int = int(current_state.get("gold", 0))
	shop_gold_label.text = "Золото: %d" % gold

	# 1. Merchant gear stock
	for ch in shop_stock_grid.get_children():
		ch.queue_free()
	var stock_raw: Variant = current_state.get("merchant_stock", [])
	var stock: Array = stock_raw as Array if stock_raw is Array else []
	for i: int in range(stock.size()):
		var item_raw: Variant = stock[i]
		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			var rarity: String = str(item.get("rarity", "rare"))
			var r_col: Color = LootSystem.get_rarity_color(rarity)
			var r_bg: Color = LootSystem.get_rarity_bg(rarity)
			var price: int = int(item.get("buy_price", 60))
			card.add_theme_stylebox_override("panel", _make_panel_style(r_bg, r_col, 6))

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)

			var icon: TextureRect = TextureRect.new()
			icon.texture = ItemIcons.get_item_icon(str(item.get("icon_key", "staff")), r_col)
			icon.custom_minimum_size = Vector2(36, 36)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			row.add_child(icon)

			var info: VBoxContainer = VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			var n_lbl: Label = Label.new()
			n_lbl.text = str(item.get("name", "Вещь"))
			n_lbl.add_theme_font_size_override("font_size", 12)
			n_lbl.add_theme_color_override("font_color", r_col)
			info.add_child(n_lbl)
			var s_lbl: Label = Label.new()
			s_lbl.text = "%s · %s" % [LootSystem.get_slot_label(str(item.get("slot", ""))), LootSystem.format_item_stats(item).replace("\n", ", ")]
			s_lbl.clip_text = true
			s_lbl.add_theme_font_size_override("font_size", 10)
			s_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.94))
			info.add_child(s_lbl)

			var buy_btn: Button = _make_button("Купить\n%d зол." % price, Vector2(92, 38), Color(0.96, 0.74, 0.24), func() -> void:
				buy_merchant_item_requested.emit(i)
			)
			buy_btn.disabled = gold < price
			row.add_child(buy_btn)
			card.mouse_entered.connect(_show_item_tooltip.bind(item, "shop"))
			card.mouse_exited.connect(_hide_item_tooltip)
		else:
			card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.06, 0.09, 0.8), Color(0.24, 0.28, 0.34), 6))
			var sold_lbl: Label = Label.new()
			sold_lbl.text = "Продано"
			sold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sold_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sold_lbl.custom_minimum_size = Vector2(0, 42)
			sold_lbl.add_theme_color_override("font_color", Color(0.50, 0.55, 0.62))
			card.add_child(sold_lbl)
		shop_stock_grid.add_child(card)

	# 2. Consumables
	for ch in shop_consumables_grid.get_children():
		ch.queue_free()
	var effects: Array[String] = ["potion_hp", "potion_mana", "scroll_power", "scroll_armor"]
	for eff_id: String in effects:
		var sample: Dictionary = LootSystem.make_consumable(eff_id, 1)
		var r_col: Color = LootSystem.get_rarity_color(str(sample.get("rarity", "uncommon")))
		var r_bg: Color = LootSystem.get_rarity_bg(str(sample.get("rarity", "uncommon")))
		var price: int = int(sample.get("buy_price", 25))

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_panel_style(r_bg, r_col, 6))

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var icon: TextureRect = TextureRect.new()
		icon.texture = ItemIcons.get_item_icon(str(sample.get("icon_key", eff_id)), r_col)
		icon.custom_minimum_size = Vector2(36, 36)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(icon)

		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var n_lbl: Label = Label.new()
		n_lbl.text = str(sample.get("name", "Зелье"))
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", r_col)
		info.add_child(n_lbl)
		var d_lbl: Label = Label.new()
		d_lbl.text = str(sample.get("desc", ""))
		d_lbl.clip_text = true
		d_lbl.add_theme_font_size_override("font_size", 10)
		d_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.94))
		info.add_child(d_lbl)

		var buy_btn: Button = _make_button("Купить\n%d зол." % price, Vector2(92, 36), r_col, func() -> void:
			buy_consumable_requested.emit(eff_id)
		)
		buy_btn.disabled = gold < price
		row.add_child(buy_btn)
		shop_consumables_grid.add_child(card)

	# 3. Equipped Upgrades (+1..+3)
	for ch in shop_upgrade_list.get_children():
		ch.queue_free()
	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	var has_any_eq: bool = false
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		if not (item_raw is Dictionary):
			continue
		has_any_eq = true
		var item: Dictionary = item_raw as Dictionary
		var r_col: Color = LootSystem.get_rarity_color(str(item.get("rarity", "common")))
		var upg: int = int(item.get("upgrade_level", 0))
		var cost: int = LootSystem.get_upgrade_cost(item)

		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.09, 0.14, 0.94), r_col, 6))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var icon: TextureRect = TextureRect.new()
		icon.texture = ItemIcons.get_item_icon(str(item.get("icon_key", slot_id)), r_col)
		icon.custom_minimum_size = Vector2(34, 34)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(icon)

		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var n_lbl: Label = Label.new()
		n_lbl.text = "%s (%s)" % [str(item.get("name", "Вещь")), LootSystem.get_slot_label(slot_id)]
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", r_col)
		info.add_child(n_lbl)
		var s_lbl: Label = Label.new()
		s_lbl.text = LootSystem.format_item_stats(item).replace("\n", " · ")
		s_lbl.add_theme_font_size_override("font_size", 10)
		s_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 0.78))
		info.add_child(s_lbl)

		var btn_txt: String = "Макс. (+3)" if upg >= 3 else "Заточить +%d (%d зол.)" % [upg + 1, cost]
		var upg_btn: Button = _make_button(btn_txt, Vector2(165, 32), Color(0.98, 0.76, 0.24), func() -> void:
			upgrade_equipped_requested.emit(slot_id)
		)
		upg_btn.disabled = upg >= 3 or gold < cost
		row.add_child(upg_btn)
		shop_upgrade_list.add_child(card)

	if not has_any_eq:
		var empty_u: Label = Label.new()
		empty_u.text = "Нет надетых предметов для улучшения."
		shop_upgrade_list.add_child(empty_u)

	# 4. Inventory Quick Sell
	for ch in shop_sell_list.get_children():
		ch.queue_free()
	var inv_raw: Variant = current_state.get("inventory", [])
	var inv: Array = inv_raw as Array if inv_raw is Array else []
	var has_sellable: bool = false
	for i: int in range(inv.size()):
		if not (inv[i] is Dictionary):
			continue
		has_sellable = true
		var item: Dictionary = inv[i] as Dictionary
		var r_col: Color = LootSystem.get_rarity_color(str(item.get("rarity", "common")))
		var gval: int = int(item.get("gold_value", 3))

		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.13, 0.94), r_col, 6))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var icon: TextureRect = TextureRect.new()
		icon.texture = ItemIcons.get_item_icon(str(item.get("icon_key", str(item.get("slot", "chest")))), r_col)
		icon.custom_minimum_size = Vector2(32, 32)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(icon)

		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var n_lbl: Label = Label.new()
		n_lbl.text = "%s (%s)" % [str(item.get("name", "Вещь")), LootSystem.get_rarity_label(str(item.get("rarity", "common")))]
		n_lbl.add_theme_font_size_override("font_size", 12)
		n_lbl.add_theme_color_override("font_color", r_col)
		info.add_child(n_lbl)
		var s_lbl: Label = Label.new()
		s_lbl.text = LootSystem.format_item_stats(item).replace("\n", " · ")
		s_lbl.add_theme_font_size_override("font_size", 10)
		s_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86))
		info.add_child(s_lbl)

		row.add_child(_make_button("Продать (+%d зол.)" % gval, Vector2(145, 30), Color(0.96, 0.72, 0.24), func() -> void:
			sell_item_requested.emit(i)
		))
		shop_sell_list.add_child(card)

	if not has_sellable:
		var empty_s: Label = Label.new()
		empty_s.text = "Сумки пусты — нечего продавать."
		shop_sell_list.add_child(empty_s)

# ==============================================================================
# Item Tooltip
# ==============================================================================
func _build_item_tooltip(root: Control) -> void:
	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_panel.custom_minimum_size = Vector2(260, 0)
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
	tooltip_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

	var kind: String = str(item.get("kind", "equipment"))
	var hint_text: String = "ПКМ — снять в сумку" if source_kind != "inv" else ("ПКМ — использовать" if kind == "consumable" else "ПКМ — надеть · ЛКМ — выбрать")
	if source_kind == "shop":
		hint_text = "Товар лавки · Цена покупки: %d зол." % int(item.get("buy_price", 50))
	if (source_kind == "inv" or source_kind == "shop") and kind == "equipment":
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

# ==============================================================================
# Settings Modal (Графика / Звук / Назначение клавиш)
# ==============================================================================
func _build_settings_modal(root: Control) -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -330
	settings_panel.offset_right = 330
	settings_panel.offset_top = -255
	settings_panel.offset_bottom = 255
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
		last_action_sig = ""
		_refresh_action_bar_visuals()
		show_toast("Клавиши сброшены по умолчанию")
	))

	_rebuild_keybinds_ui()
	_set_modal_visible(settings_panel, false)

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
	rows.append({"action": "ui_inventory", "label": "Окно персонажа и сумок"})
	rows.append({"action": "ui_talents", "label": "Окно талантов"})
	rows.append({"action": "ui_shop", "label": "Лавка Интенданта"})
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
	var buffs_d: Dictionary = state.get("buffs", {}) as Dictionary
	var b_pow: float = float(buffs_d.get("power", 0.0))
	var b_arm: float = float(buffs_d.get("armor", 0.0))
	var z_name: String = str(state.get("zone_name", "Святилище"))

	var bars_sig: String = "%d/%d|%d/%d|%d/%d|%d|%d|%d|%d/%d|%d,%d,%d,%d|%d,%d,%d,%d,%d|%s|%d:%d" % [
		roundi(hp_val), roundi(max_hp_val),
		roundi(mana_val), roundi(max_mana_val),
		xp_val, xp_next, lvl, kills, gold, army_cnt, army_cap,
		int(caps.get("minion", 1)), int(caps.get("tank", 0)), int(caps.get("mage", 0)), int(caps.get("crossbow", 0)),
		int(stats_d.get("intellect", 10)), int(stats_d.get("stamina", 12)),
		roundi(float(stats_d.get("spell_power", 40.0))), int(stats_d.get("armor", 0)), int(stats_d.get("crit_pct", 5)),
		z_name, roundi(b_pow), roundi(b_arm)
	]

	if bars_sig != last_bars_sig:
		last_bars_sig = bars_sig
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
		stats_line_label.text = "Инт: %d · Вын: %d · Магия: %d · Броня: %d · Крит: %d%%" % [
			int(stats_d.get("intellect", 10)),
			int(stats_d.get("stamina", 12)),
			roundi(float(stats_d.get("spell_power", 40.0))),
			int(stats_d.get("armor", 0)),
			int(stats_d.get("crit_pct", 5))
		]
		zone_label.text = z_name

		var active_buffs: PackedStringArray = PackedStringArray()
		if b_pow > 0.2:
			active_buffs.append("Мощь: %dс" % ceili(b_pow))
		if b_arm > 0.2:
			active_buffs.append("Кост. броня: %dс" % ceili(b_arm))
		if active_buffs.is_empty():
			buffs_line_label.visible = false
		else:
			buffs_line_label.visible = true
			buffs_line_label.text = "Свитки: " + " · ".join(active_buffs)

	_refresh_action_bar_visuals()

	if talent_panel != null and talent_panel.visible:
		var t_sig: String = _compute_talent_signature()
		if t_sig != last_talent_sig:
			_rebuild_talent_tree()

	if inventory_panel != null and inventory_panel.visible:
		var i_sig: String = _compute_inventory_signature()
		if i_sig != last_inventory_sig:
			_rebuild_inventory_ui()

	if shop_panel != null and shop_panel.visible:
		var s_sig: String = _compute_shop_signature()
		if s_sig != last_shop_sig:
			_rebuild_shop_ui()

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
	var modals: Array[PanelContainer] = [talent_panel, world_map_panel, inventory_panel, shop_panel, settings_panel]
	for m: PanelContainer in modals:
		if m != null and m != keep_node:
			_set_modal_visible(m, false)
	_hide_item_tooltip()

func _toggle_talents() -> void:
	if talent_panel == null:
		return
	var next_vis: bool = not talent_panel.visible
	_set_modal_visible(talent_panel, next_vis)
	if next_vis:
		_release_player_mouse()
		_close_other_modals(talent_panel)
		_rebuild_talent_tree()
	else:
		_hide_item_tooltip()

func _toggle_world_map() -> void:
	if world_map_panel == null:
		return
	var next_vis: bool = not world_map_panel.visible
	_set_modal_visible(world_map_panel, next_vis)
	if next_vis:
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
	var next_vis: bool = not inventory_panel.visible
	_set_modal_visible(inventory_panel, next_vis)
	if next_vis:
		_release_player_mouse()
		_close_other_modals(inventory_panel)
		_rebuild_inventory_ui()
	else:
		_hide_item_tooltip()

func _toggle_settings() -> void:
	if settings_panel == null:
		return
	var next_vis: bool = not settings_panel.visible
	_set_modal_visible(settings_panel, next_vis)
	if next_vis:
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
			last_action_sig = ""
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
				_set_modal_visible(talent_panel, false)
				_hide_item_tooltip()
			elif world_map_panel != null and world_map_panel.visible:
				_set_modal_visible(world_map_panel, false)
			elif inventory_panel != null and inventory_panel.visible:
				_set_modal_visible(inventory_panel, false)
				_hide_item_tooltip()
			elif shop_panel != null and shop_panel.visible:
				_set_modal_visible(shop_panel, false)
				_hide_item_tooltip()
			elif settings_panel != null and settings_panel.visible:
				_set_modal_visible(settings_panel, false)
			else:
				_toggle_settings()
			_release_player_mouse()
			return

		for i: int in range(10):
			if int(keybinds.get("slot_%d" % i, KEY_NONE)) == kc:
				_on_action_slot_pressed(i)
				return

		if int(keybinds.get("ui_inventory", KEY_B)) == kc or ((kc == KEY_C or kc == KEY_I) and not _is_key_bound_anywhere(kc)):
			_toggle_inventory()
		elif int(keybinds.get("ui_talents", KEY_N)) == kc:
			_toggle_talents()
		elif int(keybinds.get("ui_shop", KEY_P)) == kc:
			_toggle_shop()
		elif int(keybinds.get("ui_map", KEY_M)) == kc:
			_toggle_world_map()
		elif int(keybinds.get("ui_loot", KEY_G)) == kc:
			loot_nearby_requested.emit()
