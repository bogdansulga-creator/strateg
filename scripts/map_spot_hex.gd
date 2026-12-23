@tool
class_name MapSpotHex
extends Control

## Золотой гекс вокруг места на карте земли: обводит условную метку и по щелчку
## ведёт в дело места — уровень или сцену. Радиус и чернила подбирает карта,
## саму цель хранит `MapSpot`.

## Дело места: что откроется по щелчку.
signal chosen(spot: MapSpot)

## Дело, привязанное к месту.
var spot: MapSpot

## Радиус гекса в пикселях: точка метки должна помещаться внутри.
@export var radius: float = 36.0:
	set(value):
		radius = maxf(value, 12.0)
		_fit()
## Чернила обводки — тот же цвет, что у подписи места.
@export var ink: Color = Color(0.30, 0.19, 0.11, 1.0):
	set(value):
		ink = value
		queue_redraw()
## Толщина обводки в пикселях.
@export var stroke: float = 2.6:
	set(value):
		stroke = maxf(value, 0.5)
		queue_redraw()

var _hover := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fit()
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	gui_input.connect(_on_gui_input)


## Гекс стоит вокруг метки: размер по радиусу, центр — на самом месте.
func _fit() -> void:
	var width := radius * sqrt(3.0)
	custom_minimum_size = Vector2(width, radius * 2.0)
	size = custom_minimum_size
	position = -size * 0.5
	queue_redraw()


func _on_hover_changed(inside: bool) -> void:
	_hover = inside
	queue_redraw()


## Щелчок уходит карте: она решает, что открыть.
func _on_gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(spot)
		accept_event()


## Гекс: тёплая заливка и чернильная обводка; под мышью светится.
func _draw() -> void:
	var center := size * 0.5
	var points := PackedVector2Array()
	for i in 6:
		var angle := -PI * 0.5 + PI / 3.0 * float(i)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	# заливка ярче (просьба автора): дела читаются поверх туманной карты
	var fill := Color(0.99, 0.88, 0.55, 0.40) if _hover else Color(0.99, 0.88, 0.55, 0.20)
	draw_colored_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, ink, stroke + (1.8 if _hover else 0.0), true)
