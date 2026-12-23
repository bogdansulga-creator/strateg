@tool
class_name MoveController
extends Node

## Drives movement: click one of your units to light up the hexes it can reach,
## click a lit hex to walk there. The range comes from the unit's speed and the
## move costs stored in the TileSet, so terrain is what limits movement - no
## hardcoded rules. The yellow middle of the map is only painted differently:
## it costs the same as the grass.

## Emitted after a unit has moved, so the battle layer can repaint the zone.
signal unit_moved(unit: Unit)
## Emitted when the held unit changes, so the HUD can show what is selected.
signal selection_changed(unit: Unit)
## Emitted when the squad picked by a selection frame changes.
signal squad_changed()
## Emitted when the Светоч takes units into his column (объединение).
signal gathered(leader: Unit, joined: int)

## Map the units walk on. Resolved from the sibling "HexGrid" when empty.
@export var grid: HexGrid
## Armies. Resolved from the sibling "Units" when empty.
@export var units: Units
## Match state. Resolved from the sibling "GameState" when empty.
@export var state: GameState
## Source of clicks. Resolved from the parent when empty.
@export var controller: MapController
## Battle rules, for strikes and blocks. Resolved from the sibling "Battle".
@export var battle: BattleController
## Layer the reachable hexes are painted on. Resolved under the grid when empty.
@export var reach_layer: TileMapLayer
## Layer the trail of the bot's last moves is painted on. Resolved under the grid.
@export var trace_layer: TileMapLayer
## Цвет следа: холодный синий, чтобы не путался с оверлеями игрока.
@export var trace_modulate: Color = Color(0.42, 0.58, 1.0, 0.55)
## Показывать след ходов бота.
@export var show_trace: bool = true

## Объединение Светоча: главная фишка кампании. Механика включена; замеры
## сравнивают её режимы и цену.
@export_group("Объединение Светоча")
@export var gather_enabled: bool = true
## Сколько юнитов берёт Светоч за одно объединение.
@export var gather_limit: int = 6
## На каком расстоянии в гексах Светоч собирает юнитов и держит отряд.
@export var gather_range: int = 2
## Что с отрядом после хода Светоча: «Свита» держится и ходит дальше; «Марш»
## распадается после первого перехода. По умолчанию «Свита»: отряд идёт за
## Светочом, пока его не разобьют ударом, не отпустят или не погибнет сам Светоч
## (решение автора: игрок ведёт колонну дальше одного хода).
@export_enum("Свита (идут и дальше)", "Марш (распад после хода)") var gather_mode: int = 0

## Unit the player is holding right now, or null.
var selected: Unit
## Отряд, выделенный рамкой: по щелчку юниты идут к гексу строем.
var squad: Array[Unit] = []
## What each lit hex costs the selected unit, as { Vector2i cell: int cost }.
var cost_map: Dictionary = {}
## Гексы, по которым прошли юниты противника за его последний ход. Показываются
## игроку весь его ход, чтобы было видно, что сделал бот, и стираются, когда бот
## начинает ходить снова.
var bot_trace: Dictionary = {}


func _ready() -> void:
	_resolve()
	# слой следа мог остаться с гексами прошлого сохранения сцены: чистим сразу
	paint_trace()
	if controller != null and not controller.cell_selected.is_connected(_on_cell_selected):
		controller.cell_selected.connect(_on_cell_selected)
	if controller != null and not controller.squad_selected.is_connected(_on_squad_selected):
		controller.squad_selected.connect(_on_squad_selected)
	if state != null and not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	# the first turn_changed() is emitted before this node is ready, so refill here
	if not Engine.is_editor_hint() and state != null:
		state.reset_moves()


## What each hex the unit can still reach costs it, or an empty map when it cannot
## move. Цены считаются в полу-ОД (2 = одна ОД) с учётом местности; запас хода
## юнита - его ОД на этот ход, и шаг сверх запаса невозможен. У вил с лесным
## бонусом третья ОД работает только внутри чащи: как только путь покидает лес,
## за ход разрешены обычные две ОД (уточнение автора 12.12.2026).
func reachable_map(unit: Unit) -> Dictionary:
	var result := {}
	if unit == null or grid == null or unit.moves_left <= 0 or not can_act(unit):
		return result
	if is_joined(unit):
		# в отряде юнит не ходит сам: его несёт Светоч, зато он может бить с места
		return result
	var fields := _walk_fields(unit)
	for cell: Vector2i in fields:
		if cell == unit.cell:
			continue
		var record: Dictionary = fields[cell]
		var cheapest := -1
		for key in ["i", "o"]:
			var value: int = int(record[key])
			if value >= 0 and (cheapest < 0 or value < cheapest):
				cheapest = value
		if cheapest >= 0:
			result[cell] = cheapest
	return result


## Обход доступных гексов с учётом лесного потолка вил: путь, целиком идущий по
## лесу («i»), и путь, уже покинувший лес («o»), считаются отдельно - у второго
## потолок обычные две ОД. Возвращает { cell: {"i": полу-ОД пути «в лесу»,
## "o": путь «покинул лес», "pi"/"po": откуда пришли} }; цена -1 значит
## «состояние недостижимо».
func _walk_fields(unit: Unit) -> Dictionary:
	var fields := {}
	var budget := unit.moves_left
	var bonus_active: bool = unit.forest_od_active and unit.stats != null \
			and unit.stats.forest_bonus
	# потолок после выхода из леса: обычные две ОД (числа из правил)
	var leave_cap := -1
	if bonus_active:
		leave_cap = _rules().od_per_unit * BattleRules.POINTS_PER_OD
	var start_inside := bonus_active and unit.in_forest()
	fields[unit.cell] = {
		"i": 0 if start_inside else -1,
		"o": -1 if start_inside else 0,
		"pi": unit.cell,
		"po": unit.cell,
	}
	var queue: Array[Vector2i] = [unit.cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var record: Dictionary = fields[cell]
		var spent_inside: int = int(record["i"])
		var spent_outside: int = int(record["o"])
		for from_inside: bool in [true, false]:
			var spent: int = spent_inside if from_inside else spent_outside
			if spent < 0:
				continue
			for next in grid.neighbours(cell):
				if not grid.has_hex(next):
					continue
				var step := step_cost(unit, cell, next)
				if step <= 0:
					continue
				var total := spent + step
				if total > budget:
					continue
				var stays_inside: bool = from_inside and grid.terrain_at(next) == "forest"
				if not stays_inside and leave_cap >= 0 \
						and unit.move_points_used + total > leave_cap:
					continue
				var blocker := unit_at(next)
				if blocker != null and blocker != unit:
					continue
				if not may_enter(unit, next):
					continue
				var key := "i" if stays_inside else "o"
				var target: Dictionary = fields.get(next,
						{"i": -1, "o": -1, "pi": next, "po": next})
				if int(target[key]) >= 0 and int(target[key]) <= total:
					continue
				target[key] = total
				target["p" + key] = cell
				fields[next] = target
				queue.append(next)
	return fields


## Цена шага в полу-ОД (2 = одна ОД), с учётом местности и класса юнита.
## Правила «4 АС и 2 ОД» (решение автора 12.12.2026), числа - в battle_rules:
## поле - 1 ОД пехоте и пол-ОД коннице; лес: пехоте стандарт, вилам лишняя ОД за
## стоянку в лесу (см. Unit.od_points), а коннице граница леса стоит 2 ОД, внутри
## леса - 1 ОД за гекс; река: вход, ход и выход по 1 ОД у всех; холм: вход и ход
## внутри 2 ОД, спуск - 1 ОД. 0 - гекс непроходим.
func step_cost(unit: Unit, from: Vector2i, to: Vector2i) -> int:
	if grid == null:
		return 0
	if grid.move_cost_at(to) <= 0:
		return 0
	var rules := _rules()
	var stats: UnitStats = unit.stats if unit != null else null
	var mounted := stats != null and stats.is_cavalry
	var speed := 1 if stats == null else maxi(stats.speed, 1)
	var from_terrain := grid.terrain_at(from)
	var to_terrain := grid.terrain_at(to)
	var from_water := _is_water_terrain(from_terrain)
	var to_water := _is_water_terrain(to_terrain)
	# ровная земля: гекс пехоте за ОД, коннице - за пол-ОД (два гекса за ОД)
	var cost := int(round(float(BattleRules.POINTS_PER_OD) / float(speed)))
	if to_water or from_water:
		cost = rules.river_step_od * BattleRules.POINTS_PER_OD
		if to_water and not from_water:
			cost = rules.river_enter_od * BattleRules.POINTS_PER_OD
		elif from_water and not to_water:
			cost = rules.river_exit_od * BattleRules.POINTS_PER_OD
	if to_terrain == "forest" or from_terrain == "forest":
		if mounted and to_terrain != from_terrain:
			# граница поле/лес и лес/поле: вся ОД уходит на сам переход
			cost = rules.cavalry_forest_border_od * BattleRules.POINTS_PER_OD
		else:
			cost = BattleRules.POINTS_PER_OD
	var climb := grid.elevation_at(to) - grid.elevation_at(from)
	if climb > 0:
		cost = rules.hill_enter_od * BattleRules.POINTS_PER_OD
	elif climb < 0:
		cost = rules.hill_descent_od * BattleRules.POINTS_PER_OD
	elif grid.elevation_at(to) > 0:
		cost = rules.hill_step_od * BattleRules.POINTS_PER_OD
	return cost


## Вода ли этот гекс: река и брод живут по правилам реки - вход, ход и выход по
## ОД у всех, а удар с суши в воду сильнее на четверть.
func is_water(cell: Vector2i) -> bool:
	if grid == null:
		return false
	return _is_water_terrain(grid.terrain_at(cell))


## Числа движения: из GameState, а без него - общий набор правил.
func _rules() -> BattleRules:
	if state != null and state.rules != null:
		return state.rules
	return BattleRules.default_rules()


func _is_water_terrain(terrain: String) -> bool:
	return terrain == "river" or terrain == "ford"


## Hexes the unit can reach this turn. Empty when it has no movement left.
func reachable_cells(unit: Unit) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(reachable_map(unit).keys())
	return cells


## Unit standing on `cell`, or null.
func unit_at(cell: Vector2i) -> Unit:
	if units == null:
		return null
	for unit in units.all_units():
		if unit.cell == cell:
			return unit
	return null


## True while the unit still has ОД left this turn. A unit that braced starts its
## next turn with a single ОД.
func can_act(unit: Unit) -> bool:
	return can_act_for(unit, 1)


## Хватает ли юниту запаса ОД, чтобы заплатить `price` в полу-ОД. Шаг, удар и
## блок стоят по ОД (2 полу-ОД), уход вил из боя - две ОД, поэтому одной проверки
## "есть ли действие" мало.
func can_act_for(unit: Unit, price: int) -> bool:
	if unit == null:
		return false
	return unit.moves_left >= price


## True when the unit stands next to an enemy: it is in the fight.
func in_contact(unit: Unit) -> bool:
	if unit == null or grid == null or units == null:
		return false
	for neighbour in grid.neighbours(unit.cell):
		var other := unit_at(neighbour)
		if other != null and other.faction != unit.faction:
			return true
	return false


## Может ли юнит войти в этот гекс. Из боя не выходят те, кто не умеет отходить:
## такой юнит только переставляется вдоль линии боя - в гекс, который по-прежнему
## касается врага. Вилы из боя вырываются рывком на два гекса за два действия.
func may_enter(unit: Unit, cell: Vector2i) -> bool:
	if not in_contact(unit):
		return true
	if unit.stats != null and unit.stats.can_disengage:
		return true
	return _stays_in_contact(unit, cell)


## Останется ли юнит в бою, если встанет в этот гекс.
func _stays_in_contact(unit: Unit, cell: Vector2i) -> bool:
	for neighbour in grid.neighbours(cell):
		var other := unit_at(neighbour)
		if other != null and other.faction != unit.faction:
			return true
	return false


## Hexes the unit walks through to reach `cell`, starting with the hex it stands
## on, or an empty array when the target is out of reach. Путь собирается по тем
## же двум состояниям, что и reachable_map, поэтому лесной потолок вил не
## обходится задним ходом.
func path_to(unit: Unit, cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit == null or grid == null or not grid.has_hex(cell):
		return result
	if cell == unit.cell:
		result.append(unit.cell)
		return result
	var fields := _walk_fields(unit)
	if not fields.has(cell):
		return result
	var record: Dictionary = fields[cell]
	var entry_state := "i"
	if int(record["o"]) >= 0 \
			and (int(record["i"]) < 0 or int(record["o"]) < int(record["i"])):
		entry_state = "o"
	var chain: Array[Vector2i] = [cell]
	var here := cell
	while here != unit.cell:
		var moved := false
		var try_states: Array[String] = [entry_state]
		if entry_state == "o" and int(record["i"]) >= 0:
			try_states.append("i")
		for try_state: String in try_states:
			var parent: Vector2i = record["p" + try_state]
			if parent == here or not fields.has(parent):
				continue
			var parent_record: Dictionary = fields[parent]
			var parent_cost: int = int(parent_record[try_state])
			if parent_cost < 0 \
					or parent_cost + step_cost(unit, parent, here) != int(record[entry_state]):
				continue
			here = parent
			record = parent_record
			entry_state = try_state
			chain.append(here)
			moved = true
			break
		if not moved:
			return result
	chain.reverse()
	return chain


## Walks `unit` to `cell` and spends the movement it costs. False when the hex is
## out of reach, taken, or the unit has nothing left to spend. The unit is put on
## the new hex at once and glides there, so the board never waits for the picture.
func move_unit(unit: Unit, cell: Vector2i) -> bool:
	if unit == null or grid == null or not grid.has_hex(cell):
		return false
	if is_joined(unit):
		# объединённый юнит шагов сам не делает: его несёт Светоч
		return false
	var blocker := unit_at(cell)
	if blocker != null and blocker != unit:
		return false
	var costs := reachable_map(unit)
	if not costs.has(cell):
		return false
	# цена хода - сам путь в полу-ОД. Уход из боя для вил - рывок: две ОД сразу.
	# Обычный шаг из боя их не выпускает, поэтому цена считается здесь, а не в
	# правилах входа
	var price: int = int(costs[cell])
	if in_contact(unit) and not _stays_in_contact(unit, cell) \
			and unit.stats != null and unit.stats.can_disengage:
		price = maxi(price, 2 * BattleRules.POINTS_PER_OD)
	if not can_act_for(unit, price):
		return false
	if state != null and not state.can_activate(unit):
		return false
	var path := path_to(unit, cell)
	if path.is_empty():
		return false
	var from_world := unit.global_position
	unit.cell = cell
	unit.animate_walk(path, from_world)
	# ход тратит ОД, а не наполняет запас: до конца хода их конечное число.
	# move_points_used помнит полу-ОД, ушедшие именно на ходы: по ним вилы с
	# лесным бонусом держат потолок двух ОД за пределами чащи
	unit.actions_used += price
	unit.move_points_used += price
	unit.refresh_od()
	# первое действие юнита в ходу списывает АС стороны; рывок из боя (две ОД
	# юнита) второго АС не стоит. Ход переходит сам, когда стороне больше нечем
	# играть
	if state != null:
		state.spend_action(unit)
	# река: вошедшего с малым здоровьем уносит течением (решение автора 12.12)
	if battle != null and is_instance_valid(unit) and battle.check_water_death(unit):
		unit_moved.emit(unit)
		return true
	# отряд Светоча идёт вместе с ним: спутники не тратят ничего
	if gather_enabled and unit.stats != null and unit.stats.is_general:
		_carry_squad(unit)
		if gather_mode == 1:
			dissolve(unit)
	unit_moved.emit(unit)
	# след остаётся только от ходов противника: по нему видно, что сделал бот
	if unit.faction != 0:
		_note_trace(path)
	return true


## Запоминает гексы прохода юнита противника и перерисовывает слой следа.
func _note_trace(path: Array[Vector2i]) -> void:
	if not show_trace:
		return
	for cell in path:
		bot_trace[cell] = true
	paint_trace()


## Стирает след: бот снова начал ходить, старый след больше не нужен.
func clear_trace() -> void:
	if bot_trace.is_empty():
		return
	bot_trace = {}
	paint_trace()


## Перерисовывает слой следа ходов бота.
func paint_trace() -> void:
	if trace_layer == null:
		return
	trace_layer.modulate = trace_modulate
	for drawn in trace_layer.get_used_cells():
		trace_layer.erase_cell(drawn)
	if not show_trace:
		return
	var source := grid.overlay_source_id if grid != null else 1
	var atlas := grid.overlay_atlas if grid != null else Vector2i.ZERO
	for cell: Vector2i in bot_trace.keys():
		trace_layer.set_cell(cell, source, atlas)


## Drops the selection and clears the lit hexes, together with the marker of the
## chosen hex - otherwise the marker stays lit after a cancel.
func clear_selection() -> void:
	var had := selected != null or not squad.is_empty()
	selected = null
	squad = []
	cost_map = {}
	paint_reach([])
	if grid != null:
		grid.selected_cell = HexGrid.INVALID_CELL
	if had:
		selection_changed.emit(null)
		squad_changed.emit()


## Repaints the lit hexes from the current selection.
func refresh_selection() -> void:
	if selected == null or not is_instance_valid(selected) or selected.moves_left <= 0:
		clear_selection()
		return
	cost_map = reachable_map(selected)
	if cost_map.is_empty():
		clear_selection()
		return
	var cells: Array[Vector2i] = []
	cells.assign(cost_map.keys())
	paint_reach(cells)


## Draws `cells` on the reach layer, using the same overlay tile as the rest of
## the map so the look stays in one place.
func paint_reach(cells: Array[Vector2i]) -> void:
	if reach_layer == null:
		return
	for drawn in reach_layer.get_used_cells():
		reach_layer.erase_cell(drawn)
	var source := grid.overlay_source_id if grid != null else 1
	var atlas := grid.overlay_atlas if grid != null else Vector2i.ZERO
	for cell in cells:
		reach_layer.set_cell(cell, source, atlas)


## Забирает в отряд свои юниты внутри рамки. Отряд ходит по одному щелчку: юниты
## идут к гексу строем. Возвращает, сколько юнитов попало в рамку.
func select_squad(rect: Rect2) -> int:
	squad = []
	selected = null
	cost_map = {}
	paint_reach([])
	if grid != null:
		grid.selected_cell = HexGrid.INVALID_CELL
	if state == null or units == null or grid == null or state.current_faction != 0:
		selection_changed.emit(null)
		squad_changed.emit()
		return 0
	for unit in units.units_of(0):
		if unit.moves_left <= 0 or not can_act(unit) or is_joined(unit):
			continue
		if rect.has_point(grid.hex_to_world(unit.cell)):
			squad.append(unit)
	selection_changed.emit(null)
	squad_changed.emit()
	return squad.size()


## Отряд идёт к этому гексу: юниты по очереди встают на ближайшую свободную клетку
## на пути к цели, а оказавшись рядом с врагом на цели - бьют его. Действия
## тратятся обычные, поэтому за один ход отряд переходит не весь.
func move_squad(goal: Vector2i) -> int:
	if squad.is_empty() or state == null or grid == null:
		return 0
	var faction := state.current_faction
	var order: Array[Unit] = []
	for unit in squad:
		if is_instance_valid(unit) and unit.moves_left > 0 and can_act(unit):
			order.append(unit)
	order.sort_custom(func(a: Unit, b: Unit) -> bool:
		return a.cell.distance_squared_to(goal) < b.cell.distance_squared_to(goal))
	var moved := 0
	for unit in order:
		if state.current_faction != faction:
			break
		var target := unit_at(goal)
		if target != null and target.faction != unit.faction and battle != null \
				and battle.can_attack(unit, target):
			battle.attack(unit, target)
			moved += 1
			continue
		var step := squad_step(unit, goal)
		if step == Vector2i(-1, -1):
			continue
		if move_unit(unit, step):
			moved += 1
	squad = squad.filter(func(unit: Unit) -> bool: return is_instance_valid(unit))
	squad_changed.emit()
	return moved


## Гекс, на который шагнёт юнит отряда: ближайший к цели из доступных, но только
## если он ближе нынешнего места. (-1, -1) - идти некуда.
func squad_step(unit: Unit, goal: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	if grid == null:
		return best
	var best_distance := grid.hex_to_world(unit.cell).distance_to(grid.hex_to_world(goal))
	for cell: Vector2i in reachable_cells(unit):
		if unit_at(cell) != null:
			continue
		var distance := grid.hex_to_world(cell).distance_to(grid.hex_to_world(goal))
		if distance >= best_distance:
			continue
		best_distance = distance
		best = cell
	return best


# --------------------------------------------------------- объединение ----

## Гексовое расстояние между клетками (число шагов по соседям, местность не в
## счёт). 9999, когда карты нет.
func hex_distance(from: Vector2i, to: Vector2i) -> int:
	if grid == null:
		return 9999
	var seen := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		var distance: int = seen[here]
		if here == to:
			return distance
		for next in grid.neighbours(here):
			if not grid.has_hex(next) or seen.has(next):
				continue
			seen[next] = distance + 1
			queue.append(next)
	return 9999


## Все гексы не дальше `radius` шагов от центра, включая сам центр.
func cells_within(centre: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = [centre]
	if grid == null:
		return result
	for cell: Vector2i in grid.neighbours(centre):
		result.append(cell)
	var edge: Array[Vector2i] = result.duplicate()
	for ring in range(1, radius):
		var grown: Array[Vector2i] = []
		for cell: Vector2i in edge:
			for next: Vector2i in grid.neighbours(cell):
				if not grid.has_hex(next) or result.has(next):
					continue
				result.append(next)
				grown.append(next)
		edge = grown
	return result


## Есть ли кого объединить прямо сейчас: Светоч свободен, у него есть Действие и
## Ход стороны, а рядом стоят свои без боя в пределах gather_range.
func can_gather(leader: Unit) -> bool:
	return gather_enabled and _gather_ready(leader) and not gather_candidates(leader).is_empty()


## Кого Светоч возьмёт в отряд: свои не генералы в радиусе, не в бою и ещё не в
## отряде. Ближние идут первыми.
func gather_candidates(leader: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	if leader == null or units == null or grid == null:
		return result
	for unit in units.units_of(leader.faction):
		if unit == leader or unit.stats == null or unit.stats.is_general:
			continue
		if unit.joined_to != null or in_contact(unit):
			continue
		if hex_distance(leader.cell, unit.cell) > gather_range:
			continue
		result.append(unit)
	result.sort_custom(func(a: Unit, b: Unit) -> bool:
		return hex_distance(leader.cell, a.cell) < hex_distance(leader.cell, b.cell))
	return result


## Объединение: Светоч за одно Действие берёт под руку ближайших своих в радиусе.
## Юниты остаются на своих гексах, ничего не тратят и дальше идут вместе с ним.
## Возвращает число взятых (0, когда объединять некого или нельзя).
func gather_around(leader: Unit) -> int:
	if not _gather_ready(leader):
		return 0
	var room := gather_limit - joined_units(leader).size()
	var taken: Array[Unit] = []
	for unit in gather_candidates(leader):
		if taken.size() >= room:
			break
		taken.append(unit)
	if taken.is_empty():
		return 0
	for unit in taken:
		unit.joined_to = leader
	leader.actions_used += BattleRules.POINTS_PER_OD
	leader.refresh_od()
	if state != null:
		state.spend_action(leader)
	# золотой столб света в небо: объединение видно на карте
	var host := get_parent()
	if host != null:
		var flash := GatherLight.new()
		host.add_child(flash)
		flash.global_position = leader.global_position
	gathered.emit(leader, joined_units(leader).size())
	return taken.size()


## Юниты, идущие за этим Светочом.
func joined_units(leader: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	if leader == null or units == null:
		return result
	for unit in units.units_of(leader.faction):
		if unit.joined_to == leader:
			result.append(unit)
	return result


## Отпускает отряд Светоча: юниты снова свободны.
func dissolve(leader: Unit) -> void:
	if leader == null:
		return
	for unit in joined_units(leader):
		unit.joined_to = null


## «Отпустить отряд»: игрок сам распускает строй, когда решает, что отряд больше
## не нужен. Ничего не стоит: отряд - не действие, а состояние. Возвращает, сколько
## юнитов вышло на свободу.
func release_squad(leader: Unit) -> int:
	var freed := joined_units(leader).size()
	if freed > 0:
		dissolve(leader)
		gathered.emit(leader, 0)
	return freed


## Правда ли юнит идёт в чьём-то отряде.
func is_joined(unit: Unit) -> bool:
	return unit != null and unit.joined_to != null and is_instance_valid(unit.joined_to)


## Ведёт отряд за Светочом: каждый спутник шагает к ближайшей свободной клетке в
## gather_range от его нового места. Спутники не тратят ни Действий, ни Хода.
func _carry_squad(leader: Unit) -> void:
	for follower in joined_units(leader):
		if hex_distance(leader.cell, follower.cell) <= gather_range:
			continue
		var spot := _free_spot_near(leader, follower)
		if spot == Vector2i(-1, -1):
			continue
		var path := _free_path(follower, spot)
		if path.size() < 2:
			continue
		var from_world := follower.global_position
		follower.cell = spot
		follower.animate_walk(path, from_world)
		unit_moved.emit(follower)
		# спутник мог встать в воду у берега: раненого унесёт вместе с колонной
		if battle != null and is_instance_valid(follower):
			battle.check_water_death(follower)


## Готова ли почва для объединения: Светоч, его Действие и Ход стороны.
func _gather_ready(leader: Unit) -> bool:
	if leader == null or leader.stats == null or not leader.stats.is_general:
		return false
	if not gather_enabled or units == null or state == null:
		return false
	if is_joined(leader):
		return false
	if not can_act_for(leader, BattleRules.POINTS_PER_OD) or not state.can_activate(leader):
		return false
	return joined_units(leader).size() < gather_limit


## Свободная проходимая клетка не дальше gather_range от Светоча, ближайшая к
## спутнику. (-1, -1), когда места рядом нет.
func _free_spot_near(leader: Unit, follower: Unit) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := 9999
	for cell: Vector2i in cells_within(leader.cell, gather_range):
		if cell == leader.cell or cell == follower.cell:
			continue
		var blocker := unit_at(cell)
		if blocker != null and blocker != follower:
			continue
		if step_cost(follower, follower.cell, cell) <= 0:
			continue
		var score := hex_distance(follower.cell, cell)
		if score < best_score:
			best_score = score
			best = cell
	return best


## Короткий путь спутника к клетке: без бюджета, только проходимая земля и
## занятые гексы. Пустой массив, когда пути нет.
func _free_path(unit: Unit, cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit == null or grid == null or not grid.has_hex(cell):
		return result
	var came_from := {unit.cell: unit.cell}
	var queue: Array[Vector2i] = [unit.cell]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		if here == cell:
			break
		for next in grid.neighbours(here):
			if not grid.has_hex(next) or came_from.has(next):
				continue
			if step_cost(unit, here, next) <= 0:
				continue
			var blocker := unit_at(next)
			if blocker != null and blocker != unit:
				continue
			came_from[next] = here
			queue.append(next)
	if not came_from.has(cell):
		return result
	var step := cell
	while step != unit.cell:
		result.append(step)
		step = came_from[step]
	result.append(unit.cell)
	result.reverse()
	return result


func _on_squad_selected(rect: Rect2) -> void:
	select_squad(rect)


func _on_cell_selected(cell: Vector2i) -> void:
	if state == null or grid == null or not grid.has_hex(cell):
		return
	# отряд: щелчок по гексу ведёт отряд туда, а щелчок по своему из отряда
	# оставляет из всего отряда одного юнита
	if not squad.is_empty():
		var mate := unit_at(cell)
		if mate != null and squad.has(mate):
			squad = []
			squad_changed.emit()
		else:
			move_squad(cell)
			return
	# a click on a lit hex walks the held unit there
	if selected != null and cost_map.has(cell):
		if move_unit(selected, cell):
			refresh_selection()
			return
	# a click on an adjacent enemy strikes it, if the held unit can still fight
	if selected != null and battle != null and battle.can_attack(selected, unit_at(cell)):
		battle.attack(selected, unit_at(cell))
		refresh_selection()
		return
	# a click on a unit of the moving side picks it up
	var unit := unit_at(cell)
	if unit != null and unit.faction == state.current_faction and unit.moves_left > 0 \
			and state.can_activate(unit) and can_act(unit) and not is_joined(unit):
		var changed := selected != unit
		selected = unit
		refresh_selection()
		if changed:
			selection_changed.emit(unit)
		return
	clear_selection()


func _on_turn_changed(turn_faction: int, _turn_number: int) -> void:
	if state != null:
		state.reset_moves()
	clear_selection()
	# ход бота стирает прошлый след: он снова идёт по карте
	if turn_faction != 0:
		clear_trace()


## Ставит блок выбранному юниту по действию "block" (клавиша B), а по отмене
## (ПКМ или Esc) снимает выбор вместе с подсвеченными ходами.
func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event.is_action_pressed("block"):
		try_block()
	elif event.is_action_pressed("cancel"):
		clear_selection()


## Блок выбранному юниту: одно действие, половинный урон до его следующего хода.
func try_block() -> bool:
	if selected == null or battle == null:
		return false
	if not battle.block(selected):
		return false
	refresh_selection()
	return true


func _resolve() -> void:
	var parent := get_parent()
	if parent == null:
		return
	if grid == null:
		grid = parent.get_node_or_null("HexGrid") as HexGrid
	if units == null:
		units = parent.get_node_or_null("Units") as Units
	if state == null:
		state = parent.get_node_or_null("GameState") as GameState
	if controller == null:
		controller = parent as MapController
	if battle == null:
		battle = parent.get_node_or_null("Battle") as BattleController
	if reach_layer == null and grid != null:
		reach_layer = grid.get_node_or_null("Reach") as TileMapLayer
	if trace_layer == null and grid != null:
		trace_layer = grid.get_node_or_null("Trace") as TileMapLayer