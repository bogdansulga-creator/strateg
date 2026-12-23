@tool
class_name JoinGlow
extends Node2D

## Золотое кольцо под юнитом, объединённым Светочом, и нить к самому Светочу.
## Виден, пока Unit.joined_to указывает на живого Светоча: включает и гасит его
## Unit._apply_join_glow(). @tool, чтобы кольцо настраивалось прямо в редакторе.

## Радиус кольца в пикселях. Кольцо идёт по краю плиты и чуть шире её, чтобы
## свет читался за фишкой, а не прятался под подставкой.
@export var radius: float = 36.0
## Цвет кольца и нити.
@export var colour: Color = Color(1.0, 0.84, 0.32, 0.95)
## Дыхание кольца: доля яркости, гуляющая вверх-вниз.
@export var pulse_depth: float = 0.28
## Толщина кольца в пикселях.
@export var thickness: float = 3.5


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var unit := get_parent() as Unit
	var pulse := 1.0 - pulse_depth + pulse_depth * sin(Time.get_ticks_msec() / 300.0)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(colour, colour.a * pulse), thickness)
	# нить к Светочу: видно, кто кого ведёт
	if unit != null and unit.joined_to != null and is_instance_valid(unit.joined_to):
		var target := to_local(unit.joined_to.global_position)
		draw_line(Vector2.ZERO, target, Color(colour, colour.a * 0.5), 2.5)