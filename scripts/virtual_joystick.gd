extends Control
class_name EldoriaVirtualJoystick

signal value_changed(value: Vector2)

@export var base_color: Color = Color(0.08, 0.12, 0.16, 0.48)
@export var knob_color: Color = Color(0.72, 0.82, 0.91, 0.82)
@export_range(20.0, 100.0) var radius: float = 66.0

var value: Vector2 = Vector2.ZERO
var active_index: int = -1
var mouse_active: bool = false

func _ready() -> void:
    custom_minimum_size = Vector2(160.0, 160.0)
    mouse_filter = Control.MOUSE_FILTER_STOP
    queue_redraw()

func _gui_input(event: InputEvent) -> void:
    var center := size * 0.5
    if event is InputEventScreenTouch:
        if event.pressed and active_index == -1:
            active_index = event.index
            _update_value(event.position - center)
            accept_event()
        elif not event.pressed and event.index == active_index:
            active_index = -1
            _set_value(Vector2.ZERO)
            accept_event()
    elif event is InputEventScreenDrag and event.index == active_index:
        _update_value(event.position - center)
        accept_event()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed and active_index == -1 and not mouse_active:
            mouse_active = true
            _update_value(event.position - center)
            accept_event()
        elif not event.pressed and mouse_active:
            mouse_active = false
            _set_value(Vector2.ZERO)
            accept_event()
    elif event is InputEventMouseMotion and mouse_active:
        _update_value(event.position - center)
        accept_event()

func _update_value(offset: Vector2) -> void:
    var limited := offset.limit_length(radius)
    _set_value(Vector2(limited.x / radius, limited.y / radius))

func _set_value(next_value: Vector2) -> void:
    value = next_value
    value_changed.emit(value)
    queue_redraw()

func _draw() -> void:
    var center := size * 0.5
    draw_circle(center, radius + 5.0, Color(0.02, 0.04, 0.05, 0.22))
    draw_circle(center, radius, base_color)
    draw_arc(center, radius, 0.0, TAU, 48, Color(0.75, 0.84, 0.92, 0.42), 2.0)
    var knob_center := center + value * radius
    draw_circle(knob_center, radius * 0.38, Color(0.02, 0.04, 0.06, 0.24))
    draw_circle(knob_center, radius * 0.32, knob_color)
    draw_arc(knob_center, radius * 0.32, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.55), 2.0)
