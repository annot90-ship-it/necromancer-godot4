extends Node3D
class_name LootPickup

signal picked_up(pickup: LootPickup)

var gold_amount: int = 0
var items: Array = []
var lifetime: float = 90.0
var age: float = 0.0
var collected: bool = false
var bob_mesh: MeshInstance3D = null
var click_area: Area3D = null

func setup(p_gold: int, p_items: Array) -> void:
	gold_amount = p_gold
	items = p_items

func _ready() -> void:
	add_to_group("loot_pickups")

	var best_rarity: String = "common"
	var has_bag: bool = false
	for item_raw in items:
		if item_raw is Dictionary:
			var item: Dictionary = item_raw as Dictionary
			if str(item.get("kind", "")) == "bag":
				has_bag = true
				best_rarity = "epic"
			else:
				var r: String = str(item.get("rarity", "common"))
				if LootSystem.RARITY_ORDER.find(r) > LootSystem.RARITY_ORDER.find(best_rarity):
					best_rarity = r

	var col: Color = Color(0.98, 0.80, 0.22) if items.is_empty() else LootSystem.get_rarity_color(best_rarity)

	bob_mesh = MeshInstance3D.new()
	if not items.is_empty():
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.52, 0.38, 0.42) if has_bag else Vector3(0.46, 0.34, 0.36)
		bob_mesh.mesh = box
	else:
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.24
		cyl.height = 0.14
		bob_mesh.mesh = cyl
	bob_mesh.position = Vector3(0.0, 0.34, 0.0)
	bob_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.45 if not items.is_empty() else 1.0
	bob_mesh.material_override = mat
	add_child(bob_mesh)

	if not items.is_empty():
		var beam: MeshInstance3D = MeshInstance3D.new()
		var beam_cyl: CylinderMesh = CylinderMesh.new()
		beam_cyl.top_radius = 0.04
		beam_cyl.bottom_radius = 0.14
		beam_cyl.height = 1.85
		beam.mesh = beam_cyl
		beam.position = Vector3(0.0, 0.95, 0.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var beam_mat: StandardMaterial3D = StandardMaterial3D.new()
		beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.35)
		beam_mat.emission_enabled = true
		beam_mat.emission = col
		beam_mat.emission_energy_multiplier = 1.2
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.material_override = beam_mat
		add_child(beam)

	var label: Label3D = Label3D.new()
	if items.is_empty():
		label.text = "%d зол." % gold_amount
	else:
		var first_item: Dictionary = items[0] as Dictionary
		label.text = str(first_item.get("name", "Трофей"))
	label.font_size = 24
	label.pixel_size = 0.0055
	label.modulate = col
	label.outline_size = 5
	label.outline_modulate = Color(0.04, 0.05, 0.08)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 1.05 if items.is_empty() else 1.95, 0.0)
	add_child(label)

	click_area = Area3D.new()
	click_area.collision_layer = 16
	click_area.collision_mask = 0
	click_area.monitoring = false
	click_area.monitorable = true
	click_area.set_meta("loot_pickup", self)
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = 0.85
	shape_node.shape = sph
	shape_node.position = Vector3(0.0, 0.45, 0.0)
	click_area.add_child(shape_node)
	add_child(click_area)

func _process(delta: float) -> void:
	if collected:
		return
	age += delta
	if age >= lifetime:
		queue_free()
		return
	if bob_mesh != null:
		bob_mesh.position.y = 0.36 + sin(age * 3.4) * 0.08
		bob_mesh.rotation.y += delta * 1.6

func collect() -> void:
	if collected:
		return
	collected = true
	picked_up.emit(self)
	queue_free()
