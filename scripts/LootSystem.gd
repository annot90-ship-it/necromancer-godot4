extends RefCounted
class_name LootSystem

const RARITY_ORDER: Array[String] = ["poor", "common", "uncommon", "rare", "epic"]

const RARITY_META: Dictionary = {
	"poor": {
		"label": "Хлам",
		"color": Color(0.62, 0.64, 0.68),
		"bg": Color(0.11, 0.12, 0.16, 0.95),
		"mult": 0.72
	},
	"common": {
		"label": "Обычный",
		"color": Color(0.94, 0.95, 0.98),
		"bg": Color(0.16, 0.19, 0.25, 0.95),
		"mult": 1.0
	},
	"uncommon": {
		"label": "Необычный",
		"color": Color(0.22, 0.85, 0.45),
		"bg": Color(0.08, 0.22, 0.14, 0.95),
		"mult": 1.48
	},
	"rare": {
		"label": "Редкий",
		"color": Color(0.22, 0.74, 0.97),
		"bg": Color(0.08, 0.18, 0.28, 0.95),
		"mult": 2.10
	},
	"epic": {
		"label": "Эпический",
		"color": Color(0.75, 0.46, 0.98),
		"bg": Color(0.20, 0.10, 0.30, 0.95),
		"mult": 3.00
	}
}

const EQUIP_SLOTS: Array[String] = [
	"head",
	"neck",
	"shoulder",
	"chest",
	"waist",
	"hands",
	"legs",
	"feet",
	"ring1",
	"ring2",
	"staff",
	"tome"
]

const LEFT_PAPERDOLL_SLOTS: Array[String] = ["head", "neck", "shoulder", "chest", "waist"]
const RIGHT_PAPERDOLL_SLOTS: Array[String] = ["hands", "legs", "feet", "ring1", "ring2"]
const BOTTOM_PAPERDOLL_SLOTS: Array[String] = ["staff", "tome"]

const SLOT_LABELS: Dictionary = {
	"head": "Голова",
	"neck": "Шея",
	"shoulder": "Плечи",
	"chest": "Грудь",
	"waist": "Пояс",
	"hands": "Кисти рук",
	"legs": "Ноги",
	"feet": "Ступни",
	"ring1": "Кольцо I",
	"ring2": "Кольцо II",
	"staff": "Оружие",
	"tome": "Левая рука"
}

const SLOT_PREFIXES: Dictionary = {
	"head": ["Капюшон", "Венец", "Клобук", "Личина"],
	"neck": ["Амулет", "Медальон", "Талисман", "Подвеска"],
	"shoulder": ["Наплечье", "Оплечье", "Мантия плеч", "Пластины"],
	"chest": ["Одеяние", "Мантия", "Риза", "Облачение"],
	"waist": ["Кушак", "Пояс", "Ремень", "Шнур"],
	"hands": ["Перчатки", "Рукавицы", "Обмотки", "Наручи"],
	"legs": ["Поножи", "Брюки", "Штаны", "Кюлоты"],
	"feet": ["Сапоги", "Ботфорты", "Туфли", "Башмаки"],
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
		"neck": null,
		"shoulder": null,
		"chest": _make_starter_item("Рваная мантия послушника", "chest", {
			"intellect": 2,
			"stamina": 2,
			"armor": 8
		}),
		"waist": null,
		"hands": null,
		"legs": null,
		"feet": null,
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
		"icon_key": slot_id,
		"name": item_name,
		"slot": slot_id,
		"rarity": "common",
		"item_level": 1,
		"upgrade_level": 0,
		"gold_value": 4,
		"bag_capacity": 0,
		"stats": stats
	}

static func make_consumable(effect_id: String, count: int = 1) -> Dictionary:
	var uid: String = "cons_%d" % _next_uid
	_next_uid += 1
	if effect_id == "potion_hp":
		return {
			"uid": uid,
			"kind": "consumable",
			"icon_key": "potion_hp",
			"effect_id": "potion_hp",
			"name": "Зелье тёмного исцеления",
			"slot": "consumable",
			"rarity": "uncommon",
			"item_level": 1,
			"gold_value": 10,
			"buy_price": 22,
			"count": count,
			"desc": "Мгновенно восстанавливает 55% максимального здоровья."
		}
	if effect_id == "potion_mana":
		return {
			"uid": uid,
			"kind": "consumable",
			"icon_key": "potion_mana",
			"effect_id": "potion_mana",
			"name": "Флакон некротической маны",
			"slot": "consumable",
			"rarity": "uncommon",
			"item_level": 1,
			"gold_value": 10,
			"buy_price": 22,
			"count": count,
			"desc": "Мгновенно восстанавливает 60% максимальной маны."
		}
	if effect_id == "scroll_power":
		return {
			"uid": uid,
			"kind": "consumable",
			"icon_key": "scroll_power",
			"effect_id": "scroll_power",
			"name": "Свиток тёмной мощи",
			"slot": "consumable",
			"rarity": "rare",
			"item_level": 10,
			"gold_value": 20,
			"buy_price": 45,
			"count": count,
			"desc": "+25% к силе заклинаний и урону армии нежити на 60 сек."
		}
	return {
		"uid": uid,
		"kind": "consumable",
		"icon_key": "scroll_armor",
		"effect_id": "scroll_armor",
		"name": "Свиток костяной брони",
		"slot": "consumable",
		"rarity": "rare",
		"item_level": 10,
		"gold_value": 20,
		"buy_price": 45,
		"count": count,
		"desc": "+65 к броне и +20% макс. ОЗ на 60 сек."
	}

static func roll_gold_for_kill(zone_level: int, tier: String) -> int:
	var base: float = 5.0 + float(zone_level) * 4.0
	if tier == "boss":
		return roundi(base * 8.5 + randf_range(16.0, 34.0))
	if tier == "miniboss":
		return roundi(base * 4.2 + randf_range(6.0, 16.0))
	if tier == "elite":
		return roundi(base * 2.2 + randf_range(3.0, 8.0))
	if tier == "heavy":
		return roundi(base * 1.5 + randf_range(1.0, 5.0))
	return roundi(base * randf_range(0.75, 1.35))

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
			"icon_key": "bag",
			"name": "Сумка Повелителя (%d яч.)" % cap,
			"slot": "bag",
			"rarity": "epic",
			"item_level": maxi(10, zone_level * 12),
			"upgrade_level": 0,
			"gold_value": cap * 16,
			"bag_capacity": cap,
			"stats": {}
		})

	# Balanced loot rates: 4-5x rarer on regular mobs, guaranteed on bosses
	var equip_chance: float = 0.022
	if tier == "boss":
		equip_chance = 1.00
	elif tier == "miniboss":
		equip_chance = 0.35
	elif tier == "elite":
		equip_chance = 0.10
	elif tier == "heavy":
		equip_chance = 0.040
	elif tier == "light":
		equip_chance = 0.015

	if randf() <= equip_chance:
		var slot_id: String = EQUIP_SLOTS[randi() % EQUIP_SLOTS.size()]
		var rarity: String = _roll_rarity(tier)
		drops.append(_generate_equipment(slot_id, rarity, zone_level, tier))

	return drops

static func _roll_rarity(tier: String) -> String:
	var r: float = randf()
	if tier == "boss":
		if r < 0.52:
			return "epic"
		if r < 0.94:
			return "rare"
		return "uncommon"
	if tier == "miniboss":
		if r < 0.28:
			return "epic"
		if r < 0.78:
			return "rare"
		return "uncommon"
	if tier == "elite":
		if r < 0.10:
			return "epic"
		if r < 0.48:
			return "rare"
		return "uncommon"
	if r < 0.05:
		return "rare"
	if r < 0.42:
		return "uncommon"
	if r < 0.80:
		return "common"
	return "poor"

static func _generate_equipment(slot_id: String, rarity: String, zone_level: int, tier: String) -> Dictionary:
	var r_meta: Dictionary = RARITY_META.get(rarity, RARITY_META["common"]) as Dictionary
	var r_mult: float = float(r_meta["mult"])
	var scale: float = r_mult * (0.88 + float(zone_level) * 0.34)

	var prefixes: Array = SLOT_PREFIXES.get(slot_id, ["Вещь"]) as Array
	var prefix: String = str(prefixes[randi() % prefixes.size()])
	var suffix: String = NECRO_SUFFIXES[randi() % NECRO_SUFFIXES.size()]

	var stats: Dictionary = {}
	var is_caster_focus: bool = slot_id == "staff" or slot_id == "tome" or slot_id == "neck" or slot_id == "ring1" or slot_id == "ring2"

	if is_caster_focus:
		stats["intellect"] = maxi(1, roundi(3.4 * scale))
		stats["spell_power"] = maxi(2, roundi(6.0 * scale))
		if slot_id == "staff" or slot_id == "tome":
			stats["stamina"] = maxi(1, roundi(1.9 * scale))
		elif rarity == "rare" or rarity == "epic":
			stats["stamina"] = maxi(1, roundi(1.5 * scale))
	else:
		stats["stamina"] = maxi(1, roundi(3.2 * scale))
		stats["intellect"] = maxi(1, roundi(2.3 * scale))
		stats["armor"] = maxi(4, roundi(10.0 * scale))
		if rarity == "rare" or rarity == "epic":
			stats["spell_power"] = maxi(2, roundi(3.0 * scale))

	if (rarity == "rare" or rarity == "epic") and (slot_id == "staff" or slot_id == "tome" or slot_id == "chest" or slot_id == "head" or slot_id == "shoulder"):
		if rarity == "epic" and (tier == "boss" or randf() < 0.45):
			stats["max_minions"] = 2
		elif randf() < 0.65:
			stats["max_minions"] = 1

	var ilvl: int = maxi(1, zone_level * 9 + (12 if tier == "boss" else (6 if tier == "miniboss" else 0)))
	var gold_val: int = maxi(3, roundi(float(ilvl) * r_mult * 0.95))
	var uid: String = "eq_%d" % _next_uid
	_next_uid += 1

	return {
		"uid": uid,
		"kind": "equipment",
		"icon_key": slot_id,
		"name": "%s %s" % [prefix, suffix],
		"slot": slot_id,
		"rarity": rarity,
		"item_level": ilvl,
		"upgrade_level": 0,
		"gold_value": gold_val,
		"bag_capacity": 0,
		"stats": stats
	}

static func generate_merchant_stock(player_level: int) -> Array:
	var stock: Array = []
	var z_est: int = clampi(1 + int(float(player_level - 1) * 0.6), 1, 6)
	var candidate_slots: Array = EQUIP_SLOTS.duplicate()
	candidate_slots.shuffle()
	for i: int in range(6):
		var slot_id: String = str(candidate_slots[i])
		var rarity: String = "epic" if (i == 0 or (player_level >= 4 and randf() < 0.35)) else "rare"
		var item: Dictionary = _generate_equipment(slot_id, rarity, z_est, "miniboss" if rarity == "epic" else "elite")
		var price: int = maxi(45, int(item.get("gold_value", 20)) * 3)
		item["buy_price"] = price
		stock.append(item)
	return stock

static func get_upgrade_cost(item: Dictionary) -> int:
	var cur_upg: int = int(item.get("upgrade_level", 0))
	if cur_upg >= 3:
		return 0
	var ilvl: int = int(item.get("item_level", 1))
	return 35 * (cur_upg + 1) + ilvl * 2

static func apply_upgrade_to_item(item: Dictionary) -> void:
	var cur_upg: int = int(item.get("upgrade_level", 0))
	if cur_upg >= 3:
		return
	var next_upg: int = cur_upg + 1
	item["upgrade_level"] = next_upg
	var st: Dictionary = item.get("stats", {}) as Dictionary
	for k_raw in st.keys():
		var k: String = str(k_raw)
		if k == "max_minions":
			continue
		var cur_v: int = int(st[k])
		st[k] = maxi(cur_v + 1, roundi(float(cur_v) * 1.26))
	item["stats"] = st
	item["gold_value"] = int(item.get("gold_value", 5)) + 15
	var base_name: String = str(item.get("base_name", item.get("name", "Вещь")))
	item["base_name"] = base_name
	item["name"] = "%s +%d" % [base_name, next_upg]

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
	var kind: String = str(item.get("kind", "equipment"))
	if kind == "bag":
		return float(item.get("bag_capacity", 12)) * 10.0
	if kind == "consumable":
		return float(item.get("gold_value", 10))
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
	if slot_id == "consumable":
		return "Расходник"
	return str(SLOT_LABELS.get(slot_id, slot_id))

static func format_item_stats(item: Dictionary) -> String:
	var kind: String = str(item.get("kind", "equipment"))
	if kind == "bag":
		return "Дополнительная сумка: +%d ячеек инвентаря" % int(item.get("bag_capacity", 12))
	if kind == "consumable":
		return str(item.get("desc", "Расходный предмет"))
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
