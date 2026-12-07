extends Node3D
class_name EldoriaTreasureChest

var opened: bool = false
var lid_pivot: Node3D
var chest_material: StandardMaterial3D
var despawn_timer: float = -1.0

func _ready() -> void:
    add_to_group("treasure_chests")
    _build_chest()

func _process(delta: float) -> void:
    if opened:
        if despawn_timer < 0.0:
            despawn_timer = 30.0
        despawn_timer -= delta
        if despawn_timer <= 0.0:
            queue_free()

func _build_chest() -> void:
    var base := MeshInstance3D.new()
    var base_mesh := BoxMesh.new()
    base_mesh.size = Vector3(1.15, 0.62, 0.78)
    base.mesh = base_mesh
    chest_material = StandardMaterial3D.new()
    chest_material.albedo_color = Color(0.32, 0.16, 0.075)
    chest_material.roughness = 0.82
    base.material_override = chest_material
    base.position.y = 0.36
    add_child(base)

    lid_pivot = Node3D.new()
    lid_pivot.position = Vector3(0.0, 0.66, -0.34)
    add_child(lid_pivot)
    var lid := MeshInstance3D.new()
    var lid_mesh := BoxMesh.new()
    lid_mesh.size = Vector3(1.22, 0.24, 0.84)
    lid.mesh = lid_mesh
    lid.position = Vector3(0.0, 0.11, 0.36)
    lid.material_override = chest_material
    lid_pivot.add_child(lid)

    var metal := StandardMaterial3D.new()
    metal.albedo_color = Color(0.72, 0.53, 0.20)
    metal.metallic = 0.72
    metal.roughness = 0.32
    for z in [-0.25, 0.25]:
        var band := MeshInstance3D.new()
        var band_mesh := BoxMesh.new()
        band_mesh.size = Vector3(0.10, 0.72, 0.82)
        band.mesh = band_mesh
        band.position = Vector3(0.0, 0.40, z)
        band.material_override = metal
        add_child(band)
    var lock := MeshInstance3D.new()
    var lock_mesh := BoxMesh.new()
    lock_mesh.size = Vector3(0.18, 0.20, 0.06)
    lock.mesh = lock_mesh
    lock.position = Vector3(0.0, 0.67, -0.405)
    lock.material_override = metal
    add_child(lock)

func open(player: Node) -> String:
    if opened or not is_instance_valid(player):
        return "Este baú já foi aberto."
    opened = true
    if is_instance_valid(lid_pivot):
        var tween := create_tween()
        tween.tween_property(lid_pivot, "rotation:x", -1.35, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    var drops := [
        ["Madeira", randi_range(3, 7)],
        ["Pedra", randi_range(2, 6)],
        ["Erva", randi_range(2, 5)],
        ["Minério de Ferro", randi_range(1, 4)],
        ["Essência de Slime", randi_range(1, 3)]
    ]
    var reward: Array = drops.pick_random()
    player.call("add_item", String(reward[0]), int(reward[1]))
    if randf() < 0.35:
        player.call("add_item", "Poção de Vida", 1)
    player.call("gain_experience", 12)
    chest_material.albedo_color = Color(0.22, 0.19, 0.12)
    return "Baú aberto: %s × %d" % [str(reward[0]), int(reward[1])]
