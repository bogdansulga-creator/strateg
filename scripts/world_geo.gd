@tool
class_name WorldGeo
extends Control

## Слой географии карты мира: море, суша, внутренние воды, леса, горы и реки
## одного варианта (`GeoVariant`). Рисуется по данным, поэтому в редакторе
## видно ровно то, что лежит в ресурсе варианта.
##
## Прямоугольник холста на экране ставит экран карты (`set_map_rect`): слой
## живёт в том же месте, что и метки, и так же ловит приближение и сдвиг.

## Вариант географии: смена перерисовывает слой.
@export var variant: GeoVariant:
	set(value):
		variant = value
		queue_redraw()

## Прямоугольник холста карты на экране (в координатах слоя).
var map_rect: Rect2 = Rect2()

## Живопись карты уже нарисована отдельным слоем (`MapView`): тогда слой держит
## только рамку листа, а море, суша, леса, горы и реки приходят с живописи.
@export var painting: bool = false:
	set(value):
		painting = value
		queue_redraw()

## Рисовать ли чернилами берег. У карты земли берег не нужен: она вся внутри
## земли, и обводка легла бы по краю листа.
@export var coast_ink: bool = true:
	set(value):
		coast_ink = value
		queue_redraw()
## Красить ли воду поверх живописи. У карты земли вода уже нарисована на ней.
@export var painted_water: bool = true:
	set(value):
		painted_water = value
		queue_redraw()

## Высота и основание пика горы в пикселях экрана.
const PEAK_HEIGHT := 15.0
const PEAK_BASE := 13.0
const COAST_WIDTH := 2.5
const RIVER_WIDTH := 3.5
const FOREST_WIDTH := 2.0
const MARSH_WIDTH := 1.6
const SALT_WIDTH := 1.6
const MOUNTAIN_WIDTH := 2.0
## Чернила поверх живописи: тонкая обводка того, что обязано сходиться с данными.
const COAST_INK := Color(0.19, 0.12, 0.06, 0.6)
const INK_WIDTH := 2.4
const FOREST_INK := Color(0.12, 0.24, 0.13, 0.45)
const MOUNTAIN_INK := Color(0.24, 0.19, 0.28, 0.45)
const RIVER_INK := Color(0.14, 0.34, 0.44, 0.6)
## Кромка внутренней воды: она и есть берег Тихого Плёса.
const WATER_EDGE := Color(0.22, 0.15, 0.08, 0.55)
## Снег поверх живописи: он должен читаться ярче всего остального.
const SNOW_ALPHA := 0.62
## Прозрачность природной зоны поверх живописи: сквозь неё видно фактуру.
const BIOME_ALPHA := 0.1
## Вода, дорисованная поверх живописи: тон живого моря, сквозь который видно
## живописный остров с обителью.
const PAINTED_WATER := Color(0.10, 0.30, 0.40, 0.5)
## Прозрачность солончака и болота поверх живописи.
const SALT_ALPHA := 0.16
const MARSH_ALPHA := 0.28


## Прямоугольник холста: слой лежит ровно по нему.
func set_map_rect(rect: Rect2) -> void:
	map_rect = rect
	queue_redraw()


## Доля карты (0...1) в точку слоя.
func to_screen(norm: Vector2) -> Vector2:
	return map_rect.position + norm * map_rect.size


## Полигон из долей карты в точки слоя.
func polygon_screen(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		out.append(to_screen(point))
	return out


## Замкнутая ломаная по полигону: обводка кромки.
func _closed_line(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	if out.size() > 0:
		out.append(out[0])
	return out


## Поверх живописи ложатся те слои, что обязаны сходиться с данными: берег,
## реки, кромки лесов и хребтов (тонкими чернилами), внутренние воды, природные
## зоны земель, солончаки и болота. Так живопись даёт фактуру, а границы точные.
func _draw_over_painting() -> void:
	if coast_ink:
		for island in variant.land:
			var shore := polygon_screen(island)
			if shore.size() >= 3:
				draw_polyline(_closed_line(shore), COAST_INK, INK_WIDTH, true)
	for wood in variant.forests:
		var wood_edge := polygon_screen(wood)
		if wood_edge.size() >= 3:
			draw_polyline(_closed_line(wood_edge), FOREST_INK, 1.4, true)
	for ridge in variant.mountains:
		var crest := polygon_screen(ridge)
		if crest.size() >= 3:
			draw_polyline(_closed_line(crest), MOUNTAIN_INK, 1.4, true)
	for cap in variant.snow:
		var white := polygon_screen(cap)
		if white.size() < 3:
			continue
		draw_colored_polygon(white, Color(variant.snow_color.r, variant.snow_color.g, variant.snow_color.b, SNOW_ALPHA))
		draw_polyline(_closed_line(white), variant.snow_edge, 1.4, true)
	for stream in variant.rivers:
		if stream.size() >= 2:
			draw_polyline(polygon_screen(stream), RIVER_INK, RIVER_WIDTH, true)
	for pool in variant.water:
		if not painted_water:
			break
		var surface := polygon_screen(pool)
		if surface.size() < 3:
			continue
		draw_colored_polygon(surface, PAINTED_WATER)
		draw_polyline(_closed_line(surface), WATER_EDGE, 2.0, true)
	for zone_index in variant.biomes.size():
		var zone := polygon_screen(variant.biomes[zone_index])
		if zone.size() < 3:
			continue
		var tone: Color = variant.land_color
		if zone_index < variant.biome_colors.size():
			tone = variant.biome_colors[zone_index]
		draw_colored_polygon(zone, Color(tone.r, tone.g, tone.b, BIOME_ALPHA))
		var edge := tone.darkened(0.45)
		draw_polyline(_closed_line(zone), Color(edge.r, edge.g, edge.b, 0.22), 1.4, true)
	for flat in variant.salt_flats:
		var crust := polygon_screen(flat)
		if crust.size() >= 3:
			draw_colored_polygon(crust, Color(variant.salt_color.r, variant.salt_color.g, variant.salt_color.b, SALT_ALPHA))
	for bog in variant.marshes:
		var mire := polygon_screen(bog)
		if mire.size() >= 3:
			draw_colored_polygon(mire, Color(variant.marsh_color.r, variant.marsh_color.g, variant.marsh_color.b, MARSH_ALPHA))


func _draw() -> void:
	if variant == null:
		return
	# под живописью слой держит рамку листа и те слои, что обязаны сходиться с
	# данными: внутренние воды, природные зоны земель, солончаки и болота
	if painting:
		if map_rect.size.x <= 4.0:
			return
		_draw_over_painting()
		draw_rect(map_rect, variant.coast_color, false, 3.0)
		draw_rect(map_rect.grow(-6.0), variant.coast_color.lightened(0.35), false, 1.0)
		return
	# море занимает всё поле: карта это земля в океане
	draw_rect(Rect2(Vector2.ZERO, size), variant.sea_color)
	if map_rect.size.x <= 4.0:
		return
	# рамка листа: по ней видно, как карта вмещается в экран
	draw_rect(map_rect, variant.coast_color, false, 3.0)
	draw_rect(map_rect.grow(-6.0), variant.coast_color.lightened(0.35), false, 1.0)
	for island in variant.land:
		var land_points := polygon_screen(island)
		if land_points.size() >= 3:
			draw_colored_polygon(land_points, variant.land_color)
			var coast := land_points.duplicate()
			coast.append(land_points[0])
			draw_polyline(coast, variant.coast_color, COAST_WIDTH, true)
	for sea in variant.water:
		var sea_points := polygon_screen(sea)
		if sea_points.size() >= 3:
			draw_colored_polygon(sea_points, variant.sea_color)
			var edge := sea_points.duplicate()
			edge.append(sea_points[0])
			draw_polyline(edge, variant.coast_color, COAST_WIDTH * 0.7, true)
	for forest in variant.forests:
		var forest_points := polygon_screen(forest)
		if forest_points.size() >= 3:
			draw_colored_polygon(forest_points, variant.forest_color)
			var edge := forest_points.duplicate()
			edge.append(forest_points[0])
			draw_polyline(edge, variant.forest_edge, FOREST_WIDTH, true)
	for marsh in variant.marshes:
		var marsh_points := polygon_screen(marsh)
		if marsh_points.size() >= 3:
			draw_colored_polygon(marsh_points, variant.marsh_color)
			var marsh_edge_line := marsh_points.duplicate()
			marsh_edge_line.append(marsh_points[0])
			draw_polyline(marsh_edge_line, variant.marsh_edge, MARSH_WIDTH, true)
			# кочки: короткие чёрточки по низине
			var marsh_step := maxi(3, int(marsh_points.size() / 7.0))
			var marsh_i := 0
			while marsh_i < marsh_points.size():
				var reed := marsh_points[marsh_i]
				draw_line(reed, reed + Vector2(0.0, -5.0), variant.marsh_edge, MARSH_WIDTH)
				marsh_i += marsh_step
	for salt in variant.salt_flats:
		var salt_points := polygon_screen(salt)
		if salt_points.size() >= 3:
			draw_colored_polygon(salt_points, variant.salt_color)
			var salt_edge_line := salt_points.duplicate()
			salt_edge_line.append(salt_points[0])
			draw_polyline(salt_edge_line, variant.salt_edge, SALT_WIDTH, true)
	for range_area in variant.mountains:
		_draw_mountain(range_area)
	for river in variant.rivers:
		if river.size() >= 2:
			draw_polyline(polygon_screen(river), variant.river_color, RIVER_WIDTH, true)


## Гора: залитый массив с тёмным краем и пиками по его гребню.
func _draw_mountain(points: PackedVector2Array) -> void:
	var screen_points := polygon_screen(points)
	if screen_points.size() < 3:
		return
	draw_colored_polygon(screen_points, variant.mountain_color)
	var edge := screen_points.duplicate()
	edge.append(screen_points[0])
	draw_polyline(edge, variant.mountain_edge, MOUNTAIN_WIDTH, true)
	# пики: маленькие треугольники по каждой второй точке массива
	var step := maxi(2, int(screen_points.size() / 9.0))
	var i := 0
	while i < screen_points.size():
		var top := screen_points[i]
		var triangle := PackedVector2Array([
			top + Vector2(-PEAK_BASE * 0.5, 0.0),
			top + Vector2(0.0, -PEAK_HEIGHT),
			top + Vector2(PEAK_BASE * 0.5, 0.0),
		])
		draw_colored_polygon(triangle, variant.mountain_peak)
		i += step
