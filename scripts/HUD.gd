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
signal performance_settings_changed(render_scale: float, spell_effects_enabled: bool, fog_enabled: bool, small_vegetation_enabled: bool, render_distance: float)
signal display_settings_changed(resolution_index: int, borderless_fullscreen: bool)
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
	var icon_rect: TextureRect
	var name_label: Label
	var cd_overlay: ColorRect
	var cd_label: Label
	var accent_bar: ColorRect

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if ability_id == "":
			return null
		var preview: PanelContainer = PanelContainer.new()
		preview.custom_minimum_size = Vector2(56, 56)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.11, 0.18, 0.94)
		sb.border_color = Color(0.86, 0.68, 0.28)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		preview.add_theme_stylebox_override("panel", sb)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		preview.add_child(vbox)

		if icon_rect != null and icon_rect.texture != null:
			var tr: TextureRect = TextureRect.new()
			tr.texture = icon_rect.texture
			tr.custom_minimum_size = Vector2(30, 30)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			vbox.add_child(tr)

		var lbl: Label = Label.new()
		lbl.text = name_label.text
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
		vbox.add_child(lbl)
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
	var anim_progress: float = 1.0

	func set_anim_progress(v: float) -> void:
		anim_progress = v
		queue_redraw()

	func _draw() -> void:
		for e_raw in edges:
			if not (e_raw is Dictionary):
				continue
			var e: Dictionary = e_raw as Dictionary
			var p0: Vector2 = e["from"] as Vector2
			var p1: Vector2 = e["to"] as Vector2
			var col: Color = e["color"] as Color
			var is_anim: bool = bool(e.get("animate", false))
			if is_anim:
				var start_c: Color = Color(0.32, 0.36, 0.44, 0.78)
				var mid_c: Color = Color(0.28, 0.95, 0.50, 0.98)
				if anim_progress < 0.5:
					col = start_c.lerp(mid_c, anim_progress * 2.0)
				else:
					col = mid_c.lerp(col, (anim_progress - 0.5) * 2.0)

			var shadow_col: Color = Color(0.02, 0.03, 0.05, 0.85)
			var w: float = 4.2 if bool(e.get("unlocked", false)) else 3.2
			if absf(p0.x - p1.x) < 2.0:
				draw_line(p0 + Vector2(1.0, 1.0), p1 + Vector2(1.0, 1.0), shadow_col, w + 2.0, true)
				draw_line(p0, p1, col, w, true)
			else:
				var mid_y: float = lerpf(p0.y, p1.y, 0.48)
				draw_line(p0 + Vector2(1.0, 1.0), Vector2(p0.x, mid_y) + Vector2(1.0, 1.0), shadow_col, w + 2.0, true)
				draw_line(Vector2(p0.x, mid_y) + Vector2(1.0, 1.0), Vector2(p1.x, mid_y) + Vector2(1.0, 1.0), shadow_col, w + 2.0, true)
				draw_line(Vector2(p1.x, mid_y) + Vector2(1.0, 1.0), p1 + Vector2(1.0, 1.0), shadow_col, w + 2.0, true)
				draw_line(p0, Vector2(p0.x, mid_y), col, w, true)
				draw_line(Vector2(p0.x, mid_y), Vector2(p1.x, mid_y), col, w, true)
				draw_line(Vector2(p1.x, mid_y), p1, col, w, true)
			var tip: Vector2 = p1
			var left_pt: Vector2 = p1 + Vector2(-6.0, -8.0)
			var right_pt: Vector2 = p1 + Vector2(6.0, -8.0)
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

const TALENT_SIG_ORDER: Array[String] = [
	"minion_ranks", "tank_ranks", "crossbow_ranks", "mage_ranks", "unholy_might", "legion",
	"skull_mastery", "mana_well", "dark_crit", "bone_nova_power", "mana_efficiency", "frost_nova_skull",
	"bone_armor", "bone_shield", "soul_harvest", "heal_mastery", "minion_vampirism", "dark_pact"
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
var level_badge_label: Label
var gold_label: Label
var army_label: Label
var squad_detail_label: Label
var stats_line_label: Label
var buffs_line_label: Label
var zone_label: Label
var minimap_clock_label: Label
var toast_label: Label
var toast_timer: float = 0.0

var target_panel: PanelContainer
var target_name_label: Label
var target_tier_label: Label
var target_hp_bar: ProgressBar
var target_hp_text: Label
var target_portrait_frame: PanelContainer
var target_portrait_rect: TextureRect
var target_level_label: Label

var chat_log_lines: Array = []
var chat_log_rtl: RichTextLabel
var chat_filter: String = "all"
var chat_tab_all_btn: Button
var chat_tab_combat_btn: Button
var last_logged_zone: String = ""
var last_target_sig: String = ""

var minimap_ctrl: MinimapControl
var world_map_ctrl: MinimapControl
var world_map_panel: PanelContainer

var talent_panel: PanelContainer
var talent_header_label: Label
var talent_points_label: Label
var talent_respec_btn: Button
var talent_tabs: TabContainer
var talent_branch_canvases: Dictionary = {}
var pending_talent_flash_id: String = ""

var inventory_panel: PanelContainer
var char_title_banner_label: Label
var inv_gold_label: Label
var inv_cap_label: Label
var auto_loot_chk: CheckButton
var paperdoll_left_col: VBoxContainer
var paperdoll_right_col: VBoxContainer
var paperdoll_bottom_row: HBoxContainer
var paperdoll_viewport: SubViewport
var paperdoll_model: Node3D
var paperdoll_anim_player: AnimationPlayer
var paperdoll_idle_clip: String = ""
var paperdoll_react_clip: String = ""
var paperdoll_equip_light: OmniLight3D
var paperdoll_dragging: bool = false
var paperdoll_react_token: int = 0
var last_equipped_uids: Dictionary = {}
var char_stats_label: Label
var bag_row: GridContainer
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
var tooltip_compare: Label
var tooltip_compare_sep: ColorRect
var tooltip_hint: Label

var _modal_tweens: Dictionary = {}
var _ui_tex_cache: Dictionary = {}

var settings_panel: PanelContainer
var render_dist_slider: HSlider
var render_dist_val_label: Label
var render_scale_slider: HSlider
var render_scale_val_label: Label
var spell_effects_chk: CheckButton
var fog_chk: CheckButton
var vegetation_chk: CheckButton
var shadows_chk: CheckButton
var fps_opt: OptionButton
var resolution_opt: OptionButton
var display_mode_opt: OptionButton
var mute_chk: CheckButton
var music_slider: HSlider
var music_val_label: Label
var sfx_slider: HSlider
var sfx_val_label: Label
var keybind_list_box: VBoxContainer

var current_gfx_preset: String = "medium"
var current_render_dist: float = 45.0
var current_render_scale: float = 0.70
var current_spell_effects_enabled: bool = true
var current_fog_enabled: bool = true
var current_small_vegetation_enabled: bool = true
var current_shadows_on: bool = false
var current_fps_limit: int = 60
var current_resolution_index: int = 1
var current_borderless_fullscreen: bool = false
var current_music_vol: float = 0.45
var current_sfx_vol: float = 0.70
var current_muted: bool = false
var updating_settings_ui: bool = false

var selected_source: String = ""
var selected_inv_idx: int = -1
var selected_slot_id: String = ""
var selected_bag_idx: int = -1

var current_state: Dictionary = {}
var minimap_timer: float = 0.15
var perf_timer: float = 0.35
var perf_label: Label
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
	if minimap_timer >= 0.15:
		minimap_timer = 0.0
		_refresh_minimap_from_state()
		if minimap_clock_label != null:
			var tm: Dictionary = Time.get_time_dict_from_system()
			minimap_clock_label.text = "%02d:%02d" % [int(tm.get("hour", 12)), int(tm.get("minute", 0))]

	perf_timer += delta
	if perf_timer >= 0.35:
		perf_timer = 0.0
		if perf_label != null:
			var fps_val: int = roundi(Engine.get_frames_per_second())
			var dc_val: int = roundi(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var obj_val: int = roundi(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
			perf_label.text = "%d FPS · %d Draw Calls · %d Obj" % [fps_val, dc_val, obj_val]

	if inventory_panel != null and inventory_panel.visible and paperdoll_model != null:
		var t_sec: float = float(Time.get_ticks_msec()) * 0.001
		paperdoll_model.scale.y = 1.0 + sin(t_sec * 2.4) * 0.012
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			paperdoll_dragging = false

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

func _make_wow_frame_style(border_col: Color = Color(0.72, 0.56, 0.24)) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.068, 0.105, 0.97)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _get_portrait_texture(kind: String) -> ImageTexture:
	var key: String = "portrait_%s" % kind
	if _ui_tex_cache.has(key):
		return _ui_tex_cache[key] as ImageTexture
	var sz: int = 64
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var is_lich: bool = kind == "lich"
	var is_enemy: bool = kind == "enemy"
	var is_boss: bool = kind == "boss"
	for py: int in range(sz):
		for px: int in range(sz):
			var dx: float = (float(px) - 31.5) / 31.0
			var dy: float = (float(py) - 31.5) / 31.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d > 1.0:
				img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var bg: Color = Color(0.11, 0.09, 0.17, 1.0)
			if is_lich:
				bg = Color(0.08, 0.11, 0.20, 1.0)
			elif is_enemy:
				bg = Color(0.18, 0.06, 0.06, 1.0)
			elif is_boss:
				bg = Color(0.24, 0.07, 0.04, 1.0)
			var grad: float = clampf(1.0 - d * 0.75, 0.0, 1.0)
			bg = bg.lightened(grad * 0.18)

			if is_enemy or is_boss:
				# Horns for boss or spiked mane for ghoul
				if is_boss and dy < -0.15 and absf(dx) > 0.34 and absf(dx) < 0.72 and dy > -0.82:
					bg = Color(0.68, 0.56, 0.36, 1.0)
				var f_dx: float = dx / 0.40
				var f_dy: float = (dy + 0.02) / 0.44
				if f_dx * f_dx + f_dy * f_dy < 1.0:
					bg = Color(0.56, 0.36, 0.28, 1.0) if is_enemy else Color(0.42, 0.20, 0.16, 1.0)
				# Snarl / fangs
				if absf(dx) < 0.22 and dy > 0.14 and dy < 0.30:
					bg = Color(0.14, 0.04, 0.05, 1.0)
					if int((dx + 0.22) * 28.0) % 2 == 0 and dy < 0.22:
						bg = Color(0.92, 0.88, 0.78, 1.0)
				var e1: float = (dx + 0.15) * (dx + 0.15) + (dy + 0.08) * (dy + 0.08)
				var e2: float = (dx - 0.15) * (dx - 0.15) + (dy + 0.08) * (dy + 0.08)
				if e1 < 0.0065 or e2 < 0.0065:
					bg = Color(1.0, 0.78, 0.22, 1.0) if is_boss else Color(1.0, 0.28, 0.18, 1.0)
			else:
				# Hood / cowl silhouette
				if dy > -0.68 and absf(dx) < (0.64 - maxf(0.0, -dy) * 0.35):
					bg = Color(0.14, 0.17, 0.25, 1.0) if is_lich else Color(0.22, 0.14, 0.30, 1.0)
				# Face / skull
				var f_dx: float = dx / 0.34
				var f_dy: float = (dy + 0.06) / 0.40
				if f_dx * f_dx + f_dy * f_dy < 1.0:
					bg = Color(0.68, 0.74, 0.82, 1.0) if is_lich else Color(0.45, 0.44, 0.56, 1.0)
				# Glowing eyes
				var e1: float = (dx + 0.13) * (dx + 0.13) + (dy + 0.06) * (dy + 0.06)
				var e2: float = (dx - 0.13) * (dx - 0.13) + (dy + 0.06) * (dy + 0.06)
				if e1 < 0.0055 or e2 < 0.0055:
					bg = Color(0.32, 0.88, 1.0, 1.0) if is_lich else Color(0.76, 0.46, 1.0, 1.0)

			# Outer rim highlight
			if d > 0.90:
				bg = Color(0.94, 0.72, 0.24, 1.0) if is_boss else (Color(0.82, 0.28, 0.24, 1.0) if is_enemy else Color(0.84, 0.66, 0.28, 1.0))
			img.set_pixel(px, py, bg)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_tex_cache[key] = tex
	return tex

func _get_endcap_texture(right_side: bool) -> ImageTexture:
	var key: String = "action_endcap_%s" % ("r" if right_side else "l")
	if _ui_tex_cache.has(key):
		return _ui_tex_cache[key] as ImageTexture
	var w: int = 44
	var h: int = 64
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for py: int in range(h):
		var fy: float = float(py) / float(h)
		for px: int in range(w):
			var fx: float = float(px) / float(w)
			if right_side:
				fx = 1.0 - fx
			# Sculpted gargoyle wing / stone pillar silhouette tapering outward
			var edge_x: float = 0.16 + (1.0 - fy) * 0.28 + sin(fy * PI * 2.5) * 0.08
			if py >= 6 and px >= int(edge_x * float(w)):
				var shade: float = 0.20 + 0.14 * (1.0 - fy) + (0.12 if (px % 4 == 0 or py % 6 == 0) else 0.0)
				var col: Color = Color(shade, shade * 1.02, shade * 1.12, 0.96)
				# Metallic bronze border ridge on outer edge
				if px <= int(edge_x * float(w)) + 2 or py <= 8 or py >= h - 3:
					col = Color(0.58, 0.48, 0.30, 0.98)
				# Glowing cyan eye jewel in upper gargoyle head area
				var dx_e: float = fx - 0.64
				var dy_e: float = fy - 0.34
				if dx_e * dx_e + dy_e * dy_e < 0.005:
					col = Color(0.28, 0.84, 0.98, 1.0)
				img.set_pixel(px, py, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_tex_cache[key] = tex
	return tex

func _get_talent_backdrop_texture() -> ImageTexture:
	var key: String = "talent_bg_graveyard"
	if _ui_tex_cache.has(key):
		return _ui_tex_cache[key] as ImageTexture
	var w: int = 280
	var h: int = 225
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var moon_c: Vector2 = Vector2(float(w) * 0.68, float(h) * 0.26)
	for py: int in range(h):
		var fy: float = float(py) / float(h)
		for px: int in range(w):
			var fx: float = float(px) / float(w)
			var col: Color = Color(0.04, 0.07, 0.12, 1.0).lerp(Color(0.08, 0.14, 0.20, 1.0), clampf(fy * 1.1, 0.0, 1.0))
			var dm: float = Vector2(float(px), float(py)).distance_to(moon_c)
			if dm < 24.0:
				col = col.lerp(Color(0.76, 0.86, 0.96, 1.0), 0.72)
			elif dm < 72.0:
				var halo: float = pow(1.0 - (dm - 24.0) / 48.0, 2.0) * 0.26
				col = col.lerp(Color(0.36, 0.56, 0.74, 1.0), halo)
			# Mist horizon + tombstone silhouettes at bottom
			var hill_y: float = 0.72 + sin(fx * 9.0) * 0.04 + cos(fx * 21.0) * 0.02
			if fy > hill_y:
				col = col.lerp(Color(0.03, 0.05, 0.08, 1.0), 0.75)
			if fy > 0.62 and (absf(fx - 0.16) < 0.022 or absf(fx - 0.84) < 0.025 or (fy > 0.68 and absf(fx - 0.52) < 0.018)):
				col = col.darkened(0.45)
			img.set_pixel(px, py, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_ui_tex_cache[key] = tex
	return tex

func _build_wow_window_header(portrait_kind: String, title_text: String, close_label: String, on_close: Callable) -> HBoxContainer:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)

	var med_frame: PanelContainer = PanelContainer.new()
	med_frame.custom_minimum_size = Vector2(44, 44)
	var med_sb: StyleBoxFlat = StyleBoxFlat.new()
	med_sb.bg_color = Color(0.04, 0.05, 0.08)
	med_sb.border_color = Color(0.86, 0.68, 0.26)
	med_sb.set_border_width_all(2)
	med_sb.set_corner_radius_all(22)
	med_sb.content_margin_left = 2
	med_sb.content_margin_right = 2
	med_sb.content_margin_top = 2
	med_sb.content_margin_bottom = 2
	med_frame.add_theme_stylebox_override("panel", med_sb)
	header.add_child(med_frame)

	var portrait_rect: TextureRect = TextureRect.new()
	portrait_rect.texture = _get_portrait_texture(portrait_kind)
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	med_frame.add_child(portrait_rect)

	var title_box: PanelContainer = PanelContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_stylebox_override("panel", _make_slot_style(Color(0.09, 0.11, 0.16, 0.96), Color(0.55, 0.44, 0.22), 1, 6))
	header.add_child(title_box)

	var t_lbl: Label = Label.new()
	t_lbl.name = "HeaderTitle"
	t_lbl.text = title_text
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 16)
	t_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	title_box.add_child(t_lbl)

	var close_btn: Button = _make_button("✕", Vector2(34, 34), Color(0.86, 0.24, 0.24), on_close)
	close_btn.tooltip_text = close_label
	close_btn.add_theme_font_size_override("font_size", 15)
	header.add_child(close_btn)
	return header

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

func _set_modal_visible(panel: PanelContainer, is_open: bool, animate: bool = true) -> void:
	if panel == null:
		return
	var p_id: int = panel.get_instance_id()
	if _modal_tweens.has(p_id):
		var old_tw: Tween = _modal_tweens[p_id] as Tween
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
		_modal_tweens.erase(p_id)

	if is_open:
		panel.visible = true
		panel.process_mode = Node.PROCESS_MODE_INHERIT
		if panel == inventory_panel and paperdoll_viewport != null:
			paperdoll_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
			if paperdoll_anim_player != null and paperdoll_idle_clip != "" and not paperdoll_anim_player.is_playing():
				paperdoll_anim_player.play(paperdoll_idle_clip)
		if animate:
			var est_w: float = panel.size.x if panel.size.x > 10.0 else absf(panel.offset_right - panel.offset_left)
			var est_h: float = panel.size.y if panel.size.y > 10.0 else absf(panel.offset_bottom - panel.offset_top)
			panel.pivot_offset = Vector2(est_w * 0.5, est_h * 0.5)
			panel.scale = Vector2(0.92, 0.92)
			panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
			var tw: Tween = panel.create_tween()
			tw.set_parallel(true)
			tw.set_trans(Tween.TRANS_CUBIC)
			tw.set_ease(Tween.EASE_OUT)
			tw.tween_property(panel, "scale", Vector2.ONE, 0.15)
			tw.tween_property(panel, "modulate:a", 1.0, 0.15)
			_modal_tweens[p_id] = tw
		else:
			panel.scale = Vector2.ONE
			panel.modulate = Color.WHITE
	else:
		panel.scale = Vector2.ONE
		panel.modulate = Color.WHITE
		panel.visible = false
		panel.process_mode = Node.PROCESS_MODE_DISABLED
		if panel == inventory_panel:
			paperdoll_dragging = false
			if paperdoll_viewport != null:
				paperdoll_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if paperdoll_anim_player != null and paperdoll_anim_player.is_playing():
				paperdoll_anim_player.pause()

func _build_ui() -> void:
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left WoW 3.3.5a Player + Target + Army unit frames
	var top_left_vbox: VBoxContainer = VBoxContainer.new()
	top_left_vbox.position = Vector2(14, 14)
	top_left_vbox.add_theme_constant_override("separation", 6)
	top_left_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_left_vbox)

	var unit_frames_row: HBoxContainer = HBoxContainer.new()
	unit_frames_row.add_theme_constant_override("separation", 16)
	unit_frames_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left_vbox.add_child(unit_frames_row)

	# --- Player Unit Frame ---
	var player_frame: PanelContainer = PanelContainer.new()
	player_frame.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.07, 0.11, 0.92), Color(0.68, 0.54, 0.24), 10))
	player_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_frames_row.add_child(player_frame)

	var pf_hbox: HBoxContainer = HBoxContainer.new()
	pf_hbox.add_theme_constant_override("separation", 10)
	pf_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_frame.add_child(pf_hbox)

	var p_port_holder: Control = Control.new()
	p_port_holder.custom_minimum_size = Vector2(58, 58)
	p_port_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pf_hbox.add_child(p_port_holder)

	var p_port_ring: PanelContainer = PanelContainer.new()
	p_port_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p_port_ring.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.05, 0.08), Color(0.86, 0.68, 0.28), 2, 29))
	p_port_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_port_holder.add_child(p_port_ring)

	var p_port_tex: TextureRect = TextureRect.new()
	p_port_tex.texture = _get_portrait_texture("necro")
	p_port_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p_port_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_port_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_port_ring.add_child(p_port_tex)

	var lvl_badge_panel: PanelContainer = PanelContainer.new()
	lvl_badge_panel.position = Vector2(-4, 38)
	lvl_badge_panel.custom_minimum_size = Vector2(24, 24)
	lvl_badge_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.09, 0.08, 0.11, 0.98), Color(0.92, 0.72, 0.26), 2, 12))
	lvl_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_port_holder.add_child(lvl_badge_panel)

	level_badge_label = Label.new()
	level_badge_label.text = "1"
	level_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_badge_label.add_theme_font_size_override("font_size", 11)
	level_badge_label.add_theme_color_override("font_color", Color(0.99, 0.88, 0.42))
	level_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvl_badge_panel.add_child(level_badge_label)

	var p_bars_vbox: VBoxContainer = VBoxContainer.new()
	p_bars_vbox.add_theme_constant_override("separation", 3)
	p_bars_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_bars_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pf_hbox.add_child(p_bars_vbox)

	level_label = Label.new()
	level_label.text = "Некромант"
	level_label.add_theme_font_size_override("font_size", 13)
	level_label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_bars_vbox.add_child(level_label)

	hp_bar = _make_bar(Color(0.14, 0.72, 0.24), Vector2(184, 18))
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_text = Label.new()
	hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_text.add_theme_font_size_override("font_size", 11)
	hp_text.add_theme_color_override("font_color", Color(0.98, 1.0, 0.98))
	hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_child(hp_text)
	p_bars_vbox.add_child(hp_bar)

	mana_bar = _make_bar(Color(0.12, 0.45, 0.90), Vector2(184, 15))
	mana_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mana_text = Label.new()
	mana_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mana_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mana_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mana_text.add_theme_font_size_override("font_size", 10)
	mana_text.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0))
	mana_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mana_bar.add_child(mana_text)
	p_bars_vbox.add_child(mana_bar)

	# --- Target Enemy Unit Frame (right next to player frame) ---
	target_panel = PanelContainer.new()
	target_panel.visible = false
	target_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.06, 0.08, 0.92), Color(0.76, 0.34, 0.24), 10))
	target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_frames_row.add_child(target_panel)

	var tf_hbox: HBoxContainer = HBoxContainer.new()
	tf_hbox.add_theme_constant_override("separation", 10)
	tf_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_panel.add_child(tf_hbox)

	var t_bars_vbox: VBoxContainer = VBoxContainer.new()
	t_bars_vbox.add_theme_constant_override("separation", 4)
	t_bars_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	t_bars_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tf_hbox.add_child(t_bars_vbox)

	var t_name_row: HBoxContainer = HBoxContainer.new()
	t_name_row.add_theme_constant_override("separation", 6)
	t_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_bars_vbox.add_child(t_name_row)

	target_name_label = Label.new()
	target_name_label.text = "Враг"
	target_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_name_label.add_theme_font_size_override("font_size", 13)
	target_name_label.add_theme_color_override("font_color", Color(0.99, 0.72, 0.62))
	target_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_name_row.add_child(target_name_label)

	target_tier_label = Label.new()
	target_tier_label.text = ""
	target_tier_label.add_theme_font_size_override("font_size", 10)
	target_tier_label.add_theme_color_override("font_color", Color(0.99, 0.78, 0.24))
	target_tier_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_name_row.add_child(target_tier_label)

	target_hp_bar = _make_bar(Color(0.80, 0.16, 0.18), Vector2(178, 19))
	target_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_hp_text = Label.new()
	target_hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	target_hp_text.add_theme_font_size_override("font_size", 11)
	target_hp_text.add_theme_color_override("font_color", Color(1.0, 0.96, 0.96))
	target_hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_hp_bar.add_child(target_hp_text)
	t_bars_vbox.add_child(target_hp_bar)

	var t_port_holder: Control = Control.new()
	t_port_holder.custom_minimum_size = Vector2(56, 56)
	t_port_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tf_hbox.add_child(t_port_holder)

	target_portrait_frame = PanelContainer.new()
	target_portrait_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target_portrait_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.05, 0.04, 0.06), Color(0.82, 0.34, 0.28), 2, 28))
	target_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_port_holder.add_child(target_portrait_frame)

	target_portrait_rect = TextureRect.new()
	target_portrait_rect.texture = _get_portrait_texture("enemy")
	target_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	target_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	target_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_portrait_frame.add_child(target_portrait_rect)

	var t_lvl_panel: PanelContainer = PanelContainer.new()
	t_lvl_panel.position = Vector2(36, 36)
	t_lvl_panel.custom_minimum_size = Vector2(24, 24)
	t_lvl_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.10, 0.06, 0.07, 0.98), Color(0.92, 0.72, 0.26), 2, 12))
	t_lvl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_port_holder.add_child(t_lvl_panel)

	target_level_label = Label.new()
	target_level_label.text = "1"
	target_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	target_level_label.add_theme_font_size_override("font_size", 11)
	target_level_label.add_theme_color_override("font_color", Color(0.99, 0.86, 0.42))
	target_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_lvl_panel.add_child(target_level_label)

	# --- Army of Darkness Pet-style Frame under Player Frame ---
	var army_row_indent: MarginContainer = MarginContainer.new()
	army_row_indent.add_theme_constant_override("margin_left", 14)
	army_row_indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left_vbox.add_child(army_row_indent)

	var army_panel: PanelContainer = PanelContainer.new()
	army_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.07, 0.11, 0.88), Color(0.36, 0.56, 0.48), 8))
	army_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_row_indent.add_child(army_panel)

	var army_hbox: HBoxContainer = HBoxContainer.new()
	army_hbox.add_theme_constant_override("separation", 8)
	army_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_panel.add_child(army_hbox)

	var lich_ring: PanelContainer = PanelContainer.new()
	lich_ring.custom_minimum_size = Vector2(34, 34)
	lich_ring.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.06, 0.10), Color(0.45, 0.78, 0.68), 2, 17))
	lich_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_hbox.add_child(lich_ring)

	var lich_tex: TextureRect = TextureRect.new()
	lich_tex.texture = _get_portrait_texture("lich")
	lich_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lich_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lich_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lich_ring.add_child(lich_tex)

	var army_info_vbox: VBoxContainer = VBoxContainer.new()
	army_info_vbox.add_theme_constant_override("separation", 2)
	army_info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_hbox.add_child(army_info_vbox)

	army_label = Label.new()
	army_label.text = "Армия тьмы: 1/18"
	army_label.add_theme_font_size_override("font_size", 12)
	army_label.add_theme_color_override("font_color", Color(0.28, 0.88, 0.68))
	army_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_info_vbox.add_child(army_label)

	squad_detail_label = Label.new()
	squad_detail_label.text = "Скелеты: 1 · Танки: 0/2 · Маги: 0/5 · Арбалеты: 0/5"
	squad_detail_label.add_theme_font_size_override("font_size", 10)
	squad_detail_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	squad_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_info_vbox.add_child(squad_detail_label)

	stats_line_label = Label.new()
	stats_line_label.text = "Инт: 10 · Вын: 12 · Магия: 48 · Броня: 8 · Крит: 5%"
	stats_line_label.add_theme_font_size_override("font_size", 10)
	stats_line_label.add_theme_color_override("font_color", Color(0.68, 0.82, 0.94))
	stats_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_info_vbox.add_child(stats_line_label)

	buffs_line_label = Label.new()
	buffs_line_label.visible = false
	buffs_line_label.add_theme_font_size_override("font_size", 10)
	buffs_line_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.28))
	buffs_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_info_vbox.add_child(buffs_line_label)

	# Top-right circular minimap with Zone/Level Plaque & Clock (updated on 0.2s timer)
	var map_box: VBoxContainer = VBoxContainer.new()
	map_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_box.offset_left = -222
	map_box.offset_right = -14
	map_box.offset_top = 12
	map_box.offset_bottom = 278
	map_box.add_theme_constant_override("separation", 5)
	map_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map_box)

	var zone_plaque: PanelContainer = PanelContainer.new()
	zone_plaque.add_theme_stylebox_override("panel", _make_slot_style(Color(0.06, 0.08, 0.12, 0.94), Color(0.76, 0.60, 0.26), 2, 6))
	zone_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(zone_plaque)

	zone_label = Label.new()
	zone_label.text = "СВЯТИЛИЩЕ · УР. 1–5"
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.add_theme_font_size_override("font_size", 11)
	zone_label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
	zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zone_plaque.add_child(zone_label)

	var radar_center: CenterContainer = CenterContainer.new()
	radar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(radar_center)

	var radar_wrap: Control = Control.new()
	radar_wrap.custom_minimum_size = Vector2(180, 184)
	radar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_center.add_child(radar_wrap)

	var radar_frame: Panel = Panel.new()
	radar_frame.position = Vector2(4, 0)
	radar_frame.custom_minimum_size = Vector2(172, 172)
	radar_frame.size = Vector2(172, 172)
	radar_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var radar_sb: StyleBoxFlat = StyleBoxFlat.new()
	radar_sb.bg_color = Color(0.05, 0.08, 0.12)
	radar_sb.border_color = Color(0.84, 0.66, 0.26)
	radar_sb.set_border_width_all(3)
	radar_sb.set_corner_radius_all(86)
	radar_frame.add_theme_stylebox_override("panel", radar_sb)
	radar_wrap.add_child(radar_frame)

	minimap_ctrl = MinimapControl.new()
	minimap_ctrl.custom_minimum_size = Vector2(172, 172)
	minimap_ctrl.size = Vector2(172, 172)
	radar_frame.add_child(minimap_ctrl)

	var clock_pill: PanelContainer = PanelContainer.new()
	clock_pill.position = Vector2(62, 160)
	clock_pill.custom_minimum_size = Vector2(56, 20)
	clock_pill.add_theme_stylebox_override("panel", _make_slot_style(Color(0.07, 0.08, 0.12, 0.96), Color(0.78, 0.62, 0.28), 1, 8))
	clock_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_wrap.add_child(clock_pill)

	minimap_clock_label = Label.new()
	minimap_clock_label.text = "12:00"
	minimap_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	minimap_clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	minimap_clock_label.add_theme_font_size_override("font_size", 10)
	minimap_clock_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.72))
	minimap_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_pill.add_child(minimap_clock_label)

	var zoom_row: HBoxContainer = HBoxContainer.new()
	zoom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	zoom_row.add_theme_constant_override("separation", 5)
	map_box.add_child(zoom_row)
	zoom_row.add_child(_make_button("+", Vector2(28, 24), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor + 0.5)
	))
	zoom_row.add_child(_make_button("-", Vector2(28, 24), Color(0.82, 0.64, 0.25), func() -> void:
		minimap_ctrl.set_zoom(minimap_ctrl.zoom_factor - 0.5)
	))
	zoom_row.add_child(_make_button("Карта [M]", Vector2(82, 24), Color(0.18, 0.83, 0.75), _toggle_world_map))
	zoom_row.add_child(_make_button("⚙", Vector2(28, 24), Color(0.65, 0.72, 0.82), _toggle_settings))

	var perf_box: PanelContainer = PanelContainer.new()
	perf_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	perf_box.offset_left = -222
	perf_box.offset_right = -14
	perf_box.offset_top = 282
	perf_box.offset_bottom = 304
	perf_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perf_box.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.06, 0.10, 0.78), Color(0.38, 0.42, 0.50, 0.65), 1, 5))
	root.add_child(perf_box)

	perf_label = Label.new()
	perf_label.text = "60 FPS · 0 Draw Calls · 0 Obj"
	perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	perf_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perf_label.add_theme_font_size_override("font_size", 10)
	perf_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.92))
	perf_box.add_child(perf_label)

	# Bottom-left WoW Chat / Combat Log (MOUSE_FILTER_IGNORE on body so camera/world clicks pass through)
	var chat_box: VBoxContainer = VBoxContainer.new()
	chat_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chat_box.offset_left = 14
	chat_box.offset_right = 384
	chat_box.offset_top = -162
	chat_box.offset_bottom = -14
	chat_box.add_theme_constant_override("separation", 2)
	chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(chat_box)

	var chat_tabs_row: HBoxContainer = HBoxContainer.new()
	chat_tabs_row.add_theme_constant_override("separation", 4)
	chat_tabs_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_box.add_child(chat_tabs_row)

	chat_tab_all_btn = _make_button("Общий", Vector2(72, 22), Color(0.82, 0.64, 0.25), _set_chat_filter.bind("all"))
	chat_tab_combat_btn = _make_button("Бой", Vector2(60, 22), Color(0.55, 0.48, 0.36), _set_chat_filter.bind("combat"))
	chat_tabs_row.add_child(chat_tab_all_btn)
	chat_tabs_row.add_child(chat_tab_combat_btn)

	var chat_panel: PanelContainer = PanelContainer.new()
	chat_panel.custom_minimum_size = Vector2(370, 120)
	chat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.04, 0.07, 0.66), Color(0.45, 0.38, 0.24, 0.65), 6))
	chat_box.add_child(chat_panel)

	chat_log_rtl = RichTextLabel.new()
	chat_log_rtl.bbcode_enabled = true
	chat_log_rtl.scroll_active = false
	chat_log_rtl.fit_content = false
	chat_log_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_log_rtl.add_theme_font_size_override("normal_font_size", 11)
	chat_log_rtl.add_theme_constant_override("line_separation", 2)
	chat_panel.add_child(chat_log_rtl)

	add_log_line("[Система] Тёмный призыв активен. ЛКМ — выбор цели, ПКМ — вращение камеры.", "system")
	add_log_line("[Система] Сумки и герой [C/B], таланты [N], лавка [P], карта [M].", "system")

	# Toast banner
	toast_label = Label.new()
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -320
	toast_label.offset_right = 320
	toast_label.offset_top = 86
	toast_label.offset_bottom = 118
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.add_theme_font_size_override("font_size", 15)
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

func _set_chat_filter(next_filter: String) -> void:
	chat_filter = next_filter
	if chat_tab_all_btn != null and chat_tab_combat_btn != null:
		var all_col: Color = Color(0.84, 0.66, 0.28) if chat_filter == "all" else Color(0.42, 0.40, 0.36)
		var cmb_col: Color = Color(0.84, 0.42, 0.28) if chat_filter == "combat" else Color(0.42, 0.40, 0.36)
		chat_tab_all_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.10, 0.14, 0.92), all_col, 4))
		chat_tab_combat_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.10, 0.14, 0.92), cmb_col, 4))
	_redraw_chat_log()

func add_log_line(msg: String, category: String = "system") -> void:
	chat_log_lines.append({"text": msg, "cat": category})
	if chat_log_lines.size() > 30:
		chat_log_lines.remove_at(0)
	_redraw_chat_log()

func _redraw_chat_log() -> void:
	if chat_log_rtl == null:
		return
	var filtered: PackedStringArray = PackedStringArray()
	for entry_raw in chat_log_lines:
		if not (entry_raw is Dictionary):
			continue
		var entry: Dictionary = entry_raw as Dictionary
		var cat: String = str(entry.get("cat", "system"))
		if chat_filter == "combat" and cat != "combat":
			continue
		var col_hex: String = "#f2d675"
		if cat == "combat":
			col_hex = "#ff857a"
		elif cat == "loot":
			col_hex = "#6ee898"
		elif cat == "zone":
			col_hex = "#6ed8ff"
		filtered.append("[color=%s]%s[/color]" % [col_hex, str(entry.get("text", ""))])
	var start_i: int = maxi(0, filtered.size() - 6)
	var visible_lines: PackedStringArray = PackedStringArray()
	for idx: int in range(start_i, filtered.size()):
		visible_lines.append(filtered[idx])
	chat_log_rtl.text = "\n".join(visible_lines)

func _build_bottom_action_bar(root: Control) -> void:
	# Bottom-center carved-stone 10-slot Action Bar + full-width Purple XP bar below
	var center_vbox: VBoxContainer = VBoxContainer.new()
	center_vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	center_vbox.offset_left = -350
	center_vbox.offset_right = 350
	center_vbox.offset_top = -102
	center_vbox.offset_bottom = -10
	center_vbox.alignment = BoxContainer.ALIGNMENT_END
	center_vbox.add_theme_constant_override("separation", 4)
	center_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center_vbox)

	var bar_row: HBoxContainer = HBoxContainer.new()
	bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_row.add_theme_constant_override("separation", 0)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vbox.add_child(bar_row)

	var left_cap: TextureRect = TextureRect.new()
	left_cap.texture = _get_endcap_texture(false)
	left_cap.custom_minimum_size = Vector2(44, 64)
	left_cap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_cap.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	left_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(left_cap)

	var action_panel: PanelContainer = PanelContainer.new()
	action_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.055, 0.065, 0.095, 0.96), Color(0.58, 0.48, 0.30), 2, 6))
	bar_row.add_child(action_panel)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 4)
	action_panel.add_child(bar)

	slot_buttons.clear()
	for i: int in range(10):
		var slot_btn: ActionSlotBtn = ActionSlotBtn.new()
		slot_btn.slot_index = i
		slot_btn.custom_minimum_size = Vector2(54, 56)
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(_on_action_slot_pressed.bind(i))
		slot_btn.slot_swapped.connect(_on_action_slots_swapped)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 4
		icon_rect.offset_right = -4
		icon_rect.offset_top = 4
		icon_rect.offset_bottom = -4
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(icon_rect)
		slot_btn.icon_rect = icon_rect

		var accent_bar: ColorRect = ColorRect.new()
		accent_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		accent_bar.offset_bottom = 3
		accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(accent_bar)
		slot_btn.accent_bar = accent_bar

		var key_lbl: Label = Label.new()
		key_lbl.position = Vector2(4, 3)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_lbl.add_theme_font_size_override("font_size", 10)
		key_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.56))
		key_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
		key_lbl.add_theme_constant_override("shadow_offset_x", 1)
		key_lbl.add_theme_constant_override("shadow_offset_y", 1)
		slot_btn.add_child(key_lbl)
		slot_btn.key_label = key_lbl

		var cost_lbl: Label = Label.new()
		cost_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		cost_lbl.offset_left = -26
		cost_lbl.offset_right = -3
		cost_lbl.offset_top = 3
		cost_lbl.offset_bottom = 16
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.add_theme_font_size_override("font_size", 10)
		cost_lbl.add_theme_color_override("font_color", Color(0.38, 0.80, 1.0))
		cost_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
		cost_lbl.add_theme_constant_override("shadow_offset_x", 1)
		cost_lbl.add_theme_constant_override("shadow_offset_y", 1)
		slot_btn.add_child(cost_lbl)
		slot_btn.cost_label = cost_lbl

		var name_lbl: Label = Label.new()
		name_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_top = -15
		name_lbl.offset_bottom = -1
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 9)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
		name_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
		name_lbl.add_theme_constant_override("shadow_offset_x", 1)
		name_lbl.add_theme_constant_override("shadow_offset_y", 1)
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

	var right_cap: TextureRect = TextureRect.new()
	right_cap.texture = _get_endcap_texture(true)
	right_cap.custom_minimum_size = Vector2(44, 64)
	right_cap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	right_cap.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	right_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(right_cap)

	var xp_frame: PanelContainer = PanelContainer.new()
	xp_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.04, 0.07, 0.94), Color(0.56, 0.46, 0.28), 1, 4))
	xp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vbox.add_child(xp_frame)

	xp_bar = _make_bar(Color(0.58, 0.24, 0.86), Vector2(656, 15))
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_text = Label.new()
	xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xp_text.add_theme_font_size_override("font_size", 10)
	xp_text.add_theme_color_override("font_color", Color(0.96, 0.92, 1.0))
	xp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_bar.add_child(xp_text)
	xp_frame.add_child(xp_bar)

	# Bottom-right Gold readout + WoW horizontal Micro-menu
	var br_vbox: VBoxContainer = VBoxContainer.new()
	br_vbox.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	br_vbox.offset_left = -418
	br_vbox.offset_right = -14
	br_vbox.offset_top = -98
	br_vbox.offset_bottom = -12
	br_vbox.alignment = BoxContainer.ALIGNMENT_END
	br_vbox.add_theme_constant_override("separation", 6)
	br_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br_vbox)

	var gold_row: HBoxContainer = HBoxContainer.new()
	gold_row.alignment = BoxContainer.ALIGNMENT_END
	gold_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_vbox.add_child(gold_row)

	var gold_pill: PanelContainer = PanelContainer.new()
	gold_pill.add_theme_stylebox_override("panel", _make_slot_style(Color(0.05, 0.06, 0.09, 0.92), Color(0.76, 0.60, 0.24), 1, 6))
	gold_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_row.add_child(gold_pill)

	gold_label = Label.new()
	gold_label.text = "25 золотых"
	gold_label.add_theme_font_size_override("font_size", 12)
	gold_label.add_theme_color_override("font_color", Color(0.99, 0.86, 0.34))
	gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_pill.add_child(gold_label)

	var micro_panel: PanelContainer = PanelContainer.new()
	micro_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.055, 0.065, 0.095, 0.95), Color(0.56, 0.46, 0.28), 2, 6))
	br_vbox.add_child(micro_panel)

	var micro_hbox: HBoxContainer = HBoxContainer.new()
	micro_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	micro_hbox.add_theme_constant_override("separation", 4)
	micro_panel.add_child(micro_hbox)

	micro_hbox.add_child(_make_button("Герой\n[C]", Vector2(52, 34), Color(0.84, 0.66, 0.26), _toggle_inventory))
	micro_hbox.add_child(_make_button("Талант\n[N]", Vector2(54, 34), Color(0.96, 0.62, 0.06), _toggle_talents))
	micro_hbox.add_child(_make_button("Сумки\n[B]", Vector2(52, 34), Color(0.76, 0.56, 0.30), _toggle_inventory))
	micro_hbox.add_child(_make_button("Лавка\n[P]", Vector2(52, 34), Color(0.98, 0.78, 0.24), _toggle_shop))
	micro_hbox.add_child(_make_button("Сбор\n[G]", Vector2(50, 34), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	micro_hbox.add_child(_make_button("Карта\n[M]", Vector2(52, 34), Color(0.18, 0.83, 0.75), _toggle_world_map))
	micro_hbox.add_child(_make_button("Опции\n[Esc]", Vector2(54, 34), Color(0.58, 0.66, 0.80), _toggle_settings))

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
		var cost_str: String = str(def.get("cost", ""))
		btn.cost_label.text = cost_str if cost_str != "0" else ""
		if btn.icon_rect != null:
			btn.icon_rect.texture = ItemIcons.get_ability_icon(ab_id, accent)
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
	talent_panel.offset_left = -332
	talent_panel.offset_right = 332
	talent_panel.offset_top = -325
	talent_panel.offset_bottom = 325
	talent_panel.add_theme_stylebox_override("panel", _make_wow_frame_style(Color(0.76, 0.60, 0.24)))
	root.add_child(talent_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	talent_panel.add_child(vbox)

	var header: HBoxContainer = _build_wow_window_header("lich", "Таланты - Повелитель нежити", "Закрыть [N]", _toggle_talents)
	talent_header_label = header.find_child("HeaderTitle", true, false) as Label
	vbox.add_child(header)

	talent_tabs = TabContainer.new()
	talent_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	talent_tabs.tab_changed.connect(_on_talent_tab_changed)
	vbox.add_child(talent_tabs)

	var tab_normal: StyleBoxFlat = _make_slot_style(Color(0.08, 0.10, 0.15, 0.94), Color(0.36, 0.32, 0.24), 1, 5)
	var tab_sel: StyleBoxFlat = _make_slot_style(Color(0.16, 0.14, 0.08, 0.98), Color(0.86, 0.68, 0.26), 2, 5)
	talent_tabs.add_theme_stylebox_override("tab_unselected", tab_normal)
	talent_tabs.add_theme_stylebox_override("tab_selected", tab_sel)
	talent_tabs.add_theme_stylebox_override("tab_hovered", tab_sel)
	talent_tabs.add_theme_color_override("font_selected_color", Color(0.99, 0.86, 0.42))
	talent_tabs.add_theme_color_override("font_unselected_color", Color(0.72, 0.76, 0.82))

	var branches: Array = [
		{"key": "army", "title": "Повелитель нежити", "color": Color(0.18, 0.85, 0.72)},
		{"key": "magic", "title": "Тёмная магия", "color": Color(0.24, 0.76, 0.98)},
		{"key": "blood", "title": "Кровь и Кость", "color": Color(0.92, 0.30, 0.38)}
	]

	for b_raw in branches:
		var b: Dictionary = b_raw as Dictionary
		var b_key: String = str(b["key"])
		var b_col: Color = b["color"] as Color

		var tab_bg: PanelContainer = PanelContainer.new()
		tab_bg.name = str(b["title"])
		tab_bg.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.05, 0.09, 0.96), Color(0.45, 0.38, 0.22), 2, 6))
		talent_tabs.add_child(tab_bg)

		var tab_vbox: VBoxContainer = VBoxContainer.new()
		tab_vbox.add_theme_constant_override("separation", 4)
		tab_bg.add_child(tab_vbox)

		var center_box: CenterContainer = CenterContainer.new()
		center_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tab_vbox.add_child(center_box)

		var canvas: Control = Control.new()
		canvas.custom_minimum_size = Vector2(560, 470)
		canvas.clip_contents = true
		center_box.add_child(canvas)
		talent_branch_canvases[b_key] = {"canvas": canvas, "color": b_col, "title": str(b["title"])}

	var sub_bar: HBoxContainer = HBoxContainer.new()
	sub_bar.add_theme_constant_override("separation", 10)
	vbox.add_child(sub_bar)

	talent_respec_btn = _make_button("Сбросить", Vector2(150, 30), Color(0.76, 0.28, 0.22), func() -> void:
		talents_respec_requested.emit()
	)
	sub_bar.add_child(talent_respec_btn)

	talent_points_label = Label.new()
	talent_points_label.text = "Очков талантов: 1"
	talent_points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talent_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	talent_points_label.add_theme_font_size_override("font_size", 14)
	talent_points_label.add_theme_color_override("font_color", Color(0.99, 0.85, 0.36))
	sub_bar.add_child(talent_points_label)

	sub_bar.add_child(_make_button("Принять", Vector2(120, 30), Color(0.86, 0.66, 0.24), _toggle_talents))

	_set_modal_visible(talent_panel, false, false)

func _on_talent_tab_changed(tab_idx: int) -> void:
	var titles: Array[String] = ["Повелитель нежити", "Тёмная магия", "Кровь и Кость"]
	if talent_header_label != null and tab_idx >= 0 and tab_idx < titles.size():
		talent_header_label.text = "Таланты - %s" % titles[tab_idx]

func _compute_talent_signature() -> String:
	var p_level: int = int(current_state.get("level", 1))
	var pts: int = int(current_state.get("talent_points", 0))
	var army_cnt: int = int(current_state.get("army_count", 0))
	var army_cap: int = int(current_state.get("army_cap", 1))
	var respec_c: int = int(current_state.get("respec_cost", 0))
	var ranks: Dictionary = current_state.get("talent_ranks", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray([str(p_level), str(pts), str(army_cnt), str(army_cap), str(respec_c)])
	for k: String in TALENT_SIG_ORDER:
		parts.append(str(int(ranks.get(k, 0))))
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
	var flashed_id: String = pending_talent_flash_id
	pending_talent_flash_id = ""

	_on_talent_tab_changed(talent_tabs.current_tab)
	if talent_points_label != null:
		talent_points_label.text = "Очков талантов: %d   ·   Армия: %d/%d (Ур. %d)" % [pts, army_cnt, army_cap, p_level]
	if talent_respec_btn != null:
		talent_respec_btn.text = "Сбросить (%d зол.)" % respec_cost if respec_cost > 0 else "Сбросить"

	var defs: Array = WorldData.get_talent_defs()
	var by_id: Dictionary = {}
	for d_raw in defs:
		var d: Dictionary = d_raw as Dictionary
		by_id[str(d["id"])] = d

	var branches: Array[String] = ["army", "magic", "blood"]
	var node_w: float = 58.0
	var node_h: float = 58.0

	for b_idx: int in range(branches.size()):
		var b_key: String = branches[b_idx]
		var info: Dictionary = talent_branch_canvases[b_key] as Dictionary
		var canvas: Control = info["canvas"] as Control
		var b_col: Color = info["color"] as Color
		var b_title: String = str(info["title"])

		for ch in canvas.get_children():
			ch.queue_free()

		# Night cemetery backdrop
		var bg_rect: TextureRect = TextureRect.new()
		bg_rect.texture = _get_talent_backdrop_texture()
		bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.add_child(bg_rect)

		var spent_in_branch: int = 0
		var branch_defs: Array = []
		for d_raw in defs:
			var d: Dictionary = d_raw as Dictionary
			if str(d["branch"]) == b_key:
				branch_defs.append(d)
				spent_in_branch += int(ranks.get(str(d["id"]), 0))

		if talent_tabs.get_tab_count() > b_idx:
			talent_tabs.set_tab_title(b_idx, "%s (%d)" % [b_title, spent_in_branch])

		# Dependency arrows layer
		var arrows: TalentConnectorsControl = TalentConnectorsControl.new()
		arrows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var edges: Array = []
		var has_anim_edge: bool = false

		for d_raw in branch_defs:
			var d: Dictionary = d_raw as Dictionary
			var req_id: String = str(d.get("req_id", ""))
			if req_id != "" and by_id.has(req_id):
				var parent_d: Dictionary = by_id[req_id] as Dictionary
				var p_col: int = int(parent_d.get("col", 1))
				var p_row: int = int(parent_d.get("row", 0))
				var c_col: int = int(d.get("col", 1))
				var c_row: int = int(d.get("row", 0))
				var p_pos: Vector2 = Vector2(74.0 + float(p_col) * 176.0 + node_w * 0.5, 16.0 + float(p_row) * 89.0 + node_h)
				var c_pos: Vector2 = Vector2(74.0 + float(c_col) * 176.0 + node_w * 0.5, 16.0 + float(c_row) * 89.0 - 2.0)
				var unlocked_edge: bool = int(ranks.get(req_id, 0)) >= int(d.get("req_rank", 1))
				var edge_col: Color = Color(0.96, 0.78, 0.24, 0.96) if unlocked_edge else Color(0.32, 0.36, 0.44, 0.76)
				var animate_this: bool = (req_id == flashed_id and unlocked_edge)
				if animate_this:
					has_anim_edge = true
				edges.append({
					"from": p_pos,
					"to": c_pos,
					"color": edge_col,
					"unlocked": unlocked_edge,
					"animate": animate_this
				})

		arrows.edges = edges
		canvas.add_child(arrows)
		if has_anim_edge:
			arrows.anim_progress = 0.0
			var edge_tw: Tween = arrows.create_tween()
			edge_tw.tween_method(arrows.set_anim_progress, 0.0, 1.0, 0.38)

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

			var border_c: Color = Color(0.34, 0.38, 0.46)
			var bg_c: Color = Color(0.06, 0.08, 0.12, 0.96)
			if cur >= max_r:
				border_c = Color(0.99, 0.78, 0.22)
				bg_c = Color(0.20, 0.15, 0.05, 0.98)
			elif can_learn:
				border_c = Color(0.24, 0.94, 0.48)
				bg_c = Color(0.07, 0.20, 0.12, 0.98)
			elif cur > 0:
				border_c = Color(0.88, 0.70, 0.26)
				bg_c = Color(0.11, 0.14, 0.20, 0.98)

			var node_x: float = 74.0 + float(col_idx) * 176.0
			var node_y: float = 16.0 + float(row_idx) * 89.0

			var btn: Button = Button.new()
			btn.position = Vector2(node_x, node_y)
			btn.size = Vector2(node_w, node_h)
			btn.pivot_offset = Vector2(node_w * 0.5, node_h * 0.5)
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_stylebox_override("normal", _make_slot_style(bg_c, Color(0.56, 0.43, 0.23) if cur == 0 else border_c, 3, 5))
			btn.add_theme_stylebox_override("hover", _make_slot_style(bg_c.lightened(0.12), border_c.lightened(0.18), 3, 5))
			btn.add_theme_stylebox_override("pressed", _make_slot_style(bg_c, border_c, 3, 5))
			btn.add_theme_stylebox_override("disabled", _make_slot_style(bg_c, Color(0.40, 0.36, 0.29), 3, 5))
			btn.pressed.connect(_on_learn_talent_pressed.bind(id, can_learn))
			btn.mouse_entered.connect(_show_talent_tooltip.bind(d, cur, can_learn, by_id))
			btn.mouse_exited.connect(_hide_item_tooltip)

			var icon_frame: Panel = Panel.new()
			icon_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon_frame.offset_left = 4
			icon_frame.offset_top = 4
			icon_frame.offset_right = -4
			icon_frame.offset_bottom = -4
			icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_frame.add_theme_stylebox_override(
				"panel",
				_make_slot_style(Color(0.018, 0.022, 0.034, 1.0), Color(0.62, 0.48, 0.25), 2, 3)
			)
			btn.add_child(icon_frame)

			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.texture = ItemIcons.get_talent_icon(id, b_col)
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon_rect.offset_left = 4
			icon_rect.offset_top = 4
			icon_rect.offset_right = -4
			icon_rect.offset_bottom = -4
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if cur == 0 and not can_learn:
				icon_rect.modulate = Color(0.27, 0.29, 0.35, 0.92)
			elif cur == 0 and can_learn:
				icon_rect.modulate = Color(0.86, 0.90, 0.84, 1.0)
			else:
				icon_rect.modulate = Color.WHITE
			icon_frame.add_child(icon_rect)

			if cur == 0 and not can_learn:
				var lock_shade: ColorRect = ColorRect.new()
				lock_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				lock_shade.offset_left = 4
				lock_shade.offset_top = 4
				lock_shade.offset_right = -4
				lock_shade.offset_bottom = -4
				lock_shade.color = Color(0.025, 0.03, 0.045, 0.32)
				lock_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
				icon_frame.add_child(lock_shade)

			var rank_bg: PanelContainer = PanelContainer.new()
			rank_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			rank_bg.offset_left = -32
			rank_bg.offset_top = -18
			rank_bg.offset_right = 2
			rank_bg.offset_bottom = 2
			rank_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rank_bg.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.04, 0.07, 0.96), border_c, 1, 4))
			btn.add_child(rank_bg)

			var rank_lbl: Label = Label.new()
			rank_lbl.text = "%d/%d" % [cur, max_r]
			rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rank_lbl.add_theme_font_size_override("font_size", 10)
			rank_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.35) if cur >= max_r else (Color(0.32, 0.96, 0.56) if can_learn else Color(0.86, 0.90, 0.94)))
			rank_bg.add_child(rank_lbl)

			canvas.add_child(btn)

			if id == flashed_id:
				var glow: ColorRect = ColorRect.new()
				glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				glow.color = Color(1.0, 0.86, 0.28, 0.85)
				glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
				btn.add_child(glow)
				btn.scale = Vector2(1.16, 1.16)
				var pop_tw: Tween = btn.create_tween()
				pop_tw.set_parallel(true)
				pop_tw.set_trans(Tween.TRANS_BACK)
				pop_tw.set_ease(Tween.EASE_OUT)
				pop_tw.tween_property(btn, "scale", Vector2.ONE, 0.32)
				pop_tw.tween_property(glow, "color:a", 0.0, 0.38)
				pop_tw.chain().tween_callback(glow.queue_free)

			var name_cap: Label = Label.new()
			name_cap.position = Vector2(node_x - 32.0, node_y + node_h + 2.0)
			name_cap.size = Vector2(node_w + 64.0, 18.0)
			name_cap.text = str(d["name"])
			name_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_cap.clip_text = true
			name_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_cap.add_theme_font_size_override("font_size", 10)
			name_cap.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
			name_cap.add_theme_constant_override("shadow_offset_x", 1)
			name_cap.add_theme_constant_override("shadow_offset_y", 1)
			name_cap.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44) if cur >= max_r else (Color(0.38, 0.96, 0.58) if can_learn else (Color(0.88, 0.92, 0.96) if cur > 0 else Color(0.62, 0.68, 0.76))))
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

	tooltip_title.text = "%s - Ранг %d/%d" % [str(d["name"]), cur, max_r]
	tooltip_title.add_theme_color_override("font_color", Color(0.99, 0.98, 0.94))
	tooltip_sub.text = "Пассивный талант · Треб. уровень: %d" % min_lvl

	var body_txt: String = str(d["desc"])
	var per_r: String = str(d.get("per_rank", ""))
	if cur > 0 and per_r != "":
		body_txt += "\n\nТекущий бонус (%d ур.): %s" % [cur, per_r]
	tooltip_stats.text = body_txt

	if tooltip_compare_sep != null and tooltip_compare != null:
		tooltip_compare_sep.visible = true
		tooltip_compare.visible = true
		if cur >= max_r:
			tooltip_compare.text = "Следующий ранг:\nМаксимальный ранг достигнут."
			tooltip_compare.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
		elif per_r != "":
			tooltip_compare.text = "Следующий ранг (%d/%d):\n%s" % [cur + 1, max_r, per_r]
			tooltip_compare.add_theme_color_override("font_color", Color(0.32, 0.94, 0.56))
		else:
			tooltip_compare.visible = false
			tooltip_compare_sep.visible = false

	var hint_lines: PackedStringArray = PackedStringArray()
	if req_id != "" and by_id.has(req_id):
		var p_def: Dictionary = by_id[req_id] as Dictionary
		hint_lines.append("Требуется: %s (%d ранг)" % [str(p_def["name"]), req_r])
	if cur >= max_r:
		hint_lines.append("Изучен максимальный ранг")
	elif can_learn:
		hint_lines.append("ЛКМ — изучить талант (+1 ранг)")
	else:
		hint_lines.append("Недоступно для изучения")
	tooltip_hint.text = "\n".join(hint_lines)
	tooltip_panel.visible = true

func _on_learn_talent_pressed(id: String, can_learn: bool) -> void:
	if can_learn:
		pending_talent_flash_id = id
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
	tp_col.add_child(_make_button("7. Плато Цитадели (Боссы)", Vector2(230, 34), Color(0.96, 0.62, 0.04), _on_teleport_pressed.bind(7)))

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
	inventory_panel.offset_left = -540
	inventory_panel.offset_right = 540
	inventory_panel.offset_top = -325
	inventory_panel.offset_bottom = 325
	inventory_panel.add_theme_stylebox_override("panel", _make_wow_frame_style(Color(0.76, 0.60, 0.24)))
	root.add_child(inventory_panel)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	inventory_panel.add_child(main_vbox)

	# WoW Portrait Medallion Header
	var header: HBoxContainer = _build_wow_window_header("necromancer", "Персонаж и Инвентарь", "Закрыть [C/B]", _toggle_inventory)
	main_vbox.add_child(header)

	# Body: Left Paperdoll + Right Backpack & Bags
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main_vbox.add_child(body)

	# Left Panel: WoW 3.3.5a Paperdoll (Left 5 + Center 3D Model + Stats + Bottom 2 + Right 5)
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(416, 0)
	left_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.05, 0.09, 0.96), Color(0.45, 0.38, 0.24), 2, 8))
	body.add_child(left_panel)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vbox)

	char_title_banner_label = Label.new()
	char_title_banner_label.text = "НЕКРОМАНТ - УРОВЕНЬ 1"
	char_title_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	char_title_banner_label.add_theme_font_size_override("font_size", 14)
	char_title_banner_label.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
	left_vbox.add_child(char_title_banner_label)

	var paperdoll_hbox: HBoxContainer = HBoxContainer.new()
	paperdoll_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paperdoll_hbox.add_theme_constant_override("separation", 6)
	left_vbox.add_child(paperdoll_hbox)

	paperdoll_left_col = VBoxContainer.new()
	paperdoll_left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_left_col.add_theme_constant_override("separation", 5)
	paperdoll_hbox.add_child(paperdoll_left_col)

	var center_col: VBoxContainer = VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_theme_constant_override("separation", 6)
	paperdoll_hbox.add_child(center_col)

	var vp_frame: PanelContainer = PanelContainer.new()
	vp_frame.custom_minimum_size = Vector2(236, 286)
	vp_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.04, 0.08), Color(0.42, 0.36, 0.24), 2, 8))
	center_col.add_child(vp_frame)

	var vp_container: SubViewportContainer = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.custom_minimum_size = Vector2(228, 278)
	vp_container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	vp_container.gui_input.connect(_on_paperdoll_vp_gui_input)
	vp_frame.add_child(vp_container)

	paperdoll_viewport = SubViewport.new()
	paperdoll_viewport.own_world_3d = true
	paperdoll_viewport.transparent_bg = false
	paperdoll_viewport.msaa_3d = Viewport.MSAA_DISABLED
	paperdoll_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp_container.add_child(paperdoll_viewport)
	_populate_paperdoll_scene(paperdoll_viewport)

	var vp_overlay: Control = Control.new()
	vp_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_frame.add_child(vp_overlay)

	var reset_rot_btn: Button = _make_button("↺", Vector2(24, 24), Color(0.76, 0.62, 0.28), func() -> void:
		if paperdoll_model != null:
			var tw: Tween = create_tween()
			tw.tween_property(paperdoll_model, "rotation:y", 0.0, 0.22)
	)
	reset_rot_btn.position = Vector2(5, 5)
	reset_rot_btn.tooltip_text = "Сбросить поворот"
	vp_overlay.add_child(reset_rot_btn)

	var drag_hint: Label = Label.new()
	drag_hint.text = "ЛКМ — вращать 360°"
	drag_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	drag_hint.offset_top = -17
	drag_hint.offset_bottom = -2
	drag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_hint.add_theme_font_size_override("font_size", 10)
	drag_hint.add_theme_color_override("font_color", Color(0.68, 0.76, 0.86, 0.85))
	vp_overlay.add_child(drag_hint)

	var stats_box: PanelContainer = PanelContainer.new()
	stats_box.custom_minimum_size = Vector2(236, 78)
	stats_box.add_theme_stylebox_override("panel", _make_slot_style(Color(0.06, 0.08, 0.12, 0.96), Color(0.32, 0.36, 0.44), 1, 6))
	center_col.add_child(stats_box)

	char_stats_label = Label.new()
	char_stats_label.text = "Характеристики"
	char_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	char_stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	char_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_stats_label.add_theme_font_size_override("font_size", 11)
	char_stats_label.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96))
	stats_box.add_child(char_stats_label)

	paperdoll_bottom_row = HBoxContainer.new()
	paperdoll_bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_bottom_row.add_theme_constant_override("separation", 14)
	center_col.add_child(paperdoll_bottom_row)

	paperdoll_right_col = VBoxContainer.new()
	paperdoll_right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	paperdoll_right_col.add_theme_constant_override("separation", 5)
	paperdoll_hbox.add_child(paperdoll_right_col)

	# Right Panel: WoW Backpack (8 Extra Bag Slots) + Bags Grid (30+ Slots) + Gold & Inspector
	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.04, 0.05, 0.09, 0.96), Color(0.45, 0.38, 0.24), 2, 8))
	body.add_child(right_panel)

	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 7)
	right_panel.add_child(right_vbox)

	# Backpack top strip (8 Extra Bag slots)
	var bag_header: HBoxContainer = HBoxContainer.new()
	bag_header.add_theme_constant_override("separation", 8)
	right_vbox.add_child(bag_header)

	var bag_lbl: Label = Label.new()
	bag_lbl.text = "Рюкзак · Дополнительные сумки (8 яч.)"
	bag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_lbl.add_theme_font_size_override("font_size", 13)
	bag_lbl.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
	bag_header.add_child(bag_lbl)

	inv_cap_label = Label.new()
	inv_cap_label.text = "0 / 30"
	inv_cap_label.add_theme_font_size_override("font_size", 12)
	inv_cap_label.add_theme_color_override("font_color", Color(0.18, 0.85, 0.76))
	bag_header.add_child(inv_cap_label)

	var bags_frame: PanelContainer = PanelContainer.new()
	bags_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.05, 0.07, 0.11, 0.94), Color(0.30, 0.34, 0.42), 1, 6))
	right_vbox.add_child(bags_frame)

	bag_row = GridContainer.new()
	bag_row.columns = 8
	bag_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_row.add_theme_constant_override("h_separation", 5)
	bag_row.add_theme_constant_override("v_separation", 5)
	bags_frame.add_child(bag_row)

	# Bags main grid header
	var sumki_hdr: HBoxContainer = HBoxContainer.new()
	sumki_hdr.add_theme_constant_override("separation", 8)
	right_vbox.add_child(sumki_hdr)

	var sumki_lbl: Label = Label.new()
	sumki_lbl.text = "Сумки (ПКМ — надеть / использовать)"
	sumki_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sumki_lbl.add_theme_font_size_override("font_size", 13)
	sumki_lbl.add_theme_color_override("font_color", Color(0.90, 0.84, 0.64))
	sumki_hdr.add_child(sumki_lbl)

	auto_loot_chk = CheckButton.new()
	auto_loot_chk.text = "Автолут"
	auto_loot_chk.focus_mode = Control.FOCUS_NONE
	auto_loot_chk.toggled.connect(func(pressed: bool) -> void:
		auto_loot_toggled.emit(pressed)
	)
	sumki_hdr.add_child(auto_loot_chk)
	sumki_hdr.add_child(_make_button("Сбор [G]", Vector2(84, 26), Color(0.28, 0.84, 0.50), func() -> void:
		loot_nearby_requested.emit()
	))
	sumki_hdr.add_child(_make_button("Лавка [P]", Vector2(84, 26), Color(0.98, 0.78, 0.24), _toggle_shop))

	var inv_panel_box: PanelContainer = PanelContainer.new()
	inv_panel_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel_box.add_theme_stylebox_override("panel", _make_slot_style(Color(0.03, 0.05, 0.08, 0.94), Color(0.32, 0.36, 0.44), 1, 6))
	right_vbox.add_child(inv_panel_box)

	var inv_scroll: ScrollContainer = ScrollContainer.new()
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel_box.add_child(inv_scroll)

	inv_grid = GridContainer.new()
	inv_grid.columns = 8
	inv_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_grid.add_theme_constant_override("h_separation", 6)
	inv_grid.add_theme_constant_override("v_separation", 6)
	inv_scroll.add_child(inv_grid)

	# Bottom Inspector + Gold footer
	var insp_panel: PanelContainer = PanelContainer.new()
	insp_panel.custom_minimum_size = Vector2(0, 96)
	insp_panel.add_theme_stylebox_override("panel", _make_slot_style(Color(0.06, 0.08, 0.13, 0.96), Color(0.45, 0.38, 0.24), 1, 6))
	right_vbox.add_child(insp_panel)

	var insp_hbox: HBoxContainer = HBoxContainer.new()
	insp_hbox.add_theme_constant_override("separation", 10)
	insp_panel.add_child(insp_hbox)

	var insp_info: VBoxContainer = VBoxContainer.new()
	insp_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_info.add_theme_constant_override("separation", 2)
	insp_hbox.add_child(insp_info)

	inspector_title = Label.new()
	inspector_title.text = "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть)"
	inspector_title.add_theme_font_size_override("font_size", 13)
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
	inspector_stats.add_theme_font_size_override("font_size", 11)
	inspector_stats.add_theme_color_override("font_color", Color(0.34, 0.88, 0.55))
	insp_info.add_child(inspector_stats)

	var insp_btns: VBoxContainer = VBoxContainer.new()
	insp_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	insp_btns.add_theme_constant_override("separation", 4)
	insp_hbox.add_child(insp_btns)

	inspector_equip_btn = _make_button("Надеть", Vector2(138, 25), Color(0.22, 0.74, 0.97), _on_inspector_equip_pressed)
	inspector_sell_btn = _make_button("Продать", Vector2(138, 25), Color(0.96, 0.72, 0.24), _on_inspector_sell_pressed)
	inspector_drop_btn = _make_button("Выбросить", Vector2(138, 23), Color(0.94, 0.30, 0.30), _on_inspector_drop_pressed)
	insp_btns.add_child(inspector_equip_btn)
	insp_btns.add_child(inspector_sell_btn)
	insp_btns.add_child(inspector_drop_btn)

	var gold_footer: HBoxContainer = HBoxContainer.new()
	gold_footer.alignment = BoxContainer.ALIGNMENT_END
	right_vbox.add_child(gold_footer)

	var gold_pill: PanelContainer = PanelContainer.new()
	gold_pill.add_theme_stylebox_override("panel", _make_slot_style(Color(0.06, 0.07, 0.11, 0.96), Color(0.76, 0.58, 0.22), 1, 5))
	gold_footer.add_child(gold_pill)

	inv_gold_label = Label.new()
	inv_gold_label.text = "25 зол."
	inv_gold_label.add_theme_font_size_override("font_size", 14)
	inv_gold_label.add_theme_color_override("font_color", Color(0.99, 0.84, 0.32))
	gold_pill.add_child(inv_gold_label)

	_refresh_inspector_panel()
	_set_modal_visible(inventory_panel, false, false)

func _on_paperdoll_vp_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			paperdoll_dragging = mb.pressed
	elif event is InputEventMouseMotion and paperdoll_dragging and paperdoll_model != null:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		paperdoll_model.rotation.y += mm.relative.x * 0.016

func _populate_paperdoll_scene(vp: SubViewport) -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.06, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 0.94)
	env.ambient_light_energy = 1.15
	we.environment = env
	vp.add_child(we)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 24.0, 0.0)
	key_light.light_energy = 1.50
	key_light.light_color = Color(0.96, 0.96, 1.0)
	key_light.shadow_enabled = false
	vp.add_child(key_light)

	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-16.0, -145.0, 0.0)
	rim_light.light_energy = 0.85
	rim_light.light_color = Color(0.24, 0.78, 0.98)
	rim_light.shadow_enabled = false
	vp.add_child(rim_light)

	paperdoll_equip_light = OmniLight3D.new()
	paperdoll_equip_light.position = Vector3(0.0, 1.35, 1.45)
	paperdoll_equip_light.light_color = Color(0.98, 0.84, 0.36)
	paperdoll_equip_light.light_energy = 0.0
	paperdoll_equip_light.omni_range = 4.5
	vp.add_child(paperdoll_equip_light)

	# Stone runic pedestal beneath the Necromancer
	var ped_mesh: MeshInstance3D = MeshInstance3D.new()
	var ped_cyl: CylinderMesh = CylinderMesh.new()
	ped_cyl.top_radius = 0.88
	ped_cyl.bottom_radius = 0.98
	ped_cyl.height = 0.18
	ped_cyl.radial_segments = 28
	ped_mesh.mesh = ped_cyl
	ped_mesh.position = Vector3(0.0, -0.09, 0.0)
	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.24, 0.27, 0.34)
	ped_mat.roughness = 0.78
	ped_mesh.material_override = ped_mat
	vp.add_child(ped_mesh)

	var rune_ring: MeshInstance3D = MeshInstance3D.new()
	var rune_torus: TorusMesh = TorusMesh.new()
	rune_torus.inner_radius = 0.80
	rune_torus.outer_radius = 0.88
	rune_torus.rings = 32
	rune_torus.ring_segments = 6
	rune_ring.mesh = rune_torus
	rune_ring.position = Vector3(0.0, 0.01, 0.0)
	rune_ring.scale = Vector3(1.0, 0.16, 1.0)
	var rune_mat: StandardMaterial3D = StandardMaterial3D.new()
	rune_mat.albedo_color = Color(0.22, 0.78, 0.98, 0.88)
	rune_mat.emission_enabled = true
	rune_mat.emission = Color(0.20, 0.76, 0.98)
	rune_mat.emission_energy_multiplier = 1.6
	rune_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune_ring.material_override = rune_mat
	vp.add_child(rune_ring)

	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.18, 2.95)
	cam.fov = 38.0
	vp.add_child(cam)
	cam.look_at(Vector3(0.0, 0.94, 0.0), Vector3.UP)

	paperdoll_model = Node3D.new()
	vp.add_child(paperdoll_model)

	var packed: PackedScene = load(NECROMANCER_GLTF_PATH) as PackedScene
	if packed != null:
		var inst: Node3D = packed.instantiate() as Node3D
		if inst != null:
			paperdoll_model.add_child(inst)
			_normalize_paperdoll_model(inst, 1.92)
			paperdoll_anim_player = _find_anim_player_recursive(inst)
		if paperdoll_anim_player != null:
			if paperdoll_anim_player.has_animation("Idle_Weapon"):
				paperdoll_idle_clip = "Idle_Weapon"
			elif paperdoll_anim_player.has_animation("Idle"):
				paperdoll_idle_clip = "Idle"
			elif paperdoll_anim_player.get_animation_list().size() > 0:
				paperdoll_idle_clip = paperdoll_anim_player.get_animation_list()[0]

			if paperdoll_anim_player.has_animation("Spell1"):
				paperdoll_react_clip = "Spell1"
			elif paperdoll_anim_player.has_animation("Staff_Attack"):
				paperdoll_react_clip = "Staff_Attack"

			if paperdoll_idle_clip != "":
				var a_res: Animation = paperdoll_anim_player.get_animation(paperdoll_idle_clip)
				if a_res != null:
					a_res.loop_mode = Animation.LOOP_LINEAR
				paperdoll_anim_player.play(paperdoll_idle_clip)
			if paperdoll_react_clip != "":
				var r_res: Animation = paperdoll_anim_player.get_animation(paperdoll_react_clip)
				if r_res != null:
					r_res.loop_mode = Animation.LOOP_NONE

func _trigger_paperdoll_equip_reaction() -> void:
	if inventory_panel == null or not inventory_panel.visible:
		return
	paperdoll_react_token += 1
	var token: int = paperdoll_react_token
	if paperdoll_equip_light != null:
		paperdoll_equip_light.light_energy = 3.6
		var l_tw: Tween = create_tween()
		l_tw.tween_property(paperdoll_equip_light, "light_energy", 0.0, 0.45)
	if paperdoll_anim_player != null and paperdoll_react_clip != "":
		paperdoll_anim_player.play(paperdoll_react_clip, 0.12)
		var timer: SceneTreeTimer = get_tree().create_timer(0.82)
		timer.timeout.connect(func() -> void:
			if token == paperdoll_react_token and is_instance_valid(paperdoll_anim_player) and paperdoll_idle_clip != "":
				paperdoll_anim_player.play(paperdoll_idle_clip, 0.20)
		)

func _flash_slot_button(btn: Control, flash_col: Color = Color(1.55, 1.42, 0.85)) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	btn.modulate = flash_col
	var tw: Tween = btn.create_tween()
	tw.tween_property(btn, "modulate", Color.WHITE, 0.25)

func _normalize_paperdoll_model(root_node: Node3D, target_h: float) -> void:
	var found: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	var min_y: float = 999999.0
	var max_y: float = -999999.0
	for child_node in found:
		var mi: MeshInstance3D = child_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf: Transform3D = _relative_transform_3d(root_node, mi)
		var aabb: AABB = mi.get_aabb()
		for corner_idx: int in range(8):
			var c: Vector3 = xf * aabb.get_endpoint(corner_idx)
			min_y = minf(min_y, c.y)
			max_y = maxf(max_y, c.y)
	if max_y > min_y:
		var raw_h: float = maxf(0.1, max_y - min_y)
		var sc: float = target_h / raw_h
		root_node.scale = Vector3.ONE * sc
		root_node.position = Vector3(0.0, -min_y * sc, 0.0)

func _relative_transform_3d(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _find_anim_player_recursive(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for ch in root.get_children():
		var res: AnimationPlayer = _find_anim_player_recursive(ch)
		if res != null:
			return res
	return null

func _compute_inventory_signature() -> String:
	var p_lvl: int = int(current_state.get("level", 1))
	var gold: int = int(current_state.get("gold", 0))
	var al: bool = bool(current_state.get("auto_loot", false))
	var cap: int = int(current_state.get("inv_capacity", 30))
	var hp_m: int = roundi(float(current_state.get("max_hp", 280.0)))
	var mp_m: int = roundi(float(current_state.get("max_mana", 140.0)))
	var army_c: int = int(current_state.get("army_cap", 1))
	var st: Dictionary = current_state.get("stats", {}) as Dictionary
	var parts: PackedStringArray = PackedStringArray([
		str(p_lvl), str(gold), str(al), str(cap), str(hp_m), str(mp_m), str(army_c),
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

func _build_paperdoll_slot_button(slot_id: String, eq: Dictionary) -> Control:
	var item_raw: Variant = eq.get(slot_id, null)
	var slot_title: String = LootSystem.get_slot_label(slot_id)

	var wrap: VBoxContainer = VBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 1)

	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(52, 52)
	btn.focus_mode = Control.FOCUS_NONE
	wrap.add_child(btn)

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
		btn.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.16), border_c.lightened(0.24), 2, 6))
		btn.add_theme_stylebox_override("pressed", _make_slot_style(r_bg, border_c, 2, 6))
		btn.pressed.connect(_select_equip_slot.bind(slot_id))
		btn.gui_input.connect(_on_equip_slot_gui_input.bind(slot_id, btn))
		btn.mouse_entered.connect(_show_item_tooltip.bind(item, "equip"))
		btn.mouse_exited.connect(_hide_item_tooltip)
	else:
		icon_rect.texture = ItemIcons.get_item_icon(slot_id, Color(0.32, 0.36, 0.44))
		icon_rect.modulate = Color(0.48, 0.52, 0.60, 0.35)
		btn.add_child(icon_rect)
		btn.tooltip_text = "%s (пусто)" % slot_title
		btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.90), Color(0.26, 0.30, 0.38), 2, 6))
		btn.add_theme_stylebox_override("hover", _make_slot_style(Color(0.08, 0.10, 0.16, 0.96), Color(0.42, 0.48, 0.58), 2, 6))

	var tag_lbl: Label = Label.new()
	tag_lbl.text = slot_title
	tag_lbl.custom_minimum_size = Vector2(62, 13)
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.clip_text = true
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_size_override("font_size", 9)
	tag_lbl.add_theme_color_override("font_color", Color(0.84, 0.80, 0.66) if (item_raw is Dictionary) else Color(0.55, 0.60, 0.68))
	wrap.add_child(tag_lbl)

	return wrap

func _rebuild_inventory_ui(allow_equip_react: bool = false) -> void:
	if inventory_panel == null or paperdoll_left_col == null or bag_row == null or inv_grid == null:
		return
	last_inventory_sig = _compute_inventory_signature()
	_hide_item_tooltip()

	var p_lvl: int = int(current_state.get("level", 1))
	var gold: int = int(current_state.get("gold", 0))
	var auto_l: bool = bool(current_state.get("auto_loot", false))
	var cap: int = int(current_state.get("inv_capacity", 30))
	var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
	var bags_raw: Variant = current_state.get("bag_slots", [])
	var bags: Array = bags_raw as Array if bags_raw is Array else []
	var inv_raw: Variant = current_state.get("inventory", [])
	var inv: Array = inv_raw as Array if inv_raw is Array else []

	if char_title_banner_label != null:
		char_title_banner_label.text = "НЕКРОМАНТ - УРОВЕНЬ %d" % p_lvl
	inv_gold_label.text = "%d зол." % gold
	auto_loot_chk.set_pressed_no_signal(auto_l)

	# Detect newly equipped gear to trigger 3D character equip reaction animation
	var eq_changed: bool = false
	for slot_id: String in LootSystem.EQUIP_SLOTS:
		var item_raw: Variant = eq.get(slot_id, null)
		var cur_uid: String = str((item_raw as Dictionary).get("uid", "")) if (item_raw is Dictionary) else ""
		if allow_equip_react and last_equipped_uids.has(slot_id) and str(last_equipped_uids[slot_id]) != cur_uid and cur_uid != "":
			eq_changed = true
		last_equipped_uids[slot_id] = cur_uid
	if eq_changed:
		_trigger_paperdoll_equip_reaction()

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
		"Интеллект: %d    ·    Выносливость: %d\nСила закл.: %d    ·    Броня: %d\nКрит: %d%%    ·    ОЗ: %d  ·  Мана: %d\nМакс. армия: %d (вещи: +%d)" % [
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
		b_btn.custom_minimum_size = Vector2(54, 48)
		b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_btn.focus_mode = Control.FOCUS_NONE
		if bag_raw is Dictionary:
			var bag_item: Dictionary = bag_raw as Dictionary
			var r_col: Color = LootSystem.get_rarity_color(str(bag_item.get("rarity", "epic")))
			var r_bg: Color = LootSystem.get_rarity_bg(str(bag_item.get("rarity", "epic")))

			var b_icon: TextureRect = TextureRect.new()
			b_icon.texture = ItemIcons.get_item_icon("bag", r_col)
			b_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			b_icon.offset_left = 6
			b_icon.offset_top = 4
			b_icon.offset_right = -6
			b_icon.offset_bottom = -8
			b_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			b_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			b_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b_btn.add_child(b_icon)

			var b_cap: Label = Label.new()
			b_cap.text = "+%d" % int(bag_item.get("bag_capacity", 12))
			b_cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			b_cap.offset_left = -30
			b_cap.offset_top = -17
			b_cap.offset_right = -3
			b_cap.offset_bottom = -1
			b_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b_cap.add_theme_font_size_override("font_size", 10)
			b_cap.add_theme_color_override("font_color", r_col)
			b_btn.add_child(b_cap)

			b_btn.add_theme_stylebox_override("normal", _make_slot_style(r_bg, r_col, 2, 5))
			b_btn.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.14), r_col.lightened(0.2), 2, 5))
			b_btn.pressed.connect(_select_bag_slot.bind(i))
			b_btn.gui_input.connect(_on_bag_slot_gui_input.bind(i, b_btn))
			b_btn.mouse_entered.connect(_show_item_tooltip.bind(bag_item, "bag"))
			b_btn.mouse_exited.connect(_hide_item_tooltip)
		else:
			var empty_bag_icon: TextureRect = TextureRect.new()
			empty_bag_icon.texture = ItemIcons.get_item_icon("bag", Color(0.32, 0.36, 0.44))
			empty_bag_icon.modulate = Color(0.45, 0.48, 0.54, 0.25)
			empty_bag_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			empty_bag_icon.offset_left = 8
			empty_bag_icon.offset_top = 6
			empty_bag_icon.offset_right = -8
			empty_bag_icon.offset_bottom = -6
			empty_bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			empty_bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			empty_bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b_btn.add_child(empty_bag_icon)
			b_btn.tooltip_text = "Слот сумки %d (выпадает с боссов: 0.5%%)" % (i + 1)
			b_btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.88), Color(0.24, 0.28, 0.34), 1, 5))
			b_btn.add_theme_stylebox_override("hover", _make_slot_style(Color(0.08, 0.10, 0.15, 0.94), Color(0.36, 0.42, 0.50), 1, 5))
		bag_row.add_child(b_btn)

	# Inventory Grid (30 + extra bags) with square WoW icons
	for ch in inv_grid.get_children():
		ch.queue_free()
	for i: int in range(cap):
		var item_raw: Variant = inv[i] if i < inv.size() else null
		var cell: Button = Button.new()
		cell.custom_minimum_size = Vector2(56, 54)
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
			icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon_rect.offset_left = 5
			icon_rect.offset_top = 4
			icon_rect.offset_right = -5
			icon_rect.offset_bottom = -4
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(icon_rect)

			var badge_txt: String = ""
			var badge_col: Color = Color(0.96, 0.94, 0.88)
			if kind == "consumable":
				badge_txt = "%d" % int(item.get("count", 1))
			elif kind == "bag":
				badge_txt = "+%d" % int(item.get("bag_capacity", 12))
				badge_col = r_col
			else:
				var upg: int = int(item.get("upgrade_level", 0))
				var slot_id: String = str(item.get("slot", ""))
				var cur_eq: Variant = eq.get(slot_id, null)
				if LootSystem.get_item_score(item) > LootSystem.get_item_score(cur_eq):
					var up_lbl: Label = Label.new()
					up_lbl.text = "▲"
					up_lbl.position = Vector2(4, 2)
					up_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					up_lbl.add_theme_font_size_override("font_size", 10)
					up_lbl.add_theme_color_override("font_color", Color(0.28, 0.96, 0.52))
					cell.add_child(up_lbl)
				if upg > 0:
					badge_txt = "+%d" % upg
					badge_col = Color(0.99, 0.85, 0.32)

			if badge_txt != "":
				var b_lbl: Label = Label.new()
				b_lbl.text = badge_txt
				b_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				b_lbl.offset_left = -28
				b_lbl.offset_right = -4
				b_lbl.offset_top = -17
				b_lbl.offset_bottom = -2
				b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b_lbl.add_theme_font_size_override("font_size", 11)
				b_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
				b_lbl.add_theme_constant_override("shadow_offset_x", 1)
				b_lbl.add_theme_constant_override("shadow_offset_y", 1)
				b_lbl.add_theme_color_override("font_color", badge_col)
				cell.add_child(b_lbl)

			cell.add_theme_stylebox_override("normal", _make_slot_style(r_bg, border_c, 2, 5))
			cell.add_theme_stylebox_override("hover", _make_slot_style(r_bg.lightened(0.16), border_c.lightened(0.22), 2, 5))
			cell.add_theme_stylebox_override("pressed", _make_slot_style(r_bg, border_c, 2, 5))
			cell.pressed.connect(_select_inv_slot.bind(i))
			cell.gui_input.connect(_on_inv_slot_gui_input.bind(i, cell))
			cell.mouse_entered.connect(_show_item_tooltip.bind(item, "inv"))
			cell.mouse_exited.connect(_hide_item_tooltip)
		else:
			cell.add_theme_stylebox_override("normal", _make_slot_style(Color(0.05, 0.07, 0.11, 0.84), Color(0.20, 0.24, 0.30), 1, 5))
			cell.add_theme_stylebox_override("hover", _make_slot_style(Color(0.08, 0.10, 0.15, 0.90), Color(0.32, 0.38, 0.46), 1, 5))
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

func _on_inv_slot_gui_input(event: InputEvent, idx: int, btn: Button) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_flash_slot_button(btn, Color(1.65, 1.48, 0.78))
			equip_or_use_item_requested.emit(idx)

func _on_equip_slot_gui_input(event: InputEvent, slot_id: String, btn: Button) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_flash_slot_button(btn, Color(1.45, 1.45, 1.65))
			unequip_gear_requested.emit(slot_id)

func _on_bag_slot_gui_input(event: InputEvent, bag_idx: int, btn: Button) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_flash_slot_button(btn, Color(1.45, 1.45, 1.65))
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
# Item Tooltip (with Stat Comparison)
# ==============================================================================
func _build_item_tooltip(root: Control) -> void:
	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_panel.custom_minimum_size = Vector2(280, 0)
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

	tooltip_compare_sep = ColorRect.new()
	tooltip_compare_sep.custom_minimum_size = Vector2(0, 1)
	tooltip_compare_sep.color = Color(0.36, 0.42, 0.52, 0.55)
	tooltip_compare_sep.visible = false
	tooltip_compare_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(tooltip_compare_sep)

	tooltip_compare = Label.new()
	tooltip_compare.visible = false
	tooltip_compare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_compare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tooltip_compare.add_theme_font_size_override("font_size", 11)
	vbox.add_child(tooltip_compare)

	tooltip_hint = Label.new()
	tooltip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_hint.add_theme_font_size_override("font_size", 10)
	tooltip_hint.add_theme_color_override("font_color", Color(0.95, 0.82, 0.40))
	vbox.add_child(tooltip_hint)

func _build_stat_comparison_text(new_item: Dictionary, eq_item_raw: Variant) -> Dictionary:
	var new_st: Dictionary = new_item.get("stats", {}) as Dictionary
	var eq_st: Dictionary = (eq_item_raw as Dictionary).get("stats", {}) as Dictionary if (eq_item_raw is Dictionary) else {}
	var stat_defs: Array = [
		{"key": "intellect", "label": "Интеллект"},
		{"key": "stamina", "label": "Выносливость"},
		{"key": "spell_power", "label": "Сила магии"},
		{"key": "armor", "label": "Броня"},
		{"key": "max_minions", "label": "Макс. миньонов"}
	]
	var lines: PackedStringArray = PackedStringArray()
	if eq_item_raw is Dictionary:
		lines.append("При замене (%s):" % str((eq_item_raw as Dictionary).get("name", "надето")))
	else:
		lines.append("Слот пуст — при надевании:")

	for sd_raw in stat_defs:
		var sd: Dictionary = sd_raw as Dictionary
		var k: String = str(sd["key"])
		var diff: int = int(new_st.get(k, 0)) - int(eq_st.get(k, 0))
		if diff > 0:
			lines.append("  +%d %s" % [diff, str(sd["label"])])
		elif diff < 0:
			lines.append("  %d %s" % [diff, str(sd["label"])])

	var delta_sc: float = LootSystem.get_item_score(new_item) - LootSystem.get_item_score(eq_item_raw)
	var col: Color = Color(0.32, 0.94, 0.56) if delta_sc > 0.5 else (Color(0.96, 0.42, 0.42) if delta_sc < -0.5 else Color(0.76, 0.82, 0.90))
	if lines.size() == 1:
		lines.append("  Характеристики идентичны")
	return {"text": "\n".join(lines), "color": col}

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

	if tooltip_compare_sep != null and tooltip_compare != null:
		if (source_kind == "inv" or source_kind == "shop") and kind == "equipment":
			var eq: Dictionary = current_state.get("equipped", {}) as Dictionary
			var cur_raw: Variant = eq.get(str(item.get("slot", "")), null)
			var cmp: Dictionary = _build_stat_comparison_text(item, cur_raw)
			tooltip_compare_sep.visible = true
			tooltip_compare.visible = true
			tooltip_compare.text = str(cmp["text"])
			tooltip_compare.add_theme_color_override("font_color", cmp["color"] as Color)
		else:
			tooltip_compare_sep.visible = false
			tooltip_compare.visible = false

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
	settings_panel.offset_top = -295
	settings_panel.offset_bottom = 295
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

	# Tab 1: Graphics and performance.
	var gfx_tab: ScrollContainer = ScrollContainer.new()
	gfx_tab.name = "Графика"
	gfx_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(gfx_tab)
	var gfx_content: VBoxContainer = VBoxContainer.new()
	gfx_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_content.add_theme_constant_override("separation", 10)
	gfx_tab.add_child(gfx_content)

	var resolution_row: HBoxContainer = HBoxContainer.new()
	resolution_row.add_theme_constant_override("separation", 10)
	gfx_content.add_child(resolution_row)
	var resolution_label: Label = Label.new()
	resolution_label.text = "Разрешение окна:"
	resolution_label.custom_minimum_size = Vector2(190, 0)
	resolution_row.add_child(resolution_label)
	resolution_opt = OptionButton.new()
	resolution_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resolution_opt.focus_mode = Control.FOCUS_NONE
	resolution_opt.add_item("1920 × 1080 (Full HD)", 0)
	resolution_opt.add_item("1600 × 900", 1)
	resolution_opt.add_item("1366 × 768 (ноутбук)", 2)
	resolution_opt.add_item("1280 × 720", 3)
	resolution_opt.select(current_resolution_index)
	resolution_opt.item_selected.connect(_on_display_resolution_selected)
	resolution_row.add_child(resolution_opt)

	var display_mode_row: HBoxContainer = HBoxContainer.new()
	display_mode_row.add_theme_constant_override("separation", 10)
	gfx_content.add_child(display_mode_row)
	var display_mode_label: Label = Label.new()
	display_mode_label.text = "Режим экрана:"
	display_mode_label.custom_minimum_size = Vector2(190, 0)
	display_mode_row.add_child(display_mode_label)
	display_mode_opt = OptionButton.new()
	display_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display_mode_opt.focus_mode = Control.FOCUS_NONE
	display_mode_opt.add_item("Оконный", 0)
	display_mode_opt.add_item("Полноэкранный без рамки", 1)
	display_mode_opt.select(1 if current_borderless_fullscreen else 0)
	display_mode_opt.item_selected.connect(_on_display_mode_selected)
	display_mode_row.add_child(display_mode_opt)

	var preset_lbl: Label = Label.new()
	preset_lbl.text = "Пресет качества:"
	preset_lbl.add_theme_font_size_override("font_size", 13)
	gfx_content.add_child(preset_lbl)
	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	gfx_content.add_child(preset_row)
	preset_row.add_child(_make_button("Низкое", Vector2(100, 32), Color(0.28, 0.84, 0.50), _apply_graphics_preset.bind("low")))
	preset_row.add_child(_make_button("Среднее", Vector2(100, 32), Color(0.22, 0.74, 0.97), _apply_graphics_preset.bind("medium")))
	preset_row.add_child(_make_button("Высокое", Vector2(100, 32), Color(0.96, 0.62, 0.04), _apply_graphics_preset.bind("high")))

	var render_scale_row: HBoxContainer = HBoxContainer.new()
	render_scale_row.add_theme_constant_override("separation", 10)
	gfx_content.add_child(render_scale_row)
	var render_scale_label: Label = Label.new()
	render_scale_label.text = "Масштаб 3D-рендера:"
	render_scale_label.custom_minimum_size = Vector2(190, 0)
	render_scale_row.add_child(render_scale_label)
	render_scale_slider = HSlider.new()
	render_scale_slider.min_value = 0.50
	render_scale_slider.max_value = 1.0
	render_scale_slider.step = 0.05
	render_scale_slider.value = current_render_scale
	render_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_scale_slider.value_changed.connect(_on_render_scale_changed)
	render_scale_row.add_child(render_scale_slider)
	render_scale_val_label = Label.new()
	render_scale_val_label.text = "%d%%" % roundi(current_render_scale * 100.0)
	render_scale_val_label.custom_minimum_size = Vector2(48, 0)
	render_scale_row.add_child(render_scale_val_label)

	var dist_row: HBoxContainer = HBoxContainer.new()
	dist_row.add_theme_constant_override("separation", 10)
	gfx_content.add_child(dist_row)
	var dist_lbl: Label = Label.new()
	dist_lbl.text = "Дальность прорисовки:"
	dist_lbl.custom_minimum_size = Vector2(190, 0)
	dist_row.add_child(dist_lbl)
	render_dist_slider = HSlider.new()
	render_dist_slider.min_value = 25.0
	render_dist_slider.max_value = 45.0
	render_dist_slider.step = 10.0
	render_dist_slider.value = current_render_dist
	render_dist_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_dist_slider.value_changed.connect(_on_render_dist_changed)
	dist_row.add_child(render_dist_slider)
	render_dist_val_label = Label.new()
	render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	render_dist_val_label.custom_minimum_size = Vector2(48, 0)
	dist_row.add_child(render_dist_val_label)

	spell_effects_chk = CheckButton.new()
	spell_effects_chk.text = "Спецэффекты и частицы заклинаний"
	spell_effects_chk.button_pressed = current_spell_effects_enabled
	spell_effects_chk.focus_mode = Control.FOCUS_NONE
	spell_effects_chk.toggled.connect(_on_spell_effects_toggled)
	gfx_content.add_child(spell_effects_chk)

	fog_chk = CheckButton.new()
	fog_chk.text = "Атмосферный туман"
	fog_chk.button_pressed = current_fog_enabled
	fog_chk.focus_mode = Control.FOCUS_NONE
	fog_chk.toggled.connect(_on_fog_toggled)
	gfx_content.add_child(fog_chk)

	vegetation_chk = CheckButton.new()
	vegetation_chk.text = "Трава и мелкая растительность"
	vegetation_chk.button_pressed = current_small_vegetation_enabled
	vegetation_chk.focus_mode = Control.FOCUS_NONE
	vegetation_chk.toggled.connect(_on_vegetation_toggled)
	gfx_content.add_child(vegetation_chk)

	shadows_chk = CheckButton.new()
	shadows_chk.text = "Динамические тени"
	shadows_chk.button_pressed = current_shadows_on
	shadows_chk.focus_mode = Control.FOCUS_NONE
	shadows_chk.toggled.connect(_on_shadows_toggled)
	gfx_content.add_child(shadows_chk)

	var fps_row: HBoxContainer = HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", 10)
	gfx_content.add_child(fps_row)
	var fps_lbl: Label = Label.new()
	fps_lbl.text = "Ограничение FPS:"
	fps_lbl.custom_minimum_size = Vector2(190, 0)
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

	# Tab 2: Sound.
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

	# Tab 3: Key bindings.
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
	vbox.add_child(_make_button("Применить и сохранить", Vector2(220, 34), Color(0.22, 0.74, 0.97), _apply_settings_now))
	_set_modal_visible(settings_panel, false)

func _apply_settings_now() -> void:
	if updating_settings_ui:
		return
	display_settings_changed.emit(current_resolution_index, current_borderless_fullscreen)
	graphics_settings_changed.emit(current_gfx_preset, current_render_dist, current_shadows_on, current_fps_limit)
	_emit_performance_settings()
	audio_settings_changed.emit(current_music_vol, current_sfx_vol, current_muted)
	show_toast("Настройки применены и сохранены")

func set_display_settings(resolution_index: int, borderless_fullscreen: bool) -> void:
	current_resolution_index = clampi(resolution_index, 0, 3)
	current_borderless_fullscreen = borderless_fullscreen
	updating_settings_ui = true
	if resolution_opt != null:
		for idx: int in range(resolution_opt.item_count):
			if resolution_opt.get_item_id(idx) == current_resolution_index:
				resolution_opt.select(idx)
				break
	if display_mode_opt != null:
		for idx: int in range(display_mode_opt.item_count):
			if display_mode_opt.get_item_id(idx) == (1 if current_borderless_fullscreen else 0):
				display_mode_opt.select(idx)
				break
	updating_settings_ui = false

func set_audio_settings(music_vol: float, sfx_vol: float, is_muted: bool) -> void:
	current_music_vol = clampf(music_vol, 0.0, 1.0)
	current_sfx_vol = clampf(sfx_vol, 0.0, 1.0)
	current_muted = is_muted
	updating_settings_ui = true
	if music_slider != null:
		music_slider.value = current_music_vol
	if music_val_label != null:
		music_val_label.text = "%d%%" % roundi(current_music_vol * 100.0)
	if sfx_slider != null:
		sfx_slider.value = current_sfx_vol
	if sfx_val_label != null:
		sfx_val_label.text = "%d%%" % roundi(current_sfx_vol * 100.0)
	if mute_chk != null:
		mute_chk.button_pressed = current_muted
	updating_settings_ui = false

func _on_display_resolution_selected(idx: int) -> void:
	if resolution_opt == null:
		return
	current_resolution_index = clampi(resolution_opt.get_item_id(idx), 0, 3)

func _on_display_mode_selected(idx: int) -> void:
	if display_mode_opt == null:
		return
	current_borderless_fullscreen = display_mode_opt.get_item_id(idx) == 1

func _apply_graphics_preset(preset: String) -> void:
	current_gfx_preset = preset
	if preset == "low":
		current_render_dist = 25.0
		current_render_scale = 0.50
		current_spell_effects_enabled = false
		current_fog_enabled = false
		current_small_vegetation_enabled = false
		current_shadows_on = false
		current_fps_limit = 30
	elif preset == "high":
		current_render_dist = 45.0
		current_render_scale = 1.0
		current_spell_effects_enabled = true
		current_fog_enabled = true
		current_small_vegetation_enabled = true
		current_shadows_on = true
		current_fps_limit = 120
	else:
		current_render_dist = 35.0
		current_render_scale = 0.70
		current_spell_effects_enabled = true
		current_fog_enabled = true
		current_small_vegetation_enabled = true
		current_shadows_on = false
		current_fps_limit = 60

	updating_settings_ui = true
	render_dist_slider.value = current_render_dist
	render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	render_scale_slider.value = current_render_scale
	render_scale_val_label.text = "%d%%" % roundi(current_render_scale * 100.0)
	spell_effects_chk.button_pressed = current_spell_effects_enabled
	fog_chk.button_pressed = current_fog_enabled
	vegetation_chk.button_pressed = current_small_vegetation_enabled
	shadows_chk.button_pressed = current_shadows_on
	for idx: int in range(fps_opt.item_count):
		if fps_opt.get_item_id(idx) == current_fps_limit:
			fps_opt.selected = idx
			break
	updating_settings_ui = false

func set_performance_settings(render_scale: float, spell_effects_enabled: bool, fog_enabled: bool, small_vegetation_enabled: bool, render_distance: float) -> void:
	current_render_scale = clampf(render_scale, 0.50, 1.0)
	current_spell_effects_enabled = spell_effects_enabled
	current_fog_enabled = fog_enabled
	current_small_vegetation_enabled = small_vegetation_enabled
	current_render_dist = clampf(render_distance, 25.0, 45.0)
	updating_settings_ui = true
	if render_scale_slider != null:
		render_scale_slider.value = current_render_scale
	if render_scale_val_label != null:
		render_scale_val_label.text = "%d%%" % roundi(current_render_scale * 100.0)
	if render_dist_slider != null:
		render_dist_slider.value = current_render_dist
	if render_dist_val_label != null:
		render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	if spell_effects_chk != null:
		spell_effects_chk.button_pressed = current_spell_effects_enabled
	if fog_chk != null:
		fog_chk.button_pressed = current_fog_enabled
	if vegetation_chk != null:
		vegetation_chk.button_pressed = current_small_vegetation_enabled
	updating_settings_ui = false


func _emit_performance_settings() -> void:
	performance_settings_changed.emit(current_render_scale, current_spell_effects_enabled, current_fog_enabled, current_small_vegetation_enabled, current_render_dist)


func _on_render_scale_changed(val: float) -> void:
	current_render_scale = clampf(val, 0.50, 1.0)
	if render_scale_val_label != null:
		render_scale_val_label.text = "%d%%" % roundi(current_render_scale * 100.0)
	if not updating_settings_ui:
		current_gfx_preset = "custom"


func _on_spell_effects_toggled(pressed: bool) -> void:
	current_spell_effects_enabled = pressed
	if not updating_settings_ui:
		current_gfx_preset = "custom"


func _on_fog_toggled(pressed: bool) -> void:
	current_fog_enabled = pressed
	if not updating_settings_ui:
		current_gfx_preset = "custom"


func _on_vegetation_toggled(pressed: bool) -> void:
	current_small_vegetation_enabled = pressed
	if not updating_settings_ui:
		current_gfx_preset = "custom"


func _on_render_dist_changed(val: float) -> void:
	current_render_dist = clampf(val, 25.0, 45.0)
	if render_dist_val_label != null:
		render_dist_val_label.text = "%d м" % roundi(current_render_dist)
	if not updating_settings_ui:
		current_gfx_preset = "custom"
		_emit_performance_settings()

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
	var max_lvl: int = int(state.get("max_level", 30))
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

	if z_name != "" and z_name != last_logged_zone:
		if last_logged_zone != "":
			add_log_line("[Система] Вы вошли в зону: %s" % z_name, "zone")
		last_logged_zone = z_name

	var bars_sig: String = "%d/%d|%d/%d|%d/%d|%d/%d|%d|%d|%d/%d|%d,%d,%d,%d|%d,%d,%d,%d,%d|%s|%d:%d" % [
		roundi(hp_val), roundi(max_hp_val),
		roundi(mana_val), roundi(max_mana_val),
		xp_val, xp_next, lvl, max_lvl, kills, gold, army_cnt, army_cap,
		int(caps.get("minion", 1)), int(caps.get("tank", 0)), int(caps.get("mage", 0)), int(caps.get("crossbow", 0)),
		int(stats_d.get("intellect", 10)), int(stats_d.get("stamina", 12)),
		roundi(float(stats_d.get("spell_power", 40.0))), int(stats_d.get("armor", 0)), int(stats_d.get("crit_pct", 5)),
		z_name, roundi(b_pow), roundi(b_arm)
	]

	if bars_sig != last_bars_sig:
		last_bars_sig = bars_sig
		hp_bar.max_value = max_hp_val
		hp_bar.value = hp_val
		hp_text.text = "%d / %d" % [roundi(hp_val), roundi(max_hp_val)]

		mana_bar.max_value = max_mana_val
		mana_bar.value = mana_val
		mana_text.text = "%d / %d" % [roundi(mana_val), roundi(max_mana_val)]

		if lvl >= max_lvl:
			xp_bar.max_value = 1.0
			xp_bar.value = 1.0
			xp_text.text = "Уровень %d (Макс.)" % max_lvl
		else:
			xp_bar.max_value = float(maxi(1, xp_next))
			xp_bar.value = float(xp_val)
			xp_text.text = "Опыт: %d / %d" % [xp_val, xp_next]

		if level_badge_label != null:
			level_badge_label.text = "%d" % lvl
		level_label.text = "Некромант ★" if lvl >= max_lvl else "Некромант · Убито: %d" % kills
		gold_label.text = "%d золотых" % gold
		army_label.text = "Армия тьмы: %d/%d (макс. 18)" % [army_cnt, army_cap]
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
		zone_label.text = z_name.to_upper()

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

	# Target enemy unit frame
	var tgt_raw: Variant = state.get("target", null)
	if tgt_raw is Dictionary:
		var tgt: Dictionary = tgt_raw as Dictionary
		var t_name: String = str(tgt.get("name", "Враг"))
		var t_lvl: int = int(tgt.get("level", 1))
		var t_hp: float = maxf(0.0, float(tgt.get("hp", 0.0)))
		var t_max: float = maxf(1.0, float(tgt.get("max_hp", 1.0)))
		var t_tier: String = str(tgt.get("tier", "medium"))
		var t_sig: String = "%s|%d|%d/%d|%s" % [t_name, t_lvl, roundi(t_hp), roundi(t_max), t_tier]
		if t_sig != last_target_sig or not target_panel.visible:
			last_target_sig = t_sig
			target_panel.visible = true
			target_name_label.text = t_name
			target_hp_bar.max_value = t_max
			target_hp_bar.value = t_hp
			target_hp_text.text = "%d / %d" % [roundi(t_hp), roundi(t_max)]
			target_level_label.text = "%d" % t_lvl
			if t_tier == "boss" or t_tier == "miniboss":
				target_portrait_rect.texture = _get_portrait_texture("boss")
				target_tier_label.text = "БОСС" if t_tier == "boss" else "ЭЛ. БОСС"
				target_tier_label.add_theme_color_override("font_color", Color(0.99, 0.78, 0.24))
				target_portrait_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.06, 0.04, 0.05), Color(0.96, 0.72, 0.22), 2, 28))
			else:
				target_portrait_rect.texture = _get_portrait_texture("enemy")
				target_tier_label.text = "Элита" if t_tier == "elite" else ("Боец" if t_tier == "heavy" else "")
				target_tier_label.add_theme_color_override("font_color", Color(0.84, 0.68, 0.98) if t_tier == "elite" else Color(0.82, 0.85, 0.90))
				target_portrait_frame.add_theme_stylebox_override("panel", _make_slot_style(Color(0.05, 0.04, 0.06), Color(0.82, 0.34, 0.28), 2, 28))
	else:
		if target_panel != null and target_panel.visible:
			target_panel.visible = false
			last_target_sig = ""

	_refresh_action_bar_visuals()

	if talent_panel != null and talent_panel.visible:
		var t_sig_val: String = _compute_talent_signature()
		if t_sig_val != last_talent_sig:
			_rebuild_talent_tree()

	if inventory_panel != null and inventory_panel.visible:
		var i_sig: String = _compute_inventory_signature()
		if i_sig != last_inventory_sig:
			_rebuild_inventory_ui(true)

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
	var player_node: Node3D = WorldData.get_cached_player()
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
				var p_node: Node3D = WorldData.get_cached_player()
				if p_node != null and p_node.get("selected_target") != null and p_node.has_method("clear_target"):
					p_node.clear_target()
					return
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
