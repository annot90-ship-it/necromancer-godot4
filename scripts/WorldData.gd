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
	312.0, 360.0, 412.0, 466.0, 522.0, 578.0, 634.0, 690.0, 748.0,
	800.0, 852.0, 906.0, 960.0, 1014.0, 1068.0, 1122.0, 1175.0, 1228.0,
	1284.0, 1342.0, 1400.0, 1460.0, 1520.0, 1582.0, 1645.0, 1708.0,
	1762.0, 1816.0, 1870.0, 1924.0, 1978.0, 2032.0, 2085.0, 2136.0, 2188.0,
	2248.0, 2308.0, 2368.0, 2428.0, 2488.0, 2548.0, 2608.0, 2668.0,
	2714.0, 2760.0, 2806.0, 2852.0, 2896.0, 2936.0, 2996.0, 3120.0
]
const TERRAIN_SEGMENTS: int = 112

# 12m sampled height grid covering the playable island; bilinear reads are allocation-free.
const HEIGHT_CACHE_MIN: float = -3136.0
const HEIGHT_CACHE_CELL: float = 12.0
const HEIGHT_CACHE_WIDTH: int = 523
const HEIGHT_CACHE_COUNT: int = HEIGHT_CACHE_WIDTH * HEIGHT_CACHE_WIDTH
static var _height_cache: PackedFloat32Array = PackedFloat32Array()
static var _height_cache_ready: bool = false
static var _height_cache_task_id: int = -1

# Scene registries replace repeated SceneTree group scans in every enemy/minion AI tick.
static var _cached_player: Node3D = null
static var _cached_minions: Array[Node3D] = []
static var _cached_active_enemies: Array[Node3D] = []

const LAKES: Array = [
	{"name": "Озеро Светлых Вод", "zone": 1, "cx": 128.0, "cz": -92.0, "rx": 48.0, "rz": 38.0, "rot": 0.45, "water_y": 0.35, "depth": 2.3, "swamp": false},
	{"name": "Тихая Заводь", "zone": 1, "cx": -132.0, "cz": 112.0, "rx": 44.0, "rz": 36.0, "rot": -0.52, "water_y": 0.35, "depth": 2.2, "swamp": false},
	{"name": "Топь Мёртвых Вод", "zone": 2, "cx": 368.0, "cz": 348.0, "rx": 96.0, "rz": 78.0, "rot": 0.35, "water_y": 0.15, "depth": 2.2, "swamp": true},
	{"name": "Изумрудный Омут", "zone": 2, "cx": -362.0, "cz": -352.0, "rx": 98.0, "rz": 80.0, "rot": -0.40, "water_y": 0.15, "depth": 2.3, "swamp": true},
	{"name": "Гнилой Плёс", "zone": 2, "cx": -352.0, "cz": 368.0, "rx": 92.0, "rz": 76.0, "rot": 0.72, "water_y": 0.15, "depth": 2.1, "swamp": true},
	{"name": "Трясина Забвения", "zone": 2, "cx": 358.0, "cz": -364.0, "rx": 94.0, "rz": 74.0, "rot": -0.68, "water_y": 0.15, "depth": 2.2, "swamp": true},
	{"name": "Ледяная Бухта", "zone": 6, "cx": 1720.0, "cz": 1690.0, "rx": 106.0, "rz": 86.0, "rot": 0.65, "water_y": 0.25, "depth": 2.6, "swamp": false},
	{"name": "Глубокий Фьорд", "zone": 6, "cx": -1700.0, "cz": -1680.0, "rx": 104.0, "rz": 84.0, "rot": -0.55, "water_y": 0.25, "depth": 2.6, "swamp": false}
]

static func register_player(node: Node3D) -> void:
	_cached_player = node

static func unregister_player(node: Node3D) -> void:
	if _cached_player == node:
		_cached_player = null

static func get_cached_player() -> Node3D:
	if is_instance_valid(_cached_player):
		return _cached_player
	return null

static func register_minion(node: Node3D) -> void:
	if is_instance_valid(node) and not _cached_minions.has(node):
		_cached_minions.append(node)

static func unregister_minion(node: Node3D) -> void:
	_cached_minions.erase(node)

static func get_cached_minions() -> Array[Node3D]:
	return _cached_minions

static func register_active_enemy(node: Node3D) -> void:
	if is_instance_valid(node) and not _cached_active_enemies.has(node):
		_cached_active_enemies.append(node)

static func unregister_active_enemy(node: Node3D) -> void:
	_cached_active_enemies.erase(node)

static func get_active_enemies() -> Array[Node3D]:
	return _cached_active_enemies

static func start_height_cache_precompute() -> void:
	if _height_cache_ready or _height_cache_task_id >= 0:
		return
	_height_cache_task_id = WorkerThreadPool.add_task(
		Callable(WorldData, "_build_height_cache_thread"),
		false,
		"WorldData terrain height cache"
	)

static func _build_height_cache_thread() -> void:
	var values: PackedFloat32Array = PackedFloat32Array()
	values.resize(HEIGHT_CACHE_COUNT)
	for z_index: int in range(HEIGHT_CACHE_WIDTH):
		var world_z: float = HEIGHT_CACHE_MIN + float(z_index) * HEIGHT_CACHE_CELL
		var row_offset: int = z_index * HEIGHT_CACHE_WIDTH
		for x_index: int in range(HEIGHT_CACHE_WIDTH):
			var world_x: float = HEIGHT_CACHE_MIN + float(x_index) * HEIGHT_CACHE_CELL
			values[row_offset + x_index] = ground_height_at(world_x, world_z)
	_height_cache = values

static func poll_height_cache() -> void:
	if _height_cache_task_id < 0:
		return
	if WorkerThreadPool.is_task_completed(_height_cache_task_id):
		WorkerThreadPool.wait_for_task_completion(_height_cache_task_id)
		_height_cache_task_id = -1
		_height_cache_ready = _height_cache.size() == HEIGHT_CACHE_COUNT

static func _sample_height_cache(x: float, z: float) -> float:
	var grid_x: float = clampf((x - HEIGHT_CACHE_MIN) / HEIGHT_CACHE_CELL, 0.0, float(HEIGHT_CACHE_WIDTH - 1))
	var grid_z: float = clampf((z - HEIGHT_CACHE_MIN) / HEIGHT_CACHE_CELL, 0.0, float(HEIGHT_CACHE_WIDTH - 1))
	var x0: int = mini(int(floor(grid_x)), HEIGHT_CACHE_WIDTH - 2)
	var z0: int = mini(int(floor(grid_z)), HEIGHT_CACHE_WIDTH - 2)
	var tx: float = clampf(grid_x - float(x0), 0.0, 1.0)
	var tz: float = clampf(grid_z - float(z0), 0.0, 1.0)
	var i00: int = z0 * HEIGHT_CACHE_WIDTH + x0
	var h00: float = _height_cache[i00]
	var h10: float = _height_cache[i00 + 1]
	var h01: float = _height_cache[i00 + HEIGHT_CACHE_WIDTH]
	var h11: float = _height_cache[i00 + HEIGHT_CACHE_WIDTH + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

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
	# 4 main cardinal roads + 4 gently meandering diagonal switchback mountain trails
	var cardinal: float = get_cardinal_road_factor(theta, 0.16)
	var quarter: float = PI * 0.5
	var diag_shift: float = theta - PI * 0.25 + sin(r * 0.011) * 0.065
	var nearest_diag: float = roundf(diag_shift / quarter) * quarter
	var diff_diag: float = absf(diag_shift - nearest_diag)
	var diag: float = 1.0 - smoothstep_val(0.045, 0.115, diff_diag)
	return maxf(cardinal, diag)

static func get_canyon_factor(r: float, theta: float) -> float:
	# Winding canyons placed cleanly between cardinal and diagonal trails (offset pi/8)
	var sector: float = PI * 0.25
	var shifted: float = theta - PI * 0.125 + sin(r * 0.013) * 0.045
	var nearest: float = roundf(shifted / sector) * sector
	var diff: float = absf(shifted - nearest)
	return 1.0 - smoothstep_val(0.020, 0.068, diff)

static func get_boss_arena_factor(x: float, z: float) -> float:
	# 4 elevated circular boss plateau-arenas on cardinal axes in Zone 7
	var arena_r: float = 2784.0
	var best_f: float = 0.0
	for k: int in range(4):
		var ang: float = float(k) * PI * 0.5
		var ax: float = cos(ang) * arena_r
		var az: float = sin(ang) * arena_r
		var d: float = Vector2(x - ax, z - az).length()
		var f: float = 1.0 - smoothstep_val(58.0, 96.0, d)
		if f > best_f:
			best_f = f
	return best_f

static func get_lake_eval(x: float, z: float) -> Dictionary:
	var r: float = sqrt(x * x + z * z)
	var start_idx: int = 0
	var end_idx: int = 0
	if r <= 275.0:
		start_idx = 0
		end_idx = 2
	elif r >= 270.0 and r <= 740.0:
		start_idx = 2
		end_idx = 6
	elif r >= 2160.0 and r <= 2680.0:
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
	if r >= ISLAND_SHORE_RADIUS - 20.0:
		return -0.35
	var lk: Dictionary = get_lake_eval(x, z)
	if float(lk["d_norm"]) <= 1.04:
		return float(lk["water_y"])
	return -999.0

static func get_height_at(x: float, z: float) -> float:
	# Preserve the exact flat sanctuary floor while using interpolated samples elsewhere.
	if Vector2(x, z).length_squared() <= (SAFE_ZONE_RADIUS + 0.8) * (SAFE_ZONE_RADIUS + 0.8):
		return 0.0
	if _height_cache_ready and _height_cache.size() == HEIGHT_CACHE_COUNT:
		if x >= HEIGHT_CACHE_MIN and z >= HEIGHT_CACHE_MIN:
			var cache_max: float = HEIGHT_CACHE_MIN + float(HEIGHT_CACHE_WIDTH - 1) * HEIGHT_CACHE_CELL
			if x <= cache_max and z <= cache_max:
				return _sample_height_cache(x, z)
	return ground_height_at(x, z)

static func get_terrain_height(x: float, z: float) -> float:
	return get_height_at(x, z)

static func get_terrain_normal_at(x: float, z: float) -> Vector3:
	var eps: float = 0.9
	var h_l: float = get_height_at(x - eps, z)
	var h_r: float = get_height_at(x + eps, z)
	var h_d: float = get_height_at(x, z - eps)
	var h_u: float = get_height_at(x, z + eps)
	return Vector3(h_l - h_r, 2.0 * eps, h_d - h_u).normalized()

static func _base_ground_height(x: float, z: float, r: float, theta: float) -> float:
	var road_zone1: float = get_cardinal_road_factor(theta, 0.095)
	var trail_mtn: float = get_mountain_trail_factor(r, theta)
	var canyon_f: float = get_canyon_factor(r, theta)

	# Zone 1 (1-5): Gentle Tirisfal/Elwynn hills, wide trails, low smooth ledges
	var hill_base: float = 1.05 + sin(x * 0.030) * cos(z * 0.030) * 1.25 + sin(r * 0.042) * 0.38
	var z1_ledge: float = floorf((hill_base + 0.8) * 0.75) * 0.35
	var z1_raw: float = lerpf(hill_base, hill_base + z1_ledge * 0.35, 0.5)
	var zone1_h: float = z1_raw * (1.0 - road_zone1 * 0.82) + 0.35 * road_zone1

	# Zone 2 (6-10): Marshy lowlands with lakes, gentle shores & mossy islets/hummocks
	var hummock: float = maxf(0.0, sin(x * 0.048) * cos(z * 0.044)) * 0.95
	var swamp_raw: float = 0.62 + sin(x * 0.022) * cos(z * 0.022) * 0.36 + hummock + sin(theta * 8.0 + r * 0.015) * 0.22
	var zone2_h: float = swamp_raw * (1.0 - road_zone1 * 0.65) + 0.52 * road_zone1

	# Zone 3 (11-15): Howling Fjord terraced foothills with switchback trails
	var z3_t: float = smoothstep_val(748.0, 1228.0, r)
	var z3_slope: float = 0.85 + z3_t * 6.8
	var z3_terrace_phase: float = z3_t * 6.0
	var z3_terrace_step: float = (floorf(z3_terrace_phase) + smoothstep_val(0.35, 0.85, z3_terrace_phase - floorf(z3_terrace_phase))) / 6.0
	var z3_terraced: float = 0.85 + z3_terrace_step * 6.8 + sin(x * 0.025) * cos(z * 0.025) * 1.10
	var z3_trail_h: float = z3_slope + sin(r * 0.022) * 0.18
	var zone3_h: float = lerpf(z3_terraced, z3_trail_h, trail_mtn * 0.85)

	# Zone 4 (16-20): Dragonblight wide plateaus, smooth ridges & carved canyons/gorges
	var z4_t: float = smoothstep_val(1228.0, 1708.0, r)
	var z4_plateau_base: float = 7.65 + z4_t * 3.8 + sin(x * 0.014) * cos(z * 0.014) * 1.15
	var z4_ridge: float = maxf(0.0, cos(x * 0.022 - z * 0.019)) * 2.4 * (1.0 - trail_mtn * 0.9)
	var z4_canyon_carve: float = canyon_f * (1.0 - trail_mtn) * 3.9 * sin(smoothstep_val(1245.0, 1690.0, r) * PI)
	var z4_raw: float = z4_plateau_base + z4_ridge - z4_canyon_carve
	var z4_trail_h: float = 7.65 + z4_t * 3.8 + sin(r * 0.02) * 0.20
	var zone4_h: float = lerpf(z4_raw, z4_trail_h, trail_mtn * 0.88)

	# Zone 5 (21-25): Storm Peaks high rocky ridges & deep canyons with walkable mountain passes
	var z5_t: float = smoothstep_val(1708.0, 2188.0, r)
	var z5_env: float = sin(z5_t * PI)
	var z5_crags: float = 0.68 + 0.32 * sin(x * 0.036 + z * 0.032) + 0.16 * cos(x * 0.072 - z * 0.064)
	var z5_canyon_carve: float = canyon_f * (1.0 - trail_mtn) * 5.2 * z5_env
	var z5_raw: float = 11.2 + z5_env * 16.5 * z5_crags - z5_canyon_carve
	var z5_pass_h: float = lerpf(11.4, 7.6, z5_t) + sin(z5_t * PI) * 2.4
	var zone5_h: float = lerpf(z5_raw, z5_pass_h, trail_mtn * 0.92)

	# Zone 6 (26-30): Icecrown dark icy terraces & stepped descents toward Boss Plateaus
	var z6_t: float = smoothstep_val(2188.0, 2668.0, r)
	var z6_steps: float = 5.0
	var z6_p: float = z6_t * z6_steps
	var z6_step_t: float = (floorf(z6_p) + smoothstep_val(0.25, 0.78, z6_p - floorf(z6_p))) / z6_steps
	var z6_start: float = lerpf(11.2, 7.6, trail_mtn * 0.55)
	var z6_end: float = 3.8
	var z6_raw: float = lerpf(z6_start, z6_end, z6_step_t) + sin(x * 0.026 + z * 0.024) * 0.95 * (1.0 - trail_mtn * 0.75)
	var z6_trail_h: float = lerpf(7.6, 3.8, z6_t) + sin(r * 0.02) * 0.15
	var zone6_h: float = lerpf(z6_raw, z6_trail_h, trail_mtn * 0.82)

	# Zone 7 (31-32): Elevated Boss Plateau-Arenas dropping off cleanly to sandy ocean edge
	var z7_edge: float = smoothstep_val(2842.0, ISLAND_SHORE_RADIUS, r)
	var arena_f: float = get_boss_arena_factor(x, z)
	var z7_plateau: float = 3.8 + arena_f * 1.45 + sin(theta * 12.0) * 0.18 * (1.0 - arena_f)
	var zone7_h: float = lerpf(z7_plateau, -0.36, z7_edge)

	if r < 268.0:
		var w: float = smoothstep_val(SAFE_ZONE_RADIUS + 0.8, 36.0, r)
		var w_next: float = smoothstep_val(236.0, 268.0, r)
		return zone1_h * w * (1.0 - w_next) + zone2_h * w_next
	if r < 748.0:
		var w_next: float = smoothstep_val(710.0, 748.0, r)
		return zone2_h * (1.0 - w_next) + zone3_h * w_next
	if r < 1228.0:
		var w_next: float = smoothstep_val(1190.0, 1228.0, r)
		return zone3_h * (1.0 - w_next) + zone4_h * w_next
	if r < 1708.0:
		var w_next: float = smoothstep_val(1670.0, 1708.0, r)
		return zone4_h * (1.0 - w_next) + zone5_h * w_next
	if r < 2188.0:
		var w_next: float = smoothstep_val(2150.0, 2188.0, r)
		return zone5_h * (1.0 - w_next) + zone6_h * w_next
	if r < 2668.0:
		var w_next: float = smoothstep_val(2630.0, 2668.0, r)
		return zone6_h * (1.0 - w_next) + zone7_h * w_next
	if r <= ISLAND_SHORE_RADIUS + 10.0:
		return zone7_h

	var sea_drop: float = smoothstep_val(ISLAND_SHORE_RADIUS + 10.0, ISLAND_SHORE_RADIUS + 110.0, r)
	return -0.36 - sea_drop * 4.5

static func ground_height_at(x: float, z: float) -> float:
	var r: float = sqrt(x * x + z * z)
	if r <= SAFE_ZONE_RADIUS + 0.8:
		return 0.0

	var theta: float = atan2(z, x)
	var base_h: float = _base_ground_height(x, z, r, theta)

	# Carve smooth organic lake basins with gentle sandy-pebble shoreline ramps (and marsh islets in swamp)
	var lk: Dictionary = get_lake_eval(x, z)
	var d_norm: float = float(lk["d_norm"])
	if d_norm < 1.38:
		var water_y: float = float(lk["water_y"])
		var depth: float = float(lk["depth"])
		var is_sw: bool = bool(lk["swamp"])
		var shore_level: float = water_y + 0.24
		var bottom_level: float = water_y - depth
		var outer_blend: float = 1.0 - smoothstep_val(0.95, 1.38, d_norm)
		var basin_blend: float = 1.0 - smoothstep_val(0.36, 1.05, d_norm)
		var lake_profile: float = lerpf(shore_level, bottom_level, basin_blend)
		if is_sw and d_norm < 0.55:
			# Subtle marshy islets inside swamp basins
			var islet_noise: float = sin(x * 0.11 + z * 0.09) * cos(x * 0.08 - z * 0.12)
			if islet_noise > 0.38:
				var islet_t: float = smoothstep_val(0.38, 0.72, islet_noise) * (1.0 - smoothstep_val(0.28, 0.55, d_norm))
				lake_profile = lerpf(lake_profile, water_y + 0.42, islet_t)
		return lerpf(base_h, lake_profile, outer_blend)

	return base_h

static func get_biome_color(r: float, x: float, z: float, y: float, slope_steepness: float = 0.0) -> Color:
	var theta: float = atan2(z, x)
	var road_zone1: float = get_cardinal_road_factor(theta, 0.095)
	var trail_mtn: float = get_mountain_trail_factor(r, theta)
	var canyon_f: float = get_canyon_factor(r, theta)
	var noise: float = sin(x * 0.045 + z * 0.038) * 0.025 + cos(x * 0.019 - z * 0.025) * 0.018
	var cobble_var: float = sin(x * 1.15) * cos(z * 1.15) * 0.042

	var safe_col: Color = Color(0.34, 0.39, 0.47)

	# Zone 1: Classic Tirisfal/Elwynn moss-olive grass + dirt/cobble paths
	var grass_raw: Color = Color(0.22, 0.44, 0.18).lerp(Color(0.32, 0.52, 0.22), clampf(0.5 + noise * 7.0, 0.0, 1.0))
	var road_col: Color = Color(clampf(0.49 + cobble_var, 0.0, 1.0), clampf(0.43 + cobble_var, 0.0, 1.0), clampf(0.34 + cobble_var * 0.8, 0.0, 1.0))
	var z1_col: Color = grass_raw.lerp(road_col, road_zone1 * 0.82)

	# Zone 2: Swamp / Bog (muted emerald-peat moss + muddy trails)
	var swamp_base: Color = Color(clampf(0.16 + noise * 0.6, 0.0, 1.0), clampf(0.34 + noise, 0.0, 1.0), clampf(0.21 + noise * 0.5, 0.0, 1.0))
	var swamp_mud: Color = Color(clampf(0.32 + noise, 0.0, 1.0), clampf(0.30 + noise, 0.0, 1.0), clampf(0.20 + noise, 0.0, 1.0))
	var z2_col: Color = swamp_base.lerp(swamp_mud, road_zone1 * 0.65 + clampf(0.9 - y, 0.0, 0.5) * 0.4)

	# Zone 3: Howling Fjord terraced foothills (lush northern pine-turf + slate stone cliffs)
	var f_t: float = smoothstep_val(748.0, 1228.0, r)
	var fjord_grass: Color = Color(clampf(0.23 + noise, 0.0, 1.0), clampf(0.39 + noise, 0.0, 1.0), clampf(0.25 + noise * 0.6, 0.0, 1.0))
	var fjord_rock: Color = Color(clampf(0.35 + noise, 0.0, 1.0), clampf(0.37 + noise, 0.0, 1.0), clampf(0.41 + noise, 0.0, 1.0))
	var fjord_base: Color = fjord_grass.lerp(fjord_rock, clampf(slope_steepness * 1.45 + f_t * 0.25, 0.0, 0.88))
	var trail_col: Color = Color(clampf(0.48 + cobble_var + noise * 0.4, 0.0, 1.0), clampf(0.44 + cobble_var + noise * 0.4, 0.0, 1.0), clampf(0.36 + cobble_var * 0.8 + noise * 0.3, 0.0, 1.0))
	var z3_col: Color = fjord_base.lerp(trail_col, trail_mtn * 0.78)

	# Zone 4: Dragonblight plateaus & gorges (frosted tundra grass, snow plateaus, dark canyon stone)
	var plateau_snow: Color = Color(clampf(0.66 + noise, 0.0, 1.0), clampf(0.71 + noise, 0.0, 1.0), clampf(0.77 + noise, 0.0, 1.0))
	var tundra_earth: Color = Color(clampf(0.34 + noise, 0.0, 1.0), clampf(0.36 + noise, 0.0, 1.0), clampf(0.40 + noise, 0.0, 1.0))
	var gorge_dark: Color = Color(clampf(0.21 + noise, 0.0, 1.0), clampf(0.24 + noise, 0.0, 1.0), clampf(0.30 + noise, 0.0, 1.0))
	var z4_top: Color = tundra_earth.lerp(plateau_snow, clampf(smoothstep_val(7.2, 10.6, y) * (1.0 - slope_steepness * 1.3), 0.0, 1.0))
	var z4_base: Color = z4_top.lerp(gorge_dark, clampf(canyon_f * (1.0 - trail_mtn) * 0.85 + slope_steepness * 0.8, 0.0, 0.92))
	var z4_col: Color = z4_base.lerp(trail_col, trail_mtn * 0.72)

	# Zone 5: Storm Peaks high rocky ridges & snowy crests
	var snow_peak: float = smoothstep_val(15.0, 22.0, y) * (1.0 - trail_mtn * 0.90) * (1.0 - slope_steepness * 0.85)
	var peak_rock: Color = Color(clampf(0.33 + noise, 0.0, 1.0), clampf(0.36 + noise, 0.0, 1.0), clampf(0.43 + noise, 0.0, 1.0))
	var peak_snow: Color = Color(clampf(0.78 + noise * 0.5, 0.0, 1.0), clampf(0.83 + noise * 0.5, 0.0, 1.0), clampf(0.90 + noise * 0.5, 0.0, 1.0))
	var z5_base: Color = peak_rock.lerp(peak_snow, clampf(snow_peak, 0.0, 1.0))
	var z5_col: Color = z5_base.lerp(trail_col, trail_mtn * 0.84)

	# Zone 6: Icecrown dark obsidian-blue ice terraces
	var ice_obsidian: Color = Color(clampf(0.18 + noise, 0.0, 1.0), clampf(0.23 + noise, 0.0, 1.0), clampf(0.31 + noise, 0.0, 1.0))
	var ice_glacier: Color = Color(clampf(0.32 + noise, 0.0, 1.0), clampf(0.46 + noise, 0.0, 1.0), clampf(0.58 + noise, 0.0, 1.0))
	var z6_base: Color = ice_obsidian.lerp(ice_glacier, clampf(slope_steepness * 0.8 + maxf(0.0, sin(x * 0.05 + z * 0.05)) * 0.45, 0.0, 1.0))
	var z6_col: Color = z6_base.lerp(Color(0.38, 0.44, 0.52), trail_mtn * 0.65)

	# Zone 7: Boss Plateau-Arenas + coastal beach drop
	var arena_f: float = get_boss_arena_factor(x, z)
	var arena_stone: Color = Color(clampf(0.38 + cobble_var * 0.6, 0.0, 1.0), clampf(0.34 + cobble_var * 0.6, 0.0, 1.0), clampf(0.30 + cobble_var * 0.5, 0.0, 1.0))
	var dark_sand: Color = Color(clampf(0.62 - smoothstep_val(2850.0, ISLAND_SHORE_RADIUS + 8.0, r) * 0.24 + noise, 0.0, 1.0), clampf(0.54 - smoothstep_val(2850.0, ISLAND_SHORE_RADIUS + 8.0, r) * 0.20 + noise, 0.0, 1.0), clampf(0.38 + noise, 0.0, 1.0))
	var z7_col: Color = dark_sand.lerp(arena_stone, clampf(arena_f * 0.90 + (1.0 - smoothstep_val(2810.0, 2880.0, r)) * 0.55, 0.0, 1.0))
	var sea_col: Color = Color(0.07, 0.29, 0.42)

	var base_col: Color
	if r <= SAFE_ZONE_RADIUS:
		base_col = safe_col
	elif r < 268.0:
		var c0: Color = safe_col.lerp(z1_col, smoothstep_val(SAFE_ZONE_RADIUS, 36.0, r))
		base_col = c0.lerp(z2_col, smoothstep_val(234.0, 268.0, r))
	elif r < 748.0:
		base_col = z2_col.lerp(z3_col, smoothstep_val(710.0, 748.0, r))
	elif r < 1228.0:
		base_col = z3_col.lerp(z4_col, smoothstep_val(1190.0, 1228.0, r))
	elif r < 1708.0:
		base_col = z4_col.lerp(z5_col, smoothstep_val(1670.0, 1708.0, r))
	elif r < 2188.0:
		base_col = z5_col.lerp(z6_col, smoothstep_val(2150.0, 2188.0, r))
	elif r < 2668.0:
		base_col = z6_col.lerp(z7_col, smoothstep_val(2630.0, 2668.0, r))
	elif r <= ISLAND_SHORE_RADIUS + 10.0:
		base_col = z7_col.lerp(sea_col, smoothstep_val(ISLAND_SHORE_RADIUS - 4.0, ISLAND_SHORE_RADIUS + 10.0, r))
	else:
		base_col = sea_col

	# Smooth sandy-pebble beach & deep-lake gradient around lake edges
	var lk: Dictionary = get_lake_eval(x, z)
	var d_norm: float = float(lk["d_norm"])
	if d_norm < 1.32:
		var is_sw: bool = bool(lk["swamp"])
		var sand_col: Color = Color(0.46, 0.44, 0.32) if is_sw else Color(0.76, 0.70, 0.50)
		var pebble_col: Color = Color(0.28, 0.34, 0.28) if is_sw else Color(0.42, 0.48, 0.46)
		var deep_col: Color = Color(0.10, 0.22, 0.19) if is_sw else Color(0.11, 0.28, 0.36)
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
			"biome_name": "Тирисфальские холмы",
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
			"type_id": "bog_crawler",
			"biome_name": "Болото",
			"name": "Болотный ползун",
			"boss_title": "Топкий прародитель",
			"base_hp": 115.0,
			"damage": 14.0,
			"speed": 4.4,
			"attack_range": 2.15,
			"attack_cooldown": 1.3,
			"is_ranged": false,
			"accent": Color(0.52, 0.80, 0.09),
			"min_radius": 274.0,
			"max_radius": 748.0,
			"miniboss_count": 20,
			"mob_count": 720,
			"normal_variants": ["frog", "fish", "cactoro", "tribal"],
			"boss_variant": "fish"
		},
		{
			"level": 3,
			"min_mob_level": 11,
			"max_mob_level": 15,
			"type_id": "fjord_raider",
			"biome_name": "Предгорье",
			"name": "Налётчик предгорий",
			"boss_title": "Вождь Кровавого Топора",
			"base_hp": 155.0,
			"damage": 17.0,
			"speed": 4.4,
			"attack_range": 2.2,
			"attack_cooldown": 1.35,
			"is_ranged": false,
			"accent": Color(0.98, 0.45, 0.09),
			"min_radius": 754.0,
			"max_radius": 1228.0,
			"miniboss_count": 28,
			"mob_count": 1050,
			"normal_variants": ["tribal", "orc", "dino"],
			"boss_variant": "orc_skull"
		},
		{
			"level": 4,
			"min_mob_level": 16,
			"max_mob_level": 20,
			"type_id": "crag_golem",
			"biome_name": "Драконье Плато",
			"name": "Страж каньонов",
			"boss_title": "Демон ущелий",
			"base_hp": 210.0,
			"damage": 21.0,
			"speed": 4.2,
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
			"biome_name": "Грозовые Хребты",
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
			"biome_name": "Ледяные Террасы",
			"name": "Рыцарь льда",
			"boss_title": "Хранитель Ледяной Короны",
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
			"normal_variants": ["blue_demon", "yeti", "fish"],
			"boss_variant": "blue_demon"
		}
	]
	return specs

static func get_monster_defs() -> Dictionary:
	return {
		"bunny": {"path": "res://assets/models/monsters/Bunny.fbx", "label": "Кролик", "height": 1.35, "hover": 0.0, "color": Color(0.66, 0.59, 0.48)},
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
	return {"level": 7, "name": "Зона 7 · Плато Цитадели (Боссы 31–32 ур.)", "in_safe": false}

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
