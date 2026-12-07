extends Control
class_name EldoriaMinimap

var world: Node3D
var player: Node3D
var view_range: float = 48.0

func _ready() -> void:
    custom_minimum_size = Vector2(142.0, 142.0)
    size = Vector2(142.0, 142.0)
    mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
    queue_redraw()

func _draw() -> void:
    var center := size * 0.5
    var radius := minf(size.x, size.y) * 0.46
    draw_circle(center, radius, Color(0.025, 0.055, 0.065, 0.82))
    draw_arc(center, radius, 0.0, TAU, 64, Color(0.68, 0.78, 0.72, 0.9), 2.0, true)
    draw_arc(center, radius * 0.66, 0.0, TAU, 48, Color(0.42, 0.55, 0.54, 0.38), 1.0, true)
    draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), Color(0.42, 0.55, 0.54, 0.24), 1.0)
    draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), Color(0.42, 0.55, 0.54, 0.24), 1.0)
    if not is_instance_valid(player):
        return
    _draw_group("enemies", center, radius, Color(1.0, 0.28, 0.18), 3.6)
    _draw_group("treasure_chests", center, radius, Color(1.0, 0.78, 0.22), 3.2)
    _draw_group("village_npcs", center, radius, Color(0.28, 0.82, 0.95), 3.0)
    _draw_group("wildlife", center, radius, Color(0.62, 0.82, 0.42), 2.5)
    var facing := -player.global_transform.basis.z
    var angle := atan2(facing.z, facing.x)
    var points := PackedVector2Array([
        center + Vector2(cos(angle), sin(angle)) * 8.0,
        center + Vector2(cos(angle + 2.45), sin(angle + 2.45)) * 6.0,
        center + Vector2(cos(angle - 2.45), sin(angle - 2.45)) * 6.0
    ])
    draw_colored_polygon(points, Color(0.98, 0.94, 0.78))

func _draw_group(group_name: String, center: Vector2, radius: float, color: Color, dot_size: float) -> void:
    if not is_instance_valid(world) or not is_instance_valid(player):
        return
    for node in world.get_tree().get_nodes_in_group(group_name):
        if not is_instance_valid(node):
            continue
        if group_name == "enemies" and node.get("defeated"):
            continue
        if group_name == "treasure_chests" and node.get("opened"):
            continue
        var offset := Vector2(node.global_position.x - player.global_position.x, node.global_position.z - player.global_position.z)
        if offset.length() > view_range:
            continue
        var point := center + Vector2(offset.x, offset.y) * (radius / view_range)
        draw_circle(point, dot_size, color)
