extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player.tscn")
const MINION_SCENE: PackedScene = preload("res://scenes/Minion.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/Enemy.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/HUD.tscn")

var player: NecromancerPlayer
var hud: GameHUD
var minions: Array[UndeadMinion] = []
var enemies: Array[ZoneEnemy] = []
var zone_nature_nodes: Dictionary = {}
var world_static_body: StaticBody3D
var dais_ring: MeshInstance3D

var player_level: int = 1
var player_xp: int = 0
var player_xp_next: int = 55
var talent_points: int = 1
var kills_count: int = 0
var talent_ranks: Dictionary = {
	"minion_ranks": 0,
	"tank_ranks": 0,
	"crossbow_ranks": 0,
	"mage_ranks": 0,
	"bone_armor": 0,
	"legion": 0,
	"bone_shield": 0,
	"soul_harvest": 0,
	"dark_pact": 0,
	"skull_mastery": 0,
	"mana_well": 0,
	"frost_nova_skull": 0
}

var hud_timer: float = 0.0
var cull_timer: float = 0.0

func _ready() -> void:
	_create_environment_and_lights()
	_create_terrain_mesh_and_collision()
	_create_ocean_and_swamp()
	_create_sanctuary()
	_create_zone_boundary_rings()
	_create_wasteland_spires()
	_populate_nature_fbx()

	player = PLAYER_SCENE.instantiate() as NecromancerPlayer
	add_child(player)
	player.global_position = Vector3(0.0, WorldData.ground_height_at(0.0, 0.0) + 0.1, 0.0)
	player.stats_changed.connect(_on_player_stats_changed)
	player.message_logged.connect(_on_player_message)

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.summon_requested.connect(_on_summon_requested)
	hud.summon_squad_requested.connect(_on_summon_squad_requested)
	hud.skull_requested.connect(player.cast_skull)
	hud.nova_requested.connect(player.cast_bone_blast)
	hud.shield_requested.connect(player.cast_bone_shield)
	hud.heal_requested.connect(player.cast_dark_heal)
	hud.talent_allocated.connect(_on_talent_allocated)
	hud.talents_respec_requested.connect(_on_talents_respec)
	hud.teleport_zone_requested.connect(teleport_to_zone)

	_apply_player_stats(false)
	_summon_unit_type("minion", false)
	_spawn_all_zone_encounters()
	_update_distance_culling(0.0)
	_push_hud_snapshot()

func _create_environment_and_lights() -> void:
	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.45, 0.68)
	sky_mat.sky_horizon_color = Color(0.58, 0.74, 0.85)
	sky_mat.ground_bottom_color = Color(0.10, 0.16, 0.14)
	sky_mat.ground_horizon_color = Color(0.42, 0.56, 0.50)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.74, 0.76)
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.55, 0.72, 0.66)
	env.fog_depth_begin = 65.0
	env.fog_depth_end = 95.0
	env.fog_aerial_perspective = 0.0
	world_env.environment = env
	add_child(world_env)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 1.35
	sun.shadow_enabled = false
	add_child(sun)

func _create_terrain_mesh_and_collision() -> void:
	var ring_radii: Array[float] = WorldData.TERRAIN_RING_RADII
	var segs: int = WorldData.TERRAIN_SEGMENTS
	var ring_count: int = ring_radii.size()
	var stride: int = segs + 1

	var verts: Array[Vector3] = []
	var colors: Array[Color] = []
	var uvs: Array[Vector2] = []
	verts.resize(ring_count * stride)
	colors.resize(ring_count * stride)
	uvs.resize(ring_count * stride)

	for ri: int in range(ring_count):
		var r: float = ring_radii[ri]
		for si: int in range(stride):
			var angle: float = (float(si) / float(segs)) * TAU
			var x: float = cos(angle) * r
			var z: float = sin(angle) * r
			var y: float = WorldData.ground_height_at(x, z)
			var idx: int = ri * stride + si
			verts[idx] = Vector3(x, y, z)
			colors[idx] = WorldData.get_biome_color(r, x, z, y)
			uvs[idx] = Vector2(x * 0.025, z * 0.025)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri: int in range(ring_count - 1):
		for si: int in range(segs):
			var a: int = ri * stride + si
			var b: int = (ri + 1) * stride + si
			var c: int = (ri + 1) * stride + (si + 1)
			var d: int = ri * stride + (si + 1)

			if ri > 0:
				st.set_color(colors[a])
				st.set_uv(uvs[a])
				st.add_vertex(verts[a])

				st.set_color(colors[b])
				st.set_uv(uvs[b])
				st.add_vertex(verts[b])

				st.set_color(colors[d])
				st.set_uv(uvs[d])
				st.add_vertex(verts[d])

			st.set_color(colors[b])
			st.set_uv(uvs[b])
			st.add_vertex(verts[b])

			st.set_color(colors[c])
			st.set_uv(uvs[c])
			st.add_vertex(verts[c])

			st.set_color(colors[d])
			st.set_uv(uvs[d])
			st.add_vertex(verts[d])

	st.generate_normals()
	var terrain_mesh: ArrayMesh = st.commit()
	var terrain_inst: MeshInstance3D = MeshInstance3D.new()
	terrain_inst.name = "IslandTerrain"
	terrain_inst.mesh = terrain_mesh
	terrain_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var terrain_mat: StandardMaterial3D = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.94
	terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain_inst.material_override = terrain_mat
	add_child(terrain_inst)

	terrain_inst.create_trimesh_collision()

	world_static_body = StaticBody3D.new()
	world_static_body.name = "WorldObstacles"
	world_static_body.collision_layer = 1
	world_static_body.collision_mask = 0
	add_child(world_static_body)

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

func _create_ocean_and_swamp() -> void:
	var ocean: MeshInstance3D = MeshInstance3D.new()
	var ocean_cyl: CylinderMesh = CylinderMesh.new()
	ocean_cyl.top_radius = 3800.0
	ocean_cyl.bottom_radius = 3800.0
	ocean_cyl.height = 0.2
	ocean_cyl.radial_segments = 64
	ocean.mesh = ocean_cyl
	ocean.position = Vector3(0.0, -0.35, 0.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ocean_mat: StandardMaterial3D = StandardMaterial3D.new()
	ocean_mat.albedo_color = Color(0.09, 0.50, 0.68)
	ocean_mat.roughness = 0.45
	ocean.material_override = ocean_mat
	add_child(ocean)

	var swamp: MeshInstance3D = MeshInstance3D.new()
	var swamp_st: SurfaceTool = SurfaceTool.new()
	swamp_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var swamp_segs: int = 64
	var r_in: float = 748.0
	var r_out: float = 1228.0
	for i: int in range(swamp_segs):
		var a0: float = (float(i) / float(swamp_segs)) * TAU
		var a1: float = (float(i + 1) / float(swamp_segs)) * TAU
		var p_in0: Vector3 = Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p_out0: Vector3 = Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p_out1: Vector3 = Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var p_in1: Vector3 = Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		swamp_st.add_vertex(p_in0)
		swamp_st.add_vertex(p_out0)
		swamp_st.add_vertex(p_in1)
		swamp_st.add_vertex(p_out0)
		swamp_st.add_vertex(p_out1)
		swamp_st.add_vertex(p_in1)
	swamp_st.generate_normals()
	swamp.mesh = swamp_st.commit()
	swamp.position = Vector3(0.0, -0.04, 0.0)
	swamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var swamp_mat: StandardMaterial3D = StandardMaterial3D.new()
	swamp_mat.albedo_color = Color(0.15, 0.38, 0.30, 0.72)
	swamp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	swamp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	swamp.material_override = swamp_mat
	add_child(swamp)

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
	floor_mat.roughness = 0.9
	floor_inst.material_override = floor_mat
	add_child(floor_inst)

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
	add_child(safe_ring)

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
	plinth_mat.albedo_color = Color(0.62, 0.67, 0.74)
	plinth_mat.roughness = 0.85
	dais_inst.material_override = plinth_mat
	add_child(dais_inst)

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
	add_child(dais_ring)

	var bronze_mat: StandardMaterial3D = StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.85, 0.61, 0.26)
	bronze_mat.roughness = 0.45

	var ember_mat: StandardMaterial3D = StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.98, 0.75, 0.14)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(0.98, 0.45, 0.09)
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
		add_child(pillar)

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
		im.surface_add_vertex(Vector3(x, WorldData.ground_height_at(x, z) + 0.25, z))
	im.surface_end()
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = im
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.6)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inst.material_override = mat
	add_child(inst)

func _create_wasteland_spires() -> void:
	var spire_mesh: CylinderMesh = CylinderMesh.new()
	spire_mesh.top_radius = 0.05
	spire_mesh.bottom_radius = 1.35
	spire_mesh.height = 5.6
	spire_mesh.radial_segments = 6

	var spire_mat: StandardMaterial3D = StandardMaterial3D.new()
	spire_mat.albedo_color = Color(0.42, 0.20, 0.16)
	spire_mat.roughness = 0.9

	var count: int = 120
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spire_mesh
	mm.instance_count = count

	for i: int in range(count):
		var r: float = 290.0 + float((i * 37) % 435)
		var a: float = (float(i) / float(count)) * TAU + float(i % 4) * 0.19
		var sx: float = cos(a) * r
		var sz: float = sin(a) * r
		var sy: float = WorldData.ground_height_at(sx, sz)
		var sc: float = 0.95 + float(i % 4) * 0.38
		var basis: Basis = Basis(Vector3.UP, a)
		basis = basis.scaled(Vector3(sc, sc * 1.2, sc))
		var xform: Transform3D = Transform3D(basis, Vector3(sx, sy + 2.2 * sc, sz))
		mm.set_instance_transform(i, xform)
		_add_cylinder_collider(Vector3(sx, sy, sz), 1.15 * sc, 5.0 * sc)

	var mm_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mm_inst.multimesh = mm
	mm_inst.material_override = spire_mat
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm_inst)

func _populate_nature_fbx() -> void:
	var placements: Array = _build_nature_placements()
	var specs: Dictionary = WorldData.get_nature_specs()

	for z: int in range(1, 7):
		var z_node: Node3D = Node3D.new()
		z_node.name = "NatureZone_%d" % z
		add_child(z_node)
		zone_nature_nodes[z] = z_node

	# Group placements by zone + asset_id
	var grouped: Dictionary = {}
	for p_raw in placements:
		var p: Dictionary = p_raw as Dictionary
		var z_id: int = int(p["zone"])
		var asset_id: String = str(p["asset_id"])
		var key: String = "%d|%s" % [z_id, asset_id]
		if not grouped.has(key):
			var empty_list: Array = []
			grouped[key] = empty_list
		var list: Array = grouped[key] as Array
		list.append(p)
		var col_r: float = float(p["collider_radius"])
		if col_r > 0.0:
			_add_cylinder_collider(Vector3(float(p["x"]), float(p["y"]), float(p["z"])), col_r, 4.5)

	# Extract meshes per FBX once and spawn MultiMeshInstance3D per zone
	var extracted_cache: Dictionary = {}
	for key_raw in grouped.keys():
		var key: String = str(key_raw)
		var parts: PackedStringArray = key.split("|")
		var z_id: int = parts[0].to_int()
		var asset_id: String = parts[1]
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
					float(pl["x"]),
					float(pl["y"]) - min_y_world * sc - sink_y * sc,
					float(pl["z"])
				)
				var root_basis: Basis = Basis(Vector3.UP, float(pl["rot_y"])).scaled(Vector3.ONE * (base_scale * sc))
				var root_xf: Transform3D = Transform3D(root_basis, world_pos)
				mm.set_instance_transform(i, root_xf * local_xf)

			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			zone_parent.add_child(mmi)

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
			var mat: StandardMaterial3D = StandardMaterial3D.new()
			mat.roughness = 0.84
			mat.vertex_color_use_as_albedo = false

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

			if not has_tex:
				var brightness: float = src_col.r + src_col.g + src_col.b
				if brightness >= 0.25:
					mat.albedo_color = src_col
				else:
					var label: String = ("%s %s" % [mi.name, mat_name]).to_lower()
					var chosen: Color = foliage_col
					if label.contains("trunk") or label.contains("bark") or label.contains("wood") or label.contains("stem") or label.contains("stalk"):
						chosen = trunk_col
					elif not asset_id.begins_with("Pine_") and not asset_id.begins_with("Grass_") and not asset_id.begins_with("Rock_"):
						var sz: Vector3 = mi.get_aabb().size
						if sz.y > maxf(sz.x, sz.z) * 1.35:
							chosen = trunk_col
					mat.albedo_color = chosen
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
		var y: float = WorldData.ground_height_at(x, z)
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

	# Zone 1: Green Foothills
	for i: int in range(42):
		var a: float = float(i) * golden
		if WorldData.get_cardinal_road_factor(a, 0.14) > 0.1:
			a += 0.24
		var r: float = 42.0 + float((i * 23) % 210)
		add_item.call("CommonTree_1" if i % 2 == 0 else "CommonTree_2", 1, r, a, 0.88 + float(i % 4) * 0.14, 0.85)
	for i: int in range(80):
		var a: float = float(i) * golden * 1.13 + 0.5
		if WorldData.get_cardinal_road_factor(a, 0.1) > 0.1:
			a += 0.18
		var r: float = 34.0 + float((i * 17) % 224)
		var g_id: String = "Grass_Common_Short"
		if i % 4 == 1:
			g_id = "Grass_Common_Tall"
		elif i % 4 == 2:
			g_id = "Flower_3_Group"
		elif i % 4 == 3:
			g_id = "Bush_Common"
		add_item.call(g_id, 1, r, a, 0.85 + float(i % 3) * 0.18, 0.0)
	for i: int in range(24):
		var a: float = float(i) * golden + 1.1
		if WorldData.get_cardinal_road_factor(a, 0.15) > 0.1:
			a += 0.25
		var r: float = 46.0 + float((i * 29) % 205)
		var sc: float = 0.8 + float(i % 3) * 0.28
		add_item.call("Rock_Medium_1", 1, r, a, sc, 1.15 * sc)

	# Zone 2: Wasteland
	for i: int in range(48):
		var a: float = float(i) * golden + 0.3
		var r: float = 290.0 + float((i * 37) % 430)
		add_item.call("DeadTree_1" if i % 2 == 0 else "DeadTree_2", 2, r, a, 0.85 + float(i % 3) * 0.16, 0.85)
	for i: int in range(42):
		var a: float = float(i) * golden + 1.7
		var r: float = 295.0 + float((i * 41) % 425)
		var sc: float = 0.9 + float(i % 4) * 0.28
		add_item.call("Rock_Medium_2", 2, r, a, sc, 1.2 * sc)

	# Zone 3: Swamp
	for i: int in range(52):
		var a: float = float(i) * golden + 0.7
		var r: float = 772.0 + float((i * 43) % 430)
		add_item.call("TwistedTree_1" if i % 2 == 0 else "TwistedTree_2", 3, r, a, 0.84 + float(i % 3) * 0.14, 0.92)
	for i: int in range(66):
		var a: float = float(i) * golden + 2.1
		var r: float = 768.0 + float((i * 31) % 435)
		add_item.call("Mushroom_Common" if i % 3 == 0 else "Fern_1", 3, r, a, 0.9 + float(i % 3) * 0.22, 0.0)
	for i: int in range(32):
		var a: float = float(i) * golden + 0.2
		var r: float = 775.0 + float((i * 47) % 420)
		var sc: float = 0.85 + float(i % 3) * 0.26
		add_item.call("Rock_Medium_2", 3, r, a, sc, 1.18 * sc)

	# Zone 4: Foothills
	for i: int in range(52):
		var a: float = float(i) * golden + 0.9
		var r: float = 1250.0 + float((i * 39) % 432)
		add_item.call("Pine_1" if i % 2 == 0 else "Pine_2", 4, r, a, 0.9 + float(i % 4) * 0.14, 0.85)
	for i: int in range(56):
		var a: float = float(i) * golden + 1.4
		var r: float = 1248.0 + float((i * 29) % 440)
		add_item.call("Grass_Wispy_Tall", 4, r, a, 0.95 + float(i % 3) * 0.2, 0.0)
	for i: int in range(44):
		var a: float = float(i) * golden + 2.5
		var r: float = 1255.0 + float((i * 41) % 430)
		var sc: float = 0.95 + float(i % 4) * 0.26
		add_item.call("Rock_Medium_1", 4, r, a, sc, 1.22 * sc)

	# Zone 5: Mountains
	for i: int in range(36):
		var a: float = float(i) * golden + 0.4
		if WorldData.get_cardinal_road_factor(a, 0.2) > 0.1:
			a += 0.28
		var r: float = 1732.0 + float((i * 37) % 425)
		add_item.call("Pine_3", 5, r, a, 0.88 + float(i % 3) * 0.14, 0.85)
	for i: int in range(52):
		var a: float = float(i) * golden + 1.9
		if WorldData.get_cardinal_road_factor(a, 0.2) > 0.1:
			a += 0.28
		var r: float = 1730.0 + float((i * 43) % 435)
		var sc: float = 1.0 + float(i % 4) * 0.3
		add_item.call("Rock_Medium_1" if i % 2 == 0 else "Rock_Medium_2", 5, r, a, sc, 1.25 * sc)

	# Zone 6: Coast
	for i: int in range(38):
		var a: float = float(i) * golden + 1.2
		var r: float = 2215.0 + float((i * 33) % 415)
		add_item.call("CommonTree_3", 6, r, a, 0.88 + float(i % 3) * 0.14, 0.85)
	for i: int in range(54):
		var a: float = float(i) * golden + 2.6
		var r: float = 2212.0 + float((i * 29) % 425)
		add_item.call("Bush_Common_Flowers" if i % 2 == 0 else "Grass_Wispy_Tall", 6, r, a, 0.92 + float(i % 3) * 0.2, 0.0)
	for i: int in range(36):
		var a: float = float(i) * golden + 0.6
		var r: float = 2220.0 + float((i * 41) % 410)
		var sc: float = 0.92 + float(i % 3) * 0.25
		add_item.call("Rock_Medium_1", 6, r, a, sc, 1.2 * sc)

	return out

func _spawn_all_zone_encounters() -> void:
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

		# Spawn cohesive packs of 12-20 enemies per zone
		var pack_count: int = maxi(8, mob_count / 20)
		var pack_total: int = 0
		for p_idx: int in range(pack_count):
			var band_idx: int = p_idx % 4
			var pack_size: int = 12 + ((p_idx * 3 + z_level * 2) % 9)
			var r_center: float
			var a_center: float
			if p_idx == 0:
				r_center = min_r + minf(16.0, span * 0.12)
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
				var tier_id: String = "elite" if m_idx == 0 and band_idx >= 2 else tiers[mini(3, band_idx + (1 if m_idx % 5 == 0 else 0))]
				var v_id: String = pack_variant if m_idx % 3 != 0 else str(normal_variants[(p_idx + m_idx) % normal_variants.size()])
				_spawn_enemy_at(spec, v_id, tier_id, z_level, mx, mz, monster_defs, tier_specs, false, 0.0)
			pack_total += pack_size

		# Spawn roaming patrols across the zone
		var patrol_count: int = maxi(16, mob_count - pack_total)
		for pt_idx: int in range(patrol_count):
			var band_idx: int = pt_idx % 4
			var r0: float = min_r + span * (float(band_idx) * 0.22 + 0.05)
			var r1: float = min_r + span * (float(band_idx + 1) * 0.22)
			var pr: float = (min_r + 10.0) if pt_idx == 0 else lerpf(r0, r1, fmod(float(pt_idx) * 0.41, 1.0))
			var pa: float = (PI * 0.5) if pt_idx == 0 else ((float(pt_idx) / float(patrol_count)) * TAU + fmod(float(pt_idx) * golden, 0.45))
			var mx: float = cos(pa) * pr
			var mz: float = sin(pa) * pr
			var v_id: String = str(normal_variants[pt_idx % normal_variants.size()])
			var tier_id: String = tiers[band_idx]
			_spawn_enemy_at(spec, v_id, tier_id, z_level, mx, mz, monster_defs, tier_specs, true, float(pt_idx) * 0.85)

		var mb_count: int = int(spec["miniboss_count"])
		var mb_r: float = min_r + span * 0.92
		for j: int in range(mb_count):
			var ma: float = (float(j) / float(mb_count)) * TAU + 0.25
			_spawn_enemy_at(spec, boss_variant, "miniboss", z_level, cos(ma) * mb_r, sin(ma) * mb_r, monster_defs, tier_specs, false, 0.0)

	# Zone 7: Boss Beach (24 bosses + 24 coastal elite patrols)
	var boss_mid_r: float = (WorldData.BOSS_ZONE_MIN_RADIUS + WorldData.BOSS_ZONE_MAX_RADIUS) * 0.5
	var boss_variants: Array[String] = ["mushroom_king", "orc_skull", "demon", "yeti", "blue_demon", "orc"]
	for i: int in range(24):
		var spec: Dictionary = zone_specs[i % zone_specs.size()] as Dictionary
		var v_id: String = boss_variants[i % boss_variants.size()]
		var a: float = (float(i) / 24.0) * TAU
		var r: float = (WorldData.BOSS_ZONE_MIN_RADIUS + 20.0) if i == 0 else (boss_mid_r + (28.0 if i % 2 == 0 else -28.0))
		_spawn_enemy_at(spec, v_id, "boss", 7, cos(a) * r, sin(a) * r, monster_defs, tier_specs, false, 0.0)

	for p: int in range(24):
		var spec: Dictionary = zone_specs[p % zone_specs.size()] as Dictionary
		var v_id: String = boss_variants[(p + 2) % boss_variants.size()]
		var a: float = (float(p) / 24.0) * TAU + 0.13
		var r: float = boss_mid_r + (-42.0 if p % 2 == 0 else 42.0)
		_spawn_enemy_at(spec, v_id, "elite", 7, cos(a) * r, sin(a) * r, monster_defs, tier_specs, true, float(p) * 0.7)

func _spawn_enemy_at(spec: Dictionary, variant_id: String, tier_id: String, z_level: int, mx: float, mz: float, monster_defs: Dictionary, tier_specs: Dictionary, is_patrol: bool = false, patrol_phase: float = 0.0) -> void:
	var m_def: Dictionary = monster_defs.get(variant_id, monster_defs["bunny"]) as Dictionary
	var t_def: Dictionary = tier_specs.get(tier_id, tier_specs["medium"]) as Dictionary

	var my: float = WorldData.get_terrain_height(mx, mz) + 0.05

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
	var xp_val: int = roundi(float(t_def["xp"]) * (1.0 + float(z_level - 1) * 0.25))

	var cfg: Dictionary = {
		"name": title,
		"zone_level": z_level,
		"tier": tier_id,
		"xp_reward": xp_val,
		"hp": roundf(float(spec["base_hp"]) * hp_mult),
		"damage": roundf(float(spec["damage"]) * dmg_mult),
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
		"tier_scale": scale_mult
	}

	var enemy: ZoneEnemy = ENEMY_SCENE.instantiate() as ZoneEnemy
	enemy.configure(cfg)
	add_child(enemy)
	enemy.global_position = Vector3(mx, my, mz)
	enemy.home_pos = enemy.global_position
	enemy.patrol_anchor = enemy.global_position
	enemy.died.connect(_on_enemy_died)
	enemies.append(enemy)

func _on_enemy_died(enemy: ZoneEnemy) -> void:
	kills_count += 1
	_award_xp(enemy.xp_reward)
	var harvest_rank: int = int(talent_ranks.get("soul_harvest", 0))
	if harvest_rank > 0 and is_instance_valid(player):
		player.mana = minf(player.max_mana, player.mana + float(harvest_rank) * 14.0)
		player.hp = minf(player.max_hp, player.hp + float(harvest_rank) * 16.0)

func _award_xp(amount: int) -> void:
	player_xp += amount
	var leveled: bool = false
	while player_xp >= player_xp_next:
		player_xp -= player_xp_next
		player_level += 1
		talent_points += 1
		player_xp_next = roundi(float(player_xp_next) * 1.32 + 35.0)
		leveled = true
	if leveled:
		_apply_player_stats(true)
		if is_instance_valid(hud):
			hud.show_toast("Новый уровень %d! +1 очко талантов [N]" % player_level)

func _compute_squad_caps() -> Dictionary:
	var tank_cap: int = mini(2, int(talent_ranks.get("tank_ranks", 0)))
	var cross_cap: int = mini(5, int(talent_ranks.get("crossbow_ranks", 0)))
	var mage_cap: int = mini(5, int(talent_ranks.get("mage_ranks", 0)))
	var m_rank: int = int(talent_ranks.get("minion_ranks", 0))
	var base_minions: int = 1 if m_rank == 0 else (2 + m_rank)
	var legion_bonus: int = 2 if int(talent_ranks.get("legion", 0)) > 0 else 0
	var non_minion: int = tank_cap + cross_cap + mage_cap
	var minion_cap: int = mini(base_minions + legion_bonus, maxi(0, WorldData.MAX_ARMY - non_minion))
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

func _on_summon_requested(kind: String) -> void:
	_summon_unit_type(kind, true)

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
	add_child(unit)
	var p_yaw: float = player.model_yaw
	var sx: float = player.global_position.x + sin(p_yaw) * lz + cos(p_yaw) * lx
	var sz: float = player.global_position.z + cos(p_yaw) * lz - sin(p_yaw) * lx
	unit.global_position = Vector3(sx, WorldData.ground_height_at(sx, sz) + 0.1, sz)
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
	return 1.0 + float(armor_rank) * 0.25 + float(player_level - 1) * 0.05

func _minion_dmg_mult() -> float:
	var legion_rank: int = int(talent_ranks.get("legion", 0))
	return 1.0 + (0.5 if legion_rank > 0 else 0.0) + float(player_level - 1) * 0.04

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
	_apply_player_stats(false)
	_on_summon_squad_requested()

func _on_talents_respec() -> void:
	var spent: int = 0
	for k_raw in talent_ranks.keys():
		var k: String = str(k_raw)
		spent += int(talent_ranks[k])
		talent_ranks[k] = 0
	if spent == 0:
		return
	talent_points += spent
	_apply_player_stats(false)
	_on_summon_squad_requested()
	_push_hud_snapshot()

func _apply_player_stats(restore_full: bool) -> void:
	if not is_instance_valid(player):
		return
	var lvl_bonus: float = float(maxi(0, player_level - 1))
	var skull_rank: int = int(talent_ranks.get("skull_mastery", 0))
	var mana_rank: int = int(talent_ranks.get("mana_well", 0))
	var prev_max_hp: float = player.max_hp
	var prev_max_mana: float = player.max_mana

	player.max_hp = 280.0 + lvl_bonus * 24.0
	player.max_mana = 140.0 + lvl_bonus * 14.0 + float(mana_rank) * 45.0
	player.mana_regen = (5.5 + lvl_bonus * 0.35) * (1.0 + float(mana_rank) * 0.35)
	player.spell_power = roundf((46.0 + lvl_bonus * 4.5) * (1.0 + float(skull_rank) * 0.25))
	player.skull_mastery_rank = skull_rank
	player.frost_nova_skull_rank = int(talent_ranks.get("frost_nova_skull", 0))
	player.bone_shield_rank = int(talent_ranks.get("bone_shield", 0))
	player.dark_pact_rank = int(talent_ranks.get("dark_pact", 0))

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

	var ty: float = WorldData.ground_height_at(0.0, target_r)
	player.global_position = Vector3(0.0, ty + 0.15, target_r)
	player.velocity = Vector3.ZERO

	_cleanup_dead_minions()
	var p_yaw: float = player.model_yaw
	for u: UndeadMinion in minions:
		var sx: float = player.global_position.x + sin(p_yaw) * u.form_local_z + cos(p_yaw) * u.form_local_x
		var sz: float = player.global_position.z + cos(p_yaw) * u.form_local_z - sin(p_yaw) * u.form_local_x
		u.global_position = Vector3(sx, WorldData.ground_height_at(sx, sz) + 0.1, sz)
		u.velocity = Vector3.ZERO

	_update_distance_culling(0.0)
	_push_hud_snapshot()

func _on_player_stats_changed(_hp: float, _max_hp: float, _mana: float, _max_mana: float) -> void:
	pass

func _on_player_message(msg: String) -> void:
	if is_instance_valid(hud):
		hud.show_toast(msg)

func _process(delta: float) -> void:
	if dais_ring != null:
		dais_ring.rotation.y += delta * 0.35

	cull_timer += delta
	if cull_timer >= 0.2:
		var step_dt: float = cull_timer
		cull_timer = 0.0
		_update_distance_culling(step_dt)

	hud_timer += delta
	if hud_timer >= 0.16:
		hud_timer = 0.0
		_push_hud_snapshot()

func _update_distance_culling(step_dt: float = 0.0) -> void:
	if not is_instance_valid(player):
		return
	var p_pos: Vector3 = player.global_position
	var p_radius: float = Vector2(p_pos.x, p_pos.z).length()
	var z_info: Dictionary = WorldData.get_zone_info_by_radius(p_radius)
	var p_zone: int = int(z_info["level"])

	for z_key_raw in zone_nature_nodes.keys():
		var z_id: int = int(z_key_raw)
		var z_node: Node3D = zone_nature_nodes[z_key_raw] as Node3D
		if z_node != null:
			var center_z: int = clampi(p_zone, 1, 6)
			z_node.visible = absi(z_id - center_z) <= 1

	for enemy: ZoneEnemy in enemies:
		if not is_instance_valid(enemy):
			continue
		enemy.update_distance_culling(p_pos, step_dt)

func _push_hud_snapshot() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(player):
		return
	_cleanup_dead_minions()
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	var p_r: float = Vector2(px, pz).length()
	var z_info: Dictionary = WorldData.get_zone_info_by_radius(p_r)
	var caps: Dictionary = _compute_squad_caps()

	var minimap_entities: Array = []
	for u: UndeadMinion in minions:
		if is_instance_valid(u):
			minimap_entities.append({
				"kind": "ally",
				"x": u.global_position.x,
				"z": u.global_position.z
			})
	for e: ZoneEnemy in enemies:
		if is_instance_valid(e) and not e.dead:
			var dx: float = e.global_position.x - px
			var dz: float = e.global_position.z - pz
			if dx * dx + dz * dz <= 220.0 * 220.0 or e.is_boss or e.is_miniboss:
				minimap_entities.append({
					"kind": "boss" if e.is_boss else ("miniboss" if e.is_miniboss else "enemy"),
					"tier": e.tier,
					"x": e.global_position.x,
					"z": e.global_position.z
				})

	var state: Dictionary = {
		"hp": player.hp,
		"max_hp": player.max_hp,
		"mana": player.mana,
		"max_mana": player.max_mana,
		"level": player_level,
		"xp": player_xp,
		"xp_next": player_xp_next,
		"kills": kills_count,
		"talent_points": talent_points,
		"talent_ranks": talent_ranks.duplicate(),
		"army_count": minions.size(),
		"army_cap": int(caps["total"]),
		"caps": caps,
		"zone_name": str(z_info["name"]),
		"in_safe": bool(z_info["in_safe"]),
		"bone_shield_active": player.bone_shield_timer > 0.0,
		"player_x": px,
		"player_z": pz,
		"player_yaw": player.model_yaw,
		"minimap_entities": minimap_entities
	}
	hud.update_hud_state(state)
