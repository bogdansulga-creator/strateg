@tool
class_name StepHints
extends Node2D

## Подсказки прямо на карте: цена шага в ОД на подсвеченных гексах и прогноз
## удара, когда курсор стоит на враге и свой отряд выбран.
##
## Числа здесь не считаются заново: цена хода приходит из Movement.cost_map, а
## урон - из Battle.forecast(), который использует Unit.hit_result(). Один и тот же
## расчёт ведёт настоящий удар, поэтому подсказка не может разойтись с игрой.
##
## В редакторе на гексе preview_cell рисуется образец: по нему настраиваются
## размер и цвет шрифта, не запуская игру.

## Показывать подсказки. Выключить можно одной галочкой, не удаляя узел.
@export var enabled: bool = true

@export_group("Цена шага")
## Показывать цену хода на подсвеченных гексах.
@export var show_costs: bool = true
@export var cost_font_size: int = 16
@export var cost_colour: Color = Color(1.0, 1.0, 1.0, 0.92)
@export var cost_outline_colour: Color = Color(0.05, 0.06, 0.08, 0.85)
## Насколько ниже центра гекса стоят цифры цены, в пикселях.
@export var cost_offset_y: float = 16.0

@export_group("Прогноз удара")
## Показывать прогноз урона по врагу, на котором стоит курсор.
@export var show_forecast: bool = true
@export var forecast_font_size: int = 15
@export var forecast_colour: Color = Color(1.0, 1.0, 1.0, 0.95)
@export var forecast_back_colour: Color = Color(0.06, 0.07, 0.1, 0.88)
## Ширина и высота таблички прогноза, в пикселях.
@export var forecast_size: Vector2 = Vector2(210.0, 52.0)

@export_group("Образец в редакторе")
## Гекс, на котором в редакторе рисуется образец подсказок. Подвигай его по карте,
## чтобы примерить вид подсказок к местности.
@export var preview_cell: Vector2i = Vector2i(8, 7)

## Карта. Находится у соседа "HexGrid", если поле пустое.
@export var grid: HexGrid
## Правила движения: из них берётся цена подсвеченных ходов.
@export var movement: MoveController
## Правила боя: из них берётся прогноз удара.
@export var battle: BattleController


var _had_active_hints: bool = false


func _ready() -> void:
	_resolve()
	queue_redraw()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var has_active_hints: bool = _has_active_hints()
	# Redraw once after deselection to clear the last visible hints.
	if has_active_hints or _had_active_hints:
		queue_redraw()
	_had_active_hints = has_active_hints


func _has_active_hints() -> bool:
	if not enabled or grid == null or movement == null:
		return false
	var has_costs: bool = show_costs and not movement.cost_map.is_empty()
	var can_show_forecast: bool = show_forecast and battle != null and is_instance_valid(movement.selected)
	return has_costs or can_show_forecast


func _draw() -> void:
	if grid == null:
		return
	if Engine.is_editor_hint():
		_draw_sample()
		return
	if not enabled:
		return
	if show_costs:
		_draw_costs()
	if show_forecast:
		_draw_forecast()


## Цена шага словами, в ОД: пол-ОД - «0.5», одна ОД - «1», две - «2».
## Число приходит в полу-ОД - той же мере, в какой правила платят за шаг.
func price_text(cost_points: int) -> String:
	if cost_points <= 0:
		return ""
	return BattleRules.od_text(cost_points)


## Строки прогноза: имя цели, что снимется и приметы удара. Отдельная функция -
## её проверяют тесты, а рисует её _draw_forecast().
func forecast_lines(attacker: Unit, target: Unit) -> PackedStringArray:
	var lines := PackedStringArray()
	if battle == null or attacker == null or target == null \
			or attacker.stats == null or target.stats == null:
		return lines
	var hit := battle.forecast(attacker, target)
	if hit.is_empty():
		return lines
	lines.append(Lang.l("Удар: %s") % Lang.l(target.stats.display_name))
	var numbers: Array[String] = []
	if int(hit.get("armour", 0)) > 0:
		numbers.append(Lang.l("броня -%d") % int(hit["armour"]))
	numbers.append(Lang.l("здоровье -%d") % int(hit["health"]))
	lines.append(", ".join(numbers))
	var marks: Array[String] = []
	if hit.get("flanked", false):
		marks.append(Lang.l("во фланг"))
	if hit.get("water_bonus", false):
		marks.append(Lang.l("с берега в воду +25%"))
	if hit.get("shield", false):
		marks.append(Lang.l("щит держит броню"))
	elif target.blocking:
		marks.append(Lang.l("цель в блоке"))
	if hit.get("kills", false):
		marks.append(Lang.l("добьёт"))
	if not marks.is_empty():
		lines.append(", ".join(marks))
	return lines


func _draw_costs() -> void:
	if movement == null or movement.cost_map.is_empty():
		return
	var font := ThemeDB.fallback_font
	for key in movement.cost_map:
		var cell: Vector2i = key
		var text := price_text(int(movement.cost_map[key]))
		if text.is_empty():
			continue
		var at := to_local(grid.hex_to_world(cell)) + Vector2(0.0, cost_offset_y)
		_draw_centred(font, at, text, cost_font_size, cost_colour, cost_outline_colour)


func _draw_forecast() -> void:
	if movement == null or battle == null:
		return
	var attacker: Unit = movement.selected
	if attacker == null or not is_instance_valid(attacker):
		return
	var cell: Vector2i = grid.highlight_cell
	if cell.x < 0 or cell.y < 0:
		return
	var target := movement.unit_at(cell)
	if target == null or target.faction == attacker.faction:
		return
	var lines := forecast_lines(attacker, target)
	if lines.is_empty():
		return
	var font := ThemeDB.fallback_font
	var anchor := to_local(grid.hex_to_world(cell))
	var box := Rect2(anchor + Vector2(-forecast_size.x * 0.5, -forecast_size.y - 34.0), forecast_size)
	draw_rect(box, forecast_back_colour, true)
	draw_rect(box, cost_outline_colour, false, 1.0)
	var line_height := float(forecast_font_size) + 4.0
	for index in lines.size():
		var at := box.position + Vector2(8.0, 6.0 + float(forecast_font_size) + line_height * float(index))
		draw_string(font, at, lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, forecast_font_size, forecast_colour)


## Строка по центру точки, с тёмным контуром: цифра читается и на траве, и на песке.
func _draw_centred(font: Font, at: Vector2, text: String, font_size: int,
		colour: Color, outline: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	var left := at - Vector2(width * 0.5, 0.0)
	draw_string_outline(font, left, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, outline)
	draw_string(font, left, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


## Образец для редактора: цена и пример прогноза на гексе preview_cell.
func _draw_sample() -> void:
	if not enabled or preview_cell.x < 0 or not grid.has_hex(preview_cell):
		return
	var font := ThemeDB.fallback_font
	var anchor := to_local(grid.hex_to_world(preview_cell))
	_draw_centred(font, anchor + Vector2(0.0, cost_offset_y), "1",
			cost_font_size, cost_colour, cost_outline_colour)
	var box := Rect2(anchor + Vector2(-forecast_size.x * 0.5, -forecast_size.y - 34.0), forecast_size)
	draw_rect(box, forecast_back_colour, true)
	draw_rect(box, cost_outline_colour, false, 1.0)
	var line_height := float(forecast_font_size) + 4.0
	draw_string(font, box.position + Vector2(8.0, 6.0 + float(forecast_font_size)),
			"Удар: Вилы", HORIZONTAL_ALIGNMENT_LEFT, -1, forecast_font_size, forecast_colour)
	draw_string(font, box.position + Vector2(8.0, 6.0 + float(forecast_font_size) + line_height),
			"броня -2, здоровье -1", HORIZONTAL_ALIGNMENT_LEFT, -1, forecast_font_size, forecast_colour)


func _resolve() -> void:
	var parent := get_parent()
	if parent == null:
		return
	if grid == null:
		grid = parent.get_node_or_null("HexGrid") as HexGrid
	if movement == null:
		movement = parent.get_node_or_null("Movement") as MoveController
	if battle == null:
		battle = parent.get_node_or_null("Battle") as BattleController