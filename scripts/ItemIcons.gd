extends RefCounted
class_name ItemIcons

static var _cache: Dictionary = {}

static func get_item_icon(icon_key: String, accent: Color = Color(0.85, 0.85, 0.90)) -> ImageTexture:
	var cache_id: String = "item_%s_%s" % [icon_key, accent.to_html(false)]
	if _cache.has(cache_id):
		return _cache[cache_id] as ImageTexture

	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.08, 0.10, 0.14, 1.0))
	_draw_bg_vignette(img, accent)

	match icon_key:
		"staff":
			_draw_line(img, 7, 25, 22, 10, Color(0.55, 0.36, 0.22))
			_draw_line(img, 8, 25, 23, 10, Color(0.42, 0.26, 0.15))
			_draw_circle(img, 23, 9, 4, Color(0.18, 0.72, 0.96))
			_draw_circle(img, 23, 9, 2, Color(0.75, 0.95, 1.0))
			_draw_rect(img, 18, 12, 5, 2, Color(0.85, 0.72, 0.30))
		"tome", "skull":
			_draw_rect(img, 8, 7, 16, 18, Color(0.32, 0.16, 0.34))
			_draw_rect(img, 9, 8, 14, 16, Color(0.46, 0.24, 0.48))
			_draw_rect(img, 8, 7, 3, 18, Color(0.82, 0.66, 0.28))
			_draw_circle(img, 17, 15, 4, Color(0.90, 0.92, 0.95))
			_set_px(img, 15, 14, Color(0.15, 0.75, 0.98))
			_set_px(img, 19, 14, Color(0.15, 0.75, 0.98))
			_draw_rect(img, 15, 18, 4, 2, Color(0.80, 0.82, 0.85))
		"head":
			_draw_circle(img, 16, 14, 8, Color(0.24, 0.22, 0.34))
			_draw_rect(img, 9, 14, 14, 11, Color(0.24, 0.22, 0.34))
			_draw_circle(img, 16, 15, 5, Color(0.08, 0.08, 0.12))
			_set_px(img, 14, 15, Color(0.22, 0.85, 0.98))
			_set_px(img, 18, 15, Color(0.22, 0.85, 0.98))
			_draw_rect(img, 15, 6, 2, 3, accent)
		"shoulder":
			_draw_circle(img, 11, 16, 6, Color(0.36, 0.40, 0.48))
			_draw_circle(img, 21, 16, 6, Color(0.36, 0.40, 0.48))
			_draw_line(img, 7, 13, 5, 7, Color(0.84, 0.86, 0.90))
			_draw_line(img, 25, 13, 27, 7, Color(0.84, 0.86, 0.90))
			_draw_rect(img, 9, 14, 14, 4, accent)
		"chest":
			_draw_rect(img, 8, 8, 16, 17, Color(0.26, 0.22, 0.36))
			_draw_rect(img, 5, 9, 4, 9, Color(0.22, 0.18, 0.30))
			_draw_rect(img, 23, 9, 4, 9, Color(0.22, 0.18, 0.30))
			_draw_rect(img, 14, 9, 4, 15, accent)
			_draw_rect(img, 12, 8, 8, 3, Color(0.10, 0.10, 0.14))
		"hands":
			_draw_rect(img, 9, 11, 12, 13, Color(0.38, 0.42, 0.50))
			_draw_rect(img, 9, 7, 2, 5, Color(0.48, 0.52, 0.60))
			_draw_rect(img, 13, 6, 2, 6, Color(0.48, 0.52, 0.60))
			_draw_rect(img, 17, 6, 2, 6, Color(0.48, 0.52, 0.60))
			_draw_rect(img, 21, 13, 4, 5, Color(0.48, 0.52, 0.60))
			_draw_rect(img, 9, 21, 12, 4, accent)
		"waist":
			_draw_rect(img, 5, 13, 22, 6, Color(0.44, 0.30, 0.20))
			_draw_rect(img, 12, 11, 8, 10, Color(0.85, 0.70, 0.28))
			_draw_rect(img, 14, 13, 4, 6, accent)
		"legs":
			_draw_rect(img, 9, 7, 14, 6, Color(0.28, 0.30, 0.40))
			_draw_rect(img, 9, 13, 5, 13, Color(0.24, 0.26, 0.36))
			_draw_rect(img, 18, 13, 5, 13, Color(0.24, 0.26, 0.36))
			_draw_rect(img, 9, 17, 5, 2, accent)
			_draw_rect(img, 18, 17, 5, 2, accent)
		"feet":
			_draw_rect(img, 10, 8, 9, 12, Color(0.34, 0.24, 0.18))
			_draw_rect(img, 10, 18, 15, 6, Color(0.28, 0.19, 0.14))
			_draw_rect(img, 10, 8, 9, 3, accent)
		"neck":
			_draw_circle(img, 16, 13, 7, Color(0.82, 0.70, 0.32))
			_draw_circle(img, 16, 13, 5, Color(0.08, 0.10, 0.14))
			_draw_circle(img, 16, 21, 4, accent)
			_draw_circle(img, 16, 21, 2, Color(0.95, 0.98, 1.0))
		"ring1", "ring2", "ring":
			_draw_circle(img, 16, 17, 7, Color(0.85, 0.72, 0.30))
			_draw_circle(img, 16, 17, 4, Color(0.08, 0.10, 0.14))
			_draw_circle(img, 16, 10, 3, accent)
			_set_px(img, 15, 9, Color(1.0, 1.0, 1.0))
		"bag":
			_draw_circle(img, 16, 18, 8, Color(0.50, 0.34, 0.20))
			_draw_rect(img, 11, 9, 10, 5, Color(0.40, 0.26, 0.14))
			_draw_rect(img, 10, 12, 12, 2, accent)
			_draw_rect(img, 14, 15, 4, 3, Color(0.88, 0.72, 0.28))
		"potion_hp":
			_draw_circle(img, 16, 19, 7, Color(0.82, 0.16, 0.22))
			_draw_circle(img, 14, 17, 2, Color(0.98, 0.65, 0.68))
			_draw_rect(img, 13, 8, 6, 5, Color(0.66, 0.78, 0.88))
			_draw_rect(img, 14, 6, 4, 2, Color(0.58, 0.42, 0.24))
		"potion_mana":
			_draw_circle(img, 16, 19, 7, Color(0.16, 0.48, 0.92))
			_draw_circle(img, 14, 17, 2, Color(0.68, 0.90, 1.0))
			_draw_rect(img, 13, 8, 6, 5, Color(0.66, 0.78, 0.88))
			_draw_rect(img, 14, 6, 4, 2, Color(0.58, 0.42, 0.24))
		"scroll", "scroll_power", "scroll_armor":
			_draw_rect(img, 9, 8, 14, 16, Color(0.88, 0.80, 0.60))
			_draw_rect(img, 8, 7, 16, 3, Color(0.70, 0.56, 0.34))
			_draw_rect(img, 8, 22, 16, 3, Color(0.70, 0.56, 0.34))
			_draw_circle(img, 16, 16, 3, accent)
		_:
			_draw_circle(img, 16, 16, 6, accent)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[cache_id] = tex
	return tex

static func get_talent_icon(talent_id: String, branch_col: Color) -> ImageTexture:
	var cache_id: String = "talent_%s" % talent_id
	if _cache.has(cache_id):
		return _cache[cache_id] as ImageTexture

	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.07, 0.09, 0.14, 1.0))
	_draw_bg_vignette(img, branch_col)

	match talent_id:
		"minion_ranks", "legion":
			_draw_circle(img, 16, 13, 6, Color(0.86, 0.90, 0.94))
			_draw_rect(img, 12, 19, 8, 5, Color(0.76, 0.82, 0.86))
			_set_px(img, 14, 13, Color(0.15, 0.88, 0.75))
			_set_px(img, 18, 13, Color(0.15, 0.88, 0.75))
			if talent_id == "legion":
				_draw_rect(img, 10, 6, 12, 2, Color(0.98, 0.78, 0.24))
		"tank_ranks", "bone_armor", "bone_shield":
			_draw_circle(img, 16, 16, 8, Color(0.32, 0.44, 0.56))
			_draw_circle(img, 16, 16, 5, branch_col)
			_draw_rect(img, 14, 9, 4, 14, Color(0.88, 0.92, 0.96))
		"crossbow_ranks":
			_draw_line(img, 7, 16, 25, 16, Color(0.85, 0.74, 0.42))
			_draw_line(img, 14, 7, 19, 16, Color(0.35, 0.85, 0.62))
			_draw_line(img, 14, 25, 19, 16, Color(0.35, 0.85, 0.62))
			_draw_circle(img, 24, 16, 2, Color(0.95, 0.98, 1.0))
		"mage_ranks", "skull_mastery", "frost_nova_skull":
			_draw_circle(img, 16, 16, 7, Color(0.22, 0.74, 0.98))
			_draw_circle(img, 16, 16, 4, Color(0.85, 0.96, 1.0))
			_set_px(img, 14, 15, Color(0.05, 0.10, 0.20))
			_set_px(img, 18, 15, Color(0.05, 0.10, 0.20))
		"mana_well", "mana_efficiency":
			_draw_circle(img, 16, 18, 7, Color(0.14, 0.46, 0.94))
			_draw_circle(img, 16, 12, 4, Color(0.36, 0.78, 1.0))
			_draw_circle(img, 15, 14, 2, Color(0.88, 0.96, 1.0))
		"dark_crit", "unholy_might":
			_draw_line(img, 8, 24, 24, 8, Color(0.95, 0.80, 0.28))
			_draw_line(img, 8, 8, 24, 24, branch_col)
			_draw_circle(img, 16, 16, 3, Color(1.0, 0.95, 0.75))
		"bone_nova_power":
			for k: int in range(8):
				var a: float = (float(k) / 8.0) * TAU
				_draw_line(img, 16, 16, 16 + roundi(cos(a) * 10.0), 16 + roundi(sin(a) * 10.0), branch_col)
			_draw_circle(img, 16, 16, 4, Color(0.92, 0.96, 1.0))
		"soul_harvest", "minion_vampirism", "dark_pact", "heal_mastery":
			_draw_circle(img, 13, 14, 4, Color(0.82, 0.18, 0.28))
			_draw_circle(img, 19, 14, 4, Color(0.82, 0.18, 0.28))
			_draw_rect(img, 11, 16, 10, 5, Color(0.82, 0.18, 0.28))
			_draw_circle(img, 16, 22, 3, Color(0.96, 0.45, 0.55))
		_:
			_draw_circle(img, 16, 16, 7, branch_col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[cache_id] = tex
	return tex

static func get_ability_icon(ability_id: String, accent: Color) -> ImageTexture:
	var cache_id: String = "ability_%s" % ability_id
	if _cache.has(cache_id):
		return _cache[cache_id] as ImageTexture

	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.06, 0.08, 0.13, 1.0))
	_draw_bg_vignette(img, accent)

	match ability_id:
		"summon_minion":
			_draw_circle(img, 16, 13, 6, Color(0.84, 0.90, 0.94))
			_draw_rect(img, 12, 19, 8, 5, Color(0.70, 0.78, 0.84))
			_set_px(img, 14, 13, accent)
			_set_px(img, 18, 13, accent)
			_draw_line(img, 7, 25, 25, 25, accent)
		"summon_tank":
			_draw_circle(img, 16, 16, 8, Color(0.28, 0.38, 0.50))
			_draw_circle(img, 16, 16, 6, Color(0.18, 0.26, 0.36))
			_draw_rect(img, 14, 9, 4, 14, accent)
			_draw_rect(img, 10, 14, 12, 4, Color(0.86, 0.92, 0.98))
		"summon_mage":
			_draw_line(img, 9, 25, 21, 11, Color(0.46, 0.32, 0.22))
			_draw_circle(img, 21, 10, 5, accent)
			_draw_circle(img, 21, 10, 2, Color(0.94, 0.88, 1.0))
			_draw_circle(img, 10, 11, 2, Color(0.75, 0.52, 0.99))
		"summon_crossbow":
			_draw_line(img, 7, 16, 25, 16, Color(0.84, 0.72, 0.38))
			_draw_line(img, 13, 7, 19, 16, accent)
			_draw_line(img, 13, 25, 19, 16, accent)
			_draw_circle(img, 24, 16, 2, Color(0.95, 1.0, 0.96))
		"summon_squad":
			for ox: int in [-6, 0, 6]:
				_draw_circle(img, 16 + ox, 13, 3, Color(0.86, 0.92, 0.94))
				_draw_rect(img, 14 + ox, 17, 4, 6, accent)
			_draw_rect(img, 8, 25, 16, 2, Color(0.96, 0.80, 0.32))
		"blue_skull":
			_draw_circle(img, 16, 15, 7, Color(0.22, 0.74, 0.98))
			_draw_circle(img, 16, 14, 5, Color(0.82, 0.94, 1.0))
			_draw_rect(img, 13, 19, 6, 4, Color(0.70, 0.86, 0.96))
			_set_px(img, 14, 14, Color(0.06, 0.22, 0.45))
			_set_px(img, 18, 14, Color(0.06, 0.22, 0.45))
		"bone_blast":
			for k: int in range(8):
				var a: float = (float(k) / 8.0) * TAU
				_draw_line(img, 16, 16, 16 + roundi(cos(a) * 10.0), 16 + roundi(sin(a) * 10.0), accent)
			_draw_circle(img, 16, 16, 5, Color(0.75, 0.56, 0.99))
			_draw_circle(img, 16, 16, 2, Color(0.96, 0.94, 1.0))
		"bone_shield":
			_draw_circle(img, 16, 16, 9, Color(0.45, 0.52, 0.62))
			_draw_circle(img, 16, 16, 6, Color(0.18, 0.22, 0.30))
			_draw_rect(img, 11, 13, 10, 2, Color(0.90, 0.94, 0.98))
			_draw_rect(img, 11, 17, 10, 2, Color(0.90, 0.94, 0.98))
			_draw_circle(img, 16, 16, 2, Color(0.28, 0.82, 1.0))
		"dark_heal":
			_draw_rect(img, 14, 7, 4, 18, Color(0.26, 0.92, 0.52))
			_draw_rect(img, 7, 14, 18, 4, Color(0.26, 0.92, 0.52))
			_draw_circle(img, 16, 16, 3, Color(0.84, 1.0, 0.88))
		"recall_sanctuary":
			_draw_circle(img, 16, 16, 9, Color(0.96, 0.72, 0.22))
			_draw_circle(img, 16, 16, 6, Color(0.18, 0.62, 0.92))
			_draw_circle(img, 16, 16, 3, Color(0.85, 0.96, 1.0))
		_:
			_draw_circle(img, 16, 16, 7, accent)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[cache_id] = tex
	return tex

static func _draw_bg_vignette(img: Image, accent: Color) -> void:
	for y: int in range(32):
		for x: int in range(32):
			if x == 0 or y == 0 or x == 31 or y == 31:
				img.set_pixel(x, y, Color(accent.r * 0.65, accent.g * 0.65, accent.b * 0.65, 1.0))
			else:
				var dx: float = float(x - 16) / 16.0
				var dy: float = float(y - 16) / 16.0
				var d: float = sqrt(dx * dx + dy * dy)
				var glow: float = maxf(0.0, 1.0 - d * 0.85) * 0.22
				img.set_pixel(x, y, Color(0.07 + accent.r * glow, 0.09 + accent.g * glow, 0.14 + accent.b * glow, 1.0))

static func _set_px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 1 and x <= 30 and y >= 1 and y <= 30:
		img.set_pixel(x, y, col)

static func _draw_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y: int in range(y0, y0 + h):
		for x: int in range(x0, x0 + w):
			_set_px(img, x, y, col)

static func _draw_circle(img: Image, cx: int, cy: int, rad: int, col: Color) -> void:
	var r_sq: int = rad * rad
	for y: int in range(cy - rad, cy + rad + 1):
		for x: int in range(cx - rad, cx + rad + 1):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r_sq:
				_set_px(img, x, y, col)

static func _draw_line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var steps: int = maxi(1, maxi(absi(x1 - x0), absi(y1 - y0)))
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		_set_px(img, roundi(lerpf(float(x0), float(x1), t)), roundi(lerpf(float(y0), float(y1), t)), col)
