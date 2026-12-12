extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player.tscn")
const MINION_SCENE: PackedScene = preload("res://scenes/Minion.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/Enemy.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/HUD.tscn")

const BASE_BAG_SLOTS: int = 30
const EXTRA_BAG_SLOTS: int = 8
const MAX_PLAYER_LEVEL: int = 30
const DISPLAY_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1920, 1080),
	Vector2i(1600, 900),
	Vector2i(1366, 768),
	Vector2i(1280, 720)
]
const DISPLAY_CONFIG_PATH: String = "user://graphics_settings.cfg"

var player: NecromancerPlayer
var hud: GameHUD
var audio_sys: ProceduralAudio
var world_env_node: WorldEnvironment
var sun_light: DirectionalLight3D
var sanctuary_shadow_meshes: Array[MeshInstance3D] = []

var minions: Array[UndeadMinion] = []
var enemies: Array[ZoneEnemy] = []
var boss_and_miniboss_enemies: Array[ZoneEnemy] = []
var zone_enemies: Dictionary = {}
var enemy_spawn_records: Dictionary = {}
var enemy_spawn_records_by_id: Dictionary = {}
var enemy_spawn_chunks: Dictionary = {}
var active_enemy_records: Array = []
var next_enemy_spawn_id: int = 1
var enemy_stream_timer: float = 0.0
const ENEMY_CHUNK_SIZE: float = 60.0
const NATURE_CHUNK_SIZE: float = 60.0
const ENEMY_STREAM_SPAWN_DISTANCE: float = 50.0
const ENEMY_STREAM_DESPAWN_DISTANCE: float = 68.0
const ENEMY_STREAM_INITIAL_SPAWN_BUDGET: int = 4
const ENEMY_STREAM_SPAWN_BUDGET: int = 2
var active_pickups: Array[LootPickup] = []
var zone_nature_nodes: Dictionary = {}
var nature_chunk_nodes: Dictionary = {}
var small_vegetation_nodes: Array[MultiMeshInstance3D] = []
var water_materials: Array[StandardMaterial3D] = []
var last_cull_center_zone: int = -1
var world_static_body: StaticBody3D
var dais_ring: MeshInstance3D
var current_resolution_index: int = 1
var current_borderless_fullscreen: bool = false
var current_render_scale: float = 1.0
var applied_render_scale: float = -1.0
var current_render_distance: float = 25.0
var current_spell_effects_enabled: bool = false
var current_fog_enabled: bool = false
var current_small_vegetation_enabled: bool = true
var current_music_volume: float = 0.45
var current_sfx_volume: float = 0.70
var current_audio_muted: bool = false

var player_level: int = 1
var player_xp: int = 0
var player_xp_next: int = 55
var talent_points: int = 1
var kills_count: int = 0
var player_gold: int = 25
var auto_loot_enabled: bool = false

var talent_ranks: Dictionary = {
	"minion_ranks": 0,
	"tank_ranks": 0,
	"crossbow_ranks": 0,
	"mage_ranks": 0,
	"unholy_might": 0,
	"legion": 0,
	"skull_mastery": 0,
	"mana_well": 0,
	"dark_crit": 0,
	"bone_nova_power": 0,
	"mana_efficiency": 0,
	"frost_nova_skull": 0,
	"bone_armor": 0,
	"bone_shield": 0,
	"soul_harvest": 0,
	"heal_mastery": 0,
	"minion_vampirism": 0,
	"dark_pact": 0
}

var equipped_gear: Dictionary = {}
var bag_slots: Array = []
var inventory: Array = []
var merchant_stock: Array = []
var current_stats_summary: Dictionary = {}

var hud_timer: float = 0.0
var cull_timer: float = 0.0

func _add_world_child(child: Node) -> void:
	add_child(child)
func _ready() -> void:
	_initialize_display_settings()
	print("Necromancer renderer: %s | GPU: %s | vendor: %s | API: %s" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_api_version()])
	equipped_gear = LootSystem.create_default_equipped()
	bag_slots.resize(EXTRA_BAG_SLOTS)
	for i: int in range(EXTRA_BAG_SLOTS):
		bag_slots[i] = null
	_sync_inventory_size()
	merchant_stock = LootSystem.generate_merchant_stock(player_level)

	audio_sys = ProceduralAudio.new()
	audio_sys.name = "ProceduralAudio"
	_add_world_child(audio_sys)
	audio_sys.set_music_volume(current_music_volume)
	audio_sys.set_sfx_volume(current_sfx_volume)
	audio_sys.set_muted(current_audio_muted)

	WorldData.start_height_cache_precompute()
	_create_environment_and_lights()
	_create_terrain_mesh_and_collision()
	_create_ocean_and_swamp()
	_create_sanctuary()
	_create_zone_boundary_rings()
	_create_ancient_ruins_and_monoliths()

	player = PLAYER_SCENE.instantiate() as NecromancerPlayer
	_add_world_child(player)
	WorldData.register_player(player)
	player.global_position = Vector3(0.0, WorldData.get_terrain_height(0.0, 0.0) + 0.1, 0.0)
	player.refresh_environment_cache()
	player.stats_changed.connect(_on_player_stats_changed)
	player.message_logged.connect(_on_player_message)
	player.loot_clicked.connect(_on_loot_clicked)
	player.merchant_clicked.connect(_on_merchant_clicked)
	player.buffs_changed.connect(_on_player_buffs_changed)
	player.target_changed.connect(_on_player_target_changed)

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.ability_triggered.connect(_on_ability_triggered)
	hud.talent_allocated.connect(_on_talent_allocated)
	hud.talents_respec_requested.connect(_on_talents_respec)
	hud.teleport_zone_requested.connect(teleport_to_zone)
	hud.equip_or_use_item_requested.connect(_on_equip_or_use_item)
	hud.unequip_gear_requested.connect(_on_unequip_gear)
	hud.unequip_bag_requested.connect(_on_unequip_bag)
	hud.sell_item_requested.connect(_on_sell_item)
	hud.discard_item_requested.connect(_on_discard_item)
	hud.auto_loot_toggled.connect(_on_auto_loot_toggled)
	hud.loot_nearby_requested.connect(_collect_nearby_loot)
	hud.graphics_settings_changed.connect(_on_graphics_settings_changed)
	hud.display_settings_changed.connect(_on_display_settings_changed)
	hud.set_display_settings(current_resolution_index, current_borderless_fullscreen)
	hud.performance_settings_changed.connect(_on_performance_settings_changed)
	hud.set_performance_settings(current_render_scale, current_spell_effects_enabled, current_fog_enabled, current_small_vegetation_enabled, current_render_distance)
	hud.audio_settings_changed.connect(_on_audio_settings_changed)
	hud.set_audio_settings(current_music_volume, current_sfx_volume, current_audio_muted)
	hud.buy_merchant_item_requested.connect(_on_buy_merchant_item)
	hud.buy_consumable_requested.connect(_on_buy_consumable)
	hud.refresh_merchant_requested.connect(_on_refresh_merchant)
	hud.upgrade_equipped_requested.connect(_on_upgrade_equipped)
	hud.sell_all_junk_requested.connect(_on_sell_all_junk)
	_apply_performance_settings(false)

	Engine.max_fps = 60
	_apply_player_stats(true)
	_summon_unit_type("minion", false)
	_spawn_all_zone_encounters()
	_update_enemy_streaming(true)
	_update_distance_culling(float(Time.get_ticks_msec()) * 0.001)
	_push_hud_snapshot()

func _choose_default_resolution(screen_size: Vector2i) -> int:
	if screen_size.x >= 1920 and screen_size.y >= 1080:
		return 0
	if screen_size.x >= 1600 and screen_size.y >= 900:
		return 1
	if screen_size.x >= 1366 and screen_size.y >= 768:
		return 2
	return 3

func _initialize_display_settings() -> void:
	var screen_id: int = DisplayServer.window_get_current_screen()
	var screen_size: Vector2i = DisplayServer.screen_get_size(screen_id)
	if screen_size.x <= 0 or screen_size.y <= 0:
		screen_size = Vector2i(1600, 900)
	current_resolution_index = _choose_default_resolution(screen_size)
	current_borderless_fullscreen = false

	var config: ConfigFile = ConfigFile.new()
	var config_loaded: bool = config.load(DISPLAY_CONFIG_PATH) == OK
	if config_loaded:
		current_resolution_index = clampi(
			int(config.get_value("display", "resolution_index", current_resolution_index)),
			0,
			DISPLAY_RESOLUTIONS.size() - 1
		)
	current_render_scale = clampf(float(config.get_value("graphics", "render_scale", 1.0)), 0.75, 1.0)
	current_render_distance = clampf(float(config.get_value("graphics", "render_distance", 25.0)), 25.0, 45.0)
	current_spell_effects_enabled = bool(config.get_value("graphics", "spell_effects_enabled", false))
	current_fog_enabled = bool(config.get_value("graphics", "fog_enabled", false))
	current_small_vegetation_enabled = false
	current_music_volume = clampf(float(config.get_value("audio", "music_volume", 0.45)), 0.0, 1.0)
	current_sfx_volume = clampf(float(config.get_value("audio", "sfx_volume", 0.70)), 0.0, 1.0)
	current_audio_muted = bool(config.get_value("audio", "muted", false))

	# Apply a one-time low-spec profile on dual-core systems, then preserve user changes.
	if OS.get_processor_count() <= 2 and not bool(config.get_value("graphics", "low_end_profile_v2", false)):
		current_render_scale = 1.0
		current_render_distance = 25.0
		current_spell_effects_enabled = false
		current_fog_enabled = false
		current_small_vegetation_enabled = false
		config.set_value("graphics", "render_scale", current_render_scale)
		config.set_value("graphics", "render_distance", current_render_distance)
		config.set_value("graphics", "spell_effects_enabled", current_spell_effects_enabled)
		config.set_value("graphics", "fog_enabled", current_fog_enabled)
		config.set_value("graphics", "small_vegetation_enabled", false)
		config.set_value("graphics", "low_end_profile_v2", true)
		config.save(DISPLAY_CONFIG_PATH)

	# Older configs did not record a safe first boot and may contain a saved fullscreen flag.
	# First start after this fix always opens in a decorated, closeable window.
	var safe_window_boot_completed: bool = bool(
		config.get_value("display", "safe_window_boot_completed", false)
	)
	if safe_window_boot_completed:
		current_borderless_fullscreen = bool(
			config.get_value("display", "borderless_fullscreen", false)
		)
	else:
		current_borderless_fullscreen = false
		config.set_value("display", "borderless_fullscreen", false)
		config.set_value("display", "safe_window_boot_completed", true)
		config.save(DISPLAY_CONFIG_PATH)

	_apply_display_settings(current_resolution_index, current_borderless_fullscreen, false)

func _apply_display_settings(resolution_index: int, borderless_fullscreen: bool, save_choice: bool = true) -> void:
	current_resolution_index = clampi(resolution_index, 0, DISPLAY_RESOLUTIONS.size() - 1)
	current_borderless_fullscreen = borderless_fullscreen
	var screen_id: int = DisplayServer.window_get_current_screen()
	var screen_size: Vector2i = DisplayServer.screen_get_size(screen_id)
	if screen_size.x <= 0 or screen_size.y <= 0:
		screen_size = Vector2i(1600, 900)

	if current_borderless_fullscreen:
		# Borderless fullscreen uses the monitor's native resolution; selected window size remains saved for windowed mode.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var usable_rect: Rect2i = DisplayServer.screen_get_usable_rect(screen_id)
		if usable_rect.size.x <= 0 or usable_rect.size.y <= 0:
			usable_rect = Rect2i(DisplayServer.screen_get_position(screen_id), screen_size)
		var requested: Vector2i = DISPLAY_RESOLUTIONS[current_resolution_index]
		# Leave space for the title bar/taskbar so small laptop panels never clip the window.
		var max_window: Vector2i = usable_rect.size - Vector2i(32, 48)
		max_window.x = maxi(800, max_window.x)
		max_window.y = maxi(540, max_window.y)
		var actual_size: Vector2i = Vector2i(
			mini(requested.x, mini(1920, max_window.x)),
			mini(requested.y, mini(1080, max_window.y))
		)
		DisplayServer.window_set_min_size(Vector2i(800, 540))
		DisplayServer.window_set_max_size(Vector2i(1920, 1080))
		var target_position: Vector2i = usable_rect.position + Vector2i(roundi(float((usable_rect.size - actual_size).x) / 2.0), roundi(float((usable_rect.size - actual_size).y) / 2.0))
		# Update both the native window and its content viewport so the selected size is visible in-game.
		get_window().size = actual_size
		get_window().position = target_position
		DisplayServer.window_set_size(actual_size)
		DisplayServer.window_set_position(target_position)

	if save_choice:
		var config: ConfigFile = ConfigFile.new()
		config.load(DISPLAY_CONFIG_PATH)
		config.set_value("display", "resolution_index", current_resolution_index)
		config.set_value("display", "borderless_fullscreen", current_borderless_fullscreen)
		config.save(DISPLAY_CONFIG_PATH)
	if is_instance_valid(hud):
		hud.set_display_settings(current_resolution_index, current_borderless_fullscreen)

func _on_display_settings_changed(resolution_index: int, borderless_fullscreen: bool) -> void:
	_apply_display_settings(resolution_index, borderless_fullscreen, true)

func _create_environment_and_lights() -> void:
	world_env_node = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.17, 0.29)
	sky_mat.sky_horizon_color = Color(0.35, 0.46, 0.54)
	sky_mat.ground_bottom_color = Color(0.07, 0.10, 0.13)
	sky_mat.ground_horizon_color = Color(0.28, 0.38, 0.43)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	env.sky = sky

	# Classic WotLK 3.3.5a diffuse lighting without heavy post-processing
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.66, 0.74)
	env.ambient_light_energy = 0.92
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = false
	env.volumetric_fog_enabled = false

	# Depth fog smoothly hides the 45m Distance Culling horizon
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.36, 0.47, 0.54)
	env.fog_depth_begin = 30.0
	env.fog_depth_end = 56.0
	env.fog_aerial_perspective = 0.0
	world_env_node.environment = env
	_add_world_child(world_env_node)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-44.0, -32.0, 0.0)
	sun_light.light_color = Color(0.92, 0.91, 0.86)
	sun_light.light_energy = 1.12
	sun_light.shadow_enabled = false
	_add_world_child(sun_light)

func _hash2(ix: int, iy: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7fffffff
	return float(n) / 2147483647.0

func _tile_value_noise(fx: float, fy: float, period: int) -> float:
	var x0: int = posmod(int(floor(fx)), period)
	var y0: int = posmod(int(floor(fy)), period)
	var x1: int = (x0 + 1) % period
	var y1: int = (y0 + 1) % period
	var tx: float = fx - floor(fx)
	var ty: float = fy - floor(fy)
	var sx: float = tx * tx * (3.0 - 2.0 * tx)
	var sy: float = ty * ty * (3.0 - 2.0 * ty)
	var n00: float = _hash2(x0, y0)
	var n10: float = _hash2(x1, y0)
	var n01: float = _hash2(x0, y1)
	var n11: float = _hash2(x1, y1)
	return lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sy)

func _create_terrain_detail_texture() -> ImageTexture:
	var tex_size: int = 128
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py: int in range(tex_size):
		var fy: float = float(py) / float(tex_size)
		for px: int in range(tex_size):
			var fx: float = float(px) / float(tex_size)
			var n_macro: float = _tile_value_noise(fx * 12.0, fy * 12.0, 12)
			var n_mid: float = _tile_value_noise(fx * 32.0, fy * 32.0, 32)
			var n_fine: float = _tile_value_noise(fx * 80.0, fy * 80.0, 80)
			var blade: float = _hash2(px, py)
			var shade: float = 0.80 + n_macro * 0.07 + n_mid * 0.08 + n_fine * 0.06 + (blade - 0.5) * 0.07
			shade = clampf(shade, 0.72, 1.08)
			img.set_pixel(px, py, Color(shade, shade * 1.02, shade * 0.98, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _create_terrain_mesh_and_collision() -> void:
	var ring_radii: Array[float] = WorldData.TERRAIN_RING_RADII
	var segs: int = WorldData.TERRAIN_SEGMENTS
	var ring_count: int = ring_radii.size()
	var stride: int = segs + 1

	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var colors: Array[Color] = []
	var uvs: Array[Vector2] = []
	verts.resize(ring_count * stride)
	normals.resize(ring_count * stride)
	colors.resize(ring_count * stride)
	uvs.resize(ring_count * stride)

	var ao_step: float = 4.5
	for ri: int in range(ring_count):
		var r: float = ring_radii[ri]
		for si: int in range(stride):
			var angle: float = (float(si % segs) / float(segs)) * TAU
			var x: float = cos(angle) * r
			var z: float = sin(angle) * r
			var y: float = WorldData.get_height_at(x, z)
			var nrm: Vector3 = WorldData.get_terrain_normal_at(x, z)
			var slope_steep: float = clampf(1.0 - nrm.y, 0.0, 1.0)

			# Baked Vertex AO in valleys, crevices, canyons, and lake beds
			var avg_nb: float = (
				WorldData.get_height_at(x + ao_step, z)
				+ WorldData.get_height_at(x - ao_step, z)
				+ WorldData.get_height_at(x, z + ao_step)
				+ WorldData.get_height_at(x, z - ao_step)
			) * 0.25
			var concavity: float = clampf((avg_nb - y) * 0.16, -0.05, 0.34)
			var ao_mult: float = clampf(1.0 - concavity - slope_steep * 0.18, 0.60, 1.04)

			var base_col: Color = WorldData.get_biome_color(r, x, z, y, slope_steep)
			var lit_col: Color = Color(
				clampf(base_col.r * ao_mult, 0.0, 1.0),
				clampf(base_col.g * ao_mult, 0.0, 1.0),
				clampf(base_col.b * ao_mult, 0.0, 1.0),
				1.0
			)

			var idx: int = ri * stride + si
			verts[idx] = Vector3(x, y, z)
			normals[idx] = nrm
			colors[idx] = lit_col
			uvs[idx] = Vector2(x * 0.006, z * 0.006)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri: int in range(ring_count - 1):
		for si: int in range(segs):
			var a: int = ri * stride + si
			var b: int = (ri + 1) * stride + si
			var c: int = (ri + 1) * stride + (si + 1)
			var d: int = ri * stride + (si + 1)

			if ri > 0:
				st.set_normal(normals[a])
				st.set_color(colors[a])
				st.set_uv(uvs[a])
				st.add_vertex(verts[a])

				st.set_normal(normals[b])
				st.set_color(colors[b])
				st.set_uv(uvs[b])
				st.add_vertex(verts[b])

				st.set_normal(normals[d])
				st.set_color(colors[d])
				st.set_uv(uvs[d])
				st.add_vertex(verts[d])

			st.set_normal(normals[b])
			st.set_color(colors[b])
			st.set_uv(uvs[b])
			st.add_vertex(verts[b])

			st.set_normal(normals[c])
			st.set_color(colors[c])
			st.set_uv(uvs[c])
			st.add_vertex(verts[c])

			st.set_normal(normals[d])
			st.set_color(colors[d])
			st.set_uv(uvs[d])
			st.add_vertex(verts[d])

	st.index()
	var terrain_mesh: ArrayMesh = st.commit()
	var terrain_inst: MeshInstance3D = MeshInstance3D.new()
	terrain_inst.name = "IslandTerrain"
	terrain_inst.mesh = terrain_mesh
	terrain_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var terrain_mat: StandardMaterial3D = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.albedo_texture = _create_terrain_detail_texture()
	terrain_mat.uv1_scale = Vector3(88.0, 88.0, 88.0)
	terrain_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	terrain_mat.roughness = 0.96
	terrain_mat.metallic_specular = 0.06
	terrain_mat.metallic = 0.0
	terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain_inst.material_override = terrain_mat
	_add_world_child(terrain_inst)

	terrain_inst.create_trimesh_collision()

	world_static_body = StaticBody3D.new()
	world_static_body.name = "WorldObstacles"
	world_static_body.collision_layer = 1
	world_static_body.collision_mask = 0
	_add_world_child(world_static_body)

func _add_cylinder_collider(pos: Vector3, radius: float, height: float) -> void:
	if world_static_body == null:
		return
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	col.position = Vector3(pos.x, pos.y + height * 0.5, pos.z)
	world_static_body.add_child(col)

func _create_water_ripple_texture() -> ImageTexture:
	var tex_size: int = 128
	var img: Image = Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for py: int in range(tex_size):
		var fy: float = float(py) / float(tex_size)
		for px: int in range(tex_size):
			var fx: float = float(px) / float(tex_size)
			var w1: float = sin((fx * 6.0 + fy * 4.0) * TAU) * 0.5 + 0.5
			var w2: float = cos((fx * 5.0 - fy * 7.0) * TAU) * 0.5 + 0.5
			var n_rip: float = _tile_value_noise(fx * 12.0, fy * 12.0, 12)
			var crest: float = clampf(0.76 + (w1 * w2) * 0.18 + n_rip * 0.12, 0.72, 1.0)
			img.set_pixel(px, py, Color(crest * 0.94, crest, crest * 1.02, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_organic_lake_mesh(lk: Dictionary) -> ArrayMesh:
	var rx: float = float(lk["rx"])
	var rz: float = float(lk["rz"])
	var rot: float = float(lk["rot"])
	var cs: float = cos(rot)
	var sn: float = sin(rot)
	var segs: int = 64
	var rings: int = 8
	var max_d: float = 1.03

	var ring_verts: Array = []
	var ring_uvs: Array = []
	for r_idx: int in range(rings + 1):
		var d_norm: float = (float(r_idx) / float(rings)) * max_d
		var pts: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		pts.resize(segs + 1)
		uvs.resize(segs + 1)
		for s_idx: int in range(segs + 1):
			var ang: float = (float(s_idx % segs) / float(segs)) * TAU
			var wobble: float = 1.0 + sin(ang * 3.0 + rot * 2.0) * 0.08 + cos(ang * 5.0 - rot) * 0.04
			var r_eff: float = d_norm * wobble
			var lx: float = cos(ang) * r_eff * rx
			var lz: float = sin(ang) * r_eff * rz
			var dx: float = lx * cs - lz * sn
			var dz: float = lx * sn + lz * cs
			pts[s_idx] = Vector3(dx, 0.0, dz)
			uvs[s_idx] = Vector2(dx * 0.03, dz * 0.03)
		ring_verts.append(pts)
		ring_uvs.append(uvs)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_n: Vector3 = Vector3.UP
	for r_idx: int in range(rings):
		var cur_pts: Array = ring_verts[r_idx] as Array
		var nxt_pts: Array = ring_verts[r_idx + 1] as Array
		var cur_uvs: Array = ring_uvs[r_idx] as Array
		var nxt_uvs: Array = ring_uvs[r_idx + 1] as Array
		for s_idx: int in range(segs):
			var a: Vector3 = cur_pts[s_idx] as Vector3
			var b: Vector3 = nxt_pts[s_idx] as Vector3
			var c: Vector3 = nxt_pts[s_idx + 1] as Vector3
			var d: Vector3 = cur_pts[s_idx + 1] as Vector3
			var ua: Vector2 = cur_uvs[s_idx] as Vector2
			var ub: Vector2 = nxt_uvs[s_idx] as Vector2
			var uc: Vector2 = nxt_uvs[s_idx + 1] as Vector2
			var ud: Vector2 = cur_uvs[s_idx + 1] as Vector2

			if r_idx > 0:
				st.set_normal(up_n)
				st.set_uv(ua)
				st.add_vertex(a)
				st.set_normal(up_n)
				st.set_uv(ub)
				st.add_vertex(b)
				st.set_normal(up_n)
				st.set_uv(ud)
				st.add_vertex(d)

			st.set_normal(up_n)
			st.set_uv(ub)
			st.add_vertex(b)
			st.set_normal(up_n)
			st.set_uv(uc)
			st.add_vertex(c)
			st.set_normal(up_n)
			st.set_uv(ud)
			st.add_vertex(d)

	return st.commit()

func _create_ocean_and_swamp() -> void:
	water_materials.clear()
	var ripple_tex: ImageTexture = _create_water_ripple_texture()

	var ocean: MeshInstance3D = MeshInstance3D.new()
	ocean.name = "OceanWater"
	var ocean_cyl: CylinderMesh = CylinderMesh.new()
	ocean_cyl.top_radius = 4000.0
	ocean_cyl.bottom_radius = 4000.0
	ocean_cyl.height = 0.2
	ocean_cyl.radial_segments = 96
	ocean.mesh = ocean_cyl
	ocean.position = Vector3(0.0, -0.35, 0.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ocean_mat: StandardMaterial3D = StandardMaterial3D.new()
	ocean_mat.albedo_color = Color(0.09, 0.44, 0.62, 0.86)
	ocean_mat.albedo_texture = ripple_tex
	ocean_mat.uv1_scale = Vector3(56.0, 56.0, 1.0)
	ocean_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ocean_mat.roughness = 0.18
	ocean_mat.metallic = 0.14
	ocean_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ocean.material_override = ocean_mat
	_add_world_child(ocean)
	water_materials.append(ocean_mat)

	var clear_lake_mat: StandardMaterial3D = StandardMaterial3D.new()
	clear_lake_mat.albedo_color = Color(0.11, 0.60, 0.72, 0.74)
	clear_lake_mat.albedo_texture = ripple_tex
	clear_lake_mat.uv1_scale = Vector3(4.5, 4.5, 1.0)
	clear_lake_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	clear_lake_mat.roughness = 0.14
	clear_lake_mat.metallic = 0.14
	clear_lake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_lake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_materials.append(clear_lake_mat)

	var swamp_lake_mat: StandardMaterial3D = StandardMaterial3D.new()
	swamp_lake_mat.albedo_color = Color(0.14, 0.46, 0.36, 0.76)
	swamp_lake_mat.albedo_texture = ripple_tex
	swamp_lake_mat.uv1_scale = Vector3(5.0, 5.0, 1.0)
	swamp_lake_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	swamp_lake_mat.roughness = 0.20
	swamp_lake_mat.metallic = 0.10
	swamp_lake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	swamp_lake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_materials.append(swamp_lake_mat)

	var lakes: Array = WorldData.get_lakes()
	for i: int in range(lakes.size()):
		var lk: Dictionary = lakes[i] as Dictionary
		var lake_mesh: MeshInstance3D = MeshInstance3D.new()
		lake_mesh.name = "LakeWater_%d" % i
		lake_mesh.mesh = _build_organic_lake_mesh(lk)
		lake_mesh.position = Vector3(float(lk["cx"]), float(lk["water_y"]), float(lk["cz"]))
		lake_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lake_mesh.material_override = swamp_lake_mat if bool(lk["swamp"]) else clear_lake_mat
		_add_world_child(lake_mesh)

func _create_sanctuary() -> void:
	var floor_inst: MeshInstance3D = MeshInstance3D.new()
	var floor_cyl: CylinderMesh = CylinderMesh.new()
	floor_cyl.top_radius = WorldData.SAFE_ZONE_RADIUS
	floor_cyl.bottom_radius = WorldData.SAFE_ZONE_RADIUS
	floor_cyl.height = 0.06
	floor_cyl.radial_segments = 48
	floor_inst.mesh = floor_cyl
	floor_inst.position = Vector3(0.0, 0.02, 0.0)
	floor_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.32, 0.38, 0.46)
	floor_mat.albedo_texture = _create_terrain_detail_texture()
	floor_mat.uv1_scale = Vector3(3.0, 3.0, 1.0)
	floor_mat.roughness = 0.94
	floor_mat.metallic_specular = 0.08
	floor_mat.metallic = 0.0
	floor_inst.material_override = floor_mat
	_add_world_child(floor_inst)

	var safe_ring: MeshInstance3D = MeshInstance3D.new()
	var safe_torus: TorusMesh = TorusMesh.new()
	safe_torus.inner_radius = WorldData.SAFE_ZONE_RADIUS - 0.25
	safe_torus.outer_radius = WorldData.SAFE_ZONE_RADIUS
	safe_torus.rings = 64
	safe_torus.ring_segments = 6
	safe_ring.mesh = safe_torus
	safe_ring.position = Vector3(0.0, 0.06, 0.0)
	safe_ring.scale = Vector3(1.0, 0.12, 1.0)
	safe_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var safe_mat: StandardMaterial3D = StandardMaterial3D.new()
	safe_mat.albedo_color = Color(0.18, 0.83, 0.75, 0.82)
	safe_mat.emission_enabled = true
	safe_mat.emission = Color(0.18, 0.83, 0.75)
	safe_mat.emission_energy_multiplier = 1.2
	safe_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	safe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	safe_ring.material_override = safe_mat
	_add_world_child(safe_ring)

	var dais_inst: MeshInstance3D = MeshInstance3D.new()
	var dais_cyl: CylinderMesh = CylinderMesh.new()
	dais_cyl.top_radius = 4.4
	dais_cyl.bottom_radius = 4.9
	dais_cyl.height = 0.14
	dais_cyl.radial_segments = 28
	dais_inst.mesh = dais_cyl
	dais_inst.position = Vector3(0.0, 0.07, 0.0)
	dais_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plinth_mat: StandardMaterial3D = StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.58, 0.64, 0.72)
	plinth_mat.roughness = 0.94
	plinth_mat.metallic_specular = 0.08
	plinth_mat.metallic = 0.0
	dais_inst.material_override = plinth_mat
	_add_world_child(dais_inst)

	dais_ring = MeshInstance3D.new()
	var dais_torus: TorusMesh = TorusMesh.new()
	dais_torus.inner_radius = 4.25
	dais_torus.outer_radius = 4.45
	dais_torus.rings = 36
	dais_torus.ring_segments = 6
	dais_ring.mesh = dais_torus
	dais_ring.position = Vector3(0.0, 0.16, 0.0)
	dais_ring.scale = Vector3(1.0, 0.2, 1.0)
	dais_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dais_ring.material_override = safe_mat
	_add_world_child(dais_ring)

	var bronze_mat: StandardMaterial3D = StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.85, 0.61, 0.26)
	bronze_mat.roughness = 0.68
	bronze_mat.metallic_specular = 0.16

	var ember_mat: StandardMaterial3D = StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.22, 0.78, 0.96)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(0.18, 0.68, 0.98)
	ember_mat.emission_energy_multiplier = 2.4

	var shaft_mesh: CylinderMesh = CylinderMesh.new()
	shaft_mesh.top_radius = 0.40
	shaft_mesh.bottom_radius = 0.48
	shaft_mesh.height = 3.4
	var cap_mesh: BoxMesh = BoxMesh.new()
	cap_mesh.size = Vector3(1.2, 0.36, 1.2)
	var bowl_mesh: CylinderMesh = CylinderMesh.new()
	bowl_mesh.top_radius = 0.44
	bowl_mesh.bottom_radius = 0.24
	bowl_mesh.height = 0.36
	var ember_mesh: SphereMesh = SphereMesh.new()
	ember_mesh.radius = 0.26
	ember_mesh.height = 0.52

	var pillar_r: float = WorldData.SAFE_ZONE_RADIUS - 0.8
	for i: int in range(8):
		var angle: float = (float(i) / 8.0) * TAU + PI / 8.0
		var px: float = cos(angle) * pillar_r
		var pz: float = sin(angle) * pillar_r
		var pillar: Node3D = Node3D.new()
		pillar.position = Vector3(px, 0.0, pz)
		pillar.rotation.y = -angle
		_add_world_child(pillar)

		var base: MeshInstance3D = MeshInstance3D.new()
		base.mesh = cap_mesh
		base.position = Vector3(0.0, 0.18, 0.0)
		base.material_override = plinth_mat
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(base)

		var shaft: MeshInstance3D = MeshInstance3D.new()
		shaft.mesh = shaft_mesh
		shaft.position = Vector3(0.0, 2.06, 0.0)
		shaft.material_override = plinth_mat
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(shaft)
		sanctuary_shadow_meshes.append(shaft)

		var capital: MeshInstance3D = MeshInstance3D.new()
		capital.mesh = cap_mesh
		capital.position = Vector3(0.0, 3.94, 0.0)
		capital.material_override = plinth_mat
		capital.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(capital)

		var bowl: MeshInstance3D = MeshInstance3D.new()
		bowl.mesh = bowl_mesh
		bowl.position = Vector3(0.0, 4.30, 0.0)
		bowl.material_override = bronze_mat
		bowl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(bowl)

		var ember: MeshInstance3D = MeshInstance3D.new()
		ember.mesh = ember_mesh
		ember.position = Vector3(0.0, 4.56, 0.0)
		ember.material_override = ember_mat
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(ember)

		_add_cylinder_collider(Vector3(px, 0.0, pz), 0.75, 4.2)

	_create_merchant_npc()

func _create_merchant_npc() -> void:
	var npc: Node3D = Node3D.new()
	npc.name = "QuartermasterNPC"
	var npc_pos: Vector3 = Vector3(6.8, 0.0, 4.2)
	npc.position = npc_pos
	npc.rotation.y = atan2(-npc_pos.x, -npc_pos.z)
	_add_world_child(npc)

	var loaded: bool = false
	var mage_path: String = "res://assets/models/Skeleton_Mage_GameReady.glb"
	if ResourceLoader.exists(mage_path):
		var packed: PackedScene = load(mage_path) as PackedScene
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			if model != null:
				model.scale = Vector3.ONE * 1.02
				npc.add_child(model)
				var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
				for m_node in meshes:
					var mi: MeshInstance3D = m_node as MeshInstance3D
					if mi != null:
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var ap_found: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
				for ap_node in ap_found:
					var ap: AnimationPlayer = ap_node as AnimationPlayer
					if ap != null:
						if ap.has_animation("Weapon_Ready"):
							var anim: Animation = ap.get_animation("Weapon_Ready")
							if anim != null:
								anim.loop_mode = Animation.LOOP_LINEAR
							ap.play("Weapon_Ready")
						break
				loaded = true

	if not loaded:
		var body: MeshInstance3D = MeshInstance3D.new()
		var cap: CapsuleMesh = CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.9
		body.mesh = cap
		body.position = Vector3(0.0, 0.95, 0.0)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var body_mat: StandardMaterial3D = StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.55, 0.36, 0.18)
		body.material_override = body_mat
		npc.add_child(body)

	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.84
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.98, 0.78, 0.22, 0.88)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.98, 0.78, 0.22)
	ring_mat.emission_energy_multiplier = 1.4
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	npc.add_child(ring)

	var lbl: Label3D = Label3D.new()
	lbl.text = "Интендант Моргрейн\n[Лавка · ЛКМ]"
	lbl.font_size = 26
	lbl.pixel_size = 0.006
	lbl.modulate = Color(0.99, 0.86, 0.38)
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.04, 0.05, 0.08)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 2.45, 0.0)
	npc.add_child(lbl)

	var click_area: Area3D = Area3D.new()
	click_area.collision_layer = 16
	click_area.collision_mask = 0
	click_area.monitoring = false
	click_area.monitorable = true
	click_area.set_meta("merchant_npc", true)
	var col_shape: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 1.1
	cyl.height = 2.6
	col_shape.shape = cyl
	col_shape.position = Vector3(0.0, 1.25, 0.0)
	click_area.add_child(col_shape)
	npc.add_child(click_area)

func _create_zone_boundary_rings() -> void:
	var specs: Array = WorldData.get_zone_specs()
	for spec_raw in specs:
		var spec: Dictionary = spec_raw as Dictionary
		var max_r: float = float(spec["max_radius"])
		var col: Color = spec["accent"] as Color
		_add_terrain_ring_ribbon(max_r, col)
	_add_terrain_ring_ribbon(WorldData.BOSS_ZONE_MIN_RADIUS, Color(0.96, 0.62, 0.04))

func _add_terrain_ring_ribbon(radius: float, color: Color) -> void:
	var segs: int = 128
	var im: ImmediateMesh = ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i: int in range(segs + 1):
		var a: float = (float(i % segs) / float(segs)) * TAU
		var x: float = cos(a) * radius
		var z: float = sin(a) * radius
		im.surface_add_vertex(Vector3(x, WorldData.get_terrain_height(x, z) + 0.25, z))
	im.surface_end()
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = im
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inst.material_override = mat
	_add_world_child(inst)

func _create_ancient_ruins_and_monoliths() -> void:
	# Compound WoW-style stone ruins (pedestals, weathered pillars, broken archways, glowing runestones)
	var stone_mat: StandardMaterial3D = StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.36, 0.38, 0.44)
	stone_mat.albedo_texture = _create_terrain_detail_texture()
	stone_mat.roughness = 0.95
	stone_mat.metallic_specular = 0.07
	stone_mat.metallic = 0.0

	var dark_stone_mat: StandardMaterial3D = StandardMaterial3D.new()
	dark_stone_mat.albedo_color = Color(0.24, 0.27, 0.34)
	dark_stone_mat.roughness = 0.94
	dark_stone_mat.metallic_specular = 0.07
	dark_stone_mat.metallic = 0.0

	var rune_mat: StandardMaterial3D = StandardMaterial3D.new()
	rune_mat.albedo_color = Color(0.22, 0.78, 0.96)
	rune_mat.emission_enabled = true
	rune_mat.emission = Color(0.18, 0.72, 0.98)
	rune_mat.emission_energy_multiplier = 1.8
	rune_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var plinth_mesh: BoxMesh = BoxMesh.new()
	plinth_mesh.size = Vector3(2.6, 0.75, 2.6)

	var pillar_mesh: BoxMesh = BoxMesh.new()
	pillar_mesh.size = Vector3(1.1, 4.4, 1.1)

	var cap_mesh: BoxMesh = BoxMesh.new()
	cap_mesh.size = Vector3(1.5, 0.45, 1.5)

	var rune_mesh: BoxMesh = BoxMesh.new()
	rune_mesh.size = Vector3(1.22, 0.28, 1.22)

	var count: int = 84
	var mm_plinth: MultiMesh = MultiMesh.new()
	mm_plinth.transform_format = MultiMesh.TRANSFORM_3D
	mm_plinth.mesh = plinth_mesh
	mm_plinth.instance_count = count

	var mm_pillar: MultiMesh = MultiMesh.new()
	mm_pillar.transform_format = MultiMesh.TRANSFORM_3D
	mm_pillar.mesh = pillar_mesh
	mm_pillar.instance_count = count

	var mm_cap: MultiMesh = MultiMesh.new()
	mm_cap.transform_format = MultiMesh.TRANSFORM_3D
	mm_cap.mesh = cap_mesh
	mm_cap.instance_count = count

	var mm_rune: MultiMesh = MultiMesh.new()
	mm_rune.transform_format = MultiMesh.TRANSFORM_3D
	mm_rune.mesh = rune_mesh
	mm_rune.instance_count = count

	for i: int in range(count):
		var zone_band: int = i % 3
		var r: float = (295.0 + float((i * 37) % 425)) if zone_band == 0 else ((1260.0 + float((i * 41) % 415)) if zone_band == 1 else (1750.0 + float((i * 31) % 400)))
		var a: float = (float(i) / float(count)) * TAU + float(i % 5) * 0.21
		var sx: float = cos(a) * r
		var sz: float = sin(a) * r
		var sy: float = WorldData.get_terrain_height(sx, sz)
		var sc: float = 0.85 + float(i % 4) * 0.22
		var rot_y: float = a * 1.7 + float(i) * 0.45
		var b_base: Basis = Basis(Vector3.UP, rot_y).scaled(Vector3(sc, sc, sc))

		mm_plinth.set_instance_transform(i, Transform3D(b_base, Vector3(sx, sy + 0.30 * sc, sz)))
		var tilt_x: float = (0.08 if i % 3 == 0 else 0.0)
		var b_pil: Basis = Basis(Vector3.UP, rot_y).rotated(Vector3.RIGHT, tilt_x).scaled(Vector3(sc, sc * (0.78 if i % 4 == 0 else 1.0), sc))
		mm_pillar.set_instance_transform(i, Transform3D(b_pil, Vector3(sx, sy + 2.4 * sc, sz)))
		mm_cap.set_instance_transform(i, Transform3D(b_base, Vector3(sx, sy + 4.45 * sc, sz)))
		mm_rune.set_instance_transform(i, Transform3D(b_base, Vector3(sx, sy + 2.6 * sc, sz)))
		_add_cylinder_collider(Vector3(sx, sy, sz), 1.1 * sc, 4.8 * sc)

	var meshes_and_mats: Array = [
		{"mm": mm_plinth, "mat": dark_stone_mat},
		{"mm": mm_pillar, "mat": stone_mat},
		{"mm": mm_cap, "mat": dark_stone_mat},
		{"mm": mm_rune, "mat": rune_mat}
	]
	for entry_raw in meshes_and_mats:
		var entry: Dictionary = entry_raw as Dictionary
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.multimesh = entry["mm"] as MultiMesh
		mmi.material_override = entry["mat"] as Material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_world_child(mmi)

func _populate_nature_fbx() -> void:
	small_vegetation_nodes.clear()
	nature_chunk_nodes.clear()
	var placements: Array = _build_nature_placements()
	var specs: Dictionary = WorldData.get_nature_specs()

	for z: int in range(1, 7):
		var z_node: Node3D = Node3D.new()
		z_node.name = "NatureZone_%d" % z
		_add_world_child(z_node)
		zone_nature_nodes[z] = z_node

	var grouped: Dictionary = {}
	for p_raw in placements:
		var p: Dictionary = p_raw as Dictionary
		var z_id: int = int(p["zone"])
		var asset_id: String = str(p["asset_id"])
		var chunk_x: int = floori(float(p["x"]) / NATURE_CHUNK_SIZE)
		var chunk_z: int = floori(float(p["z"]) / NATURE_CHUNK_SIZE)
		var key: String = "%d|%s|%d|%d" % [z_id, asset_id, chunk_x, chunk_z]
		if not grouped.has(key):
			grouped[key] = []
		var list: Array = grouped[key] as Array
		list.append(p)
		var col_r: float = float(p["collider_radius"])
		if col_r > 0.0:
			_add_cylinder_collider(Vector3(float(p["x"]), float(p["y"]), float(p["z"])), col_r, 4.5)

	var extracted_cache: Dictionary = {}
	for key_raw in grouped.keys():
		var key: String = str(key_raw)
		var parts: PackedStringArray = key.split("|")
		var z_id: int = parts[0].to_int()
		var asset_id: String = parts[1]
		var chunk_x: int = parts[2].to_int()
		var chunk_z: int = parts[3].to_int()
		var items: Array = grouped[key] as Array
		if items.is_empty():
			continue

		if not extracted_cache.has(asset_id):
			var spec: Dictionary = specs.get(asset_id, {}) as Dictionary
			extracted_cache[asset_id] = _extract_nature_meshes(asset_id, spec)

		var mesh_entries: Array = extracted_cache[asset_id] as Array
		var zone_parent: Node3D = zone_nature_nodes.get(z_id) as Node3D
		if zone_parent == null:
			continue

		var parent_key: String = "%d|%d|%d" % [z_id, chunk_x, chunk_z]
		var chunk_info: Dictionary = nature_chunk_nodes.get(parent_key, {}) as Dictionary
		var chunk_node: Node3D = chunk_info.get("node") as Node3D
		var chunk_center: Vector2 = chunk_info.get("center", Vector2.ZERO) as Vector2
		if chunk_node == null:
			chunk_center = Vector2(
				(float(chunk_x) + 0.5) * NATURE_CHUNK_SIZE,
				(float(chunk_z) + 0.5) * NATURE_CHUNK_SIZE
			)
			chunk_node = Node3D.new()
			chunk_node.name = "NatureChunk_%d_%d_%d" % [z_id, chunk_x, chunk_z]
			chunk_node.position = Vector3(chunk_center.x, 0.0, chunk_center.y)
			zone_parent.add_child(chunk_node)
			nature_chunk_nodes[parent_key] = {"node": chunk_node, "center": chunk_center}

		for entry_raw in mesh_entries:
			var entry: Dictionary = entry_raw as Dictionary
			var mesh_res: Mesh = entry["mesh"] as Mesh
			var local_xf: Transform3D = entry["xform"] as Transform3D
			var base_scale: float = float(entry["base_scale"])
			var min_y_world: float = float(entry["min_y_world"])
			var sink_y: float = float(entry["sink_y"])

			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_res
			mm.instance_count = items.size()

			for i: int in range(items.size()):
				var pl: Dictionary = items[i] as Dictionary
				var sc: float = float(pl["scale"])
				var world_pos: Vector3 = Vector3(
					float(pl["x"]) - chunk_center.x,
					float(pl["y"]) - min_y_world * sc - sink_y * sc,
					float(pl["z"]) - chunk_center.y
				)
				var root_basis: Basis = Basis(Vector3.UP, float(pl["rot_y"])).scaled(Vector3.ONE * (base_scale * sc))
				var root_xf: Transform3D = Transform3D(root_basis, world_pos)
				mm.set_instance_transform(i, root_xf * local_xf)

			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "%s_MultiMesh" % asset_id
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_node.add_child(mmi)
			if asset_id.begins_with("Grass_") or asset_id.begins_with("Bush_") or asset_id.begins_with("Fern_") or asset_id.begins_with("Flower_"):
				small_vegetation_nodes.append(mmi)

func _disable_nature_wind_animation(root_node: Node3D) -> void:
	for anim_node: Node in root_node.find_children("*", "AnimationPlayer", true, false):
		var anim_player: AnimationPlayer = anim_node as AnimationPlayer
		if anim_player != null:
			anim_player.stop()
			anim_player.active = false
			anim_player.set_process(false)
			anim_player.set_physics_process(false)
	for tree_node: Node in root_node.find_children("*", "AnimationTree", true, false):
		var animation_tree: AnimationTree = tree_node as AnimationTree
		if animation_tree != null:
			animation_tree.active = false
			animation_tree.set_process(false)
			animation_tree.set_physics_process(false)
	for skeleton_node: Node in root_node.find_children("*", "Skeleton3D", true, false):
		var skeleton: Skeleton3D = skeleton_node as Skeleton3D
		if skeleton != null:
			skeleton.set_process(false)
			skeleton.set_physics_process(false)


func _extract_nature_meshes(asset_id: String, spec: Dictionary) -> Array:
	var out: Array = []
	var path: String = str(spec.get("path", ""))
	var target_h: float = float(spec.get("height", 2.0))
	var sink_ratio: float = float(spec.get("sink", 0.05))
	var trunk_col: Color = spec.get("trunk", Color(0.45, 0.32, 0.22)) as Color
	var foliage_col: Color = spec.get("foliage", Color(0.28, 0.58, 0.28)) as Color

	if path == "" or not ResourceLoader.exists(path):
		return out
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return out
	var root_node: Node3D = packed.instantiate() as Node3D
	if root_node == null:
		return out
	_disable_nature_wind_animation(root_node)

	var mesh_nodes: Array[MeshInstance3D] = []
	var found: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	for child_node in found:
		var mi: MeshInstance3D = child_node as MeshInstance3D
		if mi != null and mi.mesh != null:
			mesh_nodes.append(mi)

	var min_y: float = 999999.0
	var max_y: float = -999999.0
	for mi: MeshInstance3D in mesh_nodes:
		var xf: Transform3D = _relative_transform(root_node, mi)
		var aabb: AABB = mi.get_aabb()
		for corner_idx: int in range(8):
			var c: Vector3 = xf * aabb.get_endpoint(corner_idx)
			min_y = minf(min_y, c.y)
			max_y = maxf(max_y, c.y)

	var raw_h: float = maxf(0.05, max_y - min_y) if max_y > min_y else 1.0
	var base_scale: float = target_h / raw_h
	var min_y_world: float = (min_y * base_scale) if max_y > min_y else 0.0
	var sink_y: float = target_h * sink_ratio

	for mi: MeshInstance3D in mesh_nodes:
		var dup_mesh: Mesh = mi.mesh.duplicate() as Mesh
		if dup_mesh == null:
			continue
		for s: int in range(dup_mesh.get_surface_count()):
			var src_mat: Material = mi.get_active_material(s)
			var surface_arrays: Array = dup_mesh.surface_get_arrays(s)
			var has_vertex_colors: bool = false
			var vertex_colors_neutral: bool = false
			if surface_arrays.size() > Mesh.ARRAY_COLOR:
				var color_data: Variant = surface_arrays[Mesh.ARRAY_COLOR]
				if color_data is PackedColorArray:
					var colors: PackedColorArray = color_data as PackedColorArray
					has_vertex_colors = not colors.is_empty()
					if has_vertex_colors:
						var color_sum: Color = Color(0.0, 0.0, 0.0, 0.0)
						for vertex_color: Color in colors:
							color_sum += vertex_color
						var average_color: Color = color_sum / float(colors.size())
						var color_min: float = minf(average_color.r, minf(average_color.g, average_color.b))
						var color_max: float = maxf(average_color.r, maxf(average_color.g, average_color.b))
						vertex_colors_neutral = (color_max - color_min) <= 0.16

			var mat: StandardMaterial3D = StandardMaterial3D.new()
			mat.roughness = 0.95
			mat.metallic_specular = 0.025
			mat.metallic = 0.0
			mat.vertex_color_use_as_albedo = has_vertex_colors
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

			var has_tex: bool = false
			var src_col: Color = Color.BLACK
			var mat_name: String = ""
			if src_mat is BaseMaterial3D:
				var base: BaseMaterial3D = src_mat as BaseMaterial3D
				mat_name = base.resource_name.to_lower()
				if base.albedo_texture != null:
					mat.albedo_texture = base.albedo_texture
					mat.albedo_color = Color.WHITE
					has_tex = true
				src_col = base.albedo_color

			var label: String = ("%s %s" % [mi.name, mat_name]).to_lower()
			var chosen: Color = foliage_col
			if label.contains("trunk") or label.contains("bark") or label.contains("wood") or label.contains("stem") or label.contains("stalk"):
				chosen = trunk_col
			elif not asset_id.begins_with("Pine_") and not asset_id.begins_with("Grass_") and not asset_id.begins_with("Rock_") and not asset_id.begins_with("Flower_") and not asset_id.begins_with("Mushroom_"):
				var mesh_size: Vector3 = mi.get_aabb().size
				if mesh_size.y > maxf(mesh_size.x, mesh_size.z) * 1.35:
					chosen = trunk_col

			if not has_tex:
				var brightness: float = src_col.r + src_col.g + src_col.b
				var source_is_neutral: bool = brightness < 0.25 or (
					src_col.r >= 0.88 and src_col.g >= 0.88 and src_col.b >= 0.88
				)
				if has_vertex_colors:
					mat.albedo_color = chosen if vertex_colors_neutral or source_is_neutral else Color.WHITE
				elif source_is_neutral:
					mat.albedo_color = chosen
				else:
					mat.albedo_color = src_col
			else:
				mat.albedo_color = Color.WHITE

			if dup_mesh is ArrayMesh:
				(dup_mesh as ArrayMesh).surface_set_material(s, mat)

		out.append({
			"mesh": dup_mesh,
			"xform": _relative_transform(root_node, mi),
			"base_scale": base_scale,
			"min_y_world": min_y_world,
			"sink_y": sink_y
		})

	root_node.free()
	return out

func _relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _build_nature_placements() -> Array:
	var out: Array = []
	var golden: float = 2.399963229728653

	var add_item: Callable = func(asset_id: String, zone: int, r: float, a: float, sc: float, col_r: float) -> void:
		var x: float = cos(a) * r
		var z: float = sin(a) * r
		var is_tree: bool = asset_id.begins_with("CommonTree_") or asset_id.begins_with("TwistedTree_") or asset_id.begins_with("Pine_") or asset_id.begins_with("DeadTree_")
		if is_tree and _hash2(roundi(x * 17.0), roundi(z * 19.0)) > 0.38:
			return
		if WorldData.get_water_level_at(x, z) > -500.0:
			return
		if zone >= 3 and WorldData.get_mountain_trail_factor(r, a) > 0.24:
			return
		var y: float = WorldData.get_terrain_height(x, z)
		out.append({
			"asset_id": asset_id,
			"zone": zone,
			"x": x,
			"y": y,
			"z": z,
			"rot_y": fmod(a * 3.7 + r * 0.13, TAU),
			"scale": sc,
			"collider_radius": col_r
		})

	# Zone 1: Tirisfal Hills (dense forest, flowers, bushes, rocks; avoid lakes & roads)
	for i: int in range(360):
		var a: float = float(i) * golden
		if WorldData.get_cardinal_road_factor(a, 0.14) > 0.1:
			a += 0.24
		var r: float = 36.0 + float((i * 23) % 220)
		var tree_id: String = "CommonTree_1" if i % 3 == 0 else ("CommonTree_2" if i % 3 == 1 else "CommonTree_3")
		add_item.call(tree_id, 1, r, a, 0.84 + float(i % 5) * 0.12, 0.85)
	for i: int in range(620):
		var a: float = float(i) * golden * 1.13 + 0.5
		if WorldData.get_cardinal_road_factor(a, 0.1) > 0.1:
			a += 0.18
		var r: float = 30.0 + float((i * 17) % 230)
		var g_id: String = "Grass_Common_Short"
		var mod5: int = i % 5
		if mod5 == 1:
			g_id = "Grass_Common_Tall"
		elif mod5 == 2:
			g_id = "Flower_3_Group"
		elif mod5 == 3:
			g_id = "Bush_Common"
		elif mod5 == 4:
			g_id = "Bush_Common_Flowers"
		add_item.call(g_id, 1, r, a, 0.85 + float(i % 4) * 0.16, 0.0)
	for i: int in range(84):
		var a: float = float(i) * golden + 1.1
		if WorldData.get_cardinal_road_factor(a, 0.15) > 0.1:
			a += 0.25
		var r: float = 42.0 + float((i * 29) % 210)
		var sc: float = 0.78 + float(i % 4) * 0.22
		add_item.call("Rock_Medium_1" if i % 2 == 0 else "Rock_Medium_2", 1, r, a, sc, 1.12 * sc)

	# Zone 2: Swamp / Bog (twisted marsh trees, ferns, mushrooms, mossy boulders; skip lake basins)
	for i: int in range(420):
		var a: float = float(i) * golden + 0.3
		var r: float = 282.0 + float((i * 37) % 444)
		add_item.call("TwistedTree_1" if i % 2 == 0 else "TwistedTree_2", 2, r, a, 0.82 + float(i % 4) * 0.14, 0.90)
	for i: int in range(460):
		var a: float = float(i) * golden * 1.09 + 0.9
		var r: float = 280.0 + float((i * 29) % 450)
		var sw_id: String = "Fern_1" if i % 3 == 0 else ("Mushroom_Common" if i % 3 == 1 else "Bush_Common")
		add_item.call(sw_id, 2, r, a, 0.88 + float(i % 4) * 0.18, 0.0)
	for i: int in range(120):
		var a: float = float(i) * golden + 1.7
		var r: float = 290.0 + float((i * 41) % 436)
		var sc: float = 0.84 + float(i % 4) * 0.24
		add_item.call("Rock_Medium_2" if i % 2 == 0 else "Rock_Medium_1", 2, r, a, sc, 1.16 * sc)

	# Zone 3: Howling Fjord Foothills (dense pine woods, ferns, rocks off trails)
	for i: int in range(460):
		var a: float = float(i) * golden + 0.7
		var r: float = 766.0 + float((i * 43) % 442)
		var p_id: String = "Pine_1" if i % 3 == 0 else ("Pine_2" if i % 3 == 1 else "Pine_3")
		add_item.call(p_id, 3, r, a, 0.86 + float(i % 4) * 0.15, 0.85)
	for i: int in range(440):
		var a: float = float(i) * golden + 2.1
		var r: float = 764.0 + float((i * 31) % 448)
		var f_id: String = "Grass_Wispy_Tall" if i % 3 == 0 else ("Bush_Common" if i % 3 == 1 else "Fern_1")
		add_item.call(f_id, 3, r, a, 0.90 + float(i % 3) * 0.20, 0.0)
	for i: int in range(160):
		var a: float = float(i) * golden + 0.2
		var r: float = 772.0 + float((i * 47) % 432)
		var sc: float = 0.90 + float(i % 4) * 0.25
		add_item.call("Rock_Medium_1" if i % 2 == 0 else "Rock_Medium_2", 3, r, a, sc, 1.18 * sc)

	# Zone 4: Dragonblight Plateaus & Canyons (dead & frost pines, rocks)
	for i: int in range(360):
		var a: float = float(i) * golden + 0.9
		var r: float = 1246.0 + float((i * 39) % 444)
		var d_id: String = "DeadTree_1" if i % 3 == 0 else ("DeadTree_2" if i % 3 == 1 else "Pine_3")
		add_item.call(d_id, 4, r, a, 0.84 + float(i % 4) * 0.15, 0.85)
	for i: int in range(300):
		var a: float = float(i) * golden + 1.4
		var r: float = 1244.0 + float((i * 29) % 448)
		add_item.call("Grass_Wispy_Tall" if i % 2 == 0 else "Bush_Common", 4, r, a, 0.88 + float(i % 3) * 0.20, 0.0)
	for i: int in range(190):
		var a: float = float(i) * golden + 2.5
		var r: float = 1250.0 + float((i * 41) % 438)
		var sc: float = 0.94 + float(i % 4) * 0.28
		add_item.call("Rock_Medium_1" if i % 2 == 0 else "Rock_Medium_2", 4, r, a, sc, 1.22 * sc)

	# Zone 5: Storm Peaks (alpine pines & craggy rocks off walkable passes)
	for i: int in range(320):
		var a: float = float(i) * golden + 0.4
		var r: float = 1726.0 + float((i * 37) % 442)
		add_item.call("Pine_3" if i % 2 == 0 else "DeadTree_2", 5, r, a, 0.84 + float(i % 4) * 0.15, 0.85)
	for i: int in range(220):
		var a: float = float(i) * golden + 1.3
		var r: float = 1728.0 + float((i * 29) % 440)
		add_item.call("Grass_Wispy_Tall" if i % 3 != 0 else "Bush_Common", 5, r, a, 0.92 + float(i % 3) * 0.18, 0.0)
	for i: int in range(240):
		var a: float = float(i) * golden + 1.9
		var r: float = 1725.0 + float((i * 43) % 445)
		var sc: float = 0.98 + float(i % 4) * 0.30
		add_item.call("Rock_Medium_1" if i % 2 == 0 else "Rock_Medium_2", 5, r, a, sc, 1.25 * sc)

	# Zone 6: Icecrown Terraces (dead gnarled trees & dark jagged boulders)
	for i: int in range(340):
		var a: float = float(i) * golden + 1.2
		var r: float = 2210.0 + float((i * 33) % 430)
		add_item.call("DeadTree_1" if i % 3 != 0 else "TwistedTree_1", 6, r, a, 0.85 + float(i % 4) * 0.14, 0.85)
	for i: int in range(240):
		var a: float = float(i) * golden + 2.6
		var r: float = 2208.0 + float((i * 29) % 438)
		add_item.call("Grass_Wispy_Tall" if i % 2 == 0 else "Bush_Common", 6, r, a, 0.88 + float(i % 3) * 0.18, 0.0)
	for i: int in range(180):
		var a: float = float(i) * golden + 0.6
		var r: float = 2216.0 + float((i * 41) % 426)
		var sc: float = 0.92 + float(i % 4) * 0.26
		add_item.call("Rock_Medium_2" if i % 2 == 0 else "Rock_Medium_1", 6, r, a, sc, 1.20 * sc)

	return out

func _find_dry_spawn_xz(x: float, z: float, min_r: float, max_r: float) -> Vector2:
	if WorldData.get_water_level_at(x, z) < -500.0:
		return Vector2(x, z)
	var base_r: float = clampf(sqrt(x * x + z * z), min_r + 3.0, max_r - 3.0)
	var base_a: float = atan2(z, x)
	for step: int in range(1, 13):
		var try_a: float = base_a + float(step) * 0.26
		var try_r: float = clampf(base_r + (28.0 if step % 2 == 0 else -28.0), min_r + 3.0, max_r - 3.0)
		var tx: float = cos(try_a) * try_r
		var tz: float = sin(try_a) * try_r
		if WorldData.get_water_level_at(tx, tz) < -500.0:
			return Vector2(tx, tz)
	return Vector2(x, z)

func _compute_mob_level_for_zone(spec: Dictionary, tier_id: String, radial_t: float) -> int:
	var min_lvl: int = int(spec.get("min_mob_level", 1))
	var max_lvl: int = int(spec.get("max_mob_level", min_lvl + 4))
	if tier_id == "miniboss":
		return max_lvl
	var span_lvl: int = maxi(1, max_lvl - min_lvl)
	var base_lvl: int = min_lvl + roundi(clampf(radial_t, 0.0, 1.0) * float(span_lvl - 1))
	if tier_id == "heavy" or tier_id == "elite":
		base_lvl += 1
	return clampi(base_lvl, min_lvl, max_lvl)

func _spawn_all_zone_encounters() -> void:
	zone_enemies.clear()
	enemy_spawn_records.clear()
	enemy_spawn_records_by_id.clear()
	enemy_spawn_chunks.clear()
	active_enemy_records.clear()
	boss_and_miniboss_enemies.clear()
	enemies.clear()
	next_enemy_spawn_id = 1
	for z_id: int in range(1, 8):
		zone_enemies[z_id] = []
		enemy_spawn_records[z_id] = []

	var zone_specs: Array = WorldData.get_zone_specs()
	var monster_defs: Dictionary = WorldData.get_monster_defs()
	var tier_specs: Dictionary = WorldData.get_tier_specs()
	var golden: float = 2.399963229728653

	for spec_raw in zone_specs:
		var spec: Dictionary = spec_raw as Dictionary
		var z_level: int = int(spec["level"])
		var min_r: float = float(spec["min_radius"])
		var max_r: float = float(spec["max_radius"])
		var span: float = max_r - min_r
		var mob_count: int = int(spec["mob_count"])
		var normal_variants: Array = spec["normal_variants"] as Array
		var boss_variant: String = str(spec["boss_variant"])
		var tiers: Array[String] = ["light", "medium", "heavy", "elite"]

		var pack_count: int = maxi(10, floori(float(mob_count) / 18.0))
		var pack_total: int = 0
		for p_idx: int in range(pack_count):
			var band_idx: int = p_idx % 4
			var pack_size: int = 3 + posmod(p_idx * 3 + z_level * 2, 3)
			var r_center: float
			var a_center: float
			if p_idx == 0:
				r_center = min_r + minf(14.0, span * 0.12)
				a_center = -PI * 0.5
			else:
				var r0: float = min_r + span * (float(band_idx) * 0.21 + 0.08)
				var r1: float = min_r + span * (float(band_idx + 1) * 0.21 + 0.04)
				r_center = lerpf(r0, r1, fmod(float(p_idx) * 0.37, 1.0))
				a_center = (float(p_idx) / float(pack_count)) * TAU + float(z_level) * 0.42
			var pack_cx: float = cos(a_center) * r_center
			var pack_cz: float = sin(a_center) * r_center
			var pack_variant: String = str(normal_variants[p_idx % normal_variants.size()])

			for m_idx: int in range(pack_size):
				var local_a: float = float(m_idx) * golden + float(p_idx) * 0.7
				var local_r: float = 2.0 + sqrt(float(m_idx + 1)) * 2.4
				var mx: float = pack_cx + cos(local_a) * local_r
				var mz: float = pack_cz + sin(local_a) * local_r
				var clamped_xz: Vector2 = Vector2(mx, mz)
				var cur_r: float = clamped_xz.length()
				if cur_r > 0.01:
					var target_r: float = clampf(cur_r, min_r + 2.0, max_r - 2.0)
					if absf(target_r - cur_r) > 0.01:
						clamped_xz = clamped_xz.normalized() * target_r
						mx = clamped_xz.x
						mz = clamped_xz.y
				var dry_xz: Vector2 = _find_dry_spawn_xz(mx, mz, min_r, max_r)
				mx = dry_xz.x
				mz = dry_xz.y
				var radial_t: float = (Vector2(mx, mz).length() - min_r) / maxf(1.0, span)
				var tier_id: String = "elite" if m_idx == 0 and band_idx >= 2 else tiers[mini(3, band_idx + (1 if m_idx % 5 == 0 else 0))]
				var mob_lvl: int = _compute_mob_level_for_zone(spec, tier_id, radial_t)
				var v_id: String = pack_variant if m_idx % 3 != 0 else str(normal_variants[(p_idx + m_idx) % normal_variants.size()])
				_spawn_enemy_at(spec, v_id, tier_id, z_level, mob_lvl, mx, mz, monster_defs, tier_specs, false, 0.0)
			pack_total += pack_size

		# Keep the total ordinary population near 28% of the previous zone target.
		# This reduces background AI/instances while preserving small visible groups.
		# Keep encounter groups distributed across the whole biome. Spawn records
		# remain dormant until the player approaches, so this does not instantiate
		# the full population or run AI for distant enemies.
		var target_regular_count: int = maxi(24, roundi(float(mob_count) * 0.70))
		var patrol_count: int = maxi(16, target_regular_count - pack_total)
		for pt_idx: int in range(patrol_count):
			var band_idx: int = pt_idx % 4
			var r0: float = min_r + span * (float(band_idx) * 0.22 + 0.05)
			var r1: float = min_r + span * (float(band_idx + 1) * 0.22)
			var pr: float = (min_r + 10.0) if pt_idx == 0 else lerpf(r0, r1, fmod(float(pt_idx) * 0.41, 1.0))
			var pa: float = (PI * 0.5) if pt_idx == 0 else ((float(pt_idx) / float(patrol_count)) * TAU + fmod(float(pt_idx) * golden, 0.45))
			var dry_pt: Vector2 = _find_dry_spawn_xz(cos(pa) * pr, sin(pa) * pr, min_r, max_r)
			var mx: float = dry_pt.x
			var mz: float = dry_pt.y
			var radial_t: float = (dry_pt.length() - min_r) / maxf(1.0, span)
			var v_id: String = str(normal_variants[pt_idx % normal_variants.size()])
			var tier_id: String = tiers[band_idx]
			var mob_lvl: int = _compute_mob_level_for_zone(spec, tier_id, radial_t)
			_spawn_enemy_at(spec, v_id, tier_id, z_level, mob_lvl, mx, mz, monster_defs, tier_specs, true, float(pt_idx) * 0.85)

		var mb_count: int = int(spec["miniboss_count"])
		var mb_r: float = min_r + span * 0.90
		for j: int in range(mb_count):
			var ma: float = (float(j) / float(mb_count)) * TAU + 0.25
			var dry_mb: Vector2 = _find_dry_spawn_xz(cos(ma) * mb_r, sin(ma) * mb_r, min_r, max_r)
			var mob_lvl: int = _compute_mob_level_for_zone(spec, "miniboss", 1.0)
			_spawn_enemy_at(spec, boss_variant, "miniboss", z_level, mob_lvl, dry_mb.x, dry_mb.y, monster_defs, tier_specs, false, 0.0)

			# Each miniboss leads a compact squad: five light/medium guards.
			for guard_idx: int in range(5):
				var guard_angle: float = ma + float(guard_idx) * golden
				var guard_radius: float = 3.2 + float(guard_idx % 2) * 1.2
				var guard_x: float = dry_mb.x + cos(guard_angle) * guard_radius
				var guard_z: float = dry_mb.y + sin(guard_angle) * guard_radius
				var dry_guard: Vector2 = _find_dry_spawn_xz(guard_x, guard_z, min_r, max_r)
				var guard_tier: String = "light" if guard_idx % 2 == 0 else "medium"
				var guard_level: int = _compute_mob_level_for_zone(spec, guard_tier, 1.0)
				var guard_variant: String = str(normal_variants[(j + guard_idx) % normal_variants.size()])
				_spawn_enemy_at(spec, guard_variant, guard_tier, z_level, guard_level, dry_guard.x, dry_guard.y, monster_defs, tier_specs, false, 0.0)

	# Zone 7: Boss Beach (4-5x bosses & elites: 96 Bosses lvl 31-32 + 128 Elite guards lvl 30-31)
	var boss_mid_r: float = (WorldData.BOSS_ZONE_MIN_RADIUS + WorldData.BOSS_ZONE_MAX_RADIUS) * 0.5
	var boss_variants: Array[String] = ["mushroom_king", "orc_skull", "demon", "yeti", "blue_demon", "orc"]
	var boss_total: int = 96
	for i: int in range(boss_total):
		var spec: Dictionary = zone_specs[zone_specs.size() - 1] as Dictionary
		var v_id: String = boss_variants[i % boss_variants.size()]
		var a: float = (float(i) / float(boss_total)) * TAU
		var r: float = (WorldData.BOSS_ZONE_MIN_RADIUS + 20.0) if i == 0 else (boss_mid_r + (34.0 if i % 2 == 0 else -34.0))
		var b_lvl: int = 31 if (i % 2 == 0) else 32
		_spawn_enemy_at(spec, v_id, "boss", 7, b_lvl, cos(a) * r, sin(a) * r, monster_defs, tier_specs, false, 0.0)

	var elite_total: int = 128
	for p: int in range(elite_total):
		var spec: Dictionary = zone_specs[zone_specs.size() - 1] as Dictionary
		var v_id: String = boss_variants[(p + 2) % boss_variants.size()]
		var a: float = (float(p) / float(elite_total)) * TAU + 0.09
		var r: float = boss_mid_r + (-48.0 if p % 3 == 0 else (0.0 if p % 3 == 1 else 48.0))
		var e_lvl: int = 30 if (p % 2 == 0) else 31
		_spawn_enemy_at(spec, v_id, "elite", 7, e_lvl, cos(a) * r, sin(a) * r, monster_defs, tier_specs, true, float(p) * 0.7)

func _spawn_enemy_at(spec: Dictionary, variant_id: String, tier_id: String, z_level: int, mob_lvl: int, mx: float, mz: float, monster_defs: Dictionary, tier_specs: Dictionary, is_patrol: bool = false, patrol_phase: float = 0.0) -> void:
	var m_def: Dictionary = monster_defs.get(variant_id, monster_defs["bunny"]) as Dictionary
	var t_def: Dictionary = tier_specs.get(tier_id, tier_specs["medium"]) as Dictionary

	var base_label: String = str(m_def["label"])
	var title: String = base_label
	if tier_id == "boss":
		title = "Босс: %s" % base_label
	elif tier_id == "miniboss":
		title = "Мини-босс: %s" % base_label
	else:
		title = "%s %s" % [str(t_def["label"]), base_label.to_lower()]

	var hp_mult: float = float(t_def["hp_mult"])
	var dmg_mult: float = float(t_def["dmg_mult"])
	var scale_mult: float = float(t_def["scale_mult"])
	var min_lvl: int = int(spec.get("min_mob_level", z_level))
	var lvl_offset: int = maxi(0, mob_lvl - min_lvl)
	var lvl_stat_mult: float = 1.0 + float(lvl_offset) * 0.08
	var xp_val: int = roundi(float(t_def["xp"]) * (1.0 + float(mob_lvl - 1) * 0.10))

	var cfg: Dictionary = {
		"name": title,
		"zone_level": z_level,
		"mob_level": mob_lvl,
		"tier": tier_id,
		"xp_reward": xp_val,
		"hp": roundf(float(spec["base_hp"]) * hp_mult * lvl_stat_mult),
		"damage": roundf(float(spec["damage"]) * dmg_mult * (1.0 + float(lvl_offset) * 0.06)),
		"speed": float(spec["speed"]) * (0.94 if (tier_id == "boss" or tier_id == "miniboss") else 1.0),
		"attack_range": float(spec["attack_range"]) * (1.25 if (tier_id == "boss" or tier_id == "miniboss") else 1.0),
		"attack_cooldown": float(spec["attack_cooldown"]),
		"is_ranged": bool(spec["is_ranged"]),
		"is_patrol": is_patrol,
		"patrol_phase": patrol_phase,
		"model_path": str(m_def["path"]),
		"height": float(m_def["height"]),
		"hover": float(m_def["hover"]),
		"color": m_def["color"] as Color,
		"tier_color": t_def["color"] as Color,
		"tier_scale": scale_mult,
		"render_distance": current_render_distance,
		"spell_effects_enabled": current_spell_effects_enabled
	}

	var spawn_id: int = next_enemy_spawn_id
	next_enemy_spawn_id += 1
	var home_xz: Vector3 = Vector3(mx, 0.0, mz)
	var record: Dictionary = {
		"id": spawn_id,
		"zone": z_level,
		"x": mx,
		"z": mz,
		"config": cfg,
		"home_position": home_xz,
		"position": home_xz,
		"patrol_anchor": home_xz,
		"has_saved_state": false,
		"hp": float(cfg["hp"]),
		"attack_cooldown": 0.0,
		"patrol_phase": patrol_phase,
		"model_yaw": 0.0,
		"dead": false,
		"respawn_at_sec": 0.0,
		"spawned": false,
		"instance": null
	}
	var zone_records: Array = enemy_spawn_records.get(z_level, []) as Array
	zone_records.append(record)
	enemy_spawn_records[z_level] = zone_records
	enemy_spawn_records_by_id[spawn_id] = record
	var chunk_key: Vector2i = _enemy_chunk_key(mx, mz)
	var chunk_records: Array = enemy_spawn_chunks.get(chunk_key, []) as Array
	chunk_records.append(record)
	enemy_spawn_chunks[chunk_key] = chunk_records

func _enemy_chunk_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / ENEMY_CHUNK_SIZE), floori(z / ENEMY_CHUNK_SIZE))

func _update_enemy_streaming(force_initial: bool = false) -> void:
	if not is_instance_valid(player):
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var player_pos: Vector3 = player.global_position
	var player_x: float = player_pos.x
	var player_z: float = player_pos.z
	var spawn_sq: float = ENEMY_STREAM_SPAWN_DISTANCE * ENEMY_STREAM_SPAWN_DISTANCE
	var despawn_sq: float = ENEMY_STREAM_DESPAWN_DISTANCE * ENEMY_STREAM_DESPAWN_DISTANCE
	var spawn_budget: int = ENEMY_STREAM_INITIAL_SPAWN_BUDGET if force_initial else ENEMY_STREAM_SPAWN_BUDGET
	var center_chunk: Vector2i = _enemy_chunk_key(player_x, player_z)

	# Only active instances are considered for saving/despawning. Dormant spawn
	# points are indexed separately and are never scanned globally.
	for active_idx: int in range(active_enemy_records.size() - 1, -1, -1):
		var active_record: Dictionary = active_enemy_records[active_idx] as Dictionary
		var active_enemy: ZoneEnemy = active_record.get("instance") as ZoneEnemy
		if not is_instance_valid(active_enemy):
			active_record["spawned"] = false
			active_record["instance"] = null
			active_enemy_records.remove_at(active_idx)
			continue

		if active_enemy.dead:
			active_record["dead"] = true
			active_record["respawn_at_sec"] = active_enemy.respawn_at_sec
			active_record["hp"] = 0.0
			if now_sec >= active_enemy.respawn_at_sec:
				_despawn_streamed_enemy(active_record, active_enemy)
				active_enemy_records.remove_at(active_idx)
				continue
		else:
			active_record["dead"] = false

		var dx: float = active_enemy.global_position.x - player_x
		var dz: float = active_enemy.global_position.z - player_z
		if dx * dx + dz * dz > despawn_sq:
			_despawn_streamed_enemy(active_record, active_enemy)
			active_enemy_records.remove_at(active_idx)

	# The current chunk and its eight neighbours are the only dormant buckets scanned.
	for chunk_x: int in range(center_chunk.x - 1, center_chunk.x + 2):
		for chunk_z: int in range(center_chunk.y - 1, center_chunk.y + 2):
			var chunk_records: Array = enemy_spawn_chunks.get(Vector2i(chunk_x, chunk_z), []) as Array
			for record_raw in chunk_records:
				var record: Dictionary = record_raw as Dictionary
				if bool(record.get("spawned", false)):
					continue
				if bool(record.get("dead", false)):
					if now_sec < float(record.get("respawn_at_sec", 0.0)):
						continue
					record["dead"] = false
					record["hp"] = float((record["config"] as Dictionary).get("hp", 1.0))
					record["position"] = record["home_position"]
					record["patrol_anchor"] = record["home_position"]
					record["attack_cooldown"] = 0.0
					record["has_saved_state"] = true

				var dx: float = float(record["x"]) - player_x
				var dz: float = float(record["z"]) - player_z
				if dx * dx + dz * dz <= spawn_sq and spawn_budget > 0:
					_spawn_enemy_from_record(record)
					spawn_budget -= 1
					if spawn_budget <= 0:
						return

func _spawn_enemy_from_record(record: Dictionary) -> void:
	var cfg: Dictionary = record["config"] as Dictionary
	var spawn_pos: Vector3
	if bool(record.get("has_saved_state", false)):
		spawn_pos = record["position"] as Vector3
	else:
		var sx: float = float(record["x"])
		var sz: float = float(record["z"])
		spawn_pos = Vector3(sx, WorldData.ground_height_at(sx, sz) + 0.08, sz)
		# The first terrain sample becomes the persistent home/respawn height.
		record["home_position"] = spawn_pos
		record["position"] = spawn_pos
		record["patrol_anchor"] = spawn_pos

	var enemy: ZoneEnemy = ENEMY_SCENE.instantiate() as ZoneEnemy
	enemy.configure(cfg)
	enemy.set_cull_distance(current_render_distance)
	enemy.spell_effects_enabled = current_spell_effects_enabled
	enemy.spawn_id = int(record["id"])
	enemy.hp = clampf(float(record.get("hp", enemy.max_hp)), 0.0, enemy.max_hp)
	enemy.attack_cooldown = float(record.get("attack_cooldown", 0.0))
	enemy.patrol_phase = float(record.get("patrol_phase", 0.0))
	enemy.model_yaw = float(record.get("model_yaw", 0.0))
	enemy.died.connect(_on_enemy_died)
	_add_world_child(enemy)
	enemy.global_position = spawn_pos
	enemy.home_pos = record["home_position"] as Vector3
	enemy.patrol_anchor = record.get("patrol_anchor", enemy.home_pos) as Vector3

	record["position"] = spawn_pos
	record["has_saved_state"] = true
	record["spawned"] = true
	record["instance"] = enemy
	record["dead"] = false

	enemies.append(enemy)
	var zone_id: int = int(record["zone"])
	var zone_list: Array = zone_enemies.get(zone_id, []) as Array
	zone_list.append(enemy)
	zone_enemies[zone_id] = zone_list
	if enemy.is_boss or enemy.is_miniboss:
		boss_and_miniboss_enemies.append(enemy)
	active_enemy_records.append(record)

func _despawn_streamed_enemy(record: Dictionary, enemy: ZoneEnemy) -> void:
	record["position"] = enemy.global_position
	record["home_position"] = enemy.home_pos
	record["patrol_anchor"] = enemy.patrol_anchor
	record["hp"] = enemy.hp
	record["attack_cooldown"] = enemy.attack_cooldown
	record["patrol_phase"] = enemy.patrol_phase
	record["model_yaw"] = enemy.model_yaw
	record["dead"] = enemy.dead
	record["respawn_at_sec"] = enemy.respawn_at_sec
	record["has_saved_state"] = true
	record["spawned"] = false
	record["instance"] = null

	enemies.erase(enemy)
	boss_and_miniboss_enemies.erase(enemy)
	var zone_list: Array = zone_enemies.get(enemy.zone_level, []) as Array
	zone_list.erase(enemy)
	zone_enemies[enemy.zone_level] = zone_list
	enemy.queue_free()

func _on_enemy_died(enemy: ZoneEnemy) -> void:
	var spawn_record: Dictionary = enemy_spawn_records_by_id.get(enemy.spawn_id, {}) as Dictionary
	if not spawn_record.is_empty():
		spawn_record["dead"] = true
		spawn_record["respawn_at_sec"] = enemy.respawn_at_sec
		spawn_record["hp"] = 0.0
	kills_count += 1
	_award_xp(enemy.xp_reward)
	var harvest_rank: int = int(talent_ranks.get("soul_harvest", 0))
	if harvest_rank > 0 and is_instance_valid(player):
		player.mana = minf(player.max_mana, player.mana + float(harvest_rank) * 14.0)
		player.hp = minf(player.max_hp, player.hp + float(harvest_rank) * 18.0)

	var gold: int = LootSystem.roll_gold_for_kill(enemy.zone_level, enemy.tier)
	var drops: Array = LootSystem.roll_drops_for_kill(enemy.zone_level, enemy.tier)
	if gold <= 0 and drops.is_empty():
		return

	if auto_loot_enabled:
		var leftover_items: Array = _grant_loot_bundle(gold, drops)
		if not leftover_items.is_empty():
			_spawn_loot_pickup(enemy.global_position, 0, leftover_items)
	else:
		_spawn_loot_pickup(enemy.global_position, gold, drops)

func _spawn_loot_pickup(pos: Vector3, gold: int, drops: Array) -> void:
	var pickup: LootPickup = LootPickup.new()
	pickup.setup(gold, drops)
	_add_world_child(pickup)
	pickup.global_position = Vector3(pos.x, WorldData.get_terrain_height(pos.x, pos.z) + 0.02, pos.z)
	pickup.picked_up.connect(_on_pickup_removed.bind(pickup))
	active_pickups.append(pickup)

func _on_pickup_removed(pickup: LootPickup) -> void:
	active_pickups.erase(pickup)

func _on_loot_clicked(pickup: LootPickup) -> void:
	if not is_instance_valid(pickup) or not is_instance_valid(player):
		return
	if player.global_position.distance_squared_to(pickup.global_position) > 256.0:
		if is_instance_valid(hud):
			hud.show_toast("Подойдите ближе, чтобы забрать трофей!")
		return
	_collect_pickup(pickup)

func _on_merchant_clicked() -> void:
	if is_instance_valid(hud):
		hud.open_shop_modal()

func _on_player_buffs_changed() -> void:
	_apply_player_stats(false)
	_on_summon_squad_requested()
	_push_hud_snapshot()

func _collect_nearby_loot() -> void:
	if not is_instance_valid(player):
		return
	var collected_any: bool = false
	for i: int in range(active_pickups.size() - 1, -1, -1):
		var pickup: LootPickup = active_pickups[i]
		if not is_instance_valid(pickup) or pickup.collected:
			active_pickups.remove_at(i)
			continue
		if player.global_position.distance_squared_to(pickup.global_position) <= 144.0:
			_collect_pickup(pickup)
			collected_any = true
	if not collected_any and is_instance_valid(hud):
		hud.show_toast("Рядом нет трофеев для сбора")

func _collect_pickup(pickup: LootPickup) -> void:
	if not is_instance_valid(pickup) or pickup.collected:
		return
	var leftover: Array = _grant_loot_bundle(pickup.gold_amount, pickup.items)
	if leftover.is_empty():
		pickup.collect()
	else:
		pickup.gold_amount = 0
		pickup.items = leftover
		if is_instance_valid(hud):
			hud.show_toast("Инвентарь переполнен!")

func _grant_loot_bundle(gold: int, items: Array) -> Array:
	var leftover: Array = []
	if gold > 0:
		player_gold += gold
	var added_names: PackedStringArray = PackedStringArray()
	for item_raw in items:
		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			if _add_item_to_inventory(item):
				added_names.append(str(item.get("name", "Вещь")))
			else:
				leftover.append(item)
	if gold > 0 or not added_names.is_empty():
		if audio_sys != null:
			audio_sys.play_loot()
		if is_instance_valid(hud):
			if not added_names.is_empty():
				hud.show_toast("Получено: %s (+%d зол.)" % [", ".join(added_names), gold])
			elif gold > 0 and not auto_loot_enabled:
				hud.show_toast("Получено золото: +%d" % gold)
		_push_hud_snapshot()
	return leftover

func _get_inventory_capacity() -> int:
	var total: int = BASE_BAG_SLOTS
	for bag_raw in bag_slots:
		if bag_raw is Dictionary:
			total += int((bag_raw as Dictionary).get("bag_capacity", 0))
	return total

func _sync_inventory_size() -> void:
	var target_cap: int = _get_inventory_capacity()
	while inventory.size() < target_cap:
		inventory.append(null)
	if inventory.size() > target_cap:
		inventory.resize(target_cap)

func _add_item_to_inventory(item: Dictionary) -> bool:
	var cap: int = _get_inventory_capacity()
	_sync_inventory_size()
	if str(item.get("kind", "")) == "consumable":
		var eff_id: String = str(item.get("effect_id", ""))
		var add_cnt: int = maxi(1, int(item.get("count", 1)))
		for i: int in range(cap):
			if inventory[i] is Dictionary:
				var existing: Dictionary = inventory[i] as Dictionary
				if str(existing.get("kind", "")) == "consumable" and str(existing.get("effect_id", "")) == eff_id:
					var cur_cnt: int = int(existing.get("count", 1))
					if cur_cnt < 20:
						var take: int = mini(add_cnt, 20 - cur_cnt)
						existing["count"] = cur_cnt + take
						add_cnt -= take
						if add_cnt <= 0:
							return true
		item["count"] = add_cnt
	for i: int in range(cap):
		if inventory[i] == null:
			inventory[i] = item
			return true
	return false

func _on_equip_or_use_item(inv_idx: int) -> void:
	if inv_idx < 0 or inv_idx >= inventory.size():
		return
	var item_raw: Variant = inventory[inv_idx]
	if not (item_raw is Dictionary):
		return
	var item: Dictionary = item_raw as Dictionary
	var kind: String = str(item.get("kind", "equipment"))

	if kind == "consumable":
		if not is_instance_valid(player):
			return
		var eff_id: String = str(item.get("effect_id", ""))
		if player.consume_item(eff_id):
			var cnt: int = int(item.get("count", 1)) - 1
			if cnt <= 0:
				inventory[inv_idx] = null
			else:
				item["count"] = cnt
			if audio_sys != null:
				audio_sys.play_cast()
			_apply_player_stats(false)
			_push_hud_snapshot()
		return

	if kind == "bag":
		var empty_bag_idx: int = -1
		for i: int in range(EXTRA_BAG_SLOTS):
			if bag_slots[i] == null:
				empty_bag_idx = i
				break
		if empty_bag_idx == -1:
			if is_instance_valid(hud):
				hud.show_toast("Все 8 слотов сумок уже заняты!")
			return
		bag_slots[empty_bag_idx] = item
		inventory[inv_idx] = null
		_sync_inventory_size()
		if audio_sys != null:
			audio_sys.play_loot()
		if is_instance_valid(hud):
			hud.show_toast("Надета сумка +%d яч. (всего %d)" % [int(item.get("bag_capacity", 12)), _get_inventory_capacity()])
		_push_hud_snapshot()
		return

	var slot_id: String = str(item.get("slot", ""))
	if not equipped_gear.has(slot_id):
		return
	var prev_gear: Variant = equipped_gear[slot_id]
	equipped_gear[slot_id] = item
	inventory[inv_idx] = prev_gear if (prev_gear is Dictionary) else null
	if audio_sys != null:
		audio_sys.play_ui_click()
	_apply_player_stats(false)
	_on_summon_squad_requested()
	_push_hud_snapshot()

func _on_unequip_gear(slot_id: String) -> void:
	if not equipped_gear.has(slot_id):
		return
	var item_raw: Variant = equipped_gear[slot_id]
	if not (item_raw is Dictionary):
		return
	if not _add_item_to_inventory(item_raw as Dictionary):
		if is_instance_valid(hud):
			hud.show_toast("Нет свободного места в сумках!")
		return
	equipped_gear[slot_id] = null
	if audio_sys != null:
		audio_sys.play_ui_click()
	_apply_player_stats(false)
	_on_summon_squad_requested()
	_push_hud_snapshot()

func _on_unequip_bag(bag_idx: int) -> void:
	if bag_idx < 0 or bag_idx >= EXTRA_BAG_SLOTS:
		return
	var bag_raw: Variant = bag_slots[bag_idx]
	if not (bag_raw is Dictionary):
		return
	var bag_item: Dictionary = bag_raw as Dictionary
	var remove_cap: int = int(bag_item.get("bag_capacity", 0))
	var new_cap: int = _get_inventory_capacity() - remove_cap

	var non_empty: Array = []
	for item_raw in inventory:
		if item_raw is Dictionary:
			non_empty.append(item_raw)
	if non_empty.size() >= new_cap:
		if is_instance_valid(hud):
			hud.show_toast("Освободите место, чтобы снять эту сумку!")
		return

	bag_slots[bag_idx] = null
	inventory.clear()
	for item_raw in non_empty:
		inventory.append(item_raw)
	inventory.append(bag_item)
	_sync_inventory_size()
	if audio_sys != null:
		audio_sys.play_ui_click()
	_push_hud_snapshot()

func _on_sell_item(inv_idx: int) -> void:
	if inv_idx < 0 or inv_idx >= inventory.size():
		return
	var item_raw: Variant = inventory[inv_idx]
	if not (item_raw is Dictionary):
		return
	var item: Dictionary = item_raw as Dictionary
	var val: int = int(item.get("gold_value", 3))
	player_gold += val
	inventory[inv_idx] = null
	if audio_sys != null:
		audio_sys.play_loot()
	if is_instance_valid(hud):
		hud.show_toast("Продано: %s (+%d зол.)" % [str(item.get("name", "Вещь")), val])
	_push_hud_snapshot()

func _on_discard_item(inv_idx: int) -> void:
	if inv_idx < 0 or inv_idx >= inventory.size():
		return
	if inventory[inv_idx] == null:
		return
	inventory[inv_idx] = null
	if audio_sys != null:
		audio_sys.play_ui_click()
	_push_hud_snapshot()

func _on_buy_merchant_item(stock_idx: int) -> void:
	if stock_idx < 0 or stock_idx >= merchant_stock.size():
		return
	var item_raw: Variant = merchant_stock[stock_idx]
	if not (item_raw is Dictionary):
		return
	var item: Dictionary = item_raw as Dictionary
	var price: int = int(item.get("buy_price", 50))
	if player_gold < price:
		if is_instance_valid(hud):
			hud.show_toast("Недостаточно золота (%d зол.)!" % price)
		return
	if not _add_item_to_inventory(item):
		if is_instance_valid(hud):
			hud.show_toast("Нет свободного места в сумках!")
		return
	player_gold -= price
	merchant_stock.remove_at(stock_idx)
	if audio_sys != null:
		audio_sys.play_loot()
	if is_instance_valid(hud):
		hud.show_toast("Куплено: %s (-%d зол.)" % [str(item.get("name", "Вещь")), price])
	_push_hud_snapshot()

func _on_buy_consumable(effect_id: String) -> void:
	var item: Dictionary = LootSystem.make_consumable(effect_id, 1)
	var price: int = int(item.get("buy_price", 25))
	if player_gold < price:
		if is_instance_valid(hud):
			hud.show_toast("Недостаточно золота (%d зол.)!" % price)
		return
	if not _add_item_to_inventory(item):
		if is_instance_valid(hud):
			hud.show_toast("Нет свободного места в сумках!")
		return
	player_gold -= price
	if audio_sys != null:
		audio_sys.play_loot()
	if is_instance_valid(hud):
		hud.show_toast("Куплено: %s (-%d зол.)" % [str(item.get("name", "Зелье")), price])
	_push_hud_snapshot()

func _on_refresh_merchant() -> void:
	var cost: int = 15
	if player_gold < cost:
		if is_instance_valid(hud):
			hud.show_toast("Нужно %d золота для обновления лавки!" % cost)
		return
	player_gold -= cost
	merchant_stock = LootSystem.generate_merchant_stock(player_level)
	if audio_sys != null:
		audio_sys.play_ui_click()
	if is_instance_valid(hud):
		hud.show_toast("Ассортимент лавки обновлён (-%d зол.)" % cost)
	_push_hud_snapshot()

func _on_upgrade_equipped(slot_id: String) -> void:
	if not equipped_gear.has(slot_id):
		return
	var item_raw: Variant = equipped_gear[slot_id]
	if not (item_raw is Dictionary):
		return
	var item: Dictionary = item_raw as Dictionary
	var cur_upg: int = int(item.get("upgrade_level", 0))
	if cur_upg >= 3:
		if is_instance_valid(hud):
			hud.show_toast("Предмет уже улучшен до максимума (+3)!")
		return
	var cost: int = LootSystem.get_upgrade_cost(item)
	if player_gold < cost:
		if is_instance_valid(hud):
			hud.show_toast("Недостаточно золота для заточки (%d зол.)!" % cost)
		return
	player_gold -= cost
	LootSystem.apply_upgrade_to_item(item)
	if audio_sys != null:
		audio_sys.play_level_up()
	_apply_player_stats(false)
	_on_summon_squad_requested()
	if is_instance_valid(hud):
		hud.show_toast("Улучшено: %s (-%d зол.)" % [str(item.get("name", "Вещь")), cost])
	_push_hud_snapshot()

func _on_sell_all_junk() -> void:
	var gained: int = 0
	var sold_cnt: int = 0
	for i: int in range(inventory.size()):
		if inventory[i] is Dictionary:
			var item: Dictionary = inventory[i] as Dictionary
			var r: String = str(item.get("rarity", "common"))
			if str(item.get("kind", "")) == "equipment" and (r == "poor" or r == "common"):
				gained += int(item.get("gold_value", 3))
				inventory[i] = null
				sold_cnt += 1
	if sold_cnt == 0:
		if is_instance_valid(hud):
			hud.show_toast("В сумках нет серых/белых вещей для продажи")
		return
	player_gold += gained
	if audio_sys != null:
		audio_sys.play_loot()
	if is_instance_valid(hud):
		hud.show_toast("Продано %d вещей (+%d зол.)" % [sold_cnt, gained])
	_push_hud_snapshot()

func _on_auto_loot_toggled(enabled: bool) -> void:
	auto_loot_enabled = enabled
	if audio_sys != null:
		audio_sys.play_ui_click()
	_push_hud_snapshot()

func _award_xp(amount: int) -> void:
	if player_level >= MAX_PLAYER_LEVEL:
		player_xp = player_xp_next
		return
	player_xp += amount
	var leveled: bool = false
	while player_level < MAX_PLAYER_LEVEL and player_xp >= player_xp_next:
		player_xp -= player_xp_next
		player_level += 1
		talent_points += 1
		player_xp_next = roundi(float(player_xp_next) * 1.32 + 35.0)
		leveled = true
	if player_level >= MAX_PLAYER_LEVEL:
		player_level = MAX_PLAYER_LEVEL
		player_xp = player_xp_next
	if leveled:
		merchant_stock = LootSystem.generate_merchant_stock(player_level)
		_apply_player_stats(true)
		if audio_sys != null:
			audio_sys.play_level_up()
		if is_instance_valid(hud):
			hud.show_toast("Новый уровень %d! +1 очко талантов [N]" % player_level)
			hud.add_log_line("[Система] Достигнут уровень %d!" % player_level, "system")

func _compute_squad_caps() -> Dictionary:
	var gear: Dictionary = LootSystem.compute_gear_bonuses(equipped_gear)
	var gear_minions: int = int(gear.get("max_minions", 0))
	var tank_cap: int = mini(2, int(talent_ranks.get("tank_ranks", 0)))
	var cross_cap: int = mini(5, int(talent_ranks.get("crossbow_ranks", 0)))
	var mage_cap: int = mini(5, int(talent_ranks.get("mage_ranks", 0)))
	var m_rank: int = int(talent_ranks.get("minion_ranks", 0))
	var base_minions: int = 1 if m_rank == 0 else (2 + m_rank)
	var legion_bonus: int = 2 if int(talent_ranks.get("legion", 0)) > 0 else 0
	var non_minion: int = tank_cap + cross_cap + mage_cap
	var minion_cap: int = mini(base_minions + legion_bonus + gear_minions, maxi(0, WorldData.MAX_ARMY - non_minion))
	var total_cap: int = mini(WorldData.MAX_ARMY, non_minion + minion_cap)
	return {
		"tank": tank_cap,
		"crossbow": cross_cap,
		"mage": mage_cap,
		"minion": minion_cap,
		"total": total_cap
	}

func _build_formation_slots(caps: Dictionary) -> Array:
	var slots: Array = []
	var t_cap: int = int(caps["tank"])
	var m_cap: int = int(caps["minion"])
	var c_cap: int = int(caps["crossbow"])
	var g_cap: int = int(caps["mage"])

	for i: int in range(t_cap):
		var lx: float = -2.25 if i == 0 else 2.25
		slots.append({"kind": "tank", "lx": lx, "lz": 1.85})

	for i: int in range(m_cap):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pair_idx: int = int(floor(float(i) / 2.0))
		if pair_idx == 0:
			slots.append({"kind": "minion", "lx": side * 2.15, "lz": -0.35})
		elif pair_idx == 1:
			slots.append({"kind": "minion", "lx": side * 3.15, "lz": -1.45})
		else:
			var rear: float = float(pair_idx - 2)
			slots.append({"kind": "minion", "lx": side * (1.25 + rear * 1.1), "lz": -2.35 - rear * 0.45})

	for i: int in range(c_cap):
		var spread: float = 0.0 if c_cap == 1 else float(i) - float(c_cap - 1) * 0.5
		slots.append({"kind": "crossbow", "lx": spread * 1.5, "lz": -3.2 - absf(spread) * 0.25})

	for i: int in range(g_cap):
		var spread: float = 0.0 if g_cap == 1 else float(i) - float(g_cap - 1) * 0.5
		slots.append({"kind": "mage", "lx": spread * 1.55, "lz": -4.75 - absf(spread) * 0.25})

	return slots

func _on_ability_triggered(ability_id: String) -> void:
	if not is_instance_valid(player):
		return
	match ability_id:
		"summon_minion":
			_summon_unit_type("minion", true)
		"summon_tank":
			_summon_unit_type("tank", true)
		"summon_mage":
			_summon_unit_type("mage", true)
		"summon_crossbow":
			_summon_unit_type("crossbow", true)
		"summon_squad":
			_on_summon_squad_requested()
		"blue_skull":
			player.cast_skull()
			if audio_sys != null:
				audio_sys.play_cast()
		"bone_blast":
			player.cast_bone_blast()
			if audio_sys != null:
				audio_sys.play_cast()
		"bone_shield":
			player.cast_bone_shield()
			if audio_sys != null:
				audio_sys.play_cast()
		"dark_heal":
			player.cast_dark_heal()
			if audio_sys != null:
				audio_sys.play_cast()
		"recall_sanctuary":
			if player.recall_cooldown > 0.0:
				return
			player.recall_cooldown = 8.0
			teleport_to_zone(0)
			if audio_sys != null:
				audio_sys.play_cast()
			if is_instance_valid(hud):
				hud.show_toast("Возвращение в Святилище")

func _on_summon_squad_requested() -> void:
	_cleanup_dead_minions()
	var caps: Dictionary = _compute_squad_caps()
	var slots: Array = _build_formation_slots(caps)
	var hp_mult: float = _minion_hp_mult()
	var dmg_mult: float = _minion_dmg_mult()

	var buckets: Dictionary = {"minion": [], "tank": [], "mage": [], "crossbow": []}
	for u: UndeadMinion in minions:
		var arr: Array = buckets[u.unit_type] as Array
		arr.append(u)

	var updated: Array[UndeadMinion] = []
	for slot_raw in slots:
		var slot: Dictionary = slot_raw as Dictionary
		var k: String = str(slot["kind"])
		var lx: float = float(slot["lx"])
		var lz: float = float(slot["lz"])
		var arr: Array = buckets[k] as Array
		if not arr.is_empty():
			var existing: UndeadMinion = arr.pop_front() as UndeadMinion
			existing.set_formation_offset(lx, lz)
			existing.apply_stat_multipliers(hp_mult, dmg_mult, true)
			updated.append(existing)
		elif updated.size() < WorldData.MAX_ARMY:
			var spawned: UndeadMinion = _spawn_minion_at_slot(k, lx, lz, hp_mult, dmg_mult)
			updated.append(spawned)

	for key_raw in buckets.keys():
		var leftovers: Array = buckets[str(key_raw)] as Array
		for extra_raw in leftovers:
			var extra: UndeadMinion = extra_raw as UndeadMinion
			if is_instance_valid(extra):
				extra.queue_free()

	minions = updated
	if is_instance_valid(player):
		player.play_cast_animation()
	if audio_sys != null:
		audio_sys.play_summon()
	_push_hud_snapshot()

func _summon_unit_type(kind: String, consume_mana: bool) -> void:
	_cleanup_dead_minions()
	var caps: Dictionary = _compute_squad_caps()
	var cap_for_kind: int = int(caps.get(kind, 0))
	if cap_for_kind <= 0:
		if is_instance_valid(hud):
			hud.show_toast("Откройте этот тип войск в окне талантов [N]!")
		return

	if consume_mana and is_instance_valid(player):
		var cost: float = 18.0 if kind == "tank" else (16.0 if (kind == "mage" or kind == "crossbow") else 12.0)
		if not player.spend_mana(cost):
			return
		player.play_cast_animation()
		if audio_sys != null:
			audio_sys.play_summon()

	var slots: Array = _build_formation_slots(caps)
	var kind_slots: Array = []
	for s_raw in slots:
		var s: Dictionary = s_raw as Dictionary
		if str(s["kind"]) == kind:
			kind_slots.append(s)

	var existing_of_kind: Array[UndeadMinion] = []
	for u: UndeadMinion in minions:
		if u.unit_type == kind:
			existing_of_kind.append(u)

	var hp_mult: float = _minion_hp_mult()
	var dmg_mult: float = _minion_dmg_mult()

	for i: int in range(kind_slots.size()):
		var sl: Dictionary = kind_slots[i] as Dictionary
		var lx: float = float(sl["lx"])
		var lz: float = float(sl["lz"])
		if i < existing_of_kind.size():
			existing_of_kind[i].set_formation_offset(lx, lz)
			existing_of_kind[i].apply_stat_multipliers(hp_mult, dmg_mult, true)
		elif minions.size() < WorldData.MAX_ARMY:
			var unit: UndeadMinion = _spawn_minion_at_slot(kind, lx, lz, hp_mult, dmg_mult)
			minions.append(unit)

	_push_hud_snapshot()

func _spawn_minion_at_slot(kind: String, lx: float, lz: float, hp_mult: float, dmg_mult: float) -> UndeadMinion:
	var unit: UndeadMinion = MINION_SCENE.instantiate() as UndeadMinion
	unit.setup(kind, player, lx, lz, hp_mult, dmg_mult)
	_add_world_child(unit)
	var p_yaw: float = player.cam_yaw + PI
	var sx: float = player.global_position.x + sin(p_yaw) * lz + cos(p_yaw) * lx
	var sz: float = player.global_position.z + cos(p_yaw) * lz - sin(p_yaw) * lx
	unit.global_position = Vector3(sx, WorldData.get_terrain_height(sx, sz) + 0.1, sz)
	unit.tree_exited.connect(_on_minion_removed.bind(unit))
	return unit

func _on_minion_removed(unit: UndeadMinion) -> void:
	minions.erase(unit)

func _cleanup_dead_minions() -> void:
	for i: int in range(minions.size() - 1, -1, -1):
		if not is_instance_valid(minions[i]) or minions[i].is_queued_for_deletion():
			minions.remove_at(i)

func _minion_hp_mult() -> float:
	var armor_rank: int = int(talent_ranks.get("bone_armor", 0))
	var gear: Dictionary = LootSystem.compute_gear_bonuses(equipped_gear)
	var stam_bonus: float = float(gear.get("stamina", 0)) * 0.015
	return 1.0 + float(armor_rank) * 0.15 + float(player_level - 1) * 0.05 + stam_bonus

func _minion_dmg_mult() -> float:
	var unholy_rank: int = int(talent_ranks.get("unholy_might", 0))
	var legion_rank: int = int(talent_ranks.get("legion", 0))
	var gear: Dictionary = LootSystem.compute_gear_bonuses(equipped_gear)
	var sp_bonus: float = float(gear.get("spell_power", 0)) * 0.008
	var scroll_bonus: float = 0.25 if (is_instance_valid(player) and player.scroll_power_timer > 0.0) else 0.0
	return 1.0 + float(unholy_rank) * 0.15 + (0.35 if legion_rank > 0 else 0.0) + float(player_level - 1) * 0.04 + sp_bonus + scroll_bonus

func _on_talent_allocated(id: String) -> void:
	if talent_points <= 0:
		return
	var defs: Array = WorldData.get_talent_defs()
	var found_def: Dictionary = {}
	for d_raw in defs:
		var d: Dictionary = d_raw as Dictionary
		if str(d["id"]) == id:
			found_def = d
			break
	if found_def.is_empty():
		return
	var cur: int = int(talent_ranks.get(id, 0))
	var max_r: int = int(found_def["max_rank"])
	var min_lvl: int = int(found_def["min_level"])
	var req_id: String = str(found_def["req_id"])
	var req_rank: int = int(found_def["req_rank"])
	if cur >= max_r or player_level < min_lvl:
		return
	if req_id != "" and int(talent_ranks.get(req_id, 0)) < req_rank:
		return

	talent_ranks[id] = cur + 1
	talent_points -= 1
	if audio_sys != null:
		audio_sys.play_ui_click()
	_apply_player_stats(false)
	_on_summon_squad_requested()

func _on_talents_respec() -> void:
	var spent: int = 0
	for k_raw in talent_ranks.keys():
		spent += int(talent_ranks[str(k_raw)])
	if spent == 0:
		return
	var respec_cost: int = 0 if player_level <= 2 else 25
	if player_gold < respec_cost:
		if is_instance_valid(hud):
			hud.show_toast("Недостаточно золота для сброса (%d зол.)!" % respec_cost)
		return
	player_gold -= respec_cost
	for k_raw in talent_ranks.keys():
		talent_ranks[str(k_raw)] = 0
	talent_points += spent
	if audio_sys != null:
		audio_sys.play_ui_click()
	if is_instance_valid(hud):
		hud.show_toast("Таланты сброшены!" if respec_cost == 0 else "Таланты сброшены (-%d зол.)" % respec_cost)
	_apply_player_stats(false)
	_on_summon_squad_requested()
	_push_hud_snapshot()

func _apply_player_stats(restore_full: bool) -> void:
	if not is_instance_valid(player):
		return
	var lvl_bonus: int = maxi(0, player_level - 1)
	var skull_rank: int = int(talent_ranks.get("skull_mastery", 0))
	var mana_rank: int = int(talent_ranks.get("mana_well", 0))
	var dark_crit_rank: int = int(talent_ranks.get("dark_crit", 0))
	var nova_rank: int = int(talent_ranks.get("bone_nova_power", 0))
	var eff_rank: int = int(talent_ranks.get("mana_efficiency", 0))
	var armor_rank: int = int(talent_ranks.get("bone_armor", 0))
	var heal_rank: int = int(talent_ranks.get("heal_mastery", 0))
	var vamp_rank: int = int(talent_ranks.get("minion_vampirism", 0))
	var pact_rank: int = int(talent_ranks.get("dark_pact", 0))
	var gear: Dictionary = LootSystem.compute_gear_bonuses(equipped_gear)

	var intellect: int = 10 + lvl_bonus * 2 + int(gear["intellect"])
	var stamina: int = 12 + lvl_bonus * 2 + int(gear["stamina"])
	var armor_val: int = int(gear["armor"]) + armor_rank * 15 + (65 if player.scroll_armor_timer > 0.0 else 0)
	var gear_sp: int = int(gear["spell_power"])
	var gear_minions: int = int(gear["max_minions"])

	var prev_max_hp: float = player.max_hp
	var prev_max_mana: float = player.max_mana

	var hp_mult: float = (1.0 + float(armor_rank) * 0.08) * (1.20 if player.scroll_armor_timer > 0.0 else 1.0)
	var hp_flat: float = 120.0 if pact_rank > 0 else 0.0
	player.max_hp = roundf((160.0 + float(stamina) * 14.0 + hp_flat) * hp_mult)
	player.max_mana = 40.0 + float(intellect) * 12.0 + float(mana_rank) * 45.0
	player.mana_regen = (4.5 + float(intellect) * 0.12 + float(lvl_bonus) * 0.25) * (1.0 + float(mana_rank) * 0.30)

	var sp_scroll_mult: float = 1.25 if player.scroll_power_timer > 0.0 else 1.0
	player.spell_power = roundf((36.0 + float(intellect) * 1.2 + float(gear_sp) + float(lvl_bonus) * 3.5) * (1.0 + float(skull_rank) * 0.18) * sp_scroll_mult)
	player.armor_rating = armor_val
	player.skull_mastery_rank = skull_rank
	player.frost_nova_skull_rank = int(talent_ranks.get("frost_nova_skull", 0))
	player.bone_shield_rank = int(talent_ranks.get("bone_shield", 0))
	player.dark_pact_rank = pact_rank
	player.spell_crit_chance = minf(0.65, 0.05 + float(dark_crit_rank) * 0.06)
	player.mana_cost_mult = maxf(0.55, 1.0 - float(eff_rank) * 0.10)
	player.nova_power_mult = 1.0 + float(nova_rank) * 0.22
	player.nova_cd_reduction = float(nova_rank) * 0.8
	player.heal_mult = 1.0 + float(heal_rank) * 0.20
	player.minion_vampirism_ratio = float(vamp_rank) * 0.06

	current_stats_summary = {
		"intellect": intellect,
		"stamina": stamina,
		"spell_power": player.spell_power,
		"armor": armor_val,
		"crit_pct": roundi(player.spell_crit_chance * 100.0),
		"max_minions_bonus": gear_minions
	}

	if restore_full:
		player.hp = player.max_hp
		player.mana = player.max_mana
	else:
		player.hp = minf(player.max_hp, player.hp + maxf(0.0, player.max_hp - prev_max_hp))
		player.mana = minf(player.max_mana, player.mana + maxf(0.0, player.max_mana - prev_max_mana))

func teleport_to_zone(zone_level: int) -> void:
	if not is_instance_valid(player) or player.dead:
		return
	var target_r: float = 0.0
	if zone_level >= 1 and zone_level <= 6:
		var specs: Array = WorldData.get_zone_specs()
		var spec: Dictionary = specs[zone_level - 1] as Dictionary
		target_r = float(spec["min_radius"]) + 8.0
	elif zone_level == 7:
		target_r = WorldData.BOSS_ZONE_MIN_RADIUS + 8.0

	var ty: float = WorldData.get_terrain_height(0.0, target_r)
	player.global_position = Vector3(0.0, ty + 0.15, target_r)
	player.velocity = Vector3.ZERO
	player.refresh_environment_cache()

	_cleanup_dead_minions()
	var p_yaw: float = player.cam_yaw + PI
	for u: UndeadMinion in minions:
		var sx: float = player.global_position.x + sin(p_yaw) * u.form_local_z + cos(p_yaw) * u.form_local_x
		var sz: float = player.global_position.z + cos(p_yaw) * u.form_local_z - sin(p_yaw) * u.form_local_x
		u.global_position = Vector3(sx, WorldData.get_terrain_height(sx, sz) + 0.1, sz)
		u.velocity = Vector3.ZERO

	_update_distance_culling(float(Time.get_ticks_msec()) * 0.001)
	_push_hud_snapshot()

func _on_graphics_settings_changed(_preset: String, render_dist: float, shadows_on: bool, fps_limit: int) -> void:
	current_render_distance = clampf(render_dist, 25.0, 45.0)
	if is_instance_valid(player):
		player.set_render_distance(current_render_distance)
	for enemy: ZoneEnemy in enemies:
		if is_instance_valid(enemy):
			enemy.set_cull_distance(current_render_distance)
	if sun_light != null:
		sun_light.shadow_enabled = shadows_on
	for sm: MeshInstance3D in sanctuary_shadow_meshes:
		if is_instance_valid(sm):
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows_on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Engine.max_fps = fps_limit
	_save_graphics_settings()

func _on_audio_settings_changed(music_vol: float, sfx_vol: float, is_muted: bool) -> void:
	current_music_volume = clampf(music_vol, 0.0, 1.0)
	current_sfx_volume = clampf(sfx_vol, 0.0, 1.0)
	current_audio_muted = is_muted
	if audio_sys != null:
		audio_sys.set_music_volume(current_music_volume)
		audio_sys.set_sfx_volume(current_sfx_volume)
		audio_sys.set_muted(current_audio_muted)
	var config: ConfigFile = ConfigFile.new()
	config.load(DISPLAY_CONFIG_PATH)
	config.set_value("audio", "music_volume", current_music_volume)
	config.set_value("audio", "sfx_volume", current_sfx_volume)
	config.set_value("audio", "muted", current_audio_muted)
	config.save(DISPLAY_CONFIG_PATH)

func _on_player_stats_changed(_hp: float, _max_hp: float, _mana: float, _max_mana: float) -> void:
	pass

func _on_player_target_changed(_target: ZoneEnemy) -> void:
	_push_hud_snapshot()

func _on_player_message(msg: String) -> void:
	if is_instance_valid(hud):
		hud.show_toast(msg)
		var cat: String = "combat" if (msg.contains("Крит") or msg.contains("Череп") or msg.contains("Взрыв") or msg.contains("Щит") or msg.contains("пал")) else "system"
		hud.add_log_line("[%s] %s" % [("Бой" if cat == "combat" else "Система"), msg], cat)

func _process(delta: float) -> void:
	WorldData.poll_height_cache()
	if dais_ring != null:
		dais_ring.rotation.y += delta * 0.35

	for w_mat: StandardMaterial3D in water_materials:
		w_mat.uv1_offset.x = fmod(w_mat.uv1_offset.x + delta * 0.042, 1.0)
		w_mat.uv1_offset.y = fmod(w_mat.uv1_offset.y + delta * 0.026, 1.0)

	enemy_stream_timer += delta
	if enemy_stream_timer >= 0.35:
		enemy_stream_timer = 0.0
		_update_enemy_streaming(false)

	cull_timer += delta
	if cull_timer >= 0.35:
		cull_timer = 0.0
		_update_distance_culling(float(Time.get_ticks_msec()) * 0.001)

	hud_timer += delta
	if hud_timer >= 0.25:
		hud_timer = 0.0
		_push_hud_snapshot()

func _is_zone_near_player(z_id: int, center_z: int) -> bool:
	if absi(z_id - center_z) <= 1:
		return true
	if center_z >= 6 and z_id >= 6:
		return true
	return false

func _on_performance_settings_changed(render_scale: float, spell_effects_enabled: bool, fog_enabled: bool, small_vegetation_enabled: bool, render_distance: float) -> void:
	current_render_scale = clampf(render_scale, 0.50, 1.0)
	current_spell_effects_enabled = spell_effects_enabled
	current_fog_enabled = fog_enabled
	current_small_vegetation_enabled = small_vegetation_enabled
	current_render_distance = clampf(render_distance, 25.0, 45.0)
	_apply_performance_settings(true)


func _apply_main_viewport_render_scale() -> void:
	var target_scale: float = clampf(current_render_scale, 0.75, 1.0)
	if is_equal_approx(target_scale, applied_render_scale):
		return
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = target_scale
	applied_render_scale = target_scale


func _apply_performance_settings(save_choice: bool = false) -> void:
	current_render_scale = clampf(current_render_scale, 0.75, 1.0)
	_apply_main_viewport_render_scale()
	if is_instance_valid(player):
		player.set_render_distance(current_render_distance)
		player.set_spell_effects_enabled(current_spell_effects_enabled)
	if world_env_node != null and world_env_node.environment != null:
		world_env_node.environment.fog_enabled = current_fog_enabled
	for foliage: MultiMeshInstance3D in small_vegetation_nodes:
		if is_instance_valid(foliage):
			foliage.visible = current_small_vegetation_enabled
	for enemy: ZoneEnemy in enemies:
		if is_instance_valid(enemy):
			enemy.set_cull_distance(current_render_distance)
			enemy.spell_effects_enabled = current_spell_effects_enabled
	if save_choice:
		_save_graphics_settings()


func _save_graphics_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(DISPLAY_CONFIG_PATH)
	config.set_value("graphics", "render_scale", current_render_scale)
	config.set_value("graphics", "render_distance", current_render_distance)
	config.set_value("graphics", "spell_effects_enabled", current_spell_effects_enabled)
	config.set_value("graphics", "fog_enabled", current_fog_enabled)
	config.set_value("graphics", "small_vegetation_enabled", current_small_vegetation_enabled)
	config.save(DISPLAY_CONFIG_PATH)


func _update_distance_culling(now_sec: float = 0.0) -> void:
	if not is_instance_valid(player):
		return
	if now_sec <= 0.0:
		now_sec = float(Time.get_ticks_msec()) * 0.001
	var p_pos: Vector3 = player.global_position
	var p_radius: float = Vector2(p_pos.x, p_pos.z).length()
	var z_info: Dictionary = WorldData.get_zone_info_by_radius(p_radius)
	var p_zone: int = int(z_info["level"])

	for z_key_raw in zone_nature_nodes.keys():
		var z_id: int = int(z_key_raw)
		var z_node: Node3D = zone_nature_nodes[z_key_raw] as Node3D
		if z_node != null:
			var nature_center_z: int = clampi(p_zone, 1, 6)
			z_node.visible = absi(z_id - nature_center_z) <= 1

	# Each vegetation MultiMesh is spatially batched into 60m cells.
	var nature_cull_radius: float = current_render_distance + NATURE_CHUNK_SIZE * 0.72
	var nature_cull_sq: float = nature_cull_radius * nature_cull_radius
	for cell_key_raw in nature_chunk_nodes.keys():
		var cell_info: Dictionary = nature_chunk_nodes[cell_key_raw] as Dictionary
		var cell_node: Node3D = cell_info.get("node") as Node3D
		if cell_node == null:
			continue
		var cell_center: Vector2 = cell_info.get("center", Vector2.ZERO) as Vector2
		var cell_dx: float = cell_center.x - p_pos.x
		var cell_dz: float = cell_center.y - p_pos.z
		cell_node.visible = cell_dx * cell_dx + cell_dz * cell_dz <= nature_cull_sq

	var enemy_center_z: int = clampi(p_zone, 1, 7)
	if last_cull_center_zone != -1 and last_cull_center_zone != enemy_center_z:
		for z_key_raw in zone_enemies.keys():
			var z_id: int = int(z_key_raw)
			if not _is_zone_near_player(z_id, enemy_center_z):
				var far_arr: Array = zone_enemies[z_key_raw] as Array
				for far_raw in far_arr:
					var far_e: ZoneEnemy = far_raw as ZoneEnemy
					if is_instance_valid(far_e) and not far_e.is_culled:
						far_e.force_cull()
	last_cull_center_zone = enemy_center_z

	for z_key_raw in zone_enemies.keys():
		var z_id: int = int(z_key_raw)
		if not _is_zone_near_player(z_id, enemy_center_z):
			continue
		var z_arr: Array = zone_enemies[z_key_raw] as Array
		for e_raw in z_arr:
			var enemy: ZoneEnemy = e_raw as ZoneEnemy
			if is_instance_valid(enemy):
				enemy.update_distance_culling(p_pos, now_sec)

	if auto_loot_enabled and not active_pickups.is_empty():
		for i: int in range(active_pickups.size() - 1, -1, -1):
			var pk: LootPickup = active_pickups[i]
			if not is_instance_valid(pk) or pk.collected:
				active_pickups.remove_at(i)
				continue
			if pk.age >= 0.35 and p_pos.distance_squared_to(pk.global_position) <= 100.0:
				_collect_pickup(pk)

func _push_hud_snapshot() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(player):
		return
	_cleanup_dead_minions()
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	var p_r: float = Vector2(px, pz).length()
	var z_info: Dictionary = WorldData.get_zone_info_by_radius(p_r)
	var p_zone: int = int(z_info["level"])
	var caps: Dictionary = _compute_squad_caps()

	var minimap_entities: Array = []
	for u: UndeadMinion in minions:
		if is_instance_valid(u):
			minimap_entities.append({
				"kind": "ally",
				"x": u.global_position.x,
				"z": u.global_position.z
			})

	# Marker snapshot is drawn from the central active-enemy registry; no group scans or dormant-zone walks.
	for enemy_node: Node3D in WorldData.get_active_enemies():
		var e: ZoneEnemy = enemy_node as ZoneEnemy
		if not is_instance_valid(e) or e.dead:
			continue
		var dx: float = e.global_position.x - px
		var dz: float = e.global_position.z - pz
		if dx * dx + dz * dz > 220.0 * 220.0:
			continue
		var kind: String = "boss" if e.is_boss else ("miniboss" if e.is_miniboss else "enemy")
		minimap_entities.append({
			"kind": kind,
			"tier": e.tier,
			"color": e.fallback_color,
			"x": e.global_position.x,
			"z": e.global_position.z
		})

	var cooldowns: Dictionary = {
		"blue_skull": player.skull_cooldown,
		"bone_blast": player.nova_cooldown,
		"bone_shield": player.shield_cooldown,
		"dark_heal": player.heal_cooldown,
		"recall_sanctuary": player.recall_cooldown
	}

	var target_info: Variant = null
	if player.selected_target != null and is_instance_valid(player.selected_target):
		var tgt: ZoneEnemy = player.selected_target
		target_info = {
			"name": tgt.enemy_name,
			"level": tgt.mob_level,
			"hp": tgt.hp,
			"max_hp": tgt.max_hp,
			"tier": tgt.tier,
			"dead": tgt.dead
		}

	var state: Dictionary = {
		"hp": player.hp,
		"max_hp": player.max_hp,
		"mana": player.mana,
		"max_mana": player.max_mana,
		"level": player_level,
		"max_level": MAX_PLAYER_LEVEL,
		"xp": player_xp,
		"xp_next": player_xp_next,
		"kills": kills_count,
		"gold": player_gold,
		"talent_points": talent_points,
		"talent_ranks": talent_ranks.duplicate(),
		"army_count": minions.size(),
		"army_cap": int(caps["total"]),
		"caps": caps,
		"zone_level": p_zone,
		"zone_name": str(z_info["name"]),
		"in_safe": bool(z_info["in_safe"]),
		"target": target_info,
		"bone_shield_active": player.bone_shield_timer > 0.0,
		"bone_shield_unlocked": int(talent_ranks.get("bone_shield", 0)) > 0,
		"player_x": px,
		"player_z": pz,
		"player_yaw": player.model_yaw,
		"minimap_entities": minimap_entities,
		"cooldowns": cooldowns,
		"stats": current_stats_summary,
		"equipped": equipped_gear,
		"bag_slots": bag_slots,
		"inventory": inventory,
		"inv_capacity": _get_inventory_capacity(),
		"auto_loot": auto_loot_enabled,
		"merchant_stock": merchant_stock,
		"respec_cost": 0 if player_level <= 2 else 25,
		"buffs": {
			"power": player.scroll_power_timer,
			"armor": player.scroll_armor_timer
		}
	}
	hud.update_hud_state(state)

func _exit_tree() -> void:
	if is_instance_valid(player):
		WorldData.unregister_player(player)
