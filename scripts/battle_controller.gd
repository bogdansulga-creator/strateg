@tool
class_name BattleController
extends Node

## Ведёт бой: удар по соседнему врагу и блок.
##
## Правила по доске:
##  * удар стоит одну ОД и делается один раз за ход на юнита;
##  * блок стоит одну ОД, до своего следующего хода юнит получает вдвое меньше
##    урона, а этот следующий ход начинается с одной ОД вместо двух;
##  * река: удар с суши в воду идёт с надбавкой +25%, а юнит в воде ниже 30%
##    здоровья гибнет - «его уносит река» (решения автора 12.12.2026);
##  * урон считается по данным юнита, гибель убирает фишку с карты (сторона
##    разбита, когда выведен её последний юнит - State.has_lost()).
##
## Зона контроля рисуется на слое "Zone": соседние гексы юнитов threat_faction.
## Блок отмечается на слое "Block". Оба цвета и включение - экспортируемые поля.

## Чья зона показывается: сторона, чьи юниты держат соседние гексы под ударом.
@export var threat_faction: int = 1
## Показывать зону контроля. По умолчанию выключено: затемнение вокруг чужих
## отрядов читалось как "возможные ходы" и мешало. Правило зоны работает всегда,
## это только краска - включить обратно можно галочкой в инспекторе.
@export var show_zone: bool = false
## Цвет зоны контроля.
@export var zone_modulate: Color = Color(0.95, 0.35, 0.3, 0.32)
## Показывать отметку блока.
@export var show_block: bool = true
## Цвет отметки блока.
@export var block_modulate: Color = Color(1, 0.85, 0.35, 0.42)
## Фланг: удар, когда напротив цели стоит свой. Сила удара растёт на эту долю, и
## от неё считаются и ломание брони, и урон по здоровью.
@export var flank_bonus: float = 0.5
## Куда смотрит сторона игрока. Перед юнитом - три гекса в эту сторону, за ним -
## три напротив. По умолчанию стороны смотрят друг на друга.
@export var facing_player: Vector2 = Vector2(0, -1)
## Куда смотрит сторона противника.
@export var facing_enemy: Vector2 = Vector2(0, 1)
## Как показывать гибель отряда: огненная вспышка, удар молнии или жребий.
@export_enum("Огонь", "Молния", "Вперемешку") var death_effect: int = 2
## Оставлять вспышку на карте незатухающей: так её разглядывают на снимках.
@export var hold_death_effect: bool = false

## Сколько стоит постановка блока. По умолчанию блок берёт один Ход стороны
## и одно действие юнита; штраф на следующий ход (одно действие вместо двух)
## остаётся во всех режимах. Режимы нужны, чтобы сравнить варианты замерами.
@export_enum("Платит Ход (как сейчас)", "Без Хода из пула", "Полностью бесплатно") var block_cost_mode: int = 0

## Map. Resolved from the sibling "HexGrid" when empty.
@export var grid: HexGrid
## Armies. Resolved from the sibling "Units" when empty.
@export var units: Units
## Match state. Resolved from the sibling "GameState" when empty.
@export var state: GameState
## Movement rules. Resolved from the sibling "Movement" when empty.
@export var movement: MoveController
## Layer the zone is painted on. Resolved under the grid when empty.
@export var zone_layer: TileMapLayer
## Layer the block marks are painted on. Resolved under the grid when empty.
@export var block_layer: TileMapLayer

## Last thing that happened in the fight, for the HUD: "Рыцари бьёт Вилы: 4 урона".
var last_event: String = "" 

## Emitted after any fight action, so the HUD can refresh.
signal battle_changed()
## Удар состоялся: для звука и вспышек. killed означает, что цель погибла этим ударом.
signal unit_struck(striker: Unit, victim: Unit, killed: bool)
## Юнит встал в блок.
signal unit_blocked(unit: Unit)


func _ready() -> void:
	_resolve()
	if state != null and not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	if movement != null and not movement.unit_moved.is_connected(_on_unit_moved):
		movement.unit_moved.connect(_on_unit_moved)
	paint()


# ------------------------------------------------------------------ бой ----

## Удар по соседнему врагу: одна ОД юнита, а если он ещё не задействован
## в этом ходу, то и один АС стороны. Один удар за ход на юнита. Сначала трещит
## броня цели, и только когда она осыпалась, удары идут по здоровью целиком.
## Фланговый удар бьёт в полтора раза сильнее, а удар с суши в воду - на четверть.
func attack(attacker: Unit, target: Unit) -> bool:
	if not can_attack(attacker, target):
		return false
	var power: int = attacker.stats.attack
	var flanked := is_flanking(attacker, target)
	if flanked:
		power = maxi(1, int(float(power) * (1.0 + flank_bonus)))
	# удар с суши в воду +25%: вода не защищает, а выдаёт цель
	var water_bonus := is_water_strike(attacker, target)
	if water_bonus:
		power = maxi(1, roundi(float(power) * (1.0 + _rules().land_to_water_bonus)))
	var result: Dictionary = target.take_hit(attacker, power, flanked)
	attacker.attacked = true
	attacker.actions_used += BattleRules.POINTS_PER_OD
	attacker.refresh_od()
	if state != null:
		state.spend_action(attacker)
	var how := Lang.l(" во фланг") if flanked else ""
	if water_bonus:
		how += Lang.l(" с берега в воду")
	var chipped: int = result.get("armour", 0)
	var dealt: int = result.get("health", 0)
	var shielded: bool = result.get("shield", false)
	var attacker_name: String = Lang.l(attacker.stats.display_name)
	var target_name: String = Lang.l(target.stats.display_name)
	if chipped > 0:
		last_event = Lang.l("%s бьёт %s%s: броня %d, здоровье %d") % [attacker_name, target_name, how, chipped, dealt]
	elif shielded:
		last_event = Lang.l("%s бьёт %s%s: щит держит броню, здоровье %d") % [attacker_name, target_name, how, dealt]
	else:
		last_event = Lang.l("%s бьёт %s%s: здоровье %d") % [attacker_name, target_name, how, dealt]
	var killed := target.is_dead()
	if movement != null and movement.is_joined(target):
		# удар по отряду: связь рвётся, все вступают в бой
		movement.dissolve(target.joined_to)
	if killed:
		last_event += Lang.l(", %s погибает") % target_name
		unit_struck.emit(attacker, target, true)
		remove_unit(target)
	else:
		unit_struck.emit(attacker, target, false)
		# раненого в воде уносит река: вода не прощает слабых
		check_water_death(target)
	paint()
	battle_changed.emit()
	return true


## Прогноз удара: сколько брони и здоровья снимет этот удар, будет ли он фланговым
## и добьёт ли цель. Числа берутся из Unit.hit_result(), то есть из тех же правил,
## что применяет настоящий удар.
func forecast(attacker: Unit, target: Unit) -> Dictionary:
	if attacker == null or target == null or attacker.stats == null:
		return {}
	var power: int = attacker.stats.attack
	var flanked := is_flanking(attacker, target)
	if flanked:
		power = maxi(1, int(float(power) * (1.0 + flank_bonus)))
	var water_bonus := is_water_strike(attacker, target)
	if water_bonus:
		power = maxi(1, roundi(float(power) * (1.0 + _rules().land_to_water_bonus)))
	var result := target.hit_result(power, flanked)
	result["flanked"] = flanked
	result["water_bonus"] = water_bonus
	result["kills"] = int(result.get("health", 0)) >= target.health
	return result


## Можно ли бить: враг рядом, у юнита есть Действие или Ход стороны на него, и он не бил.
## Спутник Светоча бьёт с места, тратя своё Действие: в отряде он не ходит и не
## блокирует, но колонна без него не балласт (проверено замером: без удара
## партии морозили, 8-12 ничьих из 44).
func can_attack(attacker: Unit, target: Unit) -> bool:
	if attacker == null or target == null or attacker.faction == target.faction:
		return false
	if attacker.attacked or movement == null \
			or not movement.can_act_for(attacker, BattleRules.POINTS_PER_OD):
		return false
	if state != null and not state.can_activate(attacker):
		return false
	if grid == null:
		return false
	return grid.neighbours(attacker.cell).has(target.cell)


## Куда смотрит сторона. Стороны стоят друг напротив друга, поэтому по умолчанию
## игрок смотрит вверх, а противник вниз.
func facing_of(faction: int) -> Vector2:
	return facing_enemy if faction % 2 == 1 else facing_player


## Фланг: удар со спины цели и по одиночке. Перед юнитом три гекса - это обычный
## удар без бонусов, за ним три гекса - фланг. Если рядом с целью со стороны удара
## стоит её союзник, строй прикрывает бок и фланга нет: обойти можно только
## одинокого. Фланговый удар идёт мимо брони (см. Unit.take_hit).
func is_flanking(attacker: Unit, target: Unit) -> bool:
	if attacker == null or target == null:
		return false
	return flanks_from(attacker.cell, target)


## Будет ли фланговым удар из этого гекса: он лежит за спиной цели и её строй не
## прикрывает этот бок. Отдельная функция нужна боту - он примеряет гексы.
func flanks_from(cell: Vector2i, target: Unit) -> bool:
	if not is_flank_cell(cell, target):
		return false
	return not flank_is_covered(cell, target)


## Прикрыт ли бок: союзник цели стоит рядом с атакующим, на гексах, смежных и с
## целью. Так строй закрывает плечи и спину своих.
func flank_is_covered(cell: Vector2i, target: Unit) -> bool:
	if grid == null or target == null or movement == null:
		return false
	var near := grid.neighbours(target.cell)
	for other in grid.neighbours(cell):
		if other == target.cell or not near.has(other):
			continue
		var guard := movement.unit_at(other)
		if guard != null and guard.faction == target.faction:
			return true
	return false


## Будет ли фланговым удар, если встать в этот гекс: он лежит за спиной цели.
## Отдельная функция нужна боту - он примеряет гексы, на которые ещё не встал.
func is_flank_cell(cell: Vector2i, target: Unit) -> bool:
	if grid == null or target == null:
		return false
	var from := grid.hex_to_world(cell) - grid.hex_to_world(target.cell)
	if from.length_squared() <= 0.0:
		return false
	return from.normalized().dot(facing_of(target.faction)) < 0.0


## Может ли отряд вставать в блок: это умеют только мечи со щитом, и только в
## бою, где уровень не погасил стойку «Защита» (демо гасит её).
func can_block(unit: Unit) -> bool:
	if unit == null or unit.stats == null:
		return false
	return unit.stats.can_block and unit.block_enabled


## Ставит блок: урон по юниту до его следующего хода вдвое меньше, а сам
## следующий ход начинается с одного действия. Сколько стоит сам блок, решает
## block_cost_mode: как сейчас (Ход стороны и действие юнита), без Хода стороны
## или совсем бесплатно.
func block(unit: Unit) -> bool:
	if unit == null or unit.blocking:
		return false
	if movement != null and movement.is_joined(unit):
		last_event = Lang.l("в отряде юнит не встаёт в блок")
		battle_changed.emit()
		return false
	var pays_pool: bool = block_cost_mode == 0
	var counts_action: bool = block_cost_mode <= 1
	if counts_action and (movement == null \
			or not movement.can_act_for(unit, BattleRules.POINTS_PER_OD)):
		return false
	if not can_block(unit):
		if unit.stats != null and unit.stats.can_block:
			# меч бы умел, но этот бой идёт без стойки (демо гасит её уровнем)
			last_event = Lang.l("в этом бою стойка «Защита» выключена")
		else:
			# в оборону встают только мечи: остальным блок недоступен
			last_event = Lang.l("в блок умеют вставать только мечи")
		battle_changed.emit()
		return false
	if pays_pool and state != null and not state.can_activate(unit):
		last_event = Lang.l("стороне больше нечем оплатить блок")
		battle_changed.emit()
		return false
	unit.blocking = true
	if counts_action:
		unit.actions_used += BattleRules.POINTS_PER_OD
		unit.refresh_od()
	if pays_pool and state != null:
		state.spend_action(unit)
	last_event = Lang.l("%s встаёт в блок") % Lang.l(unit.stats.display_name)
	unit_blocked.emit(unit)
	paint()
	battle_changed.emit()
	return true


## Удар именно с суши по цели в воде: такой удар идёт с надбавкой +25%,
## а из воды в сушу бьют обычным уроном (решение автора 12.12.2026).
func is_water_strike(attacker: Unit, target: Unit) -> bool:
	if movement == null or attacker == null or target == null:
		return false
	return movement.is_water(target.cell) and not movement.is_water(attacker.cell)


## Река: юнит в воде ниже порога здоровья гибнет - «его уносит река». Порог из
## правил (30%): проверяется после входа в воду и после каждого удара. True,
## когда юнита унесло.
func check_water_death(unit: Unit) -> bool:
	if unit == null or movement == null or not is_instance_valid(unit):
		return false
	if not movement.is_water(unit.cell) or unit.stats == null:
		return false
	var threshold := maxi(1, int(ceil(float(unit.max_health()) * _rules().river_death_share)))
	if unit.health >= threshold:
		return false
	last_event = Lang.l("%s тонет: унесло рекой") % Lang.l(unit.stats.display_name)
	remove_unit(unit)
	paint()
	battle_changed.emit()
	return true


## Числа боя: из GameState, а без него - общий набор правил.
func _rules() -> BattleRules:
	if state != null and state.rules != null:
		return state.rules
	return BattleRules.default_rules()


## Убирает погибшего юнита с карты и оставляет на его месте вспышку.
func remove_unit(unit: Unit) -> void:
	if unit == null or unit.get_parent() == null:
		return
	if movement != null:
		# гибель командира распускает его отряд
		movement.dissolve(unit)
	var at := unit.global_position
	unit.get_parent().remove_child(unit)
	unit.queue_free()
	spawn_death_effect(at)


## Вспышка на месте погибшего: огонь или молния. Живёт поверх отрядов, поэтому
## её видно и после того, как фишка убрана с карты.
func spawn_death_effect(at: Vector2) -> void:
	if units == null or not units.is_inside_tree():
		return
	var effect := DeathEffect.new()
	var pick := death_effect
	if pick == 2:
		pick = randi() % 2
	effect.style = DeathEffect.Style.LIGHTNING if pick == 1 else DeathEffect.Style.FIRE
	effect.hold = hold_death_effect
	units.add_child(effect)
	effect.global_position = at
	effect.z_index = 6
	effect.play()


# ----------------------------------------------------------- зона и блок ----

## Гексы, которые держит под ударом сторона threat_faction: соседи её юнитов,
## кроме гексов, занятых её же юнитами. Список отсортирован, чтобы результат был
## предсказуем в тестах.
func zone_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if grid == null or state == null:
		return result
	var own := {}
	for unit in state.units_of(threat_faction):
		own[unit.cell] = true
	for unit in state.units_of(threat_faction):
		for neighbour in grid.neighbours(unit.cell):
			if not grid.has_hex(neighbour) or own.has(neighbour) or result.has(neighbour):
				continue
			result.append(neighbour)
	result.sort()
	return result


## Гексы юнитов, которые стоят в блоке.
func blocked_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null:
		return result
	for faction in [0, 1]:
		for unit in state.units_of(faction):
			if unit.blocking:
				result.append(unit.cell)
	result.sort()
	return result


## True when the unit stands in the zone of control - next to an enemy. Бой
## считается начатым именно так: фишки стоят рядом.
func in_zone_of(unit: Unit) -> bool:
	if unit == null or grid == null or state == null:
		return false
	for neighbour in grid.neighbours(unit.cell):
		for other in state.units_of(1 - (unit.faction % 2)):
			if other.cell == neighbour:
				return true
	return false


## Перерисовывает слои зоны и блока.
func paint() -> void:
	_fill(zone_layer, zone_cells(), show_zone, zone_modulate)
	_fill(block_layer, blocked_cells(), show_block, block_modulate)


func _fill(layer: TileMapLayer, cells: Array[Vector2i], visible_on: bool, colour: Color) -> void:
	if layer == null:
		return
	for drawn in layer.get_used_cells():
		layer.erase_cell(drawn)
	layer.visible = visible_on
	if not visible_on:
		return
	layer.modulate = colour
	var source := grid.overlay_source_id if grid != null else 1
	var atlas := grid.overlay_atlas if grid != null else Vector2i.ZERO
	for cell in cells:
		layer.set_cell(cell, source, atlas)


func _on_turn_changed(_faction: int, _turn_number: int) -> void:
	paint()
	battle_changed.emit()


func _on_unit_moved(_unit: Unit) -> void:
	paint()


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
	if movement == null:
		movement = parent.get_node_or_null("Movement") as MoveController
	if zone_layer == null and grid != null:
		zone_layer = grid.get_node_or_null("Zone") as TileMapLayer
	if block_layer == null and grid != null:
		block_layer = grid.get_node_or_null("Block") as TileMapLayer