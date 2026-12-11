extends RefCounted
class_name WorldData

const SAFE_ZONE_RADIUS: float = 22.0
const BOSS_ZONE_MIN_RADIUS: float = 2672.0
const BOSS_ZONE_MAX_RADIUS: float = 2896.0
const ISLAND_SHORE_RADIUS: float = 2916.0
const ARENA_RADIUS: float = 2896.0
const MAX_ARMY: int = 18

const TERRAIN_RING_RADII: Array[float] = [
	0.0, 11.0, 22.0, 36.0, 56.0, 80.0, 106.0, 132.0, 158.0, 184.0, 212.0, 240.0, 268.0,
	320.0, 380.0, 445.0, 515.0, 590.0, 668.0, 748.0,
	805.0, 862.0, 920.0, 978.0, 1036.0, 1094.0, 1158.0, 1228.0,
	1295.0, 1365.0, 1435.0, 1505.0, 1575.0, 1642.0, 1708.0,
	1768.0, 1828.0, 1888.0, 1948.0, 2008.0, 2068.0, 2128.0, 2188.0,
	2255.0, 2325.0, 2395.0, 2465.0, 2535.0, 2602.0, 2668.0,
	2720.0, 2772.0, 2824.0, 2872.0, 2916.0, 2968.0, 3100.0
]
const TERRAIN_SEGMENTS: int = 192

const LAKES: Array = [
	{"name": "Озеро Светлых Вод", "zone": 1, "cx": 128.0, "cz": -92.0, "rx": 50.0, "rz": 40.0, "rot": 0.45, "water_y": 0.35, "depth": 2.4, "swamp": false},
	{"name": "Тихая Заводь", "zone": 1, "cx": -132.0, "cz": 112.0, "rx": 46.0, "rz": 38.0, "rot": -0.52, "water_y": 0.35, "depth": 2.3, "swamp": false},
	{"name": "Топь Мёртвых Вод", "zone": 3, "cx": 710.0, "cz": 675.0, "rx": 125.0, "rz": 102.0, "rot": 0.35, "water_y": 0.15, "depth": 2.3, "swamp": true},
	{"name": "Изумрудный Омут", "zone": 3, "cx": -705.0, "cz": -690.0, "rx": 128.0, "rz": 105.0, "rot": -0.40, "water_y": 0.15, "depth": 2.4, "swamp": true},
	{"name": "Гнилой Плёс", "zone": 3, "cx": -695.0, "cz": 710.0, "rx": 118.0, "rz": 98.0, "rot": 0.72, "water_y": 0.15, "depth": 2.2, "swamp": true},
	{"name": "Трясина Забвения", "zone": 3, "cx": 700.0, "cz": -705.0, "rx": 122.0, "rz": 96.0, "rot": -0.68, "water_y": 0.15, "depth": 2.3, "swamp": true},
	{"name": "Бирюзовая Бухта", "zone": 6, "cx": 1720.0, "cz": 1690.0, "rx": 110.0, "rz": 88.0, "rot": 0.65, "water_y": 0.10, "depth": 2.5, "swamp": false},
	{"name": "Лагуна Прилива", "zone": 6, "cx": -1700.0, "cz": -1680.0, "rx": 108.0, "rz": 86.0, "rot": -0.55, "water_y": 0.10, "depth": 2.5, "swamp": false}
]

static func get_lakes() -> Array:
	return LAKES

static func smoothstep_val(edge0: float, edge1: float, x: float) -> float:
	var span: float = maxf(0.0001, edge1 - edge0)
	var t: float = clampf((x - edge0) / span, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func get_cardinal_road_factor(theta: float, half_width_rad: float) -> float:
	var quarter: float = PI * 0.5
	var nearest: float = roundf(theta / quarter) * quarter
	var diff: float = absf(theta - nearest)
	return 1.0 - smoothstep_val(half_width_rad * 0.45, half_width_rad, diff)

static func get_mountain_trail_factor(r: float, theta: float) -> float:
	# 4 main cardinal trails + 4 gently meandering diagonal mountain switchback trails
	var cardinal: float = get_cardinal_road_factor(theta, 0.18)
	var quarter: float = PI * 0.5
	var diag_shift: float = theta - PI * 0.25 + sin(r * 0.012) * 0.055
	var nearest_diag: float = roundf(diag_shift / quarter) * quarter
	var diff_diag: float = absf(diag_shift - nearest_diag)
	var diag: float = 1.0 - smoothstep_val(0.05, 0.125, diff_diag)
	return maxf(cardinal, diag)

static func get_lake_eval(x: float, z: float) -> Dictionary:
	var r: float = sqrt(x * x + z * z)
	var start_idx: int = 0
	var end_idx: int = 0
	if r <= 275.0:
		start_idx = 0
		end_idx = 2
	elif r >= 700.0 and r <= 1265.0:
		start_idx = 2
		end_idx = 6
	elif r >= 2140.0 and r <= 2700.0:
		start_idx = 6
		end_idx = 8
	else:
		return {"d_norm": 99.0, "water_y": -999.0, "depth": 0.0, "swamp": false}

	var best_d: float = 99.0
	var best_wy: float = -999.0
	var best_depth: float = 0.0
	var best_swamp: bool = false

	for i: int in range(start_idx, end_idx):
		var lk: Dictionary = LAKES[i] as Dictionary
		var dx: float = x - float(lk["cx"])
		var dz: float = z - float(lk["cz"])
		var rx: float = float(lk["rx"])
		var rz: float = float(lk["rz"])
		var max_r: float = maxf(rx, rz) * 1.45
		if absf(dx) > max_r or absf(dz) > max_r:
			continue
		var rot: float = float(lk["rot"])
		var cs: float = cos(rot)
		var sn: float = sin(rot)
		var lx: float = dx * cs + dz * sn
		var lz: float = -dx * sn + dz * cs
		var nx: float = lx / rx
		var nz: float = lz / rz
		var base_d: float = sqrt(nx * nx + nz * nz)
		var ang: float = atan2(nz, nx)
		# Natural organic shoreline curvature without sharp polygons
		var wobble: float = 1.0 + sin(ang * 3.0 + rot * 2.0) * 0.08 + cos(ang * 5.0 - rot) * 0.04
		var d_norm: float = base_d / wobble
		if d_norm < best_d:
			best_d = d_norm
			best_wy = float(lk["water_y"])
			best_depth = float(lk["depth"])
			best_swamp = bool(lk["swamp"])

	return {"d_norm": best_d, "water_y": best_wy, "depth": best_depth, "swamp": best_swamp}

static func get_water_level_at(x: float, z: float) -> float:
	var r: float = sqrt(x * x + z * z)
	if r >= ISLAND_SHORE_RADIUS - 32.0:
		return -0.35
	var lk: Dictionary = get_lake_eval(x, z)
	if float(lk["d_norm"]) <= 1.04:
		return float(lk["water_y"])
	return -999.0

static func get_terrain_height(x: float, z: float) -> float:
	return ground_height_at(x, z)

static func _base_ground_height(x: float, z: float, r: float, theta: float) -> float:
	var road_zone1: float = get_cardinal_road_factor(theta, 0.085)
	var trail_mtn: float = get_mountain_trail_factor(r, theta)

	var hill_base: float = 1.15 + sin(x * 0.034) * cos(z * 0.034) * 1.45 + sin(r * 0.045) * 0.45
	var steppe_h: float = hill_base * (1.0 - road_zone1 * 0.78) + 0.35 * road_zone1

	var waste_h: float = 1.25 + sin(x * 0.028) * sin(z * 0.028) * 1.65 + cos(theta * 6.0) * 0.75

	# Marshland stays mostly 0.45..1.55m above water so carved lakes have clean sandy/muddy shores
	var swamp_h: float = 0.78 + sin(x * 0.026) * cos(z * 0.026) * 0.48 + sin(theta * 8.0 + r * 0.016) * 0.28

	# Realistic foothills with terraced rocky ledges climbing smoothly toward mountains
	var foothill_progress: float = smoothstep_val(1228.0, 1708.0, r)
	var hill_waves: float = sin(x * 0.024) * cos(z * 0.024) * 1.55 + cos(theta * 7.0 + r * 0.01) * 0.75
	var ledge_step: float = sin(foothill_progress * 10.0) * 0.28 * (1.0 - trail_mtn * 0.85)
	var foothill_raw: float = 1.15 + foothill_progress * 5.8 + hill_waves + ledge_step
	var foothill_trail_h: float = 1.0 + foothill_progress * 5.4 + sin(r * 0.03) * 0.22
	var foothill_h: float = foothill_raw * (1.0 - trail_mtn * 0.80) + foothill_trail_h * (trail_mtn * 0.80)

	# High rocky mountains with walkable switchback/cardinal trails
	var mountain_env: float = sin(smoothstep_val(1700.0, 2196.0, r) * PI)
	var ridge_crags: float = 0.70 + 0.30 * sin(x * 0.038 + z * 0.034) + 0.14 * cos(x * 0.075 - z * 0.068)
	var raw_peak: float = 6.6 + mountain_env * 19.2 * ridge_crags
	var pass_t: float = smoothstep_val(1708.0, 2188.0, r)
	var pass_crest: float = sin(pass_t * PI) * 2.6
	var pass_path_h: float = 6.4 * (1.0 - pass_t) + 3.8 * pass_t + pass_crest
	var mountain_h: float = raw_peak * (1.0 - trail_mtn * 0.90) + pass_path_h * (trail_mtn * 0.90)

	# Coast & gentle beach access exits leading smoothly to sandy beaches
	var coast_progress: float = smoothstep_val(2188.0, 2668.0, r)
	var coast_start: float = 6.4 * (1.0 - trail_mtn * 0.45) + 3.8 * (trail_mtn * 0.45)
	var coast_raw: float = coast_start * (1.0 - coast_progress) + 1.05 * coast_progress + sin(x * 0.028 + z * 0.026) * 0.65 * (1.0 - coast_progress * 0.75)
	var coast_exit_h: float = 3.8 * (1.0 - coast_progress) + 1.0 * coast_progress
	var coast_h: float = coast_raw * (1.0 - trail_mtn * 0.75) + coast_exit_h * (trail_mtn * 0.75)

	var beach_progress: float = smoothstep_val(2668.0, ISLAND_SHORE_RADIUS, r)
	var beach_h: float = 1.05 * (1.0 - beach_progress) - 0.36 * beach_progress + sin(theta * 14.0) * 0.10 * (1.0 - beach_progress)

	if r < 268.0:
		var w: float = smoothstep_val(SAFE_ZONE_RADIUS + 0.8, 36.0, r)
		var w_next: float = smoothstep_val(238.0, 268.0, r)
		return steppe_h * w * (1.0 - w_next) + waste_h * w_next
	if r < 748.0:
		var w_next: float = smoothstep_val(712.0, 748.0, r)
		return waste_h * (1.0 - w_next) + swamp_h * w_next
	if r < 1228.0:
		var w_next: float = smoothstep_val(1190.0, 1228.0, r)
		return swamp_h * (1.0 - w_next) + foothill_h * w_next
	if r < 1708.0:
		var w_next: float = smoothstep_val(1670.0, 1708.0, r)
		return foothill_h * (1.0 - w_next) + mountain_h * w_next
	if r < 2188.0:
		var w_next: float = smoothstep_val(2150.0, 2188.0, r)
		return mountain_h * (1.0 - w_next) + coast_h * w_next
	if r < 2668.0:
		var w_next: float = smoothstep_val(2630.0, 2668.0, r)
		return coast_h * (1.0 - w_next) + beach_h * w_next
	if r <= ISLAND_SHORE_RADIUS + 10.0:
		return beach_h

	var sea_drop: float = smoothstep_val(ISLAND_SHORE_RADIUS + 10.0, ISLAND_SHORE_RADIUS + 110.0, r)
	return -0.36 - sea_drop * 4.5

static func ground_height_at(x: float, z: float) -> float:
	var r: float = sqrt(x * x + z * z)
	if r <= SAFE_ZONE_RADIUS + 0.8:
		return 0.0

	var theta: float = atan2(z, x)
	var base_h: float = _base_ground_height(x, z, r, theta)

	# Carve smooth organic lake basins with gentle sandy-pebble shoreline ramps
	var lk: Dictionary = get_lake_eval(x, z)
	var d_norm: float = float(lk["d_norm"])
	if d_norm < 1.38:
		var water_y: float = float(lk["water_y"])
		var depth: float = float(lk["depth"])
		var shore_level: float = water_y + 0.22
		var bottom_level: float = water_y - depth
		var outer_blend: float = 1.0 - smoothstep_val(0.95, 1.38, d_norm)
		var basin_blend: float = 1.0 - smoothstep_val(0.38, 1.05, d_norm)
		var lake_profile: float = lerpf(shore_level, bottom_level, basin_blend)
		return lerpf(base_h, lake_profile, outer_blend)

	return base_h

static func get_biome_color(r: float, x: float, z: float, y: float) -> Color:
	var theta: float = atan2(z, x)
	var road_zone1: float = get_cardinal_road_factor(theta, 0.085)
	var trail_mtn: float = get_mountain_trail_factor(r, theta)
	var noise: float = sin(x * 0.045 + z * 0.038) * 0.024 + cos(x * 0.019 - z * 0.025) * 0.018

	var safe_col: Color = Color(0.39, 0.45, 0.55)
	var grass_raw: Color = Color(0.24, 0.52, 0.18).lerp(Color(0.35, 0.62, 0.24), clampf(0.5 + noise * 7.0, 0.0, 1.0))
	var cobble_var: float = sin(x * 1.15) * cos(z * 1.15) * 0.045
	var road_col: Color = Color(clampf(0.54 + cobble_var, 0.0, 1.0), clampf(0.47 + cobble_var, 0.0, 1.0), clampf(0.36 + cobble_var * 0.8, 0.0, 1.0))
	var steppe_col: Color = grass_raw.lerp(road_col, road_zone1 * 0.84)

	var ember: float = maxf(0.0, sin(x * 0.05) * cos(z * 0.05)) * 0.12
	var waste_col: Color = Color(clampf(0.38 + ember + noise, 0.0, 1.0), clampf(0.22 + ember * 0.35 + noise * 0.6, 0.0, 1.0), clampf(0.18 + noise * 0.5, 0.0, 1.0))
	var swamp_col: Color = Color(clampf(0.17 + noise * 0.5, 0.0, 1.0), clampf(0.41 + noise, 0.0, 1.0), clampf(0.24 + noise * 0.5, 0.0, 1.0))

	# Foothills blend lush moss-grass into rocky stone ridges
	var f_t: float = smoothstep_val(1228.0, 1708.0, r)
	var foothill_grass: Color = Color(clampf(0.29 + noise, 0.0, 1.0), clampf(0.45 + noise, 0.0, 1.0), clampf(0.28 + noise * 0.5, 0.0, 1.0))
	var foothill_rock: Color = Color(clampf(0.42 + noise, 0.0, 1.0), clampf(0.45 + noise, 0.0, 1.0), clampf(0.50 + noise, 0.0, 1.0))
	var foothill_base: Color = foothill_grass.lerp(foothill_rock, smoothstep_val(2.2, 6.2, y) * 0.72 + f_t * 0.25)
	var trail_col: Color = Color(clampf(0.56 + cobble_var + noise * 0.4, 0.0, 1.0), clampf(0.50 + cobble_var + noise * 0.4, 0.0, 1.0), clampf(0.40 + cobble_var * 0.8 + noise * 0.3, 0.0, 1.0))
	var foothill_col: Color = foothill_base.lerp(trail_col, trail_mtn * 0.74)

	# Rocky slopes + snow peaks, with clear brown-grey gravel mountain trails
	var snow: float = smoothstep_val(12.0, 18.0, y) * (1.0 - trail_mtn * 0.90)
	var rock_col: Color = Color(clampf(0.40 + snow * 0.52 + noise, 0.0, 1.0), clampf(0.43 + snow * 0.51 + noise, 0.0, 1.0), clampf(0.49 + snow * 0.48 + noise, 0.0, 1.0))
	var mountain_col: Color = rock_col.lerp(trail_col, trail_mtn * 0.85)

	var t_coast: float = smoothstep_val(2188.0, 2668.0, r)
	var green_near: float = (1.0 - smoothstep_val(2188.0, 2460.0, r)) * 0.22
	var coast_raw: Color = Color(clampf(0.36 - green_near * 0.35 + t_coast * 0.48 + noise, 0.0, 1.0), clampf(0.48 + green_near * 0.32 + t_coast * 0.26 + noise, 0.0, 1.0), clampf(0.29 + t_coast * 0.16 + noise, 0.0, 1.0))
	var coast_col: Color = coast_raw.lerp(Color(0.76, 0.68, 0.46), trail_mtn * t_coast * 0.65)

	var wet: float = smoothstep_val(2865.0, ISLAND_SHORE_RADIUS + 8.0, r)
	var beach_col: Color = Color(clampf(0.93 - wet * 0.26 + noise, 0.0, 1.0), clampf(0.80 - wet * 0.22 + noise, 0.0, 1.0), clampf(0.49 - wet * 0.14 + noise, 0.0, 1.0))
	var sea_col: Color = Color(0.08, 0.36, 0.52)

	var base_col: Color
	if r <= SAFE_ZONE_RADIUS:
		base_col = safe_col
	elif r < 268.0:
		var c0: Color = safe_col.lerp(steppe_col, smoothstep_val(SAFE_ZONE_RADIUS, 36.0, r))
		base_col = c0.lerp(waste_col, smoothstep_val(234.0, 268.0, r))
	elif r < 748.0:
		base_col = waste_col.lerp(swamp_col, smoothstep_val(710.0, 748.0, r))
	elif r < 1228.0:
		base_col = swamp_col.lerp(foothill_col, smoothstep_val(1190.0, 1228.0, r))
	elif r < 1708.0:
		base_col = foothill_col.lerp(mountain_col, smoothstep_val(1670.0, 1708.0, r))
	elif r < 2188.0:
		base_col = mountain_col.lerp(coast_col, smoothstep_val(2150.0, 2188.0, r))
	elif r < 2668.0:
		base_col = coast_col.lerp(beach_col, smoothstep_val(2630.0, 2668.0, r))
	elif r <= ISLAND_SHORE_RADIUS + 10.0:
		base_col = beach_col.lerp(sea_col, smoothstep_val(ISLAND_SHORE_RADIUS - 4.0, ISLAND_SHORE_RADIUS + 10.0, r))
	else:
		base_col = sea_col

	# Smooth sandy-pebble beach & deep-lake gradient around lake edges
	var lk: Dictionary = get_lake_eval(x, z)
	var d_norm: float = float(lk["d_norm"])
	if d_norm < 1.32:
		var is_sw: bool = bool(lk["swamp"])
		var sand_col: Color = Color(0.52, 0.50, 0.36) if is_sw else Color(0.84, 0.76, 0.53)
		var pebble_col: Color = Color(0.32, 0.38, 0.32) if is_sw else Color(0.48, 0.54, 0.50)
		var deep_col: Color = Color(0.11, 0.24, 0.22) if is_sw else Color(0.12, 0.30, 0.38)
		var lake_col: Color
		if d_norm > 0.94:
			var t_sh: float = smoothstep_val(0.94, 1.12, d_norm)
			lake_col = pebble_col.lerp(sand_col, t_sh)
		else:
			var t_dp: float = smoothstep_val(0.45, 0.94, d_norm)
			lake_col = deep_col.lerp(pebble_col, t_dp)
		var edge_w: float = 1.0 - smoothstep_val(1.06, 1.32, d_norm)
		return base_col.lerp(lake_col, edge_w)

	return base_col

static func get_zone_specs() -> Array:
	var specs: Array = [
		{
			"level": 1,
			"min_mob_level": 1,
			"max_mob_level": 5,
			"type_id": "steppe_beast",
			"biome_name": "Зелёное предгорье",
			"name": "Степной хищник",
			"boss_title": "Король грибов",
			"base_hp": 80.0,
			"damage": 10.0,
			"speed": 4.4,
			"attack_range": 2.0,
			"attack_cooldown": 1.25,
			"is_ranged": false,
			"accent": Color(0.85, 0.47, 0.02),
			"min_radius": 28.0,
			"max_radius": 268.0,
			"miniboss_count": 8,
			"mob_count": 180,
			"normal_variants": ["bunny", "frog", "birb"],
			"boss_variant": "mushroom_king"
		},
		{
			"level": 2,
			"min_mob_level": 6,
			"max_mob_level": 10,
			"type_id": "wasteland_demon",
			"biome_name": "Пустошь",
			"name": "Демон пустоши",
			"boss_title": "Орк-череп",
			"base_hp": 115.0,
			"damage": 14.0,
			"speed": 4.6,
			"attack_range": 2.15,
			"attack_cooldown": 1.3,
			"is_ranged": false,
			"accent": Color(0.98, 0.45, 0.09),
			"min_radius": 274.0,
			"max_radius": 748.0,
			"miniboss_count": 20,
			"mob_count": 720,
			"normal_variants": ["cactoro", "tribal", "dino", "orc"],
			"boss_variant": "orc_skull"
		},
		{
			"level": 3,
			"min_mob_level": 11,
			"max_mob_level": 15,
			"type_id": "bog_crawler",
			"biome_name": "Болото",
			"name": "Болотный ползун",
			"boss_title": "Древняя гидра топей",
			"base_hp": 155.0,
			"damage": 17.0,
			"speed": 4.2,
			"attack_range": 2.2,
			"attack_cooldown": 1.35,
			"is_ranged": false,
			"accent": Color(0.52, 0.80, 0.09),
			"min_radius": 754.0,
			"max_radius": 1228.0,
			"miniboss_count": 28,
			"mob_count": 1050,
			"normal_variants": ["fish", "frog", "tribal"],
			"boss_variant": "fish"
		},
		{
			"level": 4,
			"min_mob_level": 16,
			"max_mob_level": 20,
			"type_id": "crag_golem",
			"biome_name": "Предгорье",
			"name": "Каменный страж",
			"boss_title": "Демон вершин",
			"base_hp": 210.0,
			"damage": 21.0,
			"speed": 4.1,
			"attack_range": 2.4,
			"attack_cooldown": 1.55,
			"is_ranged": false,
			"accent": Color(0.22, 0.74, 0.97),
			"min_radius": 1234.0,
			"max_radius": 1708.0,
			"miniboss_count": 28,
			"mob_count": 1020,
			"normal_variants": ["ninja", "alien", "orc"],
			"boss_variant": "demon"
		},
		{
			"level": 5,
			"min_mob_level": 21,
			"max_mob_level": 25,
			"type_id": "mountain_dragon",
			"biome_name": "Горы",
			"name": "Горный страж",
			"boss_title": "Владыка вершин",
			"base_hp": 195.0,
			"damage": 24.0,
			"speed": 4.7,
			"attack_range": 9.5,
			"attack_cooldown": 1.65,
			"is_ranged": true,
			"accent": Color(0.96, 0.25, 0.37),
			"min_radius": 1714.0,
			"max_radius": 2188.0,
			"miniboss_count": 28,
			"mob_count": 980,
			"normal_variants": ["yeti", "blue_demon", "ninja", "alien"],
			"boss_variant": "demon"
		},
		{
			"level": 6,
			"min_mob_level": 26,
			"max_mob_level": 30,
			"type_id": "coastal_reaver",
			"biome_name": "Берег",
			"name": "Береговой разоритель",
			"boss_title": "Повелитель прибоя",
			"base_hp": 255.0,
			"damage": 28.0,
			"speed": 4.5,
			"attack_range": 2.35,
			"attack_cooldown": 1.45,
			"is_ranged": false,
			"accent": Color(0.18, 0.83, 0.75),
			"min_radius": 2194.0,
			"max_radius": 2668.0,
			"miniboss_count": 30,
			"mob_count": 1020,
			"normal_variants": ["fish", "tribal", "blue_demon"],
			"boss_variant": "fish"
		}
	]
	return specs

static func get_monster_defs() -> Dictionary:
	return {
		"bunny": {"path": "res://assets/models/monsters/Bunny.fbx", "label": "Кролик", "height": 1.35, "hover": 0.0, "color": Color(0.92, 0.88, 0.84)},
		"frog": {"path": "res://assets/models/monsters/Frog.fbx", "label": "Лягушка", "height": 1.30, "hover": 0.0, "color": Color(0.30, 0.78, 0.32)},
		"birb": {"path": "res://assets/models/monsters/Birb.fbx", "label": "Птиц", "height": 1.25, "hover": 0.0, "color": Color(0.36, 0.78, 0.96)},
		"mushroom_king": {"path": "res://assets/models/monsters/MushroomKing.fbx", "label": "Король грибов", "height": 2.60, "hover": 0.0, "color": Color(0.92, 0.32, 0.30)},
		"cactoro": {"path": "res://assets/models/monsters/Cactoro.fbx", "label": "Какторо", "height": 1.70, "hover": 0.0, "color": Color(0.30, 0.76, 0.34)},
		"tribal": {"path": "res://assets/models/monsters/Tribal.fbx", "label": "Племенной воин", "height": 1.80, "hover": 0.0, "color": Color(0.45, 0.62, 0.18)},
		"dino": {"path": "res://assets/models/monsters/Dino.fbx", "label": "Динозавр", "height": 2.00, "hover": 0.0, "color": Color(0.32, 0.76, 0.34)},
		"orc": {"path": "res://assets/models/monsters/Orc.fbx", "label": "Орк", "height": 2.10, "hover": 0.0, "color": Color(0.44, 0.64, 0.20)},
		"orc_skull": {"path": "res://assets/models/monsters/Orc_Skull.fbx", "label": "Орк-череп", "height": 2.50, "hover": 0.0, "color": Color(0.88, 0.84, 0.78)},
		"yeti": {"path": "res://assets/models/monsters/Yeti.fbx", "label": "Йети", "height": 2.30, "hover": 0.0, "color": Color(0.93, 0.96, 0.99)},
		"blue_demon": {"path": "res://assets/models/monsters/BlueDemon.fbx", "label": "Синий демон", "height": 2.15, "hover": 0.0, "color": Color(0.14, 0.56, 0.94)},
		"ninja": {"path": "res://assets/models/monsters/Ninja.fbx", "label": "Ниндзя", "height": 1.80, "hover": 0.0, "color": Color(0.47, 0.56, 0.62)},
		"alien": {"path": "res://assets/models/monsters/Alien.fbx", "label": "Пришелец", "height": 1.70, "hover": 0.0, "color": Color(0.45, 0.85, 0.80)},
		"demon": {"path": "res://assets/models/monsters/Demon.fbx", "label": "Демон вершин", "height": 2.65, "hover": 0.0, "color": Color(0.84, 0.16, 0.16)},
		"fish": {"path": "res://assets/models/monsters/Fish.fbx", "label": "Рыба-хищник", "height": 1.25, "hover": 0.15, "color": Color(0.32, 0.76, 0.95)}
	}

static func get_tier_specs() -> Dictionary:
	return {
		"light": {"label": "Лёгкий", "hp_mult": 0.75, "dmg_mult": 0.75, "scale_mult": 0.92, "xp": 18, "color": Color(0.58, 0.64, 0.72)},
		"medium": {"label": "Средний", "hp_mult": 1.10, "dmg_mult": 1.00, "scale_mult": 1.04, "xp": 30, "color": Color(0.13, 0.77, 0.37)},
		"heavy": {"label": "Тяжёлый", "hp_mult": 1.65, "dmg_mult": 1.30, "scale_mult": 1.18, "xp": 48, "color": Color(0.22, 0.74, 0.97)},
		"elite": {"label": "Элитный", "hp_mult": 2.35, "dmg_mult": 1.60, "scale_mult": 1.32, "xp": 85, "color": Color(0.66, 0.33, 0.97)},
		"miniboss": {"label": "Мини-босс", "hp_mult": 3.40, "dmg_mult": 1.95, "scale_mult": 1.50, "xp": 155, "color": Color(0.98, 0.45, 0.09)},
		"boss": {"label": "Босс", "hp_mult": 5.50, "dmg_mult": 2.40, "scale_mult": 1.78, "xp": 380, "color": Color(0.96, 0.62, 0.04)}
	}

static func get_nature_specs() -> Dictionary:
	return {
		"CommonTree_1": {"path": "res://assets/models/nature/CommonTree_1.fbx", "height": 6.4, "sink": 0.04, "trunk": Color(0.47, 0.33, 0.23), "foliage": Color(0.25, 0.56, 0.26)},
		"CommonTree_2": {"path": "res://assets/models/nature/CommonTree_2.fbx", "height": 6.8, "sink": 0.04, "trunk": Color(0.47, 0.33, 0.23), "foliage": Color(0.30, 0.62, 0.27)},
		"CommonTree_3": {"path": "res://assets/models/nature/CommonTree_3.fbx", "height": 7.2, "sink": 0.04, "trunk": Color(0.47, 0.33, 0.23), "foliage": Color(0.22, 0.52, 0.28)},
		"DeadTree_1": {"path": "res://assets/models/nature/DeadTree_1.fbx", "height": 6.8, "sink": 0.05, "trunk": Color(0.44, 0.30, 0.22), "foliage": Color(0.44, 0.30, 0.22)},
		"DeadTree_2": {"path": "res://assets/models/nature/DeadTree_2.fbx", "height": 7.4, "sink": 0.05, "trunk": Color(0.42, 0.28, 0.20), "foliage": Color(0.42, 0.28, 0.20)},
		"TwistedTree_1": {"path": "res://assets/models/nature/TwistedTree_1.fbx", "height": 7.5, "sink": 0.04, "trunk": Color(0.38, 0.28, 0.22), "foliage": Color(0.20, 0.48, 0.26)},
		"TwistedTree_2": {"path": "res://assets/models/nature/TwistedTree_2.fbx", "height": 7.8, "sink": 0.04, "trunk": Color(0.38, 0.28, 0.22), "foliage": Color(0.24, 0.52, 0.28)},
		"Pine_1": {"path": "res://assets/models/nature/Pine_1.fbx", "height": 6.6, "sink": 0.04, "trunk": Color(0.45, 0.31, 0.21), "foliage": Color(0.18, 0.48, 0.25)},
		"Pine_2": {"path": "res://assets/models/nature/Pine_2.fbx", "height": 6.8, "sink": 0.04, "trunk": Color(0.45, 0.31, 0.21), "foliage": Color(0.20, 0.52, 0.27)},
		"Pine_3": {"path": "res://assets/models/nature/Pine_3.fbx", "height": 7.0, "sink": 0.04, "trunk": Color(0.45, 0.31, 0.21), "foliage": Color(0.24, 0.56, 0.34)},
		"Bush_Common": {"path": "res://assets/models/nature/Bush_Common.fbx", "height": 1.35, "sink": 0.14, "trunk": Color(0.24, 0.55, 0.25), "foliage": Color(0.26, 0.58, 0.27)},
		"Bush_Common_Flowers": {"path": "res://assets/models/nature/Bush_Common_Flowers.fbx", "height": 1.40, "sink": 0.14, "trunk": Color(0.26, 0.58, 0.27), "foliage": Color(0.92, 0.72, 0.31)},
		"Grass_Common_Short": {"path": "res://assets/models/nature/Grass_Common_Short.fbx", "height": 0.72, "sink": 0.05, "trunk": Color(0.30, 0.62, 0.26), "foliage": Color(0.30, 0.62, 0.26)},
		"Grass_Common_Tall": {"path": "res://assets/models/nature/Grass_Common_Tall.fbx", "height": 1.05, "sink": 0.05, "trunk": Color(0.32, 0.65, 0.27), "foliage": Color(0.32, 0.65, 0.27)},
		"Grass_Wispy_Tall": {"path": "res://assets/models/nature/Grass_Wispy_Tall.fbx", "height": 1.00, "sink": 0.05, "trunk": Color(0.48, 0.66, 0.32), "foliage": Color(0.48, 0.66, 0.32)},
		"Fern_1": {"path": "res://assets/models/nature/Fern_1.fbx", "height": 1.15, "sink": 0.09, "trunk": Color(0.22, 0.54, 0.28), "foliage": Color(0.22, 0.54, 0.28)},
		"Flower_3_Group": {"path": "res://assets/models/nature/Flower_3_Group.fbx", "height": 0.82, "sink": 0.05, "trunk": Color(0.92, 0.74, 0.28), "foliage": Color(0.92, 0.74, 0.28)},
		"Mushroom_Common": {"path": "res://assets/models/nature/Mushroom_Common.fbx", "height": 0.65, "sink": 0.06, "trunk": Color(0.91, 0.87, 0.78), "foliage": Color(0.86, 0.31, 0.29)},
		"Rock_Medium_1": {"path": "res://assets/models/nature/Rock_Medium_1.fbx", "height": 1.75, "sink": 0.16, "trunk": Color(0.52, 0.54, 0.56), "foliage": Color(0.52, 0.54, 0.56)},
		"Rock_Medium_2": {"path": "res://assets/models/nature/Rock_Medium_2.fbx", "height": 1.65, "sink": 0.12, "trunk": Color(0.46, 0.48, 0.52), "foliage": Color(0.46, 0.48, 0.52)}
	}

static func get_zone_info_by_radius(r: float) -> Dictionary:
	if r <= SAFE_ZONE_RADIUS:
		return {"level": 0, "name": "Безопасная зона (Святилище)", "in_safe": true}
	var specs: Array = get_zone_specs()
	for spec_raw in specs:
		var spec: Dictionary = spec_raw as Dictionary
		var max_r: float = float(spec["max_radius"])
		if r <= max_r + 3.0:
			return {
				"level": int(spec["level"]),
				"name": "Зона %d · %s (%d–%d ур.)" % [int(spec["level"]), str(spec["biome_name"]), int(spec["min_mob_level"]), int(spec["max_mob_level"])],
				"in_safe": false
			}
	return {"level": 7, "name": "Зона 7 · Пляж острова (Боссы 31–32 ур.)", "in_safe": false}

static func get_talent_defs() -> Array:
	var defs: Array = [
		{"id": "minion_ranks", "branch": "army", "row": 0, "col": 1, "name": "Призыв миньонов", "desc": "Ранг 1 даёт 3 миньона, далее +1 скелет за ранг (до 6).", "per_rank": "+1 скелет-воин к отряду", "max_rank": 4, "min_level": 1, "req_id": "", "req_rank": 0},
		{"id": "tank_ranks", "branch": "army", "row": 1, "col": 0, "name": "Авангард: Танки", "desc": "Открывает призыв 1, затем 2 бронированных скелетов-танков.", "per_rank": "+1 слот танка в строю", "max_rank": 2, "min_level": 2, "req_id": "minion_ranks", "req_rank": 1},
		{"id": "crossbow_ranks", "branch": "army", "row": 1, "col": 2, "name": "Арбалетчики Плети", "desc": "Открывает от 1 до 5 стрелков-арбалетчиков дальнего боя.", "per_rank": "+1 слот арбалетчика", "max_rank": 5, "min_level": 2, "req_id": "minion_ranks", "req_rank": 1},
		{"id": "mage_ranks", "branch": "army", "row": 2, "col": 1, "name": "Скелеты-маги", "desc": "Призывает от 1 до 5 скелетов-магов для огненных залпов.", "per_rank": "+1 слот мага", "max_rank": 5, "min_level": 2, "req_id": "minion_ranks", "req_rank": 2},
		{"id": "unholy_might", "branch": "army", "row": 3, "col": 0, "name": "Нечестивая мощь", "desc": "Увеличивает силу атаки всей призванной нежити на 15% за ранг.", "per_rank": "+15% урона миньонов", "max_rank": 3, "min_level": 3, "req_id": "tank_ranks", "req_rank": 1},
		{"id": "legion", "branch": "army", "row": 4, "col": 1, "name": "Легион Нежити", "desc": "+2 миньона к армии (до 18 всего) и +35% урона армии.", "per_rank": "+2 миньона и +35% урона", "max_rank": 1, "min_level": 4, "req_id": "mage_ranks", "req_rank": 2},

		{"id": "skull_mastery", "branch": "magic", "row": 0, "col": 1, "name": "Власть синего черепа", "desc": "+18% к силе заклинаний и -2 маны за бросок Синего черепа.", "per_rank": "+18% магии и -2 маны", "max_rank": 3, "min_level": 1, "req_id": "", "req_rank": 0},
		{"id": "mana_well", "branch": "magic", "row": 1, "col": 0, "name": "Источник Бездны", "desc": "+45 к макс. мане и +30% скорости восстановления маны.", "per_rank": "+45 маны и +30% реген", "max_rank": 3, "min_level": 1, "req_id": "skull_mastery", "req_rank": 1},
		{"id": "dark_crit", "branch": "magic", "row": 1, "col": 2, "name": "Леденящий крит", "desc": "+6% шанса критического удара заклинаний (1.75x урона) за ранг.", "per_rank": "+6% крит. удара закл.", "max_rank": 5, "min_level": 2, "req_id": "skull_mastery", "req_rank": 1},
		{"id": "bone_nova_power", "branch": "magic", "row": 2, "col": 1, "name": "Мощь Кост. взрыва", "desc": "+22% урона Костяного взрыва и -0.8 сек. перезарядки за ранг.", "per_rank": "+22% урона и -0.8с КД", "max_rank": 3, "min_level": 2, "req_id": "mana_well", "req_rank": 1},
		{"id": "mana_efficiency", "branch": "magic", "row": 3, "col": 2, "name": "Тёмная экономия", "desc": "Снижает затраты маны на все способности на 10% за ранг.", "per_rank": "-10% расхода маны", "max_rank": 3, "min_level": 3, "req_id": "dark_crit", "req_rank": 2},
		{"id": "frost_nova_skull", "branch": "magic", "row": 4, "col": 1, "name": "Леденящий череп", "desc": "Синий череп взрывается при попадании в радиусе 4.5 м и замедляет.", "per_rank": "АоЕ-взрыв черепа 4.5 м", "max_rank": 1, "min_level": 4, "req_id": "bone_nova_power", "req_rank": 1},

		{"id": "bone_armor", "branch": "blood", "row": 0, "col": 1, "name": "Костяной бастион", "desc": "+8% ОЗ и +15 брони некроманту, +15% ОЗ миньонам за ранг.", "per_rank": "+8% ОЗ, +15 брони, +15% ОЗ армии", "max_rank": 5, "min_level": 1, "req_id": "", "req_rank": 0},
		{"id": "bone_shield", "branch": "blood", "row": 1, "col": 1, "name": "Костяной щит", "desc": "Снижает урон на 45%/55% и ускоряет бег на 18%.", "per_rank": "Открывает / усиливает Щит", "max_rank": 2, "min_level": 2, "req_id": "bone_armor", "req_rank": 1},
		{"id": "soul_harvest", "branch": "blood", "row": 2, "col": 0, "name": "Жатва душ", "desc": "Убийство врага восполняет +14 маны и +18 ОЗ за ранг.", "per_rank": "+14 маны и +18 ОЗ за убийство", "max_rank": 3, "min_level": 2, "req_id": "bone_shield", "req_rank": 1},
		{"id": "heal_mastery", "branch": "blood", "row": 2, "col": 2, "name": "Узы смерти", "desc": "Усиливает Тёмное лечение на 20% за ранг.", "per_rank": "+20% силы лечения", "max_rank": 3, "min_level": 2, "req_id": "bone_shield", "req_rank": 1},
		{"id": "minion_vampirism", "branch": "blood", "row": 3, "col": 1, "name": "Кровавый пакт", "desc": "Некромант исцеляется на 6% от урона своей армии за ранг.", "per_rank": "+6% вампиризма от армии", "max_rank": 3, "min_level": 3, "req_id": "soul_harvest", "req_rank": 1},
		{"id": "dark_pact", "branch": "blood", "row": 4, "col": 1, "name": "Тёмный властелин", "desc": "Заклинания лечат на 25% от урона и дают +120 макс. ОЗ.", "per_rank": "25% вампиризм закл. и +120 ОЗ", "max_rank": 1, "min_level": 4, "req_id": "minion_vampirism", "req_rank": 1}
	]
	return defs
