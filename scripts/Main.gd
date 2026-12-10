extends Node3D

const PLAYER_SCENE := preload("res://scenes/Player.tscn")
const MINION_SCENE := preload("res://scenes/Minion.tscn")
const ENEMY_SCENE := preload("res://scenes/Enemy.tscn")
const HUD_SCENE := preload("res://scenes/HUD.tscn")
const MAX_ARMY := 18
const ZONES := [
	{"name":"Степной хищник","boss":"Вожак долины","hp":80.0,"damage":10.0,"speed":3.0,"color":Color(0.48,0.39,0.19),"radius":34.0},
	{"name":"Демон пустоши","boss":"Архидемон пепла","hp":115.0,"damage":14.0,"speed":3.1,"color":Color(0.55,0.13,0.08),"radius":82.0},
	{"name":"Болотный ползун","boss":"Древняя гидра топей","hp":155.0,"damage":17.0,"speed":2.8,"color":Color(0.22,0.38,0.12),"radius":130.0},
	{"name":"Каменный голем","boss":"Монолитный титан","hp":210.0,"damage":21.0,"speed":2.5,"color":Color(0.34,0.42,0.51),"radius":178.0},
	{"name":"Горный дракон","boss":"Владыка вершин","hp":195.0,"damage":24.0,"speed":3.1,"color":Color(0.34,0.14,0.52),"radius":226.0},
	{"name":"Береговой разоритель","boss":"Повелитель прибоя","hp":255.0,"damage":28.0,"speed":3.0,"color":Color(0.12,0.38,0.36),"radius":274.0}
]
var player: NecromancerPlayer
var hud: CanvasLayer
var minions: Array[Node] = []
var talent_ranks := {"minion_ranks":0,"tank_ranks":0,"mage_ranks":0,"crossbow_ranks":0,"legion":0,"bone_armor":0}
var mob_spawn_timer := 0.0

func _ready() -> void:
	_create_world()
	player = PLAYER_SCENE.instantiate() as NecromancerPlayer
	add_child(player)
	player.position = Vector3.ZERO
	hud = HUD_SCENE.instantiate() as CanvasLayer
	add_child(hud)
	hud.connect("summon_requested", _summon)
	hud.connect("skull_requested", player.cast_skull)
	hud.connect("nova_requested", player.cast_bone_blast)
	hud.connect("talent_allocated", _on_talent_allocated)
	player.stats_changed.connect(_update_hud)
	_spawn_zone_encounters()
	_update_hud(player.hp, player.max_hp, player.mana, player.max_mana)

func _create_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12,0.2,0.32)
	sky_mat.sky_horizon_color = Color(0.56,0.62,0.68)
	sky_mat.ground_bottom_color = Color(0.08,0.1,0.09)
	sky_mat.ground_horizon_color = Color(0.32,0.36,0.3)
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58,0.62,0.68)
	env.ambient_light_energy = 0.7
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-32,0)
	sun.light_energy = 1.25
	add_child(sun)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(650,650)
	ground_mesh.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.19,0.29,0.18)
	ground_mat.roughness = 1.0
	ground_mesh.material_override = ground_mat
	ground.add_child(ground_mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(650,1,650)
	collision.shape = shape
	collision.position.y = -0.5
	ground.add_child(collision)
	add_child(ground)
	_create_zone_rings()

func _create_zone_rings() -> void:
	for i in range(ZONES.size()):
		var data: Dictionary = ZONES[i]
		var ring := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = data.radius
		cylinder.bottom_radius = data.radius
		cylinder.height = 0.035
		ring.mesh = cylinder
		var mat := StandardMaterial3D.new()
		mat.albedo_color = data.color.darkened(0.25)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.35
		ring.material_override = mat
		ring.position.y = 0.025
		add_child(ring)

func _spawn_zone_encounters() -> void:
	for i in range(ZONES.size()):
		var data: Dictionary = ZONES[i]
		var angle := float(i) * TAU / float(ZONES.size())
		var center: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * (float(data.radius) * 0.62)
		for j in range(4):
			var enemy := ENEMY_SCENE.instantiate() as ZoneEnemy
			add_child(enemy)
			var offset := Vector3(cos(float(j)*1.57),0,sin(float(j)*1.57))*8.0
			enemy.position = center + offset + Vector3.UP * 0.8
			enemy.configure(data.name, data.hp * (1.0 + i * 0.22), data.damage, data.speed, false, data.color)
		var boss := ENEMY_SCENE.instantiate() as ZoneEnemy
		add_child(boss)
		boss.position = center + Vector3(12,0,12) + Vector3.UP
		boss.configure(data.boss, data.hp * 5.5, data.damage * 2.4, data.speed * 0.75, true, data.color.lightened(0.22))

func _summon(kind: String) -> void:
	var limit := _army_limit()
	if minions.size() >= limit or minions.size() >= MAX_ARMY:
		return
	var allowed := true
	match kind:
		"tank": allowed = talent_ranks.tank_ranks > 0
		"mage": allowed = talent_ranks.mage_ranks > 0
		"crossbow": allowed = talent_ranks.crossbow_ranks > 0
	if not allowed:
		return
	var count := 1
	if kind == "minion":
		count = 1 if talent_ranks.minion_ranks == 0 else mini(3 + talent_ranks.minion_ranks - 1, 6) + (2 if talent_ranks.legion > 0 else 0)
	elif kind == "tank":
		count = talent_ranks.tank_ranks
	elif kind == "mage":
		count = talent_ranks.mage_ranks
	elif kind == "crossbow":
		count = talent_ranks.crossbow_ranks
	count = mini(count, limit - minions.size())
	for i in range(count):
		var unit := MINION_SCENE.instantiate() as UndeadMinion
		unit.setup(kind, player, minions.size())
		add_child(unit)
		unit.global_position = player.global_position + Vector3(randf_range(-2.5,2.5),0,randf_range(2.0,4.0))
		minions.append(unit)
		unit.tree_exited.connect(_on_minion_removed.bind(unit))

func _on_minion_removed(unit: Node) -> void:
	minions.erase(unit)
	_update_hud(player.hp, player.max_hp, player.mana, player.max_mana)

func _army_limit() -> int:
	var non_minion := mini(2,talent_ranks.tank_ranks) + mini(5,talent_ranks.mage_ranks) + mini(5,talent_ranks.crossbow_ranks)
	var desired := 1 if talent_ranks.minion_ranks == 0 else 2 + talent_ranks.minion_ranks
	if talent_ranks.legion > 0:
		desired += 2
	return mini(MAX_ARMY, non_minion + desired)

func _on_talent_allocated(id: String) -> void:
	talent_ranks[id] = talent_ranks.get(id,0) + 1
	if id == "skull_mastery":
		player.spell_power *= 1.25
	_update_hud(player.hp, player.max_hp, player.mana, player.max_mana)

func _update_hud(hp: float, max_hp: float, mana: float, max_mana: float) -> void:
	if is_instance_valid(hud):
		hud.call("update_stats", hp,max_hp,mana,max_mana,minions.size())

func _process(delta: float) -> void:
	mob_spawn_timer += delta
	if mob_spawn_timer >= 18.0 and get_tree().get_nodes_in_group("enemies").size() < 36:
		mob_spawn_timer = 0.0
		var data: Dictionary = ZONES[randi_range(0,ZONES.size()-1)]
		var angle := randf() * TAU
		var enemy := ENEMY_SCENE.instantiate() as ZoneEnemy
		add_child(enemy)
		enemy.position = Vector3(cos(angle),0,sin(angle)) * data.radius + Vector3.UP * 0.8
		enemy.configure(data.name,data.hp,data.damage,data.speed,false,data.color)
