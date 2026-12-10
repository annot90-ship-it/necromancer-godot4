extends CanvasLayer
signal summon_requested(kind: String)
signal skull_requested
signal nova_requested
signal talents_requested
signal talent_allocated(id: String)

var hp_bar: ProgressBar
var mana_bar: ProgressBar
var army_label: Label
var talent_panel: PanelContainer
var talent_points := 1
var talent_ranks := {"minion_ranks":0,"tank_ranks":0,"crossbow_ranks":0,"mage_ranks":0,"legion":0,"bone_armor":0,"bone_shield":0,"skull_mastery":0,"mana_well":0,"soul_harvest":0,"dark_pact":0,"frost_nova_skull":0}
var talent_defs := [
	["minion_ranks","Призыв миньонов","3 миньона с ранга I; далее +1",4,1,""],
	["tank_ranks","Авангард: танки","До 2 скелетов-танков",2,2,"minion_ranks"],
	["crossbow_ranks","Арбалетчики","До 5 дальнобойных бойцов",5,2,"minion_ranks"],
	["mage_ranks","Скелеты-маги","До 5 магов",5,2,"minion_ranks"],
	["bone_armor","Костяной бастион","+25% HP нежити за ранг",3,2,"tank_ranks"],
	["legion","Легион нежити","+2 миньона и +50% урона",1,3,"bone_armor"],
	["bone_shield","Костяной щит","Снижение входящего урона",2,2,""],
	["soul_harvest","Жатва душ","+14 маны и +16 HP за убийство",2,2,"bone_shield"],
	["dark_pact","Тёмный пакт","Похищение жизни от атак",2,3,"soul_harvest"],
	["skull_mastery","Власть синего черепа","+25% силы заклинаний",3,1,""],
	["mana_well","Колодец маны","+45 максимальной маны за ранг",3,2,""],
	["frost_nova_skull","Ледяной череп","Взрыв замедления",1,3,"skull_mastery"]
]

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := HBoxContainer.new()
	top.position = Vector2(18, 18)
	top.add_theme_constant_override("separation", 12)
	root.add_child(top)
	var stats := VBoxContainer.new()
	stats.custom_minimum_size = Vector2(280, 74)
	top.add_child(stats)
	hp_bar = _bar(Color(0.72,0.12,0.16))
	mana_bar = _bar(Color(0.12,0.38,0.85))
	stats.add_child(hp_bar)
	stats.add_child(mana_bar)
	army_label = Label.new()
	army_label.text = "Армия: 0 / 18"
	army_label.add_theme_font_size_override("font_size", 18)
	top.add_child(army_label)
	var help := Label.new()
	help.text = "WASD — движение   Shift — бег   Space — прыжок   ПКМ — камера   Колесо — зум"
	help.position = Vector2(18, 112)
	help.add_theme_color_override("font_color", Color(0.92,0.9,0.78))
	root.add_child(help)
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 250
	bar.offset_right = -250
	bar.offset_top = -82
	bar.offset_bottom = -22
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	_add_button(bar,"Скелет [1]",func(): summon_requested.emit("minion"))
	_add_button(bar,"Танк [2]",func(): summon_requested.emit("tank"))
	_add_button(bar,"Маг [3]",func(): summon_requested.emit("mage"))
	_add_button(bar,"Арбалет [4]",func(): summon_requested.emit("crossbow"))
	_add_button(bar,"Синий череп [Q]",func(): skull_requested.emit())
	_add_button(bar,"Костяной взрыв [E]",func(): nova_requested.emit())
	_add_button(bar,"Таланты [N]",func(): _toggle_talents())
	talent_panel = PanelContainer.new()
	talent_panel.visible = false
	talent_panel.position = Vector2(380, 145)
	talent_panel.custom_minimum_size = Vector2(520, 570)
	root.add_child(talent_panel)
	_build_talents()

func _bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(270, 30)
	bar.max_value = 100
	bar.value = 100
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _add_button(parent: Container, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(112, 48)
	button.pressed.connect(callback)
	parent.add_child(button)

func update_stats(hp: float, max_hp: float, mana: float, max_mana: float, army: int) -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	mana_bar.max_value = max_mana
	mana_bar.value = mana
	army_label.text = "Армия: %d / 18" % army

func _toggle_talents() -> void:
	talent_panel.visible = not talent_panel.visible

func _build_talents() -> void:
	var scroll := ScrollContainer.new()
	talent_panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	var title := Label.new()
	title.text = "Таланты некроманта — очки: %d" % talent_points
	title.add_theme_font_size_override("font_size", 22)
	list.add_child(title)
	for definition in talent_defs:
		var id: String = definition[0]
		var row := HBoxContainer.new()
		var text := Label.new()
		text.text = "%s  %d/%d\n%s" % [definition[1], talent_ranks[id], definition[3], definition[2]]
		text.custom_minimum_size = Vector2(345, 48)
		row.add_child(text)
		var button := Button.new()
		button.text = "+1"
		button.disabled = talent_points <= 0 or talent_ranks[id] >= definition[3] or (definition[4] > 1 and definition[4] > talent_ranks.get("minion_ranks",0) + 1) or (definition[5] != "" and talent_ranks[definition[5]] < 1)
		button.pressed.connect(_allocate.bind(id))
		row.add_child(button)
		list.add_child(row)

func _allocate(id: String) -> void:
	var def: Array = talent_defs.filter(func(item): return item[0] == id)
	if def.is_empty() or talent_points <= 0:
		return
	var definition: Array = def[0]
	if talent_ranks[id] >= definition[3]:
		return
	if definition[5] != "" and talent_ranks[definition[5]] < 1:
		return
	if definition[4] > 1 and definition[4] > 1 and id in ["tank_ranks","crossbow_ranks","mage_ranks","bone_armor"] and talent_ranks["minion_ranks"] < 1:
		return
	talent_ranks[id] += 1
	talent_points -= 1
	talent_allocated.emit(id)
	for child in talent_panel.get_children():
		child.queue_free()
	_build_talents()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: summon_requested.emit("minion")
			KEY_2: summon_requested.emit("tank")
			KEY_3: summon_requested.emit("mage")
			KEY_4: summon_requested.emit("crossbow")
			KEY_Q: skull_requested.emit()
			KEY_E: nova_requested.emit()
			KEY_N: _toggle_talents()
