extends Control
class_name MinimapControl

var is_world_map: bool = false
var zoom_factor: float = 2.2
var player_x: float = 0.0
var player_z: float = 0.0
var player_yaw: float = 0.0
var entities: Array = []

const BIOME_LAYERS: Array = [
	{"r": 2916.0, "color": Color(0.66, 0.55, 0.35)},
	{"r": 2668.0, "color": Color(0.27, 0.28, 0.26)},
	{"r": 2188.0, "color": Color(0.28, 0.32, 0.37)},
	{"r": 1708.0, "color": Color(0.23, 0.26, 0.31)},
	{"r": 1228.0, "color": Color(0.11, 0.21, 0.15)},
	{"r": 748.0, "color": Color(0.22, 0.15, 0.13)},
	{"r": 268.0, "color": Color(0.28, 0.38, 0.18)},
	{"r": 22.0, "color": Color(0.12, 0.18, 0.24)}
]

func update_data(px: float, pz: float, pyaw: float, ents: Array) -> void:
	player_x = px
	player_z = pz
	player_yaw = pyaw
	entities = ents
	queue_redraw()

func set_zoom(next_zoom: float) -> void:
	zoom_factor = clampf(next_zoom, 0.8, 4.5)
	queue_redraw()

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 2.0 or h <= 2.0:
		return
	var cx: float = w * 0.5
	var cy: float = h * 0.5

	# Ocean base
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.17, 0.24), true)

	var scale_px: float
	var origin: Vector2
	if is_world_map:
		scale_px = (minf(w, h) * 0.46) / WorldData.ISLAND_SHORE_RADIUS
		origin = Vector2(cx, cy)
	else:
		var view_radius_m: float = 190.0 / zoom_factor
		scale_px = (minf(w, h) * 0.5) / view_radius_m
		origin = Vector2(cx - player_x * scale_px, cy - player_z * scale_px)

	for layer_raw in BIOME_LAYERS:
		var layer: Dictionary = layer_raw as Dictionary
		var rad_px: float = float(layer["r"]) * scale_px
		var col: Color = layer["color"] as Color
		draw_circle(origin, rad_px, col)

	for lk_raw in WorldData.get_lakes():
		var lk: Dictionary = lk_raw as Dictionary
		var lx: float = float(lk["cx"])
		var lz: float = float(lk["cz"])
		var r_avg: float = (float(lk["rx"]) + float(lk["rz"])) * 0.5 * scale_px
		var l_pos: Vector2 = origin + Vector2(lx * scale_px, lz * scale_px)
		if is_world_map or l_pos.distance_to(Vector2(cx, cy)) <= maxf(w, h) * 0.75 + r_avg:
			var w_col: Color = Color(0.10, 0.42, 0.38, 0.90) if bool(lk["swamp"]) else Color(0.12, 0.58, 0.72, 0.90)
			draw_circle(l_pos, maxf(2.5, r_avg), w_col)
			draw_arc(l_pos, maxf(2.5, r_avg), 0.0, TAU, 24, Color(0.84, 0.76, 0.52, 0.65), 1.2)

	draw_arc(origin, WorldData.SAFE_ZONE_RADIUS * scale_px, 0.0, TAU, 48, Color(0.18, 0.83, 0.75, 0.75), 1.5)
	draw_arc(origin, WorldData.BOSS_ZONE_MIN_RADIUS * scale_px, 0.0, TAU, 64, Color(0.96, 0.62, 0.04, 0.65), 1.5)

	var max_draw_r: float = minf(w, h) * 0.49
	for ent_raw in entities:
		var ent: Dictionary = ent_raw as Dictionary
		var kind: String = str(ent.get("kind", "enemy"))
		var ex: float = float(ent.get("x", 0.0))
		var ez: float = float(ent.get("z", 0.0))
		var pos: Vector2
		if is_world_map:
			pos = Vector2(cx + ex * scale_px, cy + ez * scale_px)
		else:
			var dx: float = (ex - player_x) * scale_px
			var dz: float = (ez - player_z) * scale_px
			if dx * dx + dz * dz > max_draw_r * max_draw_r:
				continue
			pos = Vector2(cx + dx, cy + dz)

		if kind == "ally":
			draw_circle(pos, 2.6, Color(0.18, 0.83, 0.75))
		elif kind == "boss":
			draw_circle(pos, 4.6, Color(0.98, 0.75, 0.14))
			draw_arc(pos, 4.6, 0.0, TAU, 16, Color(0.45, 0.20, 0.04), 1.2)
		elif kind == "miniboss":
			draw_circle(pos, 3.6, Color(0.98, 0.45, 0.09))
		else:
			var tier: String = str(ent.get("tier", "medium"))
			var col: Color = Color(0.94, 0.27, 0.27)
			if tier == "elite":
				col = Color(0.75, 0.52, 0.99)
			elif tier == "heavy":
				col = Color(0.22, 0.74, 0.97)
			draw_circle(pos, 2.4 if not is_world_map else 1.8, col)

	# Player arrow / marker
	var p_pos: Vector2 = Vector2(cx + player_x * scale_px, cy + player_z * scale_px) if is_world_map else Vector2(cx, cy)
	var fwd: Vector2 = Vector2(sin(player_yaw), cos(player_yaw))
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var tip: Vector2 = p_pos + fwd * 7.5
	var left_pt: Vector2 = p_pos - fwd * 5.0 - right * 4.5
	var right_pt: Vector2 = p_pos - fwd * 5.0 + right * 4.5
	var pts: PackedVector2Array = PackedVector2Array([tip, right_pt, p_pos - fwd * 2.0, left_pt])
	draw_colored_polygon(pts, Color(0.99, 0.94, 0.54))
