extends CharacterBody3D
class_name UndeadMinion

const MODELS := {
	"minion": "res://assets/models/Skeleton_Minion_GameReady.glb",
	"tank": "res://assets/models/Skeleton_Warrior_GameReady.glb",
	"mage": "res://assets/models/Skeleton_Mage_GameReady.glb",
	"crossbow": "res://assets/models/Skeleton_Rogue_GameReady.glb"
}
var unit_type := "minion"
var hp := 85.0
var damage := 13.0
var attack_range := 2.1
var attack_cooldown := 0.0
var follow_index := 0
var owner_player: Node3D
var model_root: Node3D
var anim_player: AnimationPlayer

func setup(kind: String, owner: Node3D, index: int) -> void:
	unit_type = kind
	owner_player = owner
	follow_index = index
	match unit_type:
		"tank":
			hp = 180.0
			damage = 18.0
		"mage":
			hp = 70.0
			damage = 24.0
			attack_range = 13.0
		"crossbow":
			hp = 75.0
			damage = 20.0
			attack_range = 15.0
		_:
			hp = 95.0
			damage = 14.0
			attack_range = 2.2

func _ready() -> void:
	add_to_group("minions")
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.55
	body_shape.shape = capsule
	body_shape.position.y = 0.78
	add_child(body_shape)
	var packed := load(MODELS.get(unit_type, MODELS.minion)) as PackedScene
	if packed:
		model_root = packed.instantiate() as Node3D
		add_child(model_root)
		anim_player = _find_anim(model_root)
	else:
		var mesh := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		mesh.mesh = capsule
		mesh.position.y = 0.8
		add_child(mesh)
	floor_snap_length = 0.3

func _find_anim(root: Node) -> AnimationPlayer:
	for child in root.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null

func _physics_process(delta: float) -> void:
	if not is_instance_valid(owner_player):
		return
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	var target := _nearest_enemy(attack_range + 8.0)
	var desired := owner_player.global_position + _formation_offset()
	var moving := false
	if target and global_position.distance_to(target.global_position) <= attack_range:
		if attack_cooldown <= 0.0:
			if unit_type == "mage" or unit_type == "crossbow":
				target.take_damage(damage)
			else:
				target.take_damage(damage)
			attack_cooldown = 1.25
	elif target and global_position.distance_to(target.global_position) < 18.0:
		desired = target.global_position
	if global_position.distance_to(desired) > 1.7:
		var dir := (desired - global_position).normalized()
		velocity.x = dir.x * 5.4
		velocity.z = dir.z * 5.4
		if dir.length() > 0.1:
			look_at(Vector3(global_position.x + dir.x, global_position.y, global_position.z + dir.z), Vector3.UP)
		moving = true
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	_update_animation(Vector2(velocity.x, velocity.z).length(), moving)

func _formation_offset() -> Vector3:
	var row := int(follow_index / 6)
	var col := follow_index % 6
	return Vector3((col - 2.5) * 1.45, 0, 2.8 + row * 1.8)

func _nearest_enemy(limit: float) -> Node3D:
	var best: Node3D
	var best_d := limit
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Node3D:
			var d := global_position.distance_to(node.global_position)
			if d < best_d:
				best_d = d
				best = node
	return best

func _update_animation(actual_speed: float, moving: bool) -> void:
	if not anim_player:
		return
	var walk := "MovementBasic_Walking_A"
	var run := "MovementBasic_Running_A"
	var clip := run if actual_speed > 6.0 else walk
	if not moving:
		clip = "Weapon_Ready"
	if anim_player.has_animation(clip):
		if anim_player.current_animation != clip:
			anim_player.play(clip)
		anim_player.speed_scale = clampf(actual_speed / (4.0 if clip == walk else 6.0), 0.6, 2.0) if moving else 1.0

func take_damage(amount: float) -> void:
	hp -= amount
	if hp <= 0.0:
		queue_free()
