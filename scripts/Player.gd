extends CharacterBody3D
class_name NecromancerPlayer

signal stats_changed(hp: float, max_hp: float, mana: float, max_mana: float)
signal message_logged(text: String)
signal loot_clicked(pickup: LootPickup)
signal merchant_clicked
signal buffs_changed
signal target_changed(target: ZoneEnemy)

const MODEL_PATH: String = "res://assets/models/Necromancer.gltf"
const WALK_SPEED: float = 7.4
const RUN_SPEED: float = 11.4
const TURN_SPEED: float = 2.6
const JUMP_VELOCITY: float = 9.4
const GRAVITY: float = 24.0

var hp: float = 280.0
var max_hp: float = 280.0
var mana: float = 140.0
var max_mana: float = 140.0
var mana_regen: float = 5.5
var spell_power: float = 46.0
var armor_rating: int = 0

var skull_mastery_rank: int = 0
var frost_nova_skull_rank: int = 0
var bone_shield_rank: int = 0
var dark_pact_rank: int = 0
var spell_crit_chance: float = 0.0
var mana_cost_mult: float = 1.0
var nova_power_mult: float = 1.0
var nova_cd_reduction: float = 0.0
var heal_mult: float = 1.0
var minion_vampirism_ratio: float = 0.0

var mouse_look: bool = false
var left_drag_pending: bool = false
var left_drag_look: bool = false
var left_press_over_ui: bool = false
var left_press_position: Vector2 = Vector2.ZERO
var cam_yaw: float = 0.0
var cam_pitch: float = -0.32
var target_zoom: float = 11.5
var model_yaw: float = PI
var cam_smooth_y: float = 1.65
var cam_y_init: bool = false
var dead: bool = false
var respawn_timer: float = 0.0

var skull_cooldown: float = 0.0
var nova_cooldown: float = 0.0
var shield_cooldown: float = 0.0
var heal_cooldown: float = 0.0
var recall_cooldown: float = 0.0
var bone_shield_timer: float = 0.0
var scroll_power_timer: float = 0.0
var scroll_armor_timer: float = 0.0
var action_lock_timer: float = 0.0
var was_airborne: bool = false
var airborne_time: float = 0.0
var landing_squash: float = 0.0
var water_ripple_timer: float = 0.0
var is_swimming: bool = false
var base_model_scale: Vector3 = Vector3.ONE
var base_model_y: float = 0.0
var selected_target: ZoneEnemy = null

var visual_pivot: Node3D
var model_root: Node3D
var bone_shield_mesh: Node3D
var camera_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var anim_player: AnimationPlayer

var cached_terrain_height: float = 0.0
var cached_water_level: float = -999.0
var cached_environment_xz: Vector2 = Vector2.ZERO
var cached_water_xz: Vector2 = Vector2.ZERO
var water_cache_timer: float = 0.0
var environment_cache_timer: float = 0.0
var stats_emit_timer: float = 0.0
var last_stats_snapshot: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)
var spell_effects_enabled: bool = true

static var _skull_bone_mat: StandardMaterial3D
static var _skull_eye_mat: StandardMaterial3D
static var _skull_flame_mat: StandardMaterial3D
static var _skull_cranium_mesh: SphereMesh
static var _skull_jaw_mesh: BoxMesh
static var _skull_eye_mesh: SphereMesh
static var _skull_trail_mesh: CylinderMesh
static var _skull_projectile_pool: Array[Node3D] = []

static func _ensure_skull_resources() -> void:
	if _skull_bone_mat != null:
		return
	_skull_bone_mat = StandardMaterial3D.new()
	_skull_bone_mat.albedo_color = Color(0.88, 0.95, 1.0)
	_skull_bone_mat.emission_enabled = true
	_skull_bone_mat.emission = Color(0.05, 0.52, 0.92)
	_skull_bone_mat.emission_energy_multiplier = 1.4

	_skull_eye_mat = StandardMaterial3D.new()
	_skull_eye_mat.albedo_color = Color(0.22, 0.78, 1.0)
	_skull_eye_mat.emission_enabled = true
	_skull_eye_mat.emission = Color(0.22, 0.78, 1.0)
	_skull_eye_mat.emission_energy_multiplier = 2.4

	_skull_flame_mat = StandardMaterial3D.new()
	_skull_flame_mat.albedo_color = Color(0.15, 0.65, 1.0, 0.78)
	_skull_flame_mat.emission_enabled = true
	_skull_flame_mat.emission = Color(0.15, 0.65, 1.0)
	_skull_flame_mat.emission_energy_multiplier = 2.0
	_skull_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_skull_cranium_mesh = SphereMesh.new()
	_skull_cranium_mesh.radius = 0.28
	_skull_cranium_mesh.height = 0.56
	_skull_cranium_mesh.radial_segments = 12
	_skull_cranium_mesh.rings = 8

	_skull_jaw_mesh = BoxMesh.new()
	_skull_jaw_mesh.size = Vector3(0.28, 0.16, 0.28)

	_skull_eye_mesh = SphereMesh.new()
	_skull_eye_mesh.radius = 0.06
	_skull_eye_mesh.height = 0.12
	_skull_eye_mesh.radial_segments = 8
	_skull_eye_mesh.rings = 6

	_skull_trail_mesh = CylinderMesh.new()
	_skull_trail_mesh.top_radius = 0.02
	_skull_trail_mesh.bottom_radius = 0.28
	_skull_trail_mesh.height = 0.95
	_skull_trail_mesh.radial_segments = 8
var environment_cache_valid: bool = false

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.42
	floor_stop_on_slope = true
	floor_constant_speed = true
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

	var body_shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.85
	body_shape.shape = capsule
	body_shape.position = Vector3(0.0, 0.925, 0.0)
	add_child(body_shape)

	_build_visual()
	_build_camera()
	_refresh_environment_cache()

func refresh_environment_cache() -> void:
	_refresh_environment_cache()

func _refresh_environment_cache() -> void:
	var xz: Vector2 = Vector2(global_position.x, global_position.z)
	cached_terrain_height = WorldData.get_terrain_height(xz.x, xz.y)
	cached_water_level = WorldData.get_water_level_at(xz.x, xz.y)
	cached_environment_xz = xz
	cached_water_xz = xz
	water_cache_timer = 0.10
	environment_cache_timer = 0.10
	environment_cache_valid = true

func set_spell_effects_enabled(enabled: bool) -> void:
	spell_effects_enabled = enabled
	if bone_shield_mesh != null:
		bone_shield_mesh.visible = spell_effects_enabled and bone_shield_timer > 0.0 and not dead

func _emit_stats_if_changed() -> void:
	var snapshot: Vector4 = Vector4(hp, max_hp, mana, max_mana)
	if snapshot == last_stats_snapshot:
		return
	last_stats_snapshot = snapshot
	stats_changed.emit(hp, max_hp, mana, max_mana)
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mouse_look:
		mouse_look = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _build_visual() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.rotation.y = model_yaw
	add_child(visual_pivot)

	var scene: PackedScene = load(MODEL_PATH) as PackedScene
	if scene != null:
		model_root = scene.instantiate() as Node3D
		if model_root != null:
			visual_pivot.add_child(model_root)
			_normalize_player_model(model_root, 2.05)
			anim_player = _find_animation_player(model_root)
			_configure_animations()
	if model_root == null:
		_add_fallback_body(Color(0.18, 0.24, 0.38))

	_build_ground_ring()
	_build_bone_shield_visual()

func _normalize_player_model(root_node: Node3D, target_h: float) -> void:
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
	if max_y > min_y:
		var raw_h: float = maxf(0.1, max_y - min_y)
		var sc: float = target_h / raw_h
		base_model_scale = Vector3.ONE * sc
		base_model_y = -min_y * sc
		root_node.scale = base_model_scale
		root_node.position = Vector3(0.0, base_model_y, 0.0)
	else:
		base_model_scale = Vector3.ONE
		base_model_y = 0.0
		root_node.scale = base_model_scale
		root_node.position = Vector3.ZERO

func _relative_transform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _find_animation_player(root_node: Node) -> AnimationPlayer:
	var found: Array[Node] = root_node.find_children("*", "AnimationPlayer", true, false)
	for child_node in found:
		var ap: AnimationPlayer = child_node as AnimationPlayer
		if ap != null:
			return ap
	return null

func _configure_animations() -> void:
	if anim_player == null:
		return
	var loop_clips: Array[String] = ["Idle_Weapon", "Idle", "Walk", "Run"]
	for clip_name: String in loop_clips:
		if anim_player.has_animation(clip_name):
			var anim: Animation = anim_player.get_animation(clip_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	var oneshot_clips: Array[String] = ["Spell1", "Staff_Attack", "Punch", "RecieveHit", "Death", "Jump"]
	for clip_name: String in oneshot_clips:
		if anim_player.has_animation(clip_name):
			var anim: Animation = anim_player.get_animation(clip_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_NONE
	if anim_player.has_animation("Idle_Weapon"):
		anim_player.play("Idle_Weapon")

func _add_fallback_body(color: Color) -> void:
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.9
	mesh_inst.mesh = capsule
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, 0.95, 0.0)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_pivot.add_child(mesh_inst)

func _build_ground_ring() -> void:
	var ring_inst: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.72
	torus.rings = 16
	torus.ring_segments = 5
	ring_inst.mesh = torus
	ring_inst.position = Vector3(0.0, 0.05, 0.0)
	ring_inst.scale = Vector3(1.0, 0.15, 1.0)
	ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.62, 0.04, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.96, 0.62, 0.04)
	mat.emission_energy_multiplier = 0.9
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_inst.material_override = mat
	add_child(ring_inst)

func _build_bone_shield_visual() -> void:
	bone_shield_mesh = Node3D.new()
	bone_shield_mesh.position = Vector3(0.0, 1.05, -0.34)
	bone_shield_mesh.visible = false
	visual_pivot.add_child(bone_shield_mesh)

	var bone_mat: StandardMaterial3D = StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.92, 0.95, 0.98)
	bone_mat.emission_enabled = true
	bone_mat.emission = Color(0.15, 0.22, 0.32)
	bone_mat.emission_energy_multiplier = 0.35

	var spine_mesh: CylinderMesh = CylinderMesh.new()
	spine_mesh.top_radius = 0.055
	spine_mesh.bottom_radius = 0.065
	spine_mesh.height = 0.14
	for i: int in range(6):
		var seg: MeshInstance3D = MeshInstance3D.new()
		seg.mesh = spine_mesh
		seg.material_override = bone_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.position = Vector3(0.0, -0.35 + float(i) * 0.15, -0.02 + sin(float(i) * 0.45) * 0.03)
		bone_shield_mesh.add_child(seg)

	var rib_mesh: TorusMesh = TorusMesh.new()
	rib_mesh.inner_radius = 0.22
	rib_mesh.outer_radius = 0.29
	rib_mesh.rings = 14
	rib_mesh.ring_segments = 6
	for i: int in range(4):
		var rib: MeshInstance3D = MeshInstance3D.new()
		rib.mesh = rib_mesh
		rib.material_override = bone_mat
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rib.position = Vector3(0.0, -0.22 + float(i) * 0.17, 0.14)
		rib.scale = Vector3(1.15, 0.35, 0.85)
		bone_shield_mesh.add_child(rib)

	var core_inst: MeshInstance3D = MeshInstance3D.new()
	var core_sphere: SphereMesh = SphereMesh.new()
	core_sphere.radius = 0.09
	core_sphere.height = 0.18
	core_inst.mesh = core_sphere
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.22, 0.74, 0.97)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.22, 0.74, 0.97)
	core_mat.emission_energy_multiplier = 1.5
	core_inst.material_override = core_mat
	core_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_inst.position = Vector3(0.0, 0.1, -0.09)
	bone_shield_mesh.add_child(core_inst)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0.0, 1.65, 0.0)
	camera_pivot.rotation.y = cam_yaw
	add_child(camera_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = target_zoom
	spring_arm.margin = 0.35
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(get_rid())
	spring_arm.rotation.x = cam_pitch
	camera_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.current = true
	camera.fov = 60.0
	camera.near = 0.15
	camera.far = 68.0
	camera.position = Vector3.ZERO
	spring_arm.add_child(camera)
	# Reassert the player follow camera after entering the active scene/viewport.
	camera.make_current()

func set_render_distance(far_dist: float) -> void:
	if camera != null:
		camera.far = clampf(far_dist, 48.0, 180.0)

func release_mouse_look() -> void:
	if mouse_look:
		mouse_look = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			release_mouse_look()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				left_press_over_ui = get_viewport().gui_get_hovered_control() != null
				left_drag_pending = not left_press_over_ui
				left_drag_look = false
				left_press_position = mb.position
			else:
				if left_drag_look:
					left_drag_look = false
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_look else Input.MOUSE_MODE_VISIBLE
				elif left_drag_pending and not left_press_over_ui and get_viewport().gui_get_hovered_control() == null and not mouse_look:
					_try_click_world(mb.position)
				left_drag_pending = false
				left_press_over_ui = false
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if left_drag_pending and not left_drag_look and mm.position.distance_to(left_press_position) >= 6.0:
			left_drag_look = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if mouse_look or left_drag_look:
			cam_yaw -= mm.relative.x * 0.0045
			cam_pitch = clampf(cam_pitch - mm.relative.y * 0.0035, -1.05, 0.28)
			if camera_pivot != null:
				camera_pivot.rotation.y = cam_yaw
			if spring_arm != null:
				spring_arm.rotation.x = cam_pitch

func clear_target() -> void:
	if selected_target != null:
		selected_target = null
		target_changed.emit(null)

func set_selected_target(enemy: ZoneEnemy) -> void:
	if selected_target != enemy:
		selected_target = enemy
		target_changed.emit(enemy)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			mouse_look = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_zoom = maxf(3.2, target_zoom - 0.95)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_zoom = minf(22.0, target_zoom + 0.95)

func _try_click_world(screen_pos: Vector2) -> void:
	if camera == null or not is_inside_tree():
		return
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 50.0, 16 | 4)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	if collider is Area3D:
		var area: Area3D = collider as Area3D
		if area.has_meta("merchant_npc"):
			merchant_clicked.emit()
			return
		if area.has_meta("loot_pickup"):
			var pickup: LootPickup = area.get_meta("loot_pickup") as LootPickup
			if pickup != null and is_instance_valid(pickup):
				loot_clicked.emit(pickup)
			return
		if area.has_meta("zone_enemy"):
			var enemy: ZoneEnemy = area.get_meta("zone_enemy") as ZoneEnemy
			if enemy != null and is_instance_valid(enemy) and not enemy.dead:
				set_selected_target(enemy)

func _process(delta: float) -> void:
	if camera_pivot != null:
		var target_cam_y: float = global_position.y + 1.65
		if not cam_y_init or absf(target_cam_y - cam_smooth_y) > 4.0:
			cam_smooth_y = target_cam_y
			cam_y_init = true
		else:
			cam_smooth_y = lerpf(cam_smooth_y, target_cam_y, minf(1.0, delta * 16.0))
		camera_pivot.position.y = cam_smooth_y - global_position.y
	if spring_arm != null:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_zoom, minf(1.0, delta * 14.0))
	if bone_shield_mesh != null:
		bone_shield_mesh.visible = spell_effects_enabled and bone_shield_timer > 0.0 and not dead
		if bone_shield_mesh.visible:
			bone_shield_mesh.position.y = 1.05 + sin(Time.get_ticks_msec() * 0.005) * 0.04

func _physics_process(delta: float) -> void:
	stats_emit_timer += delta
	skull_cooldown = maxf(0.0, skull_cooldown - delta)
	nova_cooldown = maxf(0.0, nova_cooldown - delta)
	shield_cooldown = maxf(0.0, shield_cooldown - delta)
	heal_cooldown = maxf(0.0, heal_cooldown - delta)
	recall_cooldown = maxf(0.0, recall_cooldown - delta)
	bone_shield_timer = maxf(0.0, bone_shield_timer - delta)
	action_lock_timer = maxf(0.0, action_lock_timer - delta)

	var buff_expired: bool = false
	if scroll_power_timer > 0.0:
		scroll_power_timer = maxf(0.0, scroll_power_timer - delta)
		if scroll_power_timer <= 0.0:
			buff_expired = true
	if scroll_armor_timer > 0.0:
		scroll_armor_timer = maxf(0.0, scroll_armor_timer - delta)
		if scroll_armor_timer <= 0.0:
			buff_expired = true
	if buff_expired:
		buffs_changed.emit()

	if dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			dead = false
			hp = max_hp
			mana = max_mana
			global_position = Vector3(0.0, WorldData.get_terrain_height(0.0, 0.0) + 0.05, 0.0)
			velocity = Vector3.ZERO
			_refresh_environment_cache()
			_play_clip("Idle_Weapon", 1.0)
			message_logged.emit("Некромант возрождён в Святилище")
		if stats_emit_timer >= 0.10:
			stats_emit_timer = 0.0
			_emit_stats_if_changed()
		return

	var current_xz: Vector2 = Vector2(global_position.x, global_position.z)
	environment_cache_timer -= delta
	if not environment_cache_valid or environment_cache_timer <= 0.0 or current_xz.distance_squared_to(cached_environment_xz) > 4.0:
		# Sample terrain and water at 10 Hz; teleports still call the public refresh method.
		_refresh_environment_cache()
	var terrain_y: float = cached_terrain_height
	var water_y: float = cached_water_level
	var water_depth: float = (water_y - terrain_y) if water_y > -500.0 else 0.0
	var in_shallow_water: bool = water_y > -500.0 and water_depth > 0.10 and global_position.y <= water_y + 0.25
	is_swimming = water_y > -500.0 and water_depth > 0.90 and global_position.y <= water_y + 0.15

	var jump_pressed: bool = Input.is_action_just_pressed("jump")
	if is_swimming:
		var target_swim_y: float = water_y - 0.68
		if jump_pressed:
			velocity.y = JUMP_VELOCITY * 0.85
			is_swimming = false
		else:
			velocity.y = clampf((target_swim_y - global_position.y) * 8.5, -5.0, 5.0)
	elif is_on_floor():
		if jump_pressed:
			velocity.y = JUMP_VELOCITY
		else:
			velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	var fb_input: float = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var lr_input: float = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var direction: Vector3 = Vector3.ZERO
	var is_turning: bool = false

	if mouse_look:
		var cam_basis: Basis = Basis(Vector3.UP, cam_yaw)
		direction = cam_basis * Vector3(lr_input, 0.0, -fb_input)
	else:
		if absf(lr_input) > 0.01:
			cam_yaw -= lr_input * TURN_SPEED * delta
			if camera_pivot != null:
				camera_pivot.rotation.y = cam_yaw
			is_turning = true
		var cam_basis: Basis = Basis(Vector3.UP, cam_yaw)
		direction = cam_basis * Vector3(0.0, 0.0, -fb_input)

	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()
	else:
		direction = Vector3.ZERO

	var is_sprinting: bool = Input.is_action_pressed("sprint") or Input.is_key_pressed(KEY_SHIFT)
	var shield_boost: float = 1.18 if bone_shield_timer > 0.0 else 1.0
	var water_speed_mult: float = 0.70 if is_swimming else (0.84 if in_shallow_water else 1.0)
	var target_speed: float = (RUN_SPEED if is_sprinting else WALK_SPEED) * shield_boost * water_speed_mult
	var grounded_or_swim: bool = is_on_floor() or is_swimming

	if direction != Vector3.ZERO:
		if grounded_or_swim:
			velocity.x = direction.x * target_speed
			velocity.z = direction.z * target_speed
		else:
			velocity.x = lerpf(velocity.x, direction.x * target_speed, minf(1.0, delta * 5.2))
			velocity.z = lerpf(velocity.z, direction.z * target_speed, minf(1.0, delta * 5.2))
		var desired_yaw: float = atan2(direction.x, direction.z)
		model_yaw = lerp_angle(model_yaw, desired_yaw, minf(1.0, delta * 14.0))
	else:
		if grounded_or_swim:
			velocity.x = move_toward(velocity.x, 0.0, target_speed * 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, target_speed * 8.0 * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 2.2 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 2.2 * delta)
		if mouse_look or is_turning:
			model_yaw = lerp_angle(model_yaw, cam_yaw + PI, minf(1.0, delta * 14.0))

	if visual_pivot != null:
		visual_pivot.rotation.y = model_yaw

	move_and_slide()
	if not jump_pressed and not is_swimming and is_on_floor():
		# CharacterBody3D applies floor_snap_length during move_and_slide().
		velocity.y = 0.0

	var pos_xz: Vector2 = Vector2(global_position.x, global_position.z)
	if pos_xz.length() > WorldData.ARENA_RADIUS - 2.0:
		var clamped_xz: Vector2 = pos_xz.normalized() * (WorldData.ARENA_RADIUS - 2.0)
		global_position.x = clamped_xz.x
		global_position.z = clamped_xz.y
	terrain_y = cached_terrain_height
	if global_position.y < terrain_y - 0.65:
		global_position.y = terrain_y + 0.02
		if velocity.y < 0.0:
			velocity.y = 0.0

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var airborne_now: bool = not is_on_floor() and not is_swimming
	if was_airborne and not airborne_now:
		landing_squash = 0.16
	if airborne_now:
		airborne_time += delta
	else:
		airborne_time = 0.0
	was_airborne = airborne_now
	landing_squash = maxf(0.0, landing_squash - delta)

	if (is_swimming or in_shallow_water) and horiz_speed > 0.6:
		water_ripple_timer -= delta
		if water_ripple_timer <= 0.0:
			water_ripple_timer = 0.34 if is_swimming else 0.42
			_spawn_water_ripple(global_position.x, global_position.z, water_y)

	if selected_target != null:
		if not is_instance_valid(selected_target) or global_position.distance_squared_to(selected_target.global_position) > 3025.0:
			clear_target()

	_update_movement_animation(horiz_speed, is_sprinting, is_turning, airborne_now, delta)
	if stats_emit_timer >= 0.10:
		stats_emit_timer = 0.0
		_emit_stats_if_changed()

func _spawn_water_ripple(wx: float, wz: float, water_y: float) -> void:
	if not is_inside_tree():
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 18
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(0.45, 0.08, 0.45)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.90, 0.98, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	scene_root.add_child(ring)
	ring.global_position = Vector3(wx, water_y + 0.04, wz)
	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(2.2, 0.08, 2.2), 0.55)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)

func _update_movement_animation(actual_speed: float, is_sprinting: bool, is_turning: bool = false, airborne_now: bool = false, delta: float = 0.016) -> void:
	if model_root != null:
		var target_pitch: float = 0.0
		var target_y_off: float = 0.0
		var target_scale_mult: Vector3 = Vector3.ONE
		if is_swimming:
			target_pitch = 0.24 if actual_speed > 0.4 else 0.08
			target_y_off = sin(Time.get_ticks_msec() * 0.006) * 0.06
		elif airborne_now:
			target_pitch = clampf(-velocity.y * 0.020, -0.18, 0.14)
			var stretch: float = clampf(absf(velocity.y) / JUMP_VELOCITY, 0.0, 1.0) * 0.05
			target_scale_mult = Vector3(1.0 - stretch * 0.4, 1.0 + stretch, 1.0 - stretch * 0.4)
		elif landing_squash > 0.0:
			var sq: float = landing_squash / 0.16
			target_scale_mult = Vector3(1.0 + sq * 0.06, 1.0 - sq * 0.10, 1.0 + sq * 0.06)

		model_root.rotation.x = lerpf(model_root.rotation.x, target_pitch, minf(1.0, delta * 12.0))
		model_root.position.y = lerpf(model_root.position.y, base_model_y + target_y_off, minf(1.0, delta * 12.0))
		model_root.scale = model_root.scale.lerp(base_model_scale * target_scale_mult, minf(1.0, delta * 14.0))

	if anim_player == null or action_lock_timer > 0.0:
		return
	if airborne_now:
		if actual_speed > 1.4:
			_play_clip("Run", 0.50)
		else:
			_play_clip("Idle_Weapon", 0.65)
		return
	if is_swimming:
		if actual_speed > 0.4:
			_play_clip("Run", 0.85)
		else:
			_play_clip("Idle_Weapon", 0.75)
		return
	var moving: bool = actual_speed > 0.35
	if not moving:
		if is_turning:
			_play_clip("Walk", 0.9)
		else:
			_play_clip("Idle_Weapon", 1.0)
		return
	if is_sprinting or actual_speed > 8.6:
		_play_clip("Run", clampf(actual_speed / 7.2, 0.85, 1.55))
	else:
		_play_clip("Walk", clampf(actual_speed / 4.2, 0.85, 1.65))

func _play_clip(clip_name: String, speed_scale: float = 1.0, force_restart: bool = false) -> void:
	if anim_player == null:
		return
	var target_clip: String = clip_name
	if not anim_player.has_animation(target_clip):
		if target_clip == "Walk" and anim_player.has_animation("Run"):
			target_clip = "Run"
		elif anim_player.has_animation("Idle_Weapon"):
			target_clip = "Idle_Weapon"
		elif anim_player.has_animation("Idle"):
			target_clip = "Idle"
		else:
			return
	if force_restart or anim_player.current_animation != target_clip or not anim_player.is_playing():
		anim_player.play(target_clip, 0.14)
	anim_player.speed_scale = speed_scale

func play_cast_animation() -> void:
	action_lock_timer = 0.42
	_play_clip("Spell1", 1.35, true)

func take_damage(amount: float) -> void:
	if dead:
		return
	var r: float = Vector2(global_position.x, global_position.z).length()
	if r <= WorldData.SAFE_ZONE_RADIUS:
		return
	var final_dmg: float = amount
	if armor_rating > 0:
		var armor_mit: float = minf(0.65, float(armor_rating) / (float(armor_rating) + 120.0))
		final_dmg *= (1.0 - armor_mit)
	if bone_shield_timer > 0.0:
		var reduction: float = 0.55 if bone_shield_rank >= 2 else 0.45
		final_dmg *= (1.0 - reduction)
	hp = maxf(0.0, hp - maxf(1.0, final_dmg))
	var audio_node: ProceduralAudio = get_node_or_null("../ProceduralAudio") as ProceduralAudio
	if audio_node != null:
		audio_node.play_hit()
	if hp <= 0.0:
		dead = true
		respawn_timer = 2.5
		_play_clip("Death", 1.0, true)
		message_logged.emit("Некромант пал! Возрождение в Святилище...")
	elif action_lock_timer <= 0.0:
		action_lock_timer = 0.25
		_play_clip("RecieveHit", 1.2, true)
	_emit_stats_if_changed()

func on_minion_dealt_damage(dmg_amount: float) -> void:
	if dead or minion_vampirism_ratio <= 0.0:
		return
	hp = minf(max_hp, hp + dmg_amount * minion_vampirism_ratio)

func consume_item(effect_id: String) -> bool:
	if dead:
		return false
	if effect_id == "potion_hp":
		hp = minf(max_hp, hp + max_hp * 0.55)
		_spawn_pulse_ring(global_position, Color(0.92, 0.24, 0.30), 2.5)
		message_logged.emit("Здоровье восстановлено зельем!")
		return true
	if effect_id == "potion_mana":
		mana = minf(max_mana, mana + max_mana * 0.60)
		_spawn_pulse_ring(global_position, Color(0.22, 0.62, 0.98), 2.5)
		message_logged.emit("Мана восстановлена флаконом!")
		return true
	if effect_id == "scroll_power":
		scroll_power_timer = 60.0
		_spawn_pulse_ring(global_position, Color(0.75, 0.42, 0.98), 3.0)
		message_logged.emit("Свиток тёмной мощи активен (60с)!")
		buffs_changed.emit()
		return true
	if effect_id == "scroll_armor":
		scroll_armor_timer = 60.0
		_spawn_pulse_ring(global_position, Color(0.92, 0.78, 0.28), 3.0)
		message_logged.emit("Свиток костяной брони активен (60с)!")
		buffs_changed.emit()
		return true
	return false

func spend_mana(amount: float) -> bool:
	var r: float = Vector2(global_position.x, global_position.z).length()
	if r <= WorldData.SAFE_ZONE_RADIUS:
		return true
	var final_cost: float = amount * mana_cost_mult
	if mana < final_cost:
		message_logged.emit("Недостаточно маны!")
		return false
	mana -= final_cost
	return true

func cast_skull() -> void:
	if dead or skull_cooldown > 0.0:
		return
	var cost: float = maxf(6.0, 12.0 - float(skull_mastery_rank) * 2.0)
	if not spend_mana(cost):
		return
	skull_cooldown = 0.6
	play_cast_animation()

	var target: ZoneEnemy = null
	if selected_target != null and is_instance_valid(selected_target) and not selected_target.dead and selected_target.visible:
		if global_position.distance_squared_to(selected_target.global_position) <= 900.0:
			target = selected_target
	if target == null:
		target = _nearest_enemy(24.0)
		if target != null:
			set_selected_target(target)
	var target_pos: Vector3
	if target != null:
		target_pos = target.global_position
		var dir: Vector3 = target_pos - global_position
		model_yaw = atan2(dir.x, dir.z)
		if visual_pivot != null:
			visual_pivot.rotation.y = model_yaw
	else:
		var forward_dir: Vector3 = Vector3(sin(model_yaw), 0.0, cos(model_yaw))
		target_pos = global_position + forward_dir * 16.0

	var is_crit: bool = spell_crit_chance > 0.0 and randf() < spell_crit_chance
	var dmg: float = spell_power * 1.15 * (1.75 if is_crit else 1.0)
	if is_crit and target != null:
		message_logged.emit("Крит! Синий череп (%d)" % roundi(dmg))
	_spawn_blue_skull_projectile(target, target_pos, dmg)
	_emit_stats_if_changed()

func cast_bone_blast() -> void:
	if dead or nova_cooldown > 0.0:
		return
	if not spend_mana(26.0):
		return
	nova_cooldown = maxf(2.5, 6.0 - nova_cd_reduction)
	play_cast_animation()
	_spawn_pulse_ring(global_position, Color(0.51, 0.55, 0.97), 7.5)

	var is_crit: bool = spell_crit_chance > 0.0 and randf() < spell_crit_chance
	var dmg: float = spell_power * 1.45 * nova_power_mult * (1.75 if is_crit else 1.0)
	var hit_total: float = 0.0
	var active_enemy_snapshot: Array[Node3D] = []
	active_enemy_snapshot.append_array(WorldData.get_active_enemies())
	for enemy_node: Node3D in active_enemy_snapshot:
		var enemy: ZoneEnemy = enemy_node as ZoneEnemy
		if enemy != null and is_instance_valid(enemy) and not enemy.dead and global_position.distance_squared_to(enemy.global_position) <= 60.84:
			enemy.apply_slow(4.0)
			enemy.take_damage(dmg)
			hit_total += dmg
	if is_crit and hit_total > 0.0:
		message_logged.emit("Крит! Костяной взрыв (%d)" % roundi(dmg))
	if dark_pact_rank > 0 and hit_total > 0.0:
		hp = minf(max_hp, hp + hit_total * (0.25 * float(dark_pact_rank)))
	_emit_stats_if_changed()

func cast_bone_shield() -> void:
	if dead:
		return
	if bone_shield_rank <= 0:
		message_logged.emit("Сначала изучите талант «Костяной щит» [N]!")
		return
	if shield_cooldown > 0.0:
		return
	if not spend_mana(18.0):
		return
	shield_cooldown = 12.0
	bone_shield_timer = 6.5
	_spawn_pulse_ring(global_position, Color(0.88, 0.92, 0.98), 3.6)
	message_logged.emit("Костяной щит активен!")
	_emit_stats_if_changed()

func cast_dark_heal() -> void:
	if dead or heal_cooldown > 0.0:
		return
	if not spend_mana(22.0):
		return
	heal_cooldown = 8.0
	play_cast_animation()
	var heal_amt: float = (max_hp * 0.35 + spell_power * 0.8) * heal_mult
	hp = minf(max_hp, hp + heal_amt)
	for ally_node: Node3D in WorldData.get_cached_minions():
		var minion: UndeadMinion = ally_node as UndeadMinion
		if minion != null:
			minion.heal(minion.max_hp * 0.45 * heal_mult)
	_spawn_pulse_ring(global_position, Color(0.29, 0.87, 0.50), 4.4)
	message_logged.emit("Тёмное лечение применено")
	_emit_stats_if_changed()

func _nearest_enemy(max_distance: float) -> ZoneEnemy:
	if not is_inside_tree():
		return null
	var best: ZoneEnemy = null
	var best_d_sq: float = max_distance * max_distance
	for node: Node3D in WorldData.get_active_enemies():
		var enemy: ZoneEnemy = node as ZoneEnemy
		if enemy != null and is_instance_valid(enemy) and not enemy.dead and enemy.visible:
			var d_sq: float = global_position.distance_squared_to(enemy.global_position)
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best = enemy
	return best

func _create_skull_projectile_node() -> Node3D:
	var skull_root: Node3D = Node3D.new()
	var cranium: MeshInstance3D = MeshInstance3D.new()
	cranium.mesh = _skull_cranium_mesh
	cranium.material_override = _skull_bone_mat
	cranium.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skull_root.add_child(cranium)

	var jaw: MeshInstance3D = MeshInstance3D.new()
	jaw.mesh = _skull_jaw_mesh
	jaw.position = Vector3(0.0, -0.20, 0.10)
	jaw.material_override = _skull_bone_mat
	jaw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skull_root.add_child(jaw)

	# Both eyes share one MultiMesh draw instead of two separate MeshInstances.
	var eyes_mm: MultiMesh = MultiMesh.new()
	eyes_mm.transform_format = MultiMesh.TRANSFORM_3D
	eyes_mm.mesh = _skull_eye_mesh
	eyes_mm.instance_count = 2
	eyes_mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(-0.10, 0.04, 0.25)))
	eyes_mm.set_instance_transform(1, Transform3D(Basis.IDENTITY, Vector3(0.10, 0.04, 0.25)))
	var eyes: MultiMeshInstance3D = MultiMeshInstance3D.new()
	eyes.multimesh = eyes_mm
	eyes.material_override = _skull_eye_mat
	eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skull_root.add_child(eyes)

	var trail: MeshInstance3D = MeshInstance3D.new()
	trail.mesh = _skull_trail_mesh
	trail.rotation.x = PI * 0.5
	trail.position = Vector3(0.0, 0.0, -0.48)
	trail.material_override = _skull_flame_mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skull_root.add_child(trail)
	return skull_root

func _acquire_skull_projectile(scene_root: Node) -> Node3D:
	var skull_root: Node3D = null
	while not _skull_projectile_pool.is_empty():
		var candidate: Node3D = _skull_projectile_pool.pop_back()
		if is_instance_valid(candidate):
			skull_root = candidate
			break
	if skull_root == null:
		skull_root = _create_skull_projectile_node()
	if skull_root.get_parent() != scene_root:
		if skull_root.get_parent() != null:
			skull_root.reparent(scene_root)
		else:
			scene_root.add_child(skull_root)
	skull_root.visible = true
	skull_root.rotation = Vector3.ZERO
	return skull_root

static func _release_skull_projectile(skull_root: Node3D) -> void:
	if not is_instance_valid(skull_root):
		return
	skull_root.visible = false
	var parent: Node = skull_root.get_parent()
	if parent != null:
		parent.remove_child(skull_root)
	if _skull_projectile_pool.size() < 4:
		_skull_projectile_pool.append(skull_root)
	else:
		skull_root.queue_free()

func _spawn_blue_skull_projectile(target: ZoneEnemy, target_pos: Vector3, dmg: float) -> void:
	if not is_inside_tree() or not spell_effects_enabled:
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	_ensure_skull_resources()

	var skull_root: Node3D = _acquire_skull_projectile(scene_root)
	var start_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var end_pos: Vector3 = target_pos + Vector3(0.0, 1.0, 0.0)
	skull_root.global_position = start_pos
	var to_end: Vector3 = end_pos - start_pos
	if to_end.length_squared() > 0.001 and absf(to_end.normalized().dot(Vector3.UP)) < 0.99:
		skull_root.look_at(end_pos, Vector3.UP)
		skull_root.rotate_y(PI)

	var dist: float = start_pos.distance_to(end_pos)
	var travel_time: float = clampf(dist / 22.0, 0.12, 0.75)
	var tween: Tween = create_tween()
	tween.tween_property(skull_root, "global_position", end_pos, travel_time)
	tween.tween_callback(_on_skull_impact.bind(skull_root, target, end_pos, dmg))

func _on_skull_impact(skull_root: Node3D, target: ZoneEnemy, impact_pos: Vector3, dmg: float) -> void:
	if is_instance_valid(skull_root):
		_release_skull_projectile(skull_root)
	if not is_inside_tree():
		return
	var hit_total: float = 0.0
	if target != null and is_instance_valid(target) and not target.dead:
		target.take_damage(dmg)
		hit_total += dmg
	if frost_nova_skull_rank > 0:
		_spawn_pulse_ring(impact_pos, Color(0.22, 0.74, 0.97), 4.5)
		var active_enemy_snapshot: Array[Node3D] = []
		active_enemy_snapshot.append_array(WorldData.get_active_enemies())
		for node: Node3D in active_enemy_snapshot:
			var other: ZoneEnemy = node as ZoneEnemy
			if other != null and is_instance_valid(other) and not other.dead and other != target:
				if other.global_position.distance_squared_to(impact_pos) <= 21.16:
					other.apply_slow(3.0)
					var splash: float = dmg * 0.55
					other.take_damage(splash)
					hit_total += splash
	else:
		_spawn_pulse_ring(impact_pos, Color(0.22, 0.74, 0.97), 1.6)
	if dark_pact_rank > 0 and hit_total > 0.0:
		hp = minf(max_hp, hp + hit_total * (0.25 * float(dark_pact_rank)))

func _spawn_pulse_ring(center: Vector3, color: Color, max_radius: float) -> void:
	if not is_inside_tree():
		return
	if not spell_effects_enabled:
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(0.3, 0.15, 0.3)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat

	scene_root.add_child(ring)
	var gy: float = WorldData.ground_height_at(center.x, center.z)
	ring.global_position = Vector3(center.x, gy + 0.12, center.z)

	var tween: Tween = ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(max_radius, 0.15, max_radius), 0.48)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.48)
	tween.chain().tween_callback(ring.queue_free)
