extends RefCounted
class_name LootSystem

const RARITY_ORDER: Array[String] = ["common", "uncommon", "rare", "epic"]

const RARITY_META: Dictionary = {
	"common": {
		"label": "Обычный",
		"color": Color(0.84, 0.87, 0.91),
		"bg": Color(0.14, 0.17, 0.23, 0.95),
		"mult": 1.0
	},
	"uncommon": {
		"label": "Необычный",
		"color": Color(0.22, 0.85, 0.45),
		"bg": Color(0.08, 0.22, 0.14, 0.95),
		"mult": 1.45
	},
	"rare": {
		"label": "Редкий",
		"color": Color(0.22, 0.74, 0.97),
		"bg": Color(0.08, 0.18, 0.28, 0.95),
		"mult": 2.05
	},
	"epic": {
		"label": "Эпический",
		"color": Color(0.75, 0.46, 0.98),
		"bg": Color(0.20, 0.10, 0.30, 0.95),
		"mult": 2.95
	}
}

const EQUIP_SLOTS: Array[String] = [
	"head",
	"shoulder",
	"chest",
	"hands",
	"waist",
	"legs",
	"feet",
	"neck",
	"ring1",
	"ring2",
	"staff",
	"tome"
]

const SLOT_LABELS: Dictionary = {
	"head": "Голова",
	"shoulder": "Плечи",
	"chest": "Грудь",
	"hands": "Руки",
	"waist": "Пояс",
	"legs": "Ноги",
	"feet": "Ступни",
	"neck": "Амулет",
	"ring1": "Кольцо I",
	"ring2": "Кольцо II",
	"staff": "Посох",
	"tome": "Череп / Фолиант"
}

const SLOT_PREFIXES: Dictionary = {
	"head": ["Капюшон", "Венец", "Клобук", "Личина"],
	"shoulder": ["Наплечье", "Оплечье", "Мантия плеч", "Пластины"],
	"chest": ["Одеяние", "Мантия", "Риза", "Облачение"],
	"hands": ["Перчатки", "Рукавицы", "Обмотки", "Наручи"],
	"waist": ["Кушак", "Пояс", "Ремень", "Шнур"],
	"legs": ["Поножи", "Брюки", "Штаны", "Кюлоты"],
	"feet": ["Сапоги", "Ботфорты", "Туфли", "Башмаки"],
	"neck": ["Амулет", "Медальон", "Талисман", "Подвеска"],
	"ring1": ["Кольцо", "Печатка", "Перстень"],
	"ring2": ["Перстень", "Кольцо", "Печать"],
	"staff": ["Посох", "Скипетр", "Жезл"],
	"tome": ["Череп", "Фолиант", "Гримуар", "Филактерия"]
}

const NECRO_SUFFIXES: Array[String] = [
	"Плети",
	"Нордскола",
	"Тёмного Завета",
	"Чумного Сердца",
	"Ледяной Короны",
	"Проклятой Жатвы",
	"Повелителя Нежити",
	"Шёпота Бездны",
	"Синего Пламени",
	"Некрополиса"
]

static var _next_uid: int = 1

static func create_default_equipped() -> Dictionary:
	return {
		"head": null,
		"shoulder": null,
		"chest": _make_starter_item("Рваная мантия послушника", "chest", {
			"intellect": 2,
			"stamina": 2,
			"armor": 8
		}),
		"hands": null,
		"waist": null,
		"legs": null,
		"feet": null,
		"neck": null,
		"ring1": null,
		"ring2": null,
		"staff": _make_starter_item("Костяной посох ученика", "staff", {
			"intellect": 3,
			"spell_power": 6
		}),
		"tome": _make_starter_item("Потрепанный фолиант праха", "tome", {
			"intellect": 2,
			"spell_power": 3
		})
	}

static func _make_starter_item(item_name: String, slot_id: String, stats: Dictionary) -> Dictionary:
	var uid: String = "starter_%d" % _next_uid
	_next_uid += 1
	return {
		"uid": uid,
		"kind": "equipment",
		"name": item_name,
		"slot": slot_id,
		"rarity": "common",
		"item_level": 1,
		"gold_value": 4,
		"bag_capacity": 0,
		"stats": stats
	}

static func roll_gold_for_kill(zone_level: int, tier: String) -> int:
	var base: float = 4.0 + float(zone_level) * 3.5
	if tier == "boss":
		return roundi(base * 7.5 + randf_range(12.0, 28.0))
	if tier == "miniboss":
		return roundi(base * 3.8 + randf_range(5.0, 14.0))
	if tier == "elite":
		return roundi(base * 2.1 + randf_range(2.0, 7.0))
	if tier == "heavy":
		return roundi(base * 1.45 + randf_range(1.0, 4.0))
	return roundi(base * randf_range(0.7, 1.3))

static func roll_drops_for_kill(zone_level: int, tier: String) -> Array:
	var drops: Array = []

	# 0.5% chance for Boss Bag (12-20 slots) strictly from bosses
	if tier == "boss" and randf() < 0.005:
		var cap: int = randi_range(12, 20)
		var bag_uid: String = "bag_%d" % _next_uid
		_next_uid += 1
		drops.append({
			"uid": bag_uid,
			"kind": "bag",
			"name": "Сумка Повелителя (%d яч.)" % cap,
			"slot": "bag",
			"rarity": "epic",
			"item_level": maxi(10, zone_level * 12),
			"gold_value": cap * 14,
			"bag_capacity": cap,
			"stats": {}
		})

	var equip_chance: float = 0.08
	if tier == "boss":
		equip_chance = 0.92
	elif tier == "miniboss":
		equip_chance = 0.65
	elif tier == "elite":
		equip_chance = 0.34
	elif tier == "heavy":
		equip_chance = 0.18
	elif tier == "medium":
		equip_chance = 0.11

	if randf() <= equip_chance:
		var slot_id: String = EQUIP_SLOTS[randi() % EQUIP_SLOTS.size()]
		var rarity: String = _roll_rarity(tier)
		drops.append(_generate_equipment(slot_id, rarity, zone_level, tier))

	return drops

static func _roll_rarity(tier: String) -> String:
	var r: float = randf()
	if tier == "boss":
		if r < 0.45:
			return "epic"
		if r < 0.90:
			return "rare"
		return "uncommon"
	if tier == "miniboss":
		if r < 0.25:
			return "epic"
		if r < 0.72:
			return "rare"
		return "uncommon"
	if tier == "elite":
		if r < 0.08:
			return "epic"
		if r < 0.42:
			return "rare"
		return "uncommon"
	if r < 0.02:
		return "rare"
	if r < 0.36:
		return "uncommon"
	return "common"

static func _generate_equipment(slot_id: String, rarity: String, zone_level: int, tier: String) -> Dictionary:
	var r_meta: Dictionary = RARITY_META.get(rarity, RARITY_META["common"]) as Dictionary
	var r_mult: float = float(r_meta["mult"])
	var scale: float = r_mult * (0.85 + float(zone_level) * 0.32)

	var prefixes: Array = SLOT_PREFIXES.get(slot_id, ["Вещь"]) as Array
	var prefix: String = str(prefixes[randi() % prefixes.size()])
	var suffix: String = NECRO_SUFFIXES[randi() % NECRO_SUFFIXES.size()]

	var stats: Dictionary = {}
	var is_caster_focus: bool = slot_id == "staff" or slot_id == "tome" or slot_id == "neck" or slot_id == "ring1" or slot_id == "ring2"

	if is_caster_focus:
		stats["intellect"] = maxi(2, roundi(3.2 * scale))
		stats["spell_power"] = maxi(3, roundi(5.8 * scale))
		if slot_id == "staff" or slot_id == "tome":
			stats["stamina"] = maxi(1, roundi(1.8 * scale))
		elif rarity == "rare" or rarity == "epic":
			stats["stamina"] = maxi(1, roundi(1.4 * scale))
	else:
		stats["stamina"] = maxi(2, roundi(3.0 * scale))
		stats["intellect"] = maxi(1, roundi(2.2 * scale))
		stats["armor"] = maxi(5, roundi(9.5 * scale))
		if rarity == "rare" or rarity == "epic":
			stats["spell_power"] = maxi(2, roundi(2.8 * scale))

	if (rarity == "rare" or rarity == "epic") and (slot_id == "staff" or slot_id == "tome" or slot_id == "chest" or slot_id == "head" or slot_id == "shoulder"):
		if rarity == "epic" and (tier == "boss" or randf() < 0.45):
			stats["max_minions"] = 2
		elif randf() < 0.65:
			stats["max_minions"] = 1

	var ilvl: int = maxi(1, zone_level * 9 + (12 if tier == "boss" else (6 if tier == "miniboss" else 0)))
	var gold_val: int = maxi(3, roundi(float(ilvl) * r_mult * 0.85))
	var uid: String = "eq_%d" % _next_uid
	_next_uid += 1

	return {
		"uid": uid,
		"kind": "equipment",
		"name": "%s %s" % [prefix, suffix],
		"slot": slot_id,
		"rarity": rarity,
		"item_level": ilvl,
		"gold_value": gold_val,
		"bag_capacity": 0,
		"stats": stats
	}

static func compute_gear_bonuses(equipped: Dictionary) -> Dictionary:
	var intellect: int = 0
	var stamina: int = 0
	var spell_power: int = 0
	var armor: int = 0
	var max_minions: int = 0

	for slot_raw in equipped.keys():
		var item_raw: Variant = equipped[slot_raw]
		if not (item_raw is Dictionary):
			continue
		var item: Dictionary = item_raw as Dictionary
		var st: Dictionary = item.get("stats", {}) as Dictionary
		intellect += int(st.get("intellect", 0))
		stamina += int(st.get("stamina", 0))
		spell_power += int(st.get("spell_power", 0))
		armor += int(st.get("armor", 0))
		max_minions += int(st.get("max_minions", 0))

	return {
		"intellect": intellect,
		"stamina": stamina,
		"spell_power": spell_power,
		"armor": armor,
		"max_minions": max_minions
	}

static func get_item_score(item_raw: Variant) -> float:
	if not (item_raw is Dictionary):
		return 0.0
	var item: Dictionary = item_raw as Dictionary
	if str(item.get("kind", "equipment")) == "bag":
		return float(item.get("bag_capacity", 12)) * 10.0
	var st: Dictionary = item.get("stats", {}) as Dictionary
	return (
		float(st.get("intellect", 0)) * 3.0 +
		float(st.get("stamina", 0)) * 2.2 +
		float(st.get("spell_power", 0)) * 2.8 +
		float(st.get("armor", 0)) * 0.45 +
		float(st.get("max_minions", 0)) * 35.0
	)

static func get_rarity_color(rarity: String) -> Color:
	var meta: Dictionary = RARITY_META.get(rarity, RARITY_META["common"]) as Dictionary
	return meta["color"] as Color

static func get_rarity_bg(rarity: String) -> Color:
	var meta: Dictionary = RARITY_META.get(rarity, RARITY_META["common"]) as Dictionary
	return meta["bg"] as Color

static func get_rarity_label(rarity: String) -> String:
	var meta: Dictionary = RARITY_META.get(rarity, RARITY_META["common"]) as Dictionary
	return str(meta["label"])

static func get_slot_label(slot_id: String) -> String:
	if slot_id == "bag":
		return "Сумка"
	return str(SLOT_LABELS.get(slot_id, slot_id))

static func format_item_stats(item: Dictionary) -> String:
	if str(item.get("kind", "equipment")) == "bag":
		return "Дополнительная сумка: +%d ячеек инвентаря" % int(item.get("bag_capacity", 12))
	var st: Dictionary = item.get("stats", {}) as Dictionary
	var lines: PackedStringArray = PackedStringArray()
	var intel: int = int(st.get("intellect", 0))
	var stam: int = int(st.get("stamina", 0))
	var sp: int = int(st.get("spell_power", 0))
	var arm: int = int(st.get("armor", 0))
	var min_b: int = int(st.get("max_minions", 0))
	if intel > 0:
		lines.append("+%d Интеллект" % intel)
	if stam > 0:
		lines.append("+%d Выносливость" % stam)
	if sp > 0:
		lines.append("+%d Сила магии" % sp)
	if arm > 0:
		lines.append("+%d Броня" % arm)
	if min_b > 0:
		lines.append("+%d Макс. миньонов" % min_b)
	if lines.is_empty():
		return "Без бонусов"
	return "\n".join(lines)
