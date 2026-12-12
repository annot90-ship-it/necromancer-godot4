extends Control
class_name MinimapControl

static var _shared_base_map_texture: ImageTexture = null

const MAP_TEXTURE_SIZE: int = 512
const MAP_WORLD_MIN: float = -3360.0
const MAP_WORLD_SIZE: float = 6720.0
const OCEAN_COLOR: Color = Color(0.05, 0.17, 0.24)

var is_world_map: bool = false
var zoom_factor: float = 2.2
var player_x: float = 0.0
var player_z: float = 0.0
var player_yaw: float = 0.0
var entities: Array = []
var base_map_texture: ImageTexture = null

func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ensure_base_map_texture()

func _ensure_base_map_texture() -> void:
	if _shared_base_map_texture != null:
		base_map_texture = _shared_base_map_texture
		return

	var img: Image = Image.create(MAP_TEXTURE_SIZE, MAP_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for py: int in range(MAP_TEXTURE_SIZE):
		var wz: float = MAP_WORLD_MIN + (float(py) + 0.5) / float(MAP_TEXTURE_SIZE) * MAP_WORLD_SIZE
		for px: int in range(MAP_TEXTURE_SIZE):
			var wx: float = MAP_WORLD_MIN + (float(px) + 0.5) / float(MAP_TEXTURE_SIZE) * MAP_WORLD_SIZE
			var radius: float = Vector2(wx, wz).length()
			var col: Color = OCEAN_COLOR
			if radius <= WorldData.SAFE_ZONE_RADIUS:
				col = Color(0.14, 0.19, 0.26)
			elif radius <= 268.0:
				col = Color(0.24, 0.40, 0.18)
			elif radius <= 748.0:
				col = Color(0.14, 0.26, 0.16)
			elif radius <= 1228.0:
				col = Color(0.21, 0.31, 0.22)
			elif radius <= 1708.0:
				col = Color(0.44, 0.48, 0.54)
			elif radius <= 2188.0:
				col = Color(0.30, 0.34, 0.42)
			elif radius <= 2668.0:
				col = Color(0.16, 0.22, 0.30)
			elif radius <= WorldData.ISLAND_SHORE_RADIUS:
				col = Color(0.45, 0.39, 0.29)

			if absf(radius - WorldData.SAFE_ZONE_RADIUS) <= 5.5:
				col = Color(0.18, 0.83, 0.75)
			elif absf(radius - WorldData.BOSS_ZONE_MIN_RADIUS) <= 7.0:
				col = Color(0.96, 0.62, 0.04)
			img.set_pixel(px, py, col)

	# Rasterize the six fixed swamp and northern lake basins once. Runtime drawing never evaluates terrain/lake data.
	for lake_raw in WorldData.get_lakes():
		var lake: Dictionary = lake_raw as Dictionary
		var cx: float = float(lake["cx"])
		var cz: float = float(lake["cz"])
		var rx: float = float(lake["rx"])
		var rz: float = float(lake["rz"])
		var rot: float = float(lake["rot"])
		var c: float = cos(rot)
		var s: float = sin(rot)
		var center_px: int = roundi((cx - MAP_WORLD_MIN) / MAP_WORLD_SIZE * float(MAP_TEXTURE_SIZE))
		var center_py: int = roundi((cz - MAP_WORLD_MIN) / MAP_WORLD_SIZE * float(MAP_TEXTURE_SIZE))
		var bound_x: int = ceili(maxf(rx, rz) * 1.14 / MAP_WORLD_SIZE * float(MAP_TEXTURE_SIZE))
		var bound_y: int = bound_x
		var water_col: Color = Color(0.10, 0.42, 0.38) if bool(lake["swamp"]) else Color(0.12, 0.58, 0.72)
		var shore_col: Color = Color(0.63, 0.57, 0.39)
		for py: int in range(maxi(0, center_py - bound_y), mini(MAP_TEXTURE_SIZE, center_py + bound_y + 1)):
			var wz: float = MAP_WORLD_MIN + (float(py) + 0.5) / float(MAP_TEXTURE_SIZE) * MAP_WORLD_SIZE
			for px: int in range(maxi(0, center_px - bound_x), mini(MAP_TEXTURE_SIZE, center_px + bound_x + 1)):
				var wx: float = MAP_WORLD_MIN + (float(px) + 0.5) / float(MAP_TEXTURE_SIZE) * MAP_WORLD_SIZE
				var dx: float = wx - cx
				var dz: float = wz - cz
				var local_x: float = c * dx + s * dz
				var local_z: float = -s * dx + c * dz
				var norm: float = sqrt((local_x * local_x) / (rx * rx) + (local_z * local_z) / (rz * rz))
				if norm <= 1.0:
					img.set_pixel(px, py, water_col)
				elif norm <= 1.10:
					img.set_pixel(px, py, shore_col)

	_shared_base_map_texture = ImageTexture.create_from_image(img)
	base_map_texture = _shared_base_map_texture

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
	if base_map_texture == null:
		_ensure_base_map_texture()
	if base_map_texture == null:
		return

	var cx: float = w * 0.5
	var cy: float = h * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), OCEAN_COLOR, true)

	var map_side: float = minf(w, h)
	var map_scale: float
	var map_rect: Rect2
	var player_marker: Vector2
	var max_draw_r: float = map_side * 0.49

	if is_world_map:
		map_side *= 0.92
		map_rect = Rect2(Vector2(cx - map_side * 0.5, cy - map_side * 0.5), Vector2(map_side, map_side))
		map_scale = map_side / MAP_WORLD_SIZE
		draw_texture_rect_region(
			base_map_texture,
			map_rect,
			Rect2(Vector2.ZERO, Vector2(MAP_TEXTURE_SIZE, MAP_TEXTURE_SIZE))
		)
		player_marker = map_rect.position + Vector2(
			(player_x - MAP_WORLD_MIN) * map_scale,
			(player_z - MAP_WORLD_MIN) * map_scale
		)
	else:
		var view_radius_m: float = 190.0 / zoom_factor
		map_rect = Rect2(Vector2(cx - map_side * 0.5, cy - map_side * 0.5), Vector2(map_side, map_side))
		map_scale = map_side / (view_radius_m * 2.0)
		var src_origin: Vector2 = Vector2(
			(player_x - view_radius_m - MAP_WORLD_MIN) / MAP_WORLD_SIZE * float(MAP_TEXTURE_SIZE),
			(player_z - view_radius_m - MAP_WORLD_MIN) / MAP_WORLD_SIZE * float(MAP_TEXTURE_SIZE)
		)
		var src_size: float = (view_radius_m * 2.0 / MAP_WORLD_SIZE) * float(MAP_TEXTURE_SIZE)
		draw_texture_rect_region(
			base_map_texture,
			map_rect,
			Rect2(src_origin, Vector2(src_size, src_size))
		)
		player_marker = Vector2(cx, cy)

	for ent_raw in entities:
		var ent: Dictionary = ent_raw as Dictionary
		var kind: String = str(ent.get("kind", "enemy"))
		var ex: float = float(ent.get("x", 0.0))
		var ez: float = float(ent.get("z", 0.0))
		var pos: Vector2
		if is_world_map:
			pos = map_rect.position + Vector2(
				(ex - MAP_WORLD_MIN) * map_scale,
				(ez - MAP_WORLD_MIN) * map_scale
			)
		else:
			var dx: float = (ex - player_x) * map_scale
			var dz: float = (ez - player_z) * map_scale
			if dx * dx + dz * dz > max_draw_r * max_draw_r:
				continue
			pos = player_marker + Vector2(dx, dz)

		if kind == "ally":
			var ally_col: Color = ent.get("color", Color(0.18, 0.83, 0.75)) as Color
			draw_circle(pos, 3.4, Color(0.035, 0.045, 0.065, 0.92))
			draw_circle(pos, 2.6, ally_col)
		elif kind == "boss":
			draw_circle(pos, 4.6, Color(0.98, 0.75, 0.14))
			draw_arc(pos, 4.6, 0.0, TAU, 16, Color(0.45, 0.20, 0.04), 1.2)
		elif kind == "miniboss":
			draw_circle(pos, 3.6, Color(0.98, 0.45, 0.09))
		else:
			var tier: String = str(ent.get("tier", "medium"))
			var col: Color = ent.get("color", Color(0.94, 0.27, 0.27)) as Color
			if tier == "elite" and not ent.has("color"):
				col = Color(0.75, 0.52, 0.99)
			elif tier == "heavy" and not ent.has("color"):
				col = Color(0.22, 0.74, 0.97)
			var marker_radius: float = 3.0 if not is_world_map else 2.2
			draw_circle(pos, marker_radius + 1.2, Color(0.035, 0.045, 0.065, 0.92))
			draw_circle(pos, marker_radius, col)
			draw_arc(pos, marker_radius + 0.5, 0.0, TAU, 16, col.lightened(0.28), 0.8)

	# Fine zone rings make the map easier to read without additional scene geometry.
	if not is_world_map:
		for zone_radius: float in [WorldData.SAFE_ZONE_RADIUS, WorldData.BOSS_ZONE_MIN_RADIUS]:
			var ring_radius: float = zone_radius * map_scale
			if ring_radius < map_side * 0.5:
				draw_arc(player_marker, ring_radius, 0.0, TAU, 64, Color(0.72, 0.82, 0.78, 0.30), 0.7, true)
	var fwd: Vector2 = Vector2(sin(player_yaw), cos(player_yaw))
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var tip: Vector2 = player_marker + fwd * 7.5
	var left_pt: Vector2 = player_marker - fwd * 5.0 - right * 4.5
	var right_pt: Vector2 = player_marker - fwd * 5.0 + right * 4.5
	var pts: PackedVector2Array = PackedVector2Array([tip, right_pt, player_marker - fwd * 2.0, left_pt])
	draw_colored_polygon(pts, Color(0.99, 0.94, 0.54))
