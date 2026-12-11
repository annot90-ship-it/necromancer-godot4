extends Node3D
class_name ZoneEnemy

signal died(enemy: ZoneEnemy)

var cull_distance_meters: float = 45.0
var spell_effects_enabled: bool = true

static var _packed_scene_cache: Dictionary = {}

var enemy_name: String = "Степной хищник"
var zone_level: int = 1
var mob_level: int = 1
var tier: String = "medium"
var xp_reward: int = 30
var max_hp: float = 80.0
var hp: float = 80.0
var damage: float = 10.0
var move_speed: float = 4.4
var attack_range: float = 2.0
var attack_interval: float = 1.3
var is_ranged: bool = false
var is_boss: bool = false
var is_miniboss: bool = false
var is_patrol: bool = false
var model_path: String = ""
var target_height: float = 1.5
var hover_offset: float = 0.0
var fallback_color: Color = Color(0.55, 0.75, 0.35)
var tier_color: Color = Color(0.22, 0.74, 0.97)
var tier_scale: float = 1.0
var spawn_id: int = -1

var home_pos: Vector3 = Vector3.ZERO
var patrol_anchor: Vector3 = Vector3.ZERO
var patrol_phase: float = 0.0
var dead: bool = false
var respawn_at_sec: float = 0.0
var attack_cooldown: float = 0.0
var slow_timer: float = 0.0
var hit_flash_timer: float = 0.0
var attack_anim_timer: float = 0.0
var ai_timer: float = 0.0
var cached_target: Node3D = null
var is_culled: bool = true
var visual_built: bool = false
var model_yaw: float = 0.0
var velocity: Vector3 = Vector3.ZERO

var visual_pivot: Node3D
var model_root: Node3D
var anim_player: AnimationPlayer
var clip_idle: String = ""
var clip_move: String = ""
var clip_attack: String = ""
var clip_hit: String = ""
var clip_death: String = ""

var hp_bar_holder: Node3D
var hp_bar_fill: MeshInstance3D
var name_label: Label3D
var ring_mesh: MeshInstance3D
var hit_area: Area3D
var body_collider: CollisionShape3D

static func prewarm_scene(path: String) -> void:
	if path != "" and not _packed_scene_cache.has(path) and ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		if ps != null:
			_packed_scene_cache[path] = ps

func configure(config: Dictionary) -> void:
	enemy_name = str(config.get("name", "Монстр"))
	zone_level = int(config.get("zone_level", 1))
	mob_level = int(config.get("mob_level", zone_level))
	tier = str(config.get("tier", "medium"))
	xp_reward = int(config.get("xp_reward", 30))
	max_hp = float(config.get("hp", 80.0))
	hp = max_hp
	damage = float(config.get("damage", 10.0))
	move_speed = float(config.get("speed", 4.4))
	attack_range = float(config.get("attack_range", 2.0))
	attack_interval = float(config.get("attack_cooldown", 1.3))
	is_ranged = bool(config.get("is_ranged", false))
	is_boss = tier == "boss"
	is_miniboss = tier == "miniboss"
	is_patrol = bool(config.get("is_patrol", false))
	patrol_phase = float(config.get("patrol_phase", 0.0))
	model_path = str(config.get("model_path", ""))
	target_height = float(config.get("height", 1.5))
	hover_offset = float(config.get("hover", 0.0))
	fallback_color = config.get("color", Color(0.55, 0.75, 0.35)) as Color
	tier_color = config.get("tier_color", Color(0.22, 0.74, 0.97)) as Color
	tier_scale = float(config.get("tier_scale", 1.0))
	cull_distance_meters = clampf(float(config.get("render_distance", 45.0)), 25.0, 45.0)
	spell_effects_enabled = bool(config.get("spell_effects_enabled", true))

func _ready() -> void:
	add_to_group("enemies")
	home_pos = global_position
	patrol_anchor = home_pos
	ai_timer = randf_range(0.0, 0.22)
	visible = false
	is_culled = true
	set_physics_process(false)

func _ensure_visual_and_collider_built() -> void:
	if visual_built:
		return
	visual_built = true

	hit_area = Area3D.new()
	hit_area.collision_layer = 4
	hit_area.collision_mask = 0
	hit_area.monitoring = false
	hit_area.monitorable = true
	hit_area.set_meta("zone_enemy", self)
	add_child(hit_area)

	body_collider = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = clampf(0.45 * tier_scale, 0.35, 1.15)
	cap.height = clampf(target_height * tier_scale, 1.1, 4.2)
	body_collider.shape = cap
	body_collider.position = Vector3(0.0, cap.height * 0.5, 0.0)
	hit_area.add_child(body_collider)

	_build_visual()

func _build_visual() -> void:
	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	var loaded_ok: bool = false
	if model_path != "":
		if not _packed_scene_cache.has(model_path) and ResourceLoader.exists(model_path):
			_packed_scene_cache[model_path] = load(model_path) as PackedScene
		var packed: PackedScene = _packed_scene_cache.get(model_path, null) as PackedScene
		if packed != null:
			model_root = packed.instantiate() as Node3D
			if model_root != null:
				visual_pivot.add_child(model_root)
				_normalize_fbx_model(model_root)
				anim_player = _find_anim(model_root)
				_map_animations()
				loaded_ok = true

	if not loaded_ok:
		_build_fallback_mesh()

	_build_tier_ring()
	if is_boss or is_miniboss:
		_build_boss_crown()
	_build_nameplate_and_hp()

func _normalize_fbx_model(root_node: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	var found: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	for child_node in found:
		var mi: MeshInstance3D = child_node as MeshInstance3D
		if mi != null and mi.mesh != null:
			meshes.append(mi)

	var min_y: float = 999999.0
	var max_y: float = -999999.0
	for mi: MeshInstance3D in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_brighten_mesh_materials(mi)
		var xf: Transform3D = _relative_transform(root_node, mi)
		var aabb: AABB = mi.get_aabb()
		for corner_idx: int in range(8):
			var c: Vector3 = xf * aabb.get_endpoint(corner_idx)
			min_y = minf(min_y, c.y)
			max_y = maxf(max_y, c.y)

	var raw_h: float = maxf(0.05, max_y - min_y) if max_y > min_y else 1.5
	var desired_h: float = target_height * tier_scale
	var scale_factor: float = desired_h / raw_h
	root_node.scale = Vector3.ONE * scale_factor

	if max_y > min_y:
		root_node.position.y = (-min_y * scale_factor) + hover_offset
	else:
		root_node.position.y = hover_offset

func _relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _brighten_mesh_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	var surface_count: int = mi.mesh.get_surface_count()
	# Use a subdued species base tint on every imported surface; white FBX materials
	# and pale textures must not become white hotspots under strong directional light.
	var model_name: String = model_path.get_file().get_basename().to_lower()
	var species_tint: Color = fallback_color.darkened(0.10).lerp(tier_color, 0.035)
	if model_name.contains("bunny") or model_name.contains("rabbit"):
		species_tint = Color(0.66, 0.59, 0.48)
	elif model_name.contains("wolf"):
		species_tint = Color(0.44, 0.43, 0.41)

	for surface_idx: int in range(surface_count):
		var source_material: Material = mi.get_active_material(surface_idx)
		var surface_arrays: Array = mi.mesh.surface_get_arrays(surface_idx)
		var has_vertex_colors: bool = false
		if surface_arrays.size() > Mesh.ARRAY_COLOR:
			var color_data: Variant = surface_arrays[Mesh.ARRAY_COLOR]
			if color_data is PackedColorArray:
				has_vertex_colors = not (color_data as PackedColorArray).is_empty()

		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.roughness = 0.86
		mat.metallic_specular = 0.04
		mat.metallic = 0.0
		mat.vertex_color_use_as_albedo = has_vertex_colors
		mat.albedo_color = species_tint
		if source_material is BaseMaterial3D:
			var base: BaseMaterial3D = source_material as BaseMaterial3D
			if base.albedo_texture != null:
				mat.albedo_texture = base.albedo_texture
				# The species tint multiplies the pale texture as well.
				mat.albedo_color = species_tint
			else:
				var source_color: Color = base.albedo_color
				var source_brightness: float = source_color.r + source_color.g + source_color.b
				var source_is_neutral: bool = source_brightness < 0.25 or (
					source_color.r >= 0.88 and source_color.g >= 0.88 and source_color.b >= 0.88
				)
				mat.albedo_color = species_tint if source_is_neutral else source_color * species_tint
		mat.emission_enabled = false
		mi.set_surface_override_material(surface_idx, mat)

func _build_fallback_mesh() -> void:
	var body: MeshInstance3D = MeshInstance3D.new()
	var cap: CapsuleMesh = CapsuleMesh.new()
	var h: float = target_height * tier_scale
	cap.radius = h * 0.28
	cap.height = h
	body.mesh = cap
	body.position = Vector3(0.0, h * 0.5, 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = fallback_color
	mat.emission_enabled = true
	mat.emission = fallback_color
	mat.emission_energy_multiplier = 0.16
	mat.roughness = 0.7
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_pivot.add_child(body)

func _build_tier_ring() -> void:
	ring_mesh = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	var r_outer: float = (1.15 if (is_boss or is_miniboss) else 0.68) * tier_scale * 0.85
	torus.inner_radius = r_outer * 0.85
	torus.outer_radius = r_outer
	torus.rings = 20
	torus.ring_segments = 6
	ring_mesh.mesh = torus
	ring_mesh.position = Vector3(0.0, 0.04, 0.0)
	ring_mesh.scale = Vector3(1.0, 0.15, 1.0)
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(tier_color.r, tier_color.g, tier_color.b, 0.78)
	mat.emission_enabled = true
	mat.emission = tier_color
	mat.emission_energy_multiplier = 1.1
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mesh.material_override = mat
	add_child(ring_mesh)

func _build_boss_crown() -> void:
	var crown: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.44
	torus.rings = 16
	torus.ring_segments = 6
	crown.mesh = torus
	crown.position = Vector3(0.0, target_height * tier_scale + 0.25, 0.0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var crown_col: Color = Color(0.98, 0.75, 0.14) if is_boss else Color(0.98, 0.45, 0.09)
	mat.albedo_color = crown_col
	mat.emission_enabled = true
	mat.emission = crown_col
	mat.emission_energy_multiplier = 1.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crown.material_override = mat
	visual_pivot.add_child(crown)

func _build_nameplate_and_hp() -> void:
	var top_y: float = target_height * tier_scale + hover_offset + (0.65 if (is_boss or is_miniboss) else 0.42)

	name_label = Label3D.new()
	name_label.text = "[%d] %s" % [mob_level, enemy_name]
	name_label.font_size = 34 if is_boss else 26
	name_label.pixel_size = 0.0065
	name_label.modulate = Color(1.0, 0.85, 0.25) if is_boss else (Color(1.0, 0.62, 0.22) if is_miniboss else Color(0.96, 0.96, 0.98))
	name_label.outline_size = 6
	name_label.outline_modulate = Color(0.04, 0.05, 0.08)
	name_label.position = Vector3(0.0, top_y + 0.28, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(name_label)

	hp_bar_holder = Node3D.new()
	hp_bar_holder.position = Vector3(0.0, top_y, 0.0)
	add_child(hp_bar_holder)

	var bar_w: float = 1.65 if is_boss else (1.35 if is_miniboss else 1.05)
	var bg: MeshInstance3D = MeshInstance3D.new()
	var bg_quad: QuadMesh = QuadMesh.new()
	bg_quad.size = Vector2(bar_w, 0.14)
	bg.mesh = bg_quad
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bg_mat: StandardMaterial3D = StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.05, 0.07, 0.10, 0.88)
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg.material_override = bg_mat
	hp_bar_holder.add_child(bg)

	hp_bar_fill = MeshInstance3D.new()
	var fill_quad: QuadMesh = QuadMesh.new()
	fill_quad.size = Vector2(bar_w - 0.08, 0.09)
	hp_bar_fill.mesh = fill_quad
	hp_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fill_mat: StandardMaterial3D = StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.96, 0.62, 0.04) if is_boss else (Color(0.98, 0.45, 0.09) if is_miniboss else Color(0.90, 0.22, 0.24))
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hp_bar_fill.material_override = fill_mat
	hp_bar_holder.add_child(hp_bar_fill)
	_refresh_hp_bar()

func _refresh_hp_bar() -> void:
	if hp_bar_fill == null:
		return
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	hp_bar_fill.scale.x = maxf(0.005, ratio)

func _find_anim(root_node: Node) -> AnimationPlayer:
	var found: Array[Node] = root_node.find_children("*", "AnimationPlayer", true, false)
	for child in found:
		var ap: AnimationPlayer = child as AnimationPlayer
		if ap != null:
			return ap
	return null

func _find_clip_by_keywords(clips: PackedStringArray, keywords: Array[String]) -> String:
	for kw: String in keywords:
		for raw_name: String in clips:
			var tail: String = raw_name.get_slice("|", raw_name.get_slice_count("|") - 1).to_lower()
			if tail == kw:
				return raw_name
	for kw: String in keywords:
		for raw_name: String in clips:
			if raw_name.to_lower().contains(kw):
				return raw_name
	return ""

func _map_animations() -> void:
	if anim_player == null:
		return
	var clips: PackedStringArray = anim_player.get_animation_list()
	if clips.is_empty():
		return
	clip_idle = _find_clip_by_keywords(clips, ["flying_idle", "idle"])
	if clip_idle == "":
		clip_idle = clips[0]
	clip_move = _find_clip_by_keywords(clips, ["run", "fast_flying", "walk"])
	if clip_move == "":
		clip_move = clip_idle
	clip_attack = _find_clip_by_keywords(clips, ["headbutt", "bite_front", "punch", "weapon", "attack"])
	clip_hit = _find_clip_by_keywords(clips, ["hitreact", "hitrecieve", "hit"])
	clip_death = _find_clip_by_keywords(clips, ["death"])

	var loop_list: Array[String] = [clip_idle, clip_move]
	for loop_clip: String in loop_list:
		if loop_clip != "" and anim_player.has_animation(loop_clip):
			var anim: Animation = anim_player.get_animation(loop_clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	var once_list: Array[String] = [clip_attack, clip_hit, clip_death]
	for once_clip: String in once_list:
		if once_clip != "" and anim_player.has_animation(once_clip):
			var anim: Animation = anim_player.get_animation(once_clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_NONE
	if clip_idle != "":
		anim_player.play(clip_idle)

func _play_mob_anim(clip_name: String, force: bool = false) -> void:
	if anim_player == null or clip_name == "" or not anim_player.has_animation(clip_name):
		return
	if force or anim_player.current_animation != clip_name or not anim_player.is_playing():
		anim_player.play(clip_name, 0.15)

func update_distance_culling(player_pos: Vector3, now_sec: float = 0.0) -> void:
	if dead:
		if now_sec <= 0.0:
			now_sec = float(Time.get_ticks_msec()) * 0.001
		if now_sec >= respawn_at_sec:
			_respawn(player_pos)
	var dist_sq: float = global_position.distance_squared_to(player_pos)
	_apply_cull_state(dist_sq > cull_distance_meters * cull_distance_meters)

func set_cull_distance(meters: float) -> void:
	cull_distance_meters = clampf(meters, 25.0, 45.0)

func force_cull() -> void:
	_apply_cull_state(true)

func _apply_cull_state(culled: bool) -> void:
	if culled:
		if is_culled:
			return
		WorldData.unregister_active_enemy(self)
		visible = false
		if body_collider != null and not body_collider.disabled:
			body_collider.set_deferred("disabled", true)
		if hit_area != null and hit_area.monitorable:
			hit_area.set_deferred("monitorable", false)
		if anim_player != null and anim_player.is_playing():
			anim_player.pause()
		if is_in_group("active_enemies"):
			remove_from_group("active_enemies")
		if is_physics_processing():
			set_physics_process(false)
		is_culled = true
		return

	_ensure_visual_and_collider_built()
	visible = true
	if dead:
		WorldData.unregister_active_enemy(self)
		if body_collider != null and not body_collider.disabled:
			body_collider.set_deferred("disabled", true)
		if hit_area != null and hit_area.monitorable:
			hit_area.set_deferred("monitorable", false)
		if is_in_group("active_enemies"):
			remove_from_group("active_enemies")
		if is_physics_processing():
			set_physics_process(false)
		is_culled = false
		return

	if body_collider != null and body_collider.disabled:
		body_collider.set_deferred("disabled", false)
	if hit_area != null and not hit_area.monitorable:
		hit_area.set_deferred("monitorable", true)
	if not is_in_group("active_enemies"):
		add_to_group("active_enemies")
	WorldData.register_active_enemy(self)
	if not is_physics_processing():
		set_physics_process(true)
	if is_culled and anim_player != null:
		if anim_player.current_animation != "":
			anim_player.play()
		elif clip_idle != "":
			_play_mob_anim(clip_idle, false)
	is_culled = false

func _exit_tree() -> void:
	WorldData.unregister_active_enemy(self)

func _physics_process(delta: float) -> void:
	if not is_inside_tree() or dead:
		set_physics_process(false)
		return

	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	slow_timer = maxf(0.0, slow_timer - delta)
	hit_flash_timer = maxf(0.0, hit_flash_timer - delta)
	attack_anim_timer = maxf(0.0, attack_anim_timer - delta)
	ai_timer -= delta

	var aggro_radius: float = 18.0 if is_boss else (15.0 if is_miniboss else 12.5)
	if ai_timer <= 0.0:
		ai_timer = 0.22
		var player_node: Node3D = WorldData.get_cached_player()
		if player_node != null and global_position.distance_squared_to(player_node.global_position) > cull_distance_meters * cull_distance_meters:
			_apply_cull_state(true)
			return
		cached_target = _nearest_ally_outside_safe_zone(aggro_radius)
		if is_patrol and cached_target == null:
			patrol_phase += 0.38
			var p_rad: float = 6.5
			var px: float = home_pos.x + cos(patrol_phase) * p_rad
			var pz: float = home_pos.z + sin(patrol_phase) * p_rad
			if Vector2(px, pz).length() > WorldData.SAFE_ZONE_RADIUS + 2.0 and WorldData.get_water_level_at(px, pz) < -500.0:
				patrol_anchor = Vector3(px, home_pos.y, pz)
	elif cached_target != null:
		if not is_instance_valid(cached_target):
			cached_target = null
		elif cached_target is NecromancerPlayer and (cached_target as NecromancerPlayer).dead:
			cached_target = null
		elif Vector2(cached_target.global_position.x, cached_target.global_position.z).length() <= WorldData.SAFE_ZONE_RADIUS:
			cached_target = null

	var target: Node3D = cached_target
	var eff_speed: float = move_speed * (0.55 if slow_timer > 0.0 else 1.0)
	var is_moving: bool = false

	if target != null:
		var to_target: Vector2 = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z)
		var dist: float = to_target.length()
		model_yaw = lerp_angle(model_yaw, atan2(to_target.x, to_target.y), minf(1.0, delta * 9.0))

		if dist > attack_range:
			var dir2: Vector2 = to_target / maxf(0.001, dist)
			var next_xz: Vector2 = Vector2(global_position.x + dir2.x * eff_speed * delta, global_position.z + dir2.y * eff_speed * delta)
			if next_xz.length() > WorldData.SAFE_ZONE_RADIUS + 0.6:
				velocity.x = dir2.x * eff_speed
				velocity.z = dir2.y * eff_speed
				is_moving = true
			else:
				velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
			if attack_cooldown <= 0.0:
				attack_cooldown = attack_interval
				attack_anim_timer = 0.45
				_play_mob_anim(clip_attack, true)
				if is_ranged:
					_fire_enemy_orb(target)
				elif target.has_method("take_damage"):
					target.take_damage(damage)
	else:
		var anchor: Vector3 = patrol_anchor if is_patrol else home_pos
		var to_home: Vector2 = Vector2(anchor.x - global_position.x, anchor.z - global_position.z)
		var d_home: float = to_home.length()
		if d_home > 1.2:
			var dir2: Vector2 = to_home / d_home
			var patrol_spd: float = eff_speed * (0.62 if is_patrol else 0.85)
			velocity.x = dir2.x * patrol_spd
			velocity.z = dir2.y * patrol_spd
			model_yaw = lerp_angle(model_yaw, atan2(dir2.x, dir2.y), minf(1.0, delta * 6.0))
			is_moving = true
		else:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)

	if visual_pivot != null:
		visual_pivot.rotation.y = model_yaw

	global_position.x += velocity.x * delta
	global_position.z += velocity.z * delta
	global_position.y = WorldData.get_terrain_height(global_position.x, global_position.z) + 0.02

	if hit_flash_timer <= 0.0 and attack_anim_timer <= 0.0:
		_play_mob_anim(clip_move if is_moving else clip_idle)

func _nearest_ally_outside_safe_zone(limit: float) -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d_sq: float = limit * limit

	var player_node: Node3D = WorldData.get_cached_player()
	if player_node != null and is_instance_valid(player_node):
		var player_script: NecromancerPlayer = player_node as NecromancerPlayer
		var player_dead: bool = player_script != null and player_script.dead
		if not player_dead and Vector2(player_node.global_position.x, player_node.global_position.z).length() > WorldData.SAFE_ZONE_RADIUS:
			var player_d_sq: float = global_position.distance_squared_to(player_node.global_position)
			if player_d_sq < best_d_sq:
				best_d_sq = player_d_sq
				best = player_node

	for ally_node: Node3D in WorldData.get_cached_minions():
		if is_instance_valid(ally_node):
			if Vector2(ally_node.global_position.x, ally_node.global_position.z).length() > WorldData.SAFE_ZONE_RADIUS:
				var ally_d_sq: float = global_position.distance_squared_to(ally_node.global_position)
				if ally_d_sq < best_d_sq:
					best_d_sq = ally_d_sq
					best = ally_node
	return best

func _fire_enemy_orb(target: Node3D) -> void:
	if not is_inside_tree() or not is_instance_valid(target):
		return
	if not spell_effects_enabled:
		if target.has_method("take_damage"):
			target.take_damage(damage)
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var orb: MeshInstance3D = MeshInstance3D.new()
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	orb.mesh = sph
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.25, 0.37)
	mat.emission_enabled = true
	mat.emission = Color(0.96, 0.25, 0.37)
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = mat

	scene_root.add_child(orb)
	var start_pos: Vector3 = global_position + Vector3(0.0, 1.3, 0.0)
	var end_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	orb.global_position = start_pos
	var dist: float = start_pos.distance_to(end_pos)
	var tween: Tween = orb.create_tween()
	tween.tween_property(orb, "global_position", end_pos, clampf(dist / 16.0, 0.15, 0.8))
	tween.tween_callback(ZoneEnemy._finish_enemy_orb.bind(orb, target, damage))

static func _finish_enemy_orb(orb: Node3D, target: Node3D, dmg_amount: float) -> void:
	if is_instance_valid(orb):
		orb.queue_free()
	if is_instance_valid(target) and target.has_method("take_damage"):
		target.take_damage(dmg_amount)

func apply_slow(duration: float) -> void:
	slow_timer = maxf(slow_timer, duration)

func take_damage(amount: float) -> void:
	if dead:
		return
	hp = maxf(0.0, hp - amount)
	hit_flash_timer = 0.22
	_refresh_hp_bar()
	if hp <= 0.0:
		dead = true
		cached_target = null
		respawn_at_sec = float(Time.get_ticks_msec()) * 0.001 + randf_range(15.0, 20.0)
		velocity = Vector3.ZERO
		if is_in_group("active_enemies"):
			remove_from_group("active_enemies")
		WorldData.unregister_active_enemy(self)
		if body_collider != null:
			body_collider.set_deferred("disabled", true)
		if hit_area != null:
			hit_area.set_deferred("monitorable", false)
		if ring_mesh != null:
			ring_mesh.visible = false
		if hp_bar_holder != null:
			hp_bar_holder.visible = false
		set_physics_process(false)
		if clip_death != "":
			_play_mob_anim(clip_death, true)
		elif visual_pivot != null:
			visual_pivot.rotation.x = -PI * 0.45
			visual_pivot.position.y = 0.25
		died.emit(self)
	elif spell_effects_enabled and clip_hit != "":
		_play_mob_anim(clip_hit, true)

func _respawn(player_pos: Vector3) -> void:
	dead = false
	hp = max_hp
	slow_timer = 0.0
	cached_target = null
	global_position = home_pos
	patrol_anchor = home_pos
	velocity = Vector3.ZERO
	if visual_pivot != null:
		visual_pivot.rotation.x = 0.0
		visual_pivot.position.y = 0.0
	if ring_mesh != null:
		ring_mesh.visible = true
	if hp_bar_holder != null:
		hp_bar_holder.visible = true
	_refresh_hp_bar()
	if global_position.distance_squared_to(player_pos) <= cull_distance_meters * cull_distance_meters:
		_apply_cull_state(false)
		_play_mob_anim(clip_idle, true)
	else:
		_apply_cull_state(true)
