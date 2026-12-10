extends CharacterBody3D
class_name ZoneEnemy

var enemy_name := "Степной хищник"
var max_hp := 80.0
var hp := 80.0
var damage := 10.0
var move_speed := 3.2
var attack_range := 2.0
var attack_cooldown := 0.0
var boss := false
var hp_bar: ProgressBar
var label: Label3D
var visual: Node3D

func configure(title: String, health: float, hit_damage: float, speed: float, is_boss: bool, tint: Color) -> void:
	enemy_name = title
	max_hp = health
	hp = health
	damage = hit_damage
	move_speed = speed
	boss = is_boss
	if is_instance_valid(visual):
		visual.queue_free()
		visual = null
	_build_visual(tint)

func _ready() -> void:
	add_to_group("enemies")
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.58 if boss else 0.38
	capsule.height = 2.3 if boss else 1.5
	body_shape.shape = capsule
	body_shape.position.y = capsule.height * 0.5
	add_child(body_shape)
	floor_snap_length = 0.3
	if visual == null:
		_build_visual(Color(0.48, 0.28, 0.18))

func _build_visual(tint: Color) -> void:
	visual = Node3D.new()
	add_child(visual)
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.62 if boss else 0.42
	mesh.height = 2.4 if boss else 1.55
	body.mesh = mesh
	body.position.y = mesh.height * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.9
	body.material_override = mat
	visual.add_child(body)
	label = Label3D.new()
	label.text = enemy_name
	label.position.y = mesh.height + 0.55
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	visual.add_child(label)
	hp_bar = ProgressBar.new()
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(110, 12)
	var canvas := SubViewport.new()
	canvas.size = Vector2i(120, 20)
	canvas.transparent_bg = true
	canvas.add_child(hp_bar)
	var sprite := Sprite3D.new()
	sprite.texture = canvas.get_texture()
	sprite.position.y = mesh.height + 0.25
	sprite.pixel_size = 0.01
	visual.add_child(canvas)
	visual.add_child(sprite)

func _physics_process(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not player:
		return
	var nearest: Node3D = player
	var nearest_d := global_position.distance_to(player.global_position)
	for ally in get_tree().get_nodes_in_group("minions"):
		if ally is Node3D:
			var d := global_position.distance_to(ally.global_position)
			if d < nearest_d:
				nearest_d = d
				nearest = ally
	if nearest_d > attack_range:
		var dir := (nearest.global_position - global_position).normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		look_at(Vector3(nearest.global_position.x, global_position.y, nearest.global_position.z), Vector3.UP)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		if attack_cooldown <= 0.0:
			if nearest.has_method("take_damage"):
				nearest.take_damage(damage)
			attack_cooldown = 1.35
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()

func take_damage(amount: float) -> void:
	hp = maxf(0.0, hp - amount)
	if is_instance_valid(hp_bar):
		hp_bar.value = hp
	if hp <= 0.0:
		queue_free()
