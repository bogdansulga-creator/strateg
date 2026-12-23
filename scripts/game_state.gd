@tool
class_name GameState
extends Node

## Emitted whenever the move passes to the other side.
signal turn_changed(faction: int, turn_number: int)
## Emitted whenever the moves left change, so the HUD can follow the count.
signal moves_changed(left: int)

## Armies this state watches. Resolved from the sibling "Units" when left empty.
@export var units: Units
## Which side is moving: 0 = player, 1 = enemy.
@export var current_faction: int = 0
## Number of the current turn, starting at 1.
@export var turn_number: int = 1
## АС (активации солдата) за ход: столько юнитов сторона задействует. 0 - число
## берётся из правил (data/battle_rules.tres). Задействованный юнит тратит свои
## ОД (до двух); первое его действие в ходу списывает один АС, остальные идут без
## нового АС.
@export var moves_per_turn: int = 0
## ОД (очки действия) у одного юнита за ход. 0 - число из правил. ОД платят за
## шаг, удар и блок; вилам, начавшим ход в лесу, правила дают лишнюю ОД.
@export var max_actions_per_unit: int = 0
## Числа движения и боя новых правил «4 АС и 2 ОД» (решение автора 12.12.2026).
## Пусто - берётся общий набор data/battle_rules.tres: крутите числа в ресурсе,
## код читает их каждый шаг.
@export var rules: BattleRules
## Start a fresh match when the scene is run. Off when the scene is edited.
@export var reset_on_ready: bool = true
## Зерно боя: 0 - каждый запуск случаен, как раньше. Другое число задаёт общий
## случай партии: боты и мелкие броски идут одной последовательностью, и та же
## партия повторяется от запуска к запуску. Для полного повтора закрепите и
## layout_seed у Units.
@export var battle_seed: int = 0
## Печатать каждый переход хода в консоль. Выключенный, лог остаётся чистым на
## длинных замерах ботов.
@export var trace_turns: bool = false
## Живёт ли в этом бою стойка «Защита» (блок): уровень гасит её в демо
## (LevelData.block_enabled, ставит LevelLoader). Панель действий по этому полю
## прячет кнопку блока, а мечи в блок не встают (просьба автора 12.12.2026).
@export var block_enabled: bool = true
## Сторона, которую в этом бою ведёт бот: её ход игрок не может прервать кнопкой
## (её ставит BotController при запуске боя). -1 - бота нет, обе стороны ходят
## вручную: песочница и замеры. Иначе второй щелчок «Конец хода» отбирал бы ход у
## противника, и бота можно было заморить без ходов (баг автора 23.12.2026).
@export var bot_plays_side: int = -1

const FACTION_NAMES: Array[String] = ["Игрок", "Противник"]

## Ходы, оставшиеся стороне: по одному на юнит, ещё не задействованный в этом
## ходу. Refilled by end_turn().
var moves_left: int = 0

## Обе стороны стояли на поле к началу боя: иначе песочница с односторонней
## расстановкой объявляла бы победу сразу. Строка HUD и экран исхода показывают
## исход, только когда здесь true. Ставится в reset().
var had_two_armies: bool = false

## Демо-правило «сломать 3/5»: доля боевых юнитов стороны (Светоча не считаем),
## потеря которой значит, что её строй сломлен. Ставится из уровня
## (LevelData.win_share); 0 - правило выключено (решение автора 12.12.2026).
var break_share: float = 0.0
## Боевые юниты (без Светочей) и Светочи сторон на старте боя: по ним считаются
## потери и падение Светоча. Заполняется в reset().
var soldiers_at_start: Array[int] = [0, 0]
var generals_at_start: Array[int] = [0, 0]

## Read-only. Shown in the Inspector so the match state is visible while editing.
var state_label: String = ""


func _ready() -> void:
	_resolve_units()
	_sync_rules()
	if reset_on_ready and not Engine.is_editor_hint():
		reset()
	else:
		moves_left = moves_per_turn
	refresh_label()


## Подтягивает числа из правил: АС стороны и ОД юнита. Значения, заданные в
## инспекторе вручную (> 0), не трогаются.
func _sync_rules() -> void:
	if rules == null:
		rules = BattleRules.default_rules()
	if rules == null:
		return
	if moves_per_turn <= 0:
		moves_per_turn = rules.activations_per_turn
	if max_actions_per_unit <= 0:
		max_actions_per_unit = rules.od_per_unit


## Starts a fresh match: the player moves first, turn 1.
func reset() -> void:
	if battle_seed != 0:
		seed(battle_seed)
	current_faction = 0
	turn_number = 1
	moves_left = moves_per_turn
	had_two_armies = not units_of(0).is_empty() and not units_of(1).is_empty()
	soldiers_at_start = [_count_soldiers(0), _count_soldiers(1)]
	generals_at_start = [_count_generals(0), _count_generals(1)]
	turn_changed.emit(current_faction, turn_number)
	moves_changed.emit(moves_left)
	refresh_label()


## Passes the move to the other side and counts a full turn when the player's
## move comes round again. The new side gets a full set of moves.
func end_turn() -> void:
	current_faction = 1 - (current_faction % 2)
	if current_faction == 0:
		turn_number += 1
	moves_left = moves_per_turn
	turn_changed.emit(current_faction, turn_number)
	moves_changed.emit(moves_left)
	refresh_label()
	if trace_turns:
		print("ход перешёл: %s, ход №%d" % [faction_name(current_faction), turn_number])


## Завершение хода ИГРОКОМ: ход стороны, которую ведёт бот, так прервать нельзя.
## Иначе вторым щелчком игрок забирал бы ход у противника, и бот не играл бы
## вовсе (баг автора 23.12.2026). Ход бота отдаёт сам BotController, когда
## стороне больше нечем играть.
func player_end_turn() -> void:
	if bot_plays_side >= 0 and current_faction == bot_plays_side:
		return
	end_turn()


## Может ли сторона задействовать этого юнита: он либо уже задействован, либо у
## стороны остался свободный Ход. Без юнита проверяется только запас Ходов.
func can_activate(unit: Unit = null) -> bool:
	if unit == null:
		return moves_left > 0
	return unit.activated or moves_left > 0


## Есть ли стороне чем играть: свободный АС или задействованный юнит с
## неистраченными ОД.
func can_side_act(faction: int = -1) -> bool:
	var side: int = current_faction if faction < 0 else faction
	for unit in units_of(side):
		if unit.joined_to != null and is_instance_valid(unit.joined_to):
			# объединённый юнит не играет сам: его несёт Светоч
			continue
		if unit.activated:
			if unit.moves_left > 0:
				return true
		elif moves_left > 0:
			return true
	return false


## Списывает Действие юнита. Первое Действие юнита в ходу тратит один Ход
## стороны, второе идёт без нового Хода. Без юнита Ход списывается напрямую
## (диагностика и замеры). Ход переходит сам, когда стороне больше нечем играть.
## False, когда списывать нечего.
func spend_action(unit: Unit = null) -> bool:
	if unit == null or not unit.activated:
		if moves_left <= 0:
			return false
		moves_left -= 1
		if unit != null:
			unit.activated = true
		moves_changed.emit(moves_left)
	if not can_side_act():
		end_turn()
	else:
		refresh_label()
	return true


## Side that does not move now.
func enemy_faction() -> int:
	return 1 - (current_faction % 2)


## Name of a side as the player sees it.
func faction_name(faction: int) -> String:
	return FACTION_NAMES[faction % FACTION_NAMES.size()]


## Units of one side still on the map.
func units_of(faction: int) -> Array[Unit]:
	if units == null:
		return []
	return units.units_of(faction)


## True when the side has no units left on the map - the match's only victory
## condition: бой выигран, когда противник разбит целиком. Полководца не
## считаем: Светоч - обычный (сильный) юнит, решение автора 12.12.2026.
func has_lost(faction: int) -> bool:
	return units_of(faction).is_empty()


## Пал ли Светоч стороны: он был на старте боя и его больше нет. False, когда
## Светочей у стороны не было вовсе (первый бой демо идёт без них).
func general_lost(faction: int) -> bool:
	if generals_at_start[faction % 2] <= 0:
		return false
	return _count_generals(faction) <= 0


## Сломлен ли строй стороны: она потеряла не меньше break_share своих боевых
## юнитов (демо-правило «3/5»). break_share == 0 - правило выключено.
func army_broken(faction: int) -> bool:
	var total: int = soldiers_at_start[faction % 2]
	if break_share <= 0.0 or total <= 0:
		return false
	var need := int(ceil(float(total) * break_share))
	return total - _count_soldiers(faction) >= need


## Внутренний флаг демо: строй противника сломлен - по нему запустится сцена
## побега вражеского Светоча. На экран флаг не выводится (просьба автора
## 12.12.2026); считается на месте, поэтому его видно и когда экран исхода спит.
var foe_army_broken: bool:
	get:
		return army_broken(1)


## Внутренний флаг демо: вражеский Светоч сражён. Отдельный от foe_army_broken,
## чтобы сцена различала побег и гибель: если Светоча убили, сцена тоже
## включается (просьба автора 12.12.2026).
var foe_general_slain: bool:
	get:
		return general_lost(1)


## Боевые юниты стороны: все, кроме Светочей.
func _count_soldiers(faction: int) -> int:
	var count := 0
	for unit in units_of(faction):
		if unit.stats != null and not unit.stats.is_general:
			count += 1
	return count


## Светочи стороны на карте.
func _count_generals(faction: int) -> int:
	var count := 0
	for unit in units_of(faction):
		if unit.stats != null and unit.stats.is_general:
			count += 1
	return count


## Gives every unit of the moving side its movement points and actions back.
## Called whenever the turn changes, so movement lives in one place instead of
## inside each unit.
func reset_moves() -> void:
	for unit in units_of(current_faction):
		unit.actions_used = 0
		unit.attacked = false
		unit.activated = false
		# блок держится до этого хода, но сам ход стоит одной ОД
		unit.block_penalty = unit.blocking
		unit.blocking = false
		# запас ОД заново: вилы, начавшие ход в лесу, начинают с трёх ОД;
		# вход в лес посреди хода бонуса не даёт
		unit.begin_turn_od()


## Rebuilds the read-only line for the Inspector.
func refresh_label() -> void:
	state_label = "ход: %s  |  ход №%d  |  АС: %d  |  юнитов: %d против %d" % [
		faction_name(current_faction),
		turn_number,
		moves_left,
		units_of(0).size(),
		units_of(1).size(),
	]


func _get_property_list() -> Array[Dictionary]:
	return [{
		"name": "state_label",
		"type": TYPE_STRING,
		"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
	}]


func _resolve_units() -> void:
	if units != null:
		return
	var parent := get_parent()
	if parent != null:
		units = parent.get_node_or_null("Units") as Units


## Wired to MapController.end_turn_pressed in the scene (клавиша хода).
func _on_end_turn_pressed() -> void:
	player_end_turn()