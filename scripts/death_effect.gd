@tool
class_name DeathEffect
extends Node2D

## Вспышка на месте погибшего отряда. Два вида: огненный взрыв и удар молнии -
## выбираются полем `style` или жребием у узла Battle. Скрипт инструментальный:
## в редакторе рисуется тот кадр, что задан полем `progress`, поэтому эффект
## можно подобрать прямо в сцене, не запуская игру.

enum Style { FIRE, LIGHTNING }

## Что показывать: огонь или молнию.
@export var style: Style = Style.FIRE:
	set(value):
		style = value
		queue_redraw()
## Сколько живёт вспышка, в секундах.
@export var duration: float = 0.55
## Кадр от 0 (начало) до 1 (конец). В игре его ведёт анимация.
@export_range(0.0, 1.0) var progress: float = 0.35:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()
## Замереть на кадре и не исчезать: нужно демонстрационным сценам, где вспышку
## хотят рассмотреть на снимке.
@export var hold: bool = false

@export_group("Огонь")
## Ядро вспышки.
@export var fire_inner: Color = Color(1.0, 0.95, 0.62)
## Кольцо и языки пламени.
@export var fire_outer: Color = Color(0.95, 0.34, 0.1)
## Радиус разлёта.
@export var fire_radius: float = 32.0

@export_group("Молния")
## Цвет разряда.
@export var bolt_colour: Color = Color(0.86, 0.95, 1.0)
## Толщина разряда.
@export var bolt_width: float = 5.0
## С какой высоты бьёт.
@export var bolt_height: float = 130.0
## Номер жребия: с одним и тем же числом молния всегда одинаковая.
@export var bolt_seed: int = 7


## Проигрывает вспышку и убирает себя. Вызывается после удаления фишки.
func play() -> void:
	if hold:
		progress = maxf(progress, 0.25)
		return
	if not is_inside_tree():
		queue_free()
		return
	var tween := create_tween()
	tween.tween_property(self, "progress", 1.0, duration).from(0.0)
	tween.tween_callback(queue_free)


## Ломаная линия разряда: сверху вниз, с ответвлениями в стороны.
func bolt_points() -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = bolt_seed
	var points := PackedVector2Array()
	var steps := 7
	for index in steps + 1:
		var t := float(index) / float(steps)
		var y := -bolt_height * (1.0 - t)
		var x := 0.0
		if index != 0 and index != steps:
			x = rng.randf_range(-16.0, 16.0)
		points.append(Vector2(x, y))
	return points


func _draw() -> void:
	if style == Style.LIGHTNING:
		_draw_lightning()
	else:
		_draw_fire()


func _draw_fire() -> void:
	var grow := 0.35 + progress * 0.75
	var fade := clampf(1.0 - progress, 0.0, 1.0)
	# кольцо пламени
	var outer := fire_outer
	outer.a *= fade
	draw_circle(Vector2.ZERO, fire_radius * grow, outer)
	# языки в стороны
	for index in 6:
		var angle := TAU * float(index) / 6.0
		var direction := Vector2.RIGHT.rotated(angle)
		var flame := fire_outer
		flame.a *= fade * 0.85
		draw_line(direction * fire_radius * 0.35 * grow, direction * fire_radius * (0.8 + progress * 0.7),
				flame, 3.0, true)
	# ядро: гаснет быстрее кольца, поэтому вспышка получается живой
	var inner := fire_inner
	inner.a *= clampf(fade * 1.8, 0.0, 1.0)
	draw_circle(Vector2.ZERO, fire_radius * grow * 0.55, inner)


func _draw_lightning() -> void:
	var fade := clampf(1.0 - progress, 0.0, 1.0)
	var bolt := bolt_points()
	var colour := bolt_colour
	colour.a = clampf(fade * 2.0, 0.0, 1.0)
	# свечение вокруг разряда, потом сам разряд
	var glow := colour
	glow.a *= 0.45
	draw_polyline(bolt, glow, bolt_width * 2.6, true)
	draw_polyline(bolt, colour, bolt_width, true)
	# ответвления у нижней трети
	for index in 2:
		var origin: Vector2 = bolt[bolt.size() - 2 - index]
		var branch := PackedVector2Array([origin, origin + Vector2(12.0 + index * 4.0, -9.0)])
		draw_polyline(branch, colour, bolt_width * 0.5, true)
	# вспышка в точке удара
	var impact := bolt_colour
	impact.a *= fade
	draw_circle(Vector2.ZERO, 16.0 + progress * 16.0, impact)
	var core := Color(1.0, 1.0, 1.0)
	core.a *= clampf(fade * 1.5, 0.0, 1.0)
	draw_circle(Vector2.ZERO, 7.0 + progress * 6.0, core)