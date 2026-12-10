extends CharacterBody3D
class_name NecromancerPlayer

signal stats_changed(hp: float, max_hp: float, mana: float, max_mana: float)

const MODEL := "res://assets/models/Necromancer.gltf"
const WALK_SPEED := 6.0
const RUN_SPEED := 9.0
const JUMP_VELOCITY := 5.2
var hp := 280.0
var max_hp := 300.0
var mana := 140.0
var max_mana := 175.0
var spell_power := 46.0
var mouse_look := false
var yaw := 0.0
var pitch := -0.28
var zoom := 8.0
var model_root: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var anim_player: AnimationPlayer
var attack_cooldown := 0.0

func _ready() -> void:
	add_to_group("player")
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	body_shape.shape = capsule
	body_shape.position.y = 0.9
	add_child(body_shape)
	_build_visual()
	_build_camera()
	floor_snap_length = 0.35
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

func _build_visual() -> void:
	var scene := load(MODEL) as PackedScene
	if scene:
		model_root = scene.instantiate() as Node3D
		add_child(model_root)
		model_root.scale = Vector3.ONE * 1.0
		anim_player = _find_animation_player(model_root)
	else:
		_add_fallback_body(Color(0.18, 0.24, 0.38))
	if model_root:
		model_root.position.y = 0.0

func _find_animation_player(root: Node) -> AnimationPlayer:
	for child in root.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null

func _add_fallback_body(color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.9
	mesh.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	mesh.position.y = 0.95
	add_child(mesh)

func _build_camera() -> void:
	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = zoom
	spring_arm.margin = 0.2
	spring_arm.position = Vector3(0, 1.65, 0)
	spring_arm.rotation.x = pitch
	add_child(spring_arm)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 70.0
	spring_arm.add_child(camera)
	camera.position = Vector3(0, 0, 0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			mouse_look = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_look else Input.MOUSE_MODE_VISIBLE
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(3.0, zoom - 0.65)
			var zoom_tween := create_tween()
			zoom_tween.tween_property(spring_arm, "spring_length", zoom, 0.18)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(15.0, zoom + 0.65)
			var zoom_tween := create_tween()
			zoom_tween.tween_property(spring_arm, "spring_length", zoom, 0.18)
	elif event is InputEventMouseMotion and mouse_look:
		yaw -= event.relative.x * 0.004
		pitch = clampf(pitch - event.relative.y * 0.003, -0.95, 0.25)
		rotation.y = yaw
		spring_arm.rotation.x = pitch

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 7.0 * delta)
	move_and_slide()
	_update_animation(Vector2(velocity.x, velocity.z).length())
	mana = minf(max_mana, mana + 5.5 * delta)
	stats_changed.emit(hp, max_hp, mana, max_mana)

func _update_animation(actual_speed: float) -> void:
	if not anim_player:
		return
	var moving := actual_speed > 0.25
	var clip := "MovementBasic_Running_A" if actual_speed > 6.5 else "MovementBasic_Walking_A"
	if not moving:
		clip = "Idle_Weapon"
	if anim_player.has_animation(clip):
		if anim_player.current_animation != clip:
			anim_player.play(clip)
		if moving:
			var nominal := 3.0 if clip.contains("Walking") else 5.0
			anim_player.speed_scale = clampf(actual_speed / nominal, 0.65, 2.2)
		else:
			anim_player.speed_scale = 1.0

func take_damage(amount: float) -> void:
	hp = maxf(0.0, hp - amount)
	stats_changed.emit(hp, max_hp, mana, max_mana)

func spend_mana(amount: float) -> bool:
	if mana < amount:
		return false
	mana -= amount
	return true

func cast_skull() -> void:
	if not spend_mana(18.0):
		return
	var target := _nearest_enemy(22.0)
	if target:
		target.take_damage(spell_power * 1.15)
		_spawn_projectile(target.global_position, Color(0.2, 0.65, 1.0))
	stats_changed.emit(hp, max_hp, mana, max_mana)

func cast_bone_blast() -> void:
	if not spend_mana(32.0):
		return
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node3D and global_position.distance_to(enemy.global_position) < 7.0:
			enemy.take_damage(spell_power * 0.75)
	stats_changed.emit(hp, max_hp, mana, max_mana)

func _nearest_enemy(max_distance: float) -> Node3D:
	var best: Node3D
	var best_d := max_distance
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Node3D:
			var d := global_position.distance_to(node.global_position)
			if d < best_d:
				best_d = d
				best = node
	return best

func _spawn_projectile(target: Vector3, color: Color) -> void:
	var orb := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	orb.material_override = mat
	get_tree().current_scene.add_child(orb)
	orb.global_position = global_position + Vector3.UP * 1.4
	var tween := create_tween()
	tween.tween_property(orb, "global_position", target + Vector3.UP, 0.22)
	tween.tween_callback(orb.queue_free)
