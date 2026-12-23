@tool
class_name HealthRing
extends Node2D

## Health drawn around a unit as a hexagon, so the arc follows the outline of the
## faction plate instead of cutting across its corners. The full outline is the
## unit at full strength; the coloured part shortens as it takes damage and turns
## yellow and then red. Everything is exported, so the look is tuned in the
## Inspector and shows up in the editor straight away.

## Width of the hexagon in pixels. A little wider than the faction plate (52 px),
## so the arc sits just outside it and reads as its outline. Together with the
## thickness it fills the last strip of the map hex: the outer edge stays inside
## the hex, the inner edge meets the plate.
@export var width: float = 57.0:
	set(value):
		width = maxf(value, 1.0)
		queue_redraw()
## Thickness of the line in pixels.
@export var thickness: float = 5.0
## Dark under-layer a little wider than the strip. It separates the ring of one
## unit from the ring of its neighbour when the two stand in touching hexes.
@export var contour_width: float = 1.0
@export var contour_colour: Color = Color(0.02, 0.02, 0.03, 0.6)
## Outline drawn behind the health arc. Цветное здоровье рисуется поверх, поэтому
## этот цвет и есть "потерянное здоровье": он остаётся пустым. Держим его почти
## чёрным, чтобы убыль читалась сразу и не сливалась с травой.
@export var empty_colour: Color = Color(0.02, 0.02, 0.03, 0.96)
## Arc colour while the unit is healthy. Kept dark on purpose: a light green
## blends into the grass, and the ring has to read over the field.
@export var high_colour: Color = Color(0.13, 0.42, 0.16)
## Arc colour once health drops below mid_threshold.
@export var mid_colour: Color = Color(0.88, 0.64, 0.25)
## Arc colour once health drops below low_threshold.
@export var low_colour: Color = Color(0.77, 0.33, 0.25)
## Share of health left below which the ring turns yellow.
@export_range(0.0, 1.0) var mid_threshold: float = 0.6
## Share of health left below which the ring turns red.
@export_range(0.0, 1.0) var low_threshold: float = 0.3

@export_group("Number")
## Draw the health left as a number on the unit.
@export var show_number: bool = true
## Where the number sits: positive is below the unit's centre. Kept at the bottom
## strip of the ring, so the number reads as part of the health bar and the icon
## stays clear.
@export var number_offset: float = 27.0
## Font size of the number.
@export var number_size: int = 12
@export var number_colour: Color = Color(1, 1, 1)
## Plate behind the number, so it stays readable over any icon.
@export var badge_colour: Color = Color(0.08, 0.1, 0.12, 0.78)

## How far the top corners sit from the left/right points, as a share of the
## width. Matches the hexagons of the tile atlas and of the faction plate.
const CORNER_INSET := 14.0 / 64.0

## Values the unit pushes in.
var current: int = 0
var maximum: int = 0


## Sets both numbers and redraws. Called by Unit whenever health changes.
func set_health(current_value: int, maximum_value: int) -> void:
	current = maxi(current_value, 0)
	maximum = maxi(maximum_value, 0)
	queue_redraw()


## Share of health left: 1.0 for an untouched unit, 0.0 for a dead one.
func fraction() -> float:
	if maximum <= 0:
		return 0.0
	return clampf(float(current) / float(maximum), 0.0, 1.0)


## Colour the arc uses at the current health.
func ring_colour() -> Color:
	var share := fraction()
	if share <= low_threshold:
		return low_colour
	if share <= mid_threshold:
		return mid_colour
	return high_colour


## The six corners, clockwise from the left point - the same shape as a map hex.
func hexagon() -> PackedVector2Array:
	var half := width * 0.5
	var inset := width * CORNER_INSET
	return PackedVector2Array([
		Vector2(-half, 0.0),
		Vector2(-half + inset, -half),
		Vector2(half - inset, -half),
		Vector2(half, 0.0),
		Vector2(half - inset, half),
		Vector2(-half + inset, half),
	])


## Points covering `share` of the outline, starting at the left point and running
## clockwise. One point when the share is zero, all seven when it is full.
func arc_points(share: float) -> PackedVector2Array:
	var corners := hexagon()
	var lengths := PackedFloat32Array()
	var total := 0.0
	for index in corners.size():
		var length := corners[index].distance_to(corners[(index + 1) % corners.size()])
		lengths.append(length)
		total += length

	var wanted := total * clampf(share, 0.0, 1.0)
	var result := PackedVector2Array([corners[0]])
	var walked := 0.0
	for index in corners.size():
		if walked >= wanted:
			break
		var from := corners[index]
		var to := corners[(index + 1) % corners.size()]
		var step: float = lengths[index]
		var left := wanted - walked
		if left >= step:
			result.append(to)
			walked += step
		else:
			result.append(from.lerp(to, left / step))
			walked = wanted
	return result


func _draw() -> void:
	var outline := hexagon()
	var closed := outline.duplicate()
	closed.append(outline[0])
	# dark under-layer: keeps the ring apart from the ring of a neighbouring unit
	if contour_width > 0.0:
		draw_polyline(closed, contour_colour, thickness + contour_width * 2.0, true)
		for corner in outline:
			draw_circle(corner, thickness * 0.5 + contour_width, contour_colour)
	draw_polyline(closed, empty_colour, thickness, true)
	for corner in outline:
		draw_circle(corner, thickness * 0.5, empty_colour)

	var share := fraction()
	if share > 0.0:
		var arc := arc_points(share)
		if arc.size() >= 2:
			var colour := ring_colour()
			draw_polyline(arc, colour, thickness, true)
			# round every joint and end, so corners do not look notched
			for point in arc:
				draw_circle(point, thickness * 0.5, colour)

	if show_number and maximum > 0:
		_draw_number()


func _draw_number() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var text := str(current)
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size).x
	var ascent := font.get_ascent(number_size)
	var descent := font.get_descent(number_size)
	var padding := Vector2(4.0, 1.0)
	var size := Vector2(text_width + padding.x * 2.0, ascent + descent + padding.y * 2.0)
	var rect := Rect2(Vector2(-size.x * 0.5, number_offset - size.y * 0.5), size)

	var box := StyleBoxFlat.new()
	box.bg_color = badge_colour
	box.corner_radius_top_left = 4
	box.corner_radius_top_right = 4
	box.corner_radius_bottom_left = 4
	box.corner_radius_bottom_right = 4
	draw_style_box(box, rect)
	draw_string(font, Vector2(-text_width * 0.5, rect.position.y + padding.y + ascent), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, number_colour)