extends Node3D
class_name UndeadMinion

const MODEL_PATHS: Dictionary = {
	"minion": "res://assets/models/Skeleton_Minion_GameReady.glb",
	"tank": "res://assets/models/Skeleton_Warrior_GameReady.glb",
	"mage": "res://assets/models/Skeleton_Mage_GameReady.glb",
	"crossbow": "res://assets/models/Skeleton_Rogue_GameReady.glb"
}

const TARGET_HEIGHTS: Dictionary = {
	"minion": 1.28,
	"tank": 1.44,
	"mage": 1.34,
	"crossbow": 1.30
}

const MODEL_SCALES: Dictionary = {
	"minion": 0.645,
	"tank": 0.72,
	"mage": 0.69,
	"crossbow": 0.675
}

const RING_COLORS: Dictionary = {
	"minion": Color(0.18, 0.83, 0.75, 0.65),
	"tank": Color(0.22, 0.74, 0.97, 0.72),
	"mage": Color(0.75, 0.52, 0.99, 0.72),
	"crossbow": Color(0.20, 0.83, 0.60, 0.72)
}

const GRAVITY: float = 28.0

var unit_type: String = "minion"
var max_hp: float = 155.0
var hp: float = 155.0
var damage: float = 22.0
var attack_range: float = 2.1
var attack_interval: float = 1.25
var move_speed: float = 7.6
var run_speed: float = 11.8
var attack_cooldown: float = 0.0
var action_lock_timer: float = 0.0
var windup_timer: float = 0.0
var ai_timer: float = 0.0
var pending_target: ZoneEnemy = null
var cached_target: ZoneEnemy = null

var form_local_x: float = 0.0
var form_local_z: float = -2.5
var owner_player: NecromancerPlayer = null
var model_yaw: float = 0.0
var velocity: Vector3 = Vector3.ZERO

var visual_pivot: Node3D
var model_root: Node3D
var anim_player: AnimationPlayer
var hp_bar_fill: MeshInstance3D
var hp_bar_holder: Node3D
var terrain_sample_timer: float = 0.0
var cached_ground_height: float = 0.0
var has_ground_sample: bool = false
var last_ground_sample_xz: Vector2 = Vector2.ZERO

static var _shared_enemy_snapshot: Array[Node3D] = []
static var _shared_enemy_snapshot_msec: int = -1

func setup(kind: String, player_node: NecromancerPlayer, local_x: float, local_z: float, hp_mult: float, dmg_mult: float) -> void:
	unit_type = kind
	owner_player = player_node
	form_local_x = local_x
	form_local_z = local_z
	apply_stat_multipliers(hp_mult, dmg_mult, false)

func apply_stat_multipliers(hp_mult: float, dmg_mult: float, heal_partial: bool) -> void:
	var base_hp: float = 155.0
	var base_dmg: float = 22.0
	if unit_type == "tank":
		base_hp = 230.0
		base_dmg = 24.0
		attack_range = 2.3
		attack_interval = 1.35
	elif unit_type == "mage":
		base_hp = 115.0
		base_dmg = 28.0
		attack_range = 14.0
		attack_interval = 1.55
	elif unit_type == "crossbow":
		base_hp = 130.0
		base_dmg = 26.0
		attack_range = 13.0
		attack_interval = 1.05
	else:
		base_hp = 155.0
		base_dmg = 22.0
		attack_range = 2.1
		attack_interval = 1.25

	var old_max: float = max_hp
	max_hp = roundf(base_hp * hp_mult)
	damage = roundf(base_dmg * dmg_mult)
	if heal_partial:
		hp = minf(max_hp, hp + maxf(25.0, max_hp - old_max))
	else:
		hp = max_hp
	_refresh_hp_bar()

func set_formation_offset(local_x: float, local_z: float) -> void:
	form_local_x = local_x
	form_local_z = local_z

func get_map_marker_color() -> Color:
	var col: Color = RING_COLORS.get(unit_type, Color(0.18, 0.83, 0.75, 0.65)) as Color
	return Color(col.r, col.g, col.b, 1.0)

func _ready() -> void:
	add_to_group("minions")
	WorldData.register_minion(self)
	ai_timer = randf_range(0.0, 0.22)

	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	var model_path: String = str(MODEL_PATHS.get(unit_type, MODEL_PATHS["minion"]))
	var packed: PackedScene = load(model_path) as PackedScene
	if packed != null:
		model_root = packed.instantiate() as Node3D
		if model_root != null:
			visual_pivot.add_child(model_root)
			_normalize_minion_model(model_root)
			anim_player = _find_anim(model_root)
			_configure_animations()
	if model_root == null:
		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		var capsule: CapsuleMesh = CapsuleMesh.new()
		capsule.radius = 0.28
		capsule.height = 1.25
		mesh_inst.mesh = capsule
		mesh_inst.position = Vector3(0.0, 0.625, 0.0)
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual_pivot.add_child(mesh_inst)

	_build_ring()
	_build_hp_bar()

	if anim_player != null and anim_player.has_animation("General_Spawn_Ground"):
		action_lock_timer = 0.55
		anim_player.play("General_Spawn_Ground")

func _exit_tree() -> void:
	WorldData.unregister_minion(self)

func _normalize_minion_model(root_node: Node3D) -> void:
	var found: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	var min_y: float = 999999.0
	var max_y: float = -999999.0
	for child_node in found:
		var mi: MeshInstance3D = child_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf: Transform3D = _relative_transform(root_node, mi)
		var aabb: AABB = mi.get_aabb()
		for corner_idx: int in range(8):
			var c: Vector3 = xf * aabb.get_endpoint(corner_idx)
			min_y = minf(min_y, c.y)
			max_y = maxf(max_y, c.y)
	var desired_h: float = float(TARGET_HEIGHTS.get(unit_type, 1.28))
	if max_y > min_y:
		var raw_h: float = maxf(0.1, max_y - min_y)
		var sc: float = desired_h / raw_h
		root_node.scale = Vector3.ONE * sc
		root_node.position = Vector3(0.0, -min_y * sc, 0.0)
	else:
		var fallback_sc: float = float(MODEL_SCALES.get(unit_type, 0.645))
		root_node.scale = Vector3.ONE * fallback_sc

func _relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _find_anim(root_node: Node) -> AnimationPlayer:
	var found: Array[Node] = root_node.find_children("*", "AnimationPlayer", true, false)
	for child in found:
		var ap: AnimationPlayer = child as AnimationPlayer
		if ap != null:
			return ap
	return null

func _configure_animations() -> void:
	if anim_player == null:
		return
	var loops: Array[String] = [
		"Weapon_Ready",
		"General_Idle_A",
		"MovementBasic_Walking_A",
		"MovementBasic_Walking_B",
		"MovementBasic_Running_A",
		"MovementBasic_Running_B"
	]
	for clip: String in loops:
		if anim_player.has_animation(clip):
			var anim: Animation = anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	var oneshots: Array[String] = [
		"Weapon_Attack_Slash",
		"Weapon_Attack_Overhead",
		"Weapon_Attack_Ranged",
		"Weapon_Attack_Thrust",
		"Shield_Bash",
		"General_Hit_A",
		"General_Death_A",
		"General_Spawn_Ground"
	]
	for clip: String in oneshots:
		if anim_player.has_animation(clip):
			var anim: Animation = anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_NONE

func _build_ring() -> void:
	var ring_inst: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.40
	torus.outer_radius = 0.46
	torus.rings = 18
	torus.ring_segments = 6
	ring_inst.mesh = torus
	ring_inst.position = Vector3(0.0, 0.04, 0.0)
	ring_inst.scale = Vector3(1.0, 0.14, 1.0)
	ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var col: Color = RING_COLORS.get(unit_type, Color(0.18, 0.83, 0.75, 0.65)) as Color
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = 0.85
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_inst.material_override = mat
	add_child(ring_inst)

func _build_hp_bar() -> void:
	hp_bar_holder = Node3D.new()
	hp_bar_holder.position = Vector3(0.0, 1.48, 0.0)
	hp_bar_holder.visible = false
	add_child(hp_bar_holder)

	var bg: MeshInstance3D = MeshInstance3D.new()
	var bg_quad: QuadMesh = QuadMesh.new()
	bg_quad.size = Vector2(0.95, 0.10)
	bg.mesh = bg_quad
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bg_mat: StandardMaterial3D = StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.06, 0.08, 0.12, 0.85)
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg.material_override = bg_mat
	hp_bar_holder.add_child(bg)

	hp_bar_fill = MeshInstance3D.new()
	var fill_quad: QuadMesh = QuadMesh.new()
	fill_quad.size = Vector2(0.89, 0.06)
	hp_bar_fill.mesh = fill_quad
	hp_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fill_mat: StandardMaterial3D = StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.18, 0.85, 0.65)
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hp_bar_fill.material_override = fill_mat
	hp_bar_holder.add_child(hp_bar_fill)

func _refresh_hp_bar() -> void:
	if hp_bar_holder == null or hp_bar_fill == null:
		return
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	hp_bar_holder.visible = ratio < 0.99
	hp_bar_fill.scale.x = maxf(0.01, ratio)

func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not is_instance_valid(owner_player):
		return

	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	action_lock_timer = maxf(0.0, action_lock_timer - delta)
	ai_timer -= delta

	var p_pos: Vector3 = owner_player.global_position
	var player_r: float = Vector2(p_pos.x, p_pos.z).length()
	var in_safe: bool = player_r <= WorldData.SAFE_ZONE_RADIUS
	if in_safe and hp < max_hp:
		heal(14.0 * delta)

	if windup_timer > 0.0:
		windup_timer = maxf(0.0, windup_timer - delta)
		if windup_timer <= 0.0:
			if is_instance_valid(pending_target) and not pending_target.dead:
				_execute_attack(pending_target)
			pending_target = null

	var is_ranged: bool = unit_type == "mage" or unit_type == "crossbow"
	var search_lim: float = 15.5 if is_ranged else 12.5
	if in_safe:
		cached_target = null
	elif ai_timer <= 0.0:
		# Stagger target searches; all minions reuse the same short-lived enemy snapshot.
		ai_timer = 0.30 + randf_range(0.0, 0.035)
		cached_target = _nearest_enemy(search_lim)
	elif cached_target != null and (not is_instance_valid(cached_target) or cached_target.dead or not cached_target.visible):
		cached_target = null

	var target: ZoneEnemy = cached_target
	var p_yaw: float = owner_player.cam_yaw + PI
	var slot_offset: Vector3 = Vector3(
		sin(p_yaw) * form_local_z + cos(p_yaw) * form_local_x,
		0.0,
		cos(p_yaw) * form_local_z - sin(p_yaw) * form_local_x
	)
	var formation_pos: Vector3 = p_pos + slot_offset

	var desired_pos: Vector3 = formation_pos
	var want_run: bool = false
	var should_move: bool = false

	if target != null and action_lock_timer <= 0.0:
		var d_target: float = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
		if d_target <= attack_range:
			var face_vec: Vector3 = target.global_position - global_position
			model_yaw = lerp_angle(model_yaw, atan2(face_vec.x, face_vec.z), minf(1.0, delta * 12.0))
			if attack_cooldown <= 0.0:
				_start_attack(target)
		elif not is_ranged:
			desired_pos = target.global_position
			want_run = d_target > 4.2
			should_move = true
		else:
			var d_slot: float = Vector2(formation_pos.x - global_position.x, formation_pos.z - global_position.z).length()
			if d_slot > 0.85:
				want_run = d_slot > 4.0
				should_move = true
	elif action_lock_timer <= 0.0:
		var d_slot: float = Vector2(formation_pos.x - global_position.x, formation_pos.z - global_position.z).length()
		if d_slot > 16.0:
			global_position = Vector3(formation_pos.x, WorldData.get_terrain_height(formation_pos.x, formation_pos.z) + 0.05, formation_pos.z)
			velocity = Vector3.ZERO
		elif d_slot > 0.7:
			want_run = d_slot > 3.6
			should_move = true
		else:
			model_yaw = lerp_angle(model_yaw, p_yaw, minf(1.0, delta * 6.0))

	if should_move and action_lock_timer <= 0.0:
		var to_dest: Vector2 = Vector2(desired_pos.x - global_position.x, desired_pos.z - global_position.z)
		var dist_dest: float = to_dest.length()
		if dist_dest > 0.15:
			var dir2: Vector2 = to_dest / dist_dest
			var spd: float = run_speed if want_run else move_speed
			velocity.x = dir2.x * spd
			velocity.z = dir2.y * spd
			model_yaw = lerp_angle(model_yaw, atan2(dir2.x, dir2.y), minf(1.0, delta * 10.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 28.0 * delta)

	if visual_pivot != null:
		visual_pivot.rotation.y = model_yaw

	global_position.x += velocity.x * delta
	global_position.z += velocity.z * delta
	terrain_sample_timer -= delta
	var current_xz: Vector2 = Vector2(global_position.x, global_position.z)
	var radial_distance: float = current_xz.length()
	var in_swamp_band: bool = radial_distance >= 230.0 and radial_distance <= 748.0
	var needs_ground_sample: bool = not has_ground_sample or terrain_sample_timer <= 0.0 or current_xz.distance_squared_to(last_ground_sample_xz) >= (0.36 if in_swamp_band else 0.64)
	if needs_ground_sample:
		# The 12m height cache can interpolate across lake banks; swamp actors sample the exact ground profile.
		cached_ground_height = WorldData.ground_height_at(global_position.x, global_position.z) if in_swamp_band else WorldData.get_terrain_height(global_position.x, global_position.z)
		last_ground_sample_xz = current_xz
		terrain_sample_timer = 0.12 if in_swamp_band else 0.08
		has_ground_sample = true
	global_position.y = cached_ground_height + 0.02

	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	_update_animation(horiz_spd, want_run)

func _start_attack(target: ZoneEnemy) -> void:
	attack_cooldown = attack_interval
	action_lock_timer = 0.52
	windup_timer = 0.24
	pending_target = target

	var clip: String = "Weapon_Attack_Slash"
	if unit_type == "mage" or unit_type == "crossbow":
		clip = "Weapon_Attack_Ranged"
	elif unit_type == "tank" and randf() < 0.35:
		clip = "Shield_Bash"
	elif randf() < 0.45:
		clip = "Weapon_Attack_Overhead"

	if anim_player != null and anim_player.has_animation(clip):
		anim_player.play(clip, 0.1)
		anim_player.speed_scale = 1.25

func _execute_attack(target: ZoneEnemy) -> void:
	if not is_instance_valid(target) or target.dead:
		return
	if unit_type == "mage":
		_fire_projectile(target.global_position, Color(0.75, 0.52, 0.99), false, target)
	elif unit_type == "crossbow":
		_fire_projectile(target.global_position, Color(0.18, 0.88, 0.72), true, target)
	else:
		if global_position.distance_to(target.global_position) <= attack_range + 1.1:
			target.take_damage(damage)
			if is_instance_valid(owner_player):
				owner_player.on_minion_dealt_damage(damage)

func _fire_projectile(target_pos: Vector3, color: Color, is_bolt: bool, target: ZoneEnemy) -> void:
	if not is_inside_tree():
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var proj: MeshInstance3D = MeshInstance3D.new()
	if is_bolt:
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.03
		cyl.bottom_radius = 0.03
		cyl.height = 0.65
		proj.mesh = cyl
	else:
		var sph: SphereMesh = SphereMesh.new()
		sph.radius = 0.16
		sph.height = 0.32
		proj.mesh = sph

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	proj.material_override = mat
	proj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	scene_root.add_child(proj)
	var start_pos: Vector3 = global_position + Vector3(0.0, 0.92, 0.0)
	var end_pos: Vector3 = target_pos + Vector3(0.0, 0.85, 0.0)
	proj.global_position = start_pos
	if is_bolt:
		var to_end: Vector3 = end_pos - start_pos
		if to_end.length_squared() > 0.001 and absf(to_end.normalized().dot(Vector3.UP)) < 0.99:
			proj.look_at(end_pos, Vector3.UP)
			proj.rotate_x(PI * 0.5)

	var dist: float = start_pos.distance_to(end_pos)
	var travel_t: float = clampf(dist / (24.0 if is_bolt else 18.0), 0.10, 0.75)
	var tween: Tween = proj.create_tween()
	tween.tween_property(proj, "global_position", end_pos, travel_t)
	tween.tween_callback(UndeadMinion._finish_projectile.bind(proj, target, damage, owner_player))

static func _finish_projectile(proj: Node3D, target: ZoneEnemy, dmg_amount: float, p_owner: NecromancerPlayer) -> void:
	if is_instance_valid(proj):
		proj.queue_free()
	if is_instance_valid(target) and not target.dead:
		target.take_damage(dmg_amount)
		if is_instance_valid(p_owner):
			p_owner.on_minion_dealt_damage(dmg_amount)

func _nearest_enemy(limit: float) -> ZoneEnemy:
	if not is_inside_tree():
		return null
	var best: ZoneEnemy = null
	var best_d_sq: float = limit * limit
	var now_msec: int = Time.get_ticks_msec()
	if _shared_enemy_snapshot_msec < 0 or now_msec - _shared_enemy_snapshot_msec >= 180:
		_shared_enemy_snapshot = WorldData.get_active_enemies()
		_shared_enemy_snapshot_msec = now_msec
	for node: Node3D in _shared_enemy_snapshot:
		var enemy: ZoneEnemy = node as ZoneEnemy
		if enemy != null and is_instance_valid(enemy) and not enemy.dead and enemy.visible:
			var d_sq: float = global_position.distance_squared_to(enemy.global_position)
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best = enemy
	return best

func _update_animation(actual_speed: float, want_run: bool) -> void:
	if anim_player == null or action_lock_timer > 0.0:
		return
	var moving: bool = actual_speed > 0.3
	if not moving:
		if anim_player.has_animation("Weapon_Ready") and anim_player.current_animation != "Weapon_Ready":
			anim_player.play("Weapon_Ready", 0.14)
		anim_player.speed_scale = 1.0
		return

	var walk_clip: String = "MovementBasic_Walking_B" if unit_type == "crossbow" else "MovementBasic_Walking_A"
	var run_clip: String = "MovementBasic_Running_B" if anim_player.has_animation("MovementBasic_Running_B") else "MovementBasic_Running_A"
	var clip: String = run_clip if (want_run or actual_speed > 7.8) else walk_clip
	if anim_player.has_animation(clip):
		if anim_player.current_animation != clip or not anim_player.is_playing():
			anim_player.play(clip, 0.14)
		var nominal: float = 6.0 if clip == run_clip else 3.8
		anim_player.speed_scale = clampf(actual_speed / nominal, 0.75, 1.9)

func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	_refresh_hp_bar()

func take_damage(amount: float) -> void:
	var r: float = Vector2(global_position.x, global_position.z).length()
	if r <= WorldData.SAFE_ZONE_RADIUS:
		return
	hp = maxf(0.0, hp - amount)
	_refresh_hp_bar()
	if hp <= 0.0:
		queue_free()
