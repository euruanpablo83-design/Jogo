extends Control
class_name EldoriaVirtualJoystick

signal value_changed(value: Vector2)

@export var base_color: Color = Color(0.08, 0.12, 0.16, 0.48)
@export var knob_color: Color = Color(0.72, 0.82, 0.91, 0.82)
@export_range(20.0, 100.0) var radius: float = 70.0
@export_range(0.0, 0.3) var deadzone: float = 0.09

var value: Vector2 = Vector2.ZERO
var active_index: int = -1
var mouse_active: bool = false

func _ready() -> void:
    custom_minimum_size = Vector2(176.0, 176.0)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    queue_redraw()

func _input(event: InputEvent) -> void:
    # Captura diretamente os eventos da tela e converte coordenadas do viewport
    # para coordenadas locais do controle. Isso evita falhas de toque no Android.
    var inverse := get_global_transform_with_canvas().affine_inverse()
    if event is InputEventScreenTouch:
        var local_position: Vector2 = inverse * event.position
        if event.pressed and active_index == -1 and Rect2(Vector2.ZERO, size).has_point(local_position):
            active_index = event.index
            _update_value(local_position - size * 0.5)
            get_viewport().set_input_as_handled()
        elif not event.pressed and event.index == active_index:
            active_index = -1
            _set_value(Vector2.ZERO)
            get_viewport().set_input_as_handled()
    elif event is InputEventScreenDrag and event.index == active_index:
        var local_position: Vector2 = inverse * event.position
        _update_value(local_position - size * 0.5)
        get_viewport().set_input_as_handled()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        var local_position: Vector2 = inverse * event.position
        if event.pressed and active_index == -1 and not mouse_active and Rect2(Vector2.ZERO, size).has_point(local_position):
            mouse_active = true
            _update_value(local_position - size * 0.5)
            get_viewport().set_input_as_handled()
        elif not event.pressed and mouse_active:
            mouse_active = false
            _set_value(Vector2.ZERO)
            get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and mouse_active:
        var local_position: Vector2 = inverse * event.position
        _update_value(local_position - size * 0.5)
        get_viewport().set_input_as_handled()
)

func _update_value(offset: Vector2) -> void:
    var active_radius := minf(radius, minf(size.x, size.y) * 0.40)
    var limited := offset.limit_length(active_radius)
    var next_value := Vector2(limited.x / active_radius, limited.y / active_radius)
    if next_value.length() < deadzone:
        next_value = Vector2.ZERO
    _set_value(next_value)

func _set_value(next_value: Vector2) -> void:
    value = next_value
    value_changed.emit(value)
    queue_redraw()

func _draw() -> void:
    var center := size * 0.5
    var draw_radius := minf(radius, minf(size.x, size.y) * 0.40)
    # Base circular com aro duplo e marcas direcionais discretas.
    draw_circle(center + Vector2(0.0, 4.0), draw_radius + 8.0, Color(0.01, 0.025, 0.035, 0.34))
    draw_circle(center, draw_radius + 5.0, Color(0.22, 0.32, 0.39, 0.34))
    draw_circle(center, draw_radius, base_color)
    draw_arc(center, draw_radius, 0.0, TAU, 64, Color(0.78, 0.88, 0.96, 0.58), 2.2)
    draw_arc(center, draw_radius * 0.56, 0.0, TAU, 48, Color(0.78, 0.88, 0.96, 0.13), 1.0)
    draw_line(center + Vector2(-draw_radius * 0.28, 0.0), center + Vector2(draw_radius * 0.28, 0.0), Color(0.78, 0.88, 0.96, 0.12), 1.0)
    draw_line(center + Vector2(0.0, -draw_radius * 0.28), center + Vector2(0.0, draw_radius * 0.28), Color(0.78, 0.88, 0.96, 0.12), 1.0)
    var knob_center := center + value * draw_radius
    draw_circle(knob_center + Vector2(0.0, 3.0), draw_radius * 0.39, Color(0.0, 0.015, 0.025, 0.38))
    draw_circle(knob_center, draw_radius * 0.34, knob_color)
    draw_arc(knob_center, draw_radius * 0.34, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.72), 2.0)
