@tool
class_name GatherLight
extends Node2D

## Вспышка объединения: золотой столб света в небо и расходящееся кольцо от ног.
## Живёт меньше секунды и сама убирается со сцены. @tool: в редакторе включается
## галочкой editor_hold и держится, чтобы её можно было настроить.

## Цвет столба и кольца.
@export var colour: Color = Color(1.0, 0.86, 0.36, 0.9)
## Высота столба света в пикселях.
@export var height: float = 220.0
## Ширина основания столба.
@export var base_width: float = 26.0
## Сколько секунд живёт вспышка.
@export var duration: float = 0.7
## В редакторе: держать вспышку в полном размере, чтобы разглядеть её настройки.
@export var editor_hold: bool = false

var _age: float = 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		queue_redraw()
		return
	_age += delta
	queue_redraw()
	if not editor_hold and _age >= duration:
		queue_free()


func _draw() -> void:
	var t := 0.0 if Engine.is_editor_hint() else clampf(_age / maxf(duration, 0.01), 0.0, 1.0)
	var fade := 1.0 - t
	# столб света сужается кверху и гаснет
	var top := -height * (0.6 + 0.4 * t)
	var half := base_width * 0.5 * (1.0 - 0.5 * t)
	var beam := PackedVector2Array([
		Vector2(-half, 0.0), Vector2(half, 0.0),
		Vector2(half * 0.35, top), Vector2(-half * 0.35, top),
	])
	draw_colored_polygon(beam, Color(colour, colour.a * fade * 0.55))
	# кольцо, расходящееся от ног
	var ring := base_width + height * 0.5 * t
	draw_arc(Vector2.ZERO, ring * 0.45, 0.0, TAU, 48, Color(colour, colour.a * fade * 0.8), 3.0)