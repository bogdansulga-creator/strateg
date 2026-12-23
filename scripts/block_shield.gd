@tool
class_name BlockShield
extends Node2D

## The block mark over a unit: a dome, a hexagonal shield or sparks running along
## the hex edge. The colour is always the colour of the team that holds the block,
## so a mark of the player reads blue and a mark of the enemy red. The script is a
## tool: switch the node's `visible` on in the editor and the mark shows up there,
## with `pulse` and `sweep_speed` running live.

enum Style { DOME, SHIELD, ORBIT }

## What to draw: the dome over the unit, the shield plate or the sparks.
@export var style: Style = Style.DOME:
	set(value):
		style = value
		queue_redraw()
## Colour of the team. The unit pushes it in as soon as the block is raised.
@export var colour: Color = Color(0.42, 0.68, 1.0):
	set(value):
		colour = value
		queue_redraw()
## Width of the hexagon the shield plate and the sparks are built on. Matches the
## health ring, so the mark lies exactly on the hex of the unit.
@export var width: float = 57.0:
	set(value):
		width = maxf(value, 4.0)
		queue_redraw()
## Thickness of the lines.
@export var thickness: float = 4.0
## Breathe the mark.
@export var pulse: bool = true
## How strong the breathing is.
@export_range(0.0, 1.0) var pulse_amount: float = 0.45
## Speed of the breathing.
@export var pulse_speed: float = 2.2
## How fast the highlight and the sparks run along the outline.
@export var sweep_speed: float = 0.35
## How fast the mark calms down after a blow lands on the block.
@export var flash_speed: float = 2.5
## How bright the echo of that blow is.
@export_range(0.0, 1.0) var flash_strength: float = 0.9

## Same corner cut as the tiles of the map and the health ring.
const CORNER_INSET := 14.0 / 64.0

var _phase: float = 0.0
## How much of the echo of a blow is left: 1 right after the hit, 0 when calm.
var flash_left: float = 0.0


## Echo of a blow that landed on the block - a short ripple over the mark.
## Called by Unit.take_hit() when the unit is braced.
func flash() -> void:
	flash_left = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_phase += delta * pulse_speed
	if flash_left > 0.0:
		flash_left = maxf(0.0, flash_left - delta * flash_speed)
	queue_redraw()


## The six corners, clockwise from the left point - the shape of a map hex.
func hexagon_points(hex_width: float) -> PackedVector2Array:
	var half := hex_width * 0.5
	var inset := hex_width * CORNER_INSET
	return PackedVector2Array([
		Vector2(-half, 0.0),
		Vector2(-half + inset, -half),
		Vector2(half - inset, -half),
		Vector2(half, 0.0),
		Vector2(half - inset, half),
		Vector2(-half + inset, half),
	])


## Length of the outline of that hexagon.
func perimeter(hex_width: float) -> float:
	var corners := hexagon_points(hex_width)
	var total := 0.0
	for index in corners.size():
		total += corners[index].distance_to(corners[(index + 1) % corners.size()])
	return total


## A point on the outline `walked` pixels from the left corner, clockwise.
func point_along(walked: float, hex_width: float) -> Vector2:
	var corners := hexagon_points(hex_width)
	var wanted := fposmod(walked, perimeter(hex_width))
	for index in corners.size():
		var from := corners[index]
		var to := corners[(index + 1) % corners.size()]
		var step := from.distance_to(to)
		if wanted <= step:
			return from.lerp(to, wanted / step)
		wanted -= step
	return corners[0]


func _draw() -> void:
	match style:
		Style.SHIELD:
			_draw_shield()
		Style.ORBIT:
			_draw_sparks()
		_:
			_draw_dome()
	if flash_left > 0.01:
		_draw_flash()


## Dome: a half round vault over the unit.
func _draw_dome() -> void:
	var radius := width * 0.42
	var height := width * 0.4
	var y_offset := -width * 0.25
	var breathe := 1.0 + sin(_phase) * pulse_amount * 0.5
	var points := PackedVector2Array()
	var steps := 18
	for index in steps + 1:
		var angle := PI + PI * float(index) / float(steps)
		points.append(Vector2(cos(angle) * radius, y_offset + sin(angle) * height))
	var closed := points.duplicate()
	closed.append(Vector2(points[points.size() - 1].x, y_offset))
	closed.append(Vector2(points[0].x, y_offset))
	var fill := colour
	fill.a = clampf(colour.a * 0.42 * breathe, 0.0, 1.0)
	draw_colored_polygon(closed, fill)
	var rim := colour
	rim.a = clampf(colour.a * 0.95 * breathe, 0.0, 1.0)
	draw_polyline(points, rim, thickness * 0.6, true)
	var shine := Color(1.0, 1.0, 1.0, clampf(0.35 * breathe, 0.0, 1.0))
	draw_arc(Vector2(0.0, y_offset), radius * 0.9, PI + 0.55, PI + 1.55, 12, shine, 1.5, true)
	var base := rim
	base.a *= 0.7
	draw_line(Vector2(-radius, y_offset), Vector2(radius, y_offset), base, 1.5)


## Shield: a see-through plate over the whole hex, with a bright piece running
## along its edge.
func _draw_shield() -> void:
	var corners := hexagon_points(width)
	var closed := corners.duplicate()
	closed.append(corners[0])
	var breathe := 1.0 + sin(_phase) * pulse_amount * 0.35
	var fill := colour
	fill.a = clampf(colour.a * 0.22 * breathe, 0.0, 1.0)
	draw_colored_polygon(corners, fill)
	var rim := colour
	rim.a = clampf(colour.a * 0.85 * breathe, 0.0, 1.0)
	draw_polyline(closed, rim, thickness, true)
	for corner in corners:
		draw_circle(corner, thickness * 0.5, rim)
	var total := perimeter(width)
	var start := fposmod(_phase * sweep_speed, 1.0) * total
	var trail := PackedVector2Array()
	var steps := 10
	for index in steps + 1:
		trail.append(point_along(start + total * 0.16 * float(index) / float(steps), width))
	var glow := colour
	glow.a = clampf(colour.a, 0.0, 1.0)
	draw_polyline(trail, glow, thickness * 1.5, true)
	draw_polyline(trail, Color(1.0, 1.0, 1.0, 0.85), thickness * 0.6, true)


## Sparks: three glowing points running along the hex edge.
func _draw_sparks() -> void:
	var total := perimeter(width)
	var breathe := 1.0 + sin(_phase * 1.6) * pulse_amount * 0.25
	for index in 3:
		var at := point_along(_phase * sweep_speed * total + total * float(index) / 3.0, width)
		var glow := colour
		glow.a = clampf(colour.a * 0.45 * breathe, 0.0, 1.0)
		draw_circle(at, thickness * 2.0 * breathe, glow)
		var body := colour
		body.a = clampf(colour.a, 0.0, 1.0)
		draw_circle(at, thickness * 0.9, body)
		draw_circle(at, thickness * 0.35, Color(1.0, 1.0, 1.0, 0.9))


## Echo of a blow: a ring running away from the unit and a bright copy of the mark.
func _draw_flash() -> void:
	var wave := clampf(1.0 - flash_left, 0.0, 1.0)
	var power := flash_left * flash_strength
	var radius := width * (0.24 + 0.42 * wave)
	var ring := Color(1.0, 1.0, 1.0, 0.85 * power)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, ring, 1.5 + 3.0 * power, true)
	var echo := colour
	echo.a = clampf(colour.a * power, 0.0, 1.0)
	var echo_width := 1.0 + 3.0 * power
	if style == Style.DOME:
		var dome := PackedVector2Array()
		var grow := 1.0 + 0.35 * power
		var y_offset := -width * 0.25
		var steps := 18
		for index in steps + 1:
			var angle := PI + PI * float(index) / float(steps)
			dome.append(Vector2(cos(angle) * width * 0.42 * grow,
					y_offset + sin(angle) * width * 0.4 * grow))
		draw_polyline(dome, echo, echo_width, true)
	else:
		var corners := hexagon_points(width * (1.05 + 0.15 * power))
		var closed := corners.duplicate()
		closed.append(corners[0])
		draw_polyline(closed, echo, echo_width, true)