@tool
class_name BotController
extends Node

## Plays the enemy's turns, so the match can be played alone.
##
## Every pick stays inside the normal rules: it walks a unit towards the player
## using the same reachable_map() the player's clicks use. Three extras make it
## less of a pushover:
##  * it keeps `guard_size` units around its own Светоч and recalls the nearest
##    one when that ring is broken;
##  * it will not park a unit next to a stronger enemy on its own, but steps in
##    willingly when a second unit can stand beside it - the pair strikes together;
##  * бесстрашные (рыцари) - исключение: они встают под сильного и в одиночку;
##  * a small random nudge keeps it from playing every match the same way;
##  * once the enemy is down to its Светоч and hunt_fighters fighters, it stops
##    being careful and goes for the kill, so matches reach their end;
##  * it does not step back onto the hex it has just left (shuffle_penalty) - that
##    is what makes long endgames grind instead of closing.

## Side the bot plays: 0 = player, 1 = enemy.
@export var faction: int = 1
## Whether the bot plays at all. Turn it off to move both sides by hand.
@export var enabled: bool = true
## Тихий режим для замеров: не печатать ходы бота, чтобы лог не разрастался.
@export var quiet: bool = false
## Pause before the first move, so the player sees the turn change.
@export var think_delay: float = 0.8
## Pause between the bot's moves, so each one can be watched. The walk animation
## of the unit itself plays on top of this pause.
@export var step_delay: float = 0.7

@export_group("Character")
## How many of its own units the bot keeps beside its Светоч.
@export var guard_size: int = 2
## How much the bot prefers a hex where a second unit can join it, in map pixels.
## One row is about 66 px, so 70 means "striking together outweighs one step".
@export var pair_bonus: float = 70.0
## Size of the random nudge added to every score. 0 makes the bot predictable,
## larger values make matches differ.
@export var randomness: float = 8.0
## Насколько бот ценит заход со спины: за такой гекс он держится, даже если тот не
## ближе к цели. Так у бота появляется обход, а не только лобовая атака.
@export var flank_move_bonus: float = 70.0
## Fix the nudge for repeatable matches: 0 means a fresh random one every turn.
@export var random_seed: int = 0
## Сколько боевых юнитов может остаться у противника, чтобы бот перестал
## осторожничать и пошёл добивать его Светоч. Пока враг сильнее, бот бережётся;
## когда у врага остались Светоч и не больше hunt_fighters бойцов, бот идёт на
## генерала даже в одиночку - иначе партия виснет без развязки.
@export var hunt_fighters: int = 1
## Штраф за возврат на гекс, с которого юнит недавно ушёл. Чем свежее возврат,
## тем он тяжелее (штраф умножается на номер шага с конца): маятник между двумя
## гексами гаснет за пару кругов, а нужный обход остаётся возможным.
@export var shuffle_penalty: float = 2.0
## Сколько последних гексов каждого юнита бот помнит для штрафа за возврат.
## 1 ведёт себя как раньше (только последний шаг), 3 гасит маятник между парой
## гексов - именно так Светоч перестаёт ходить туда-сюда в глухих углах.
@export var step_memory: int = 3
## Сколько своих ходов подряд может пройти без единой потери с обеих сторон,
## прежде чем бот перестанет осторожничать и пойдёт на вражеского Светоча.
## Долгая возня без крови (обе армии топчутся у брода) иначе тянет партию в
## лимит ходов. 0 выключает предохранитель.
@export var stalemate_turns: int = 8
## Пользоваться объединением вокруг своего Светоча. Решение автора: бот пока
## механику не применяет (замер показал, что колонна режет боту темп втрое и
## морозит партии). Правила сбора остаются на месте: их включат, когда у бота
## появится своя логика марша и сюжетное право на объединение.
@export var use_gather: bool = false
## Ближе какого расстояния до ближайшего врага бот не собирает отряд: на короткой
## дороге строй только мешает, колонна идёт маршем на дальний переход.
@export var gather_min_distance: int = 4
## Сколько ходов бота Светоч не собирает отряд после того, как отпустил его:
## иначе выходит маятник «собрал-отпустил» (замер: 191 сбор за партию).
@export var gather_cooldown: int = 3
## Предел ожидания конца шага, мс: если анимация оборвалась и сигнал не придёт,
## бот всё равно продолжит ход.
const WALK_WAIT_MS := 8000
## Предел всего хода бота, мс: сторож на случай непредвиденной позиции. Как только
## время вышло, бот печатает предупреждение в консоль и отдаёт ход назад, чтобы
## партия не висла на его ходу.
const TURN_LIMIT_MS := 20000

## Map the units walk on. Resolved from the sibling "HexGrid" when empty.
@export var grid: HexGrid
## Armies. Resolved from the sibling "Units" when empty.
@export var units: Units
## Match state. Resolved from the sibling "GameState" when empty.
@export var state: GameState
## Movement rules. Resolved from the sibling "Movement" when empty.
@export var movement: MoveController
## Battle rules, for strikes. Resolved from the sibling "Battle" when empty.
@export var battle: BattleController

## True while the bot walks its units, so a repeated turn signal cannot start a
## second run on top of the first.
var busy: bool = false

## Enemy the first unit of a pair has already stepped up to: the next action must
## bring the partner to the same enemy, otherwise the pair becomes two lone units.
var pending_pair: Dictionary = {}
## История недавних гексов каждого юнита: { Unit: Array[Vector2i] }. По ней бот
## не возвращается туда, откуда только что ушёл. Живёт между ходами бота -
## маятник виден именно там.
var step_history: Dictionary = {}
## Сколько ходов бота за партию легло на гекс из своей истории. Счётчик для
## замеров: маятник на карте превращается в растущее число.
var repeat_steps: int = 0
## Счётчик предохранителя развязки: сколько ходов бота подряд никто не гибнет.
var _calm_turns: int = 0
var _last_seen_count: int = -1
## Ходов до того, как Светоч снова соберёт отряд: ставится после отпуска.
var _gather_pause: int = 0


func _ready() -> void:
	_resolve()
	if state != null:
		if not state.turn_changed.is_connected(_on_turn_changed):
			state.turn_changed.connect(_on_turn_changed)
		# сторона бота: пока её ход идёт, кнопка «Конец хода» молчит и гаснет,
		# иначе игрок вторым щелчком забирал бы ход у противника
		if enabled and faction == 1 and not Engine.is_editor_hint():
			state.bot_plays_side = faction


## One move for one action as {"unit": Unit, "cell": Vector2i}, or an empty
## dictionary when no unit can gain ground. The guard duty comes first, then the
## best step towards the player that does not leave a unit stranded.
func choose_move() -> Dictionary:
	if state == null or movement == null or grid == null:
		return {}
	var mine := reach_by_unit()
	if mine.is_empty():
		return {}
	# враг почти разбит: бот бросает охрану и идёт на его Светоч
	var hunt := hunt_target()
	if hunt == null:
		var guard := guard_move(mine)
		if not guard.is_empty():
			return guard
		var follow := follow_up_move(mine)
		if not follow.is_empty():
			return follow
	var targets: Array[Vector2i] = []
	if hunt != null:
		targets.append(hunt.cell)
	else:
		targets = _target_positions()
	if targets.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed if random_seed != 0 else randi()
	# расстояния считаются по проходимой земле, с обходом реки: прямая линия
	# упирается в воду и запирает отряд на берегу
	var field := _distance_field(targets)
	var best := {}
	var best_score := INF
	for key in mine:
		var unit: Unit = key
		var reach: Dictionary = mine[key]
		var standing := _field_distance(field, unit.cell)
		for cell_key in reach:
			var cell: Vector2i = cell_key
			var distance := _field_distance(field, cell)
			# заход со спины: такой гекс годится, даже если он не ближе к цели
			# (на добивании бот не обходит, а идёт напрямую)
			var sneak := flank_target(cell) if hunt == null else null
			if (distance >= standing and sneak == null) \
					or (hunt == null and not is_fearless(unit) \
							and is_lonely_against_stronger(unit, cell, mine)):
				continue
			# cheaper ground wins ties, so the unit keeps movement for later turns
			var score := distance + float(reach[cell_key]) * 0.01 + rng.randf() * randomness
			if sneak != null:
				score -= flank_move_bonus
			# шаг назад не повторяется: иначе отряд ходит туда-сюда и партия
			# виснет. Свежий возврат штрафуется тяжелее - маятник гаснет
			var back := back_step_depth(unit, cell)
			if back > 0:
				score += shuffle_penalty * float(back)
			var pair := pair_enemy(unit, cell, mine)
			if pair != null:
				# a pair only counts when the partner is worth fighting beside and
				# a move is still left for it this turn
				var moves_needed: int = 1 if unit.activated else 2
				if state.moves_left < moves_needed \
						or not pair_is_worth_it(unit, pair, cell, mine):
					continue
				score -= pair_bonus
			if score < best_score:
				best_score = score
				best = {"unit": unit, "cell": cell}
				if pair != null:
					best["pair"] = pair
	return best


## Recalls the nearest free unit to the bot's own Светоч when its ring is thin,
## so the commander is never left standing alone. Бесстрашные рейдеры в охрану
## идут последними: сперва кольцо занимают обычные юниты, и только когда никто
## из них не успевает - рыцари.
func guard_move(mine: Dictionary) -> Dictionary:
	var general := own_general()
	if general == null or guard_count(general) >= guard_size:
		return {}
	var best := _best_guard(mine, general, false)
	if best.is_empty():
		best = _best_guard(mine, general, true)
	return best


## Лучший ход к кольцу Светоча среди обычных юнитов (prefer_fearless = false)
## или среди бесстрашных (true). Пусто, когда таких ходов нет.
func _best_guard(mine: Dictionary, general: Unit, prefer_fearless: bool) -> Dictionary:
	var best := {}
	var best_distance := INF
	for key in mine:
		var unit: Unit = key
		if is_fearless(unit) != prefer_fearless:
			continue
		if unit.cell in grid.neighbours(general.cell):
			continue  # already on duty: sending it round the ring adds nothing
		var reach: Dictionary = mine[key]
		for cell in grid.neighbours(general.cell):
			if not reach.has(cell):
				continue
			var distance := _distance(unit.cell, [general.cell])
			if distance < best_distance:
				best_distance = distance
				best = {"unit": unit, "cell": cell}
	return best


## The bot's own general, or null when it has none left.
func own_general() -> Unit:
	for unit in state.units_of(faction):
		if unit.general:
			return unit
	return null


## How many of the bot's units stand next to `general` right now.
func guard_count(general: Unit) -> int:
	var ring := 0
	for unit in state.units_of(faction):
		if unit.cell in grid.neighbours(general.cell):
			ring += 1
	return ring


## Enemies standing next to `cell` that are clearly stronger than `unit`: their
## blow lands harder than the answering one.
func strong_neighbours(unit: Unit, cell: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	if state == null:
		return result
	for enemy in state.units_of(1 - (faction % 2)):
		if not grid.neighbours(cell).has(enemy.cell):
			continue
		if is_stronger(enemy, unit):
			result.append(enemy)
	return result


## True when stepping into `cell` means facing a stronger enemy alone: no other
## unit of the side can stand beside that enemy and hit it in the same turn.
func is_lonely_against_stronger(unit: Unit, cell: Vector2i, mine: Dictionary) -> bool:
	for enemy in strong_neighbours(unit, cell):
		if mate_can_join(unit, enemy, cell, mine) == null:
			return true
	return false


## A unit of the side that can stand next to `enemy` this turn and strike with
## `unit`, or null when there is none. `cell` is the hex `unit` is taking.
func mate_can_join(unit: Unit, enemy: Unit, cell: Vector2i, mine: Dictionary) -> Unit:
	for key in mine:
		var mate: Unit = key
		if mate == unit:
			continue
		var reach: Dictionary = mine[key]
		for neighbour in grid.neighbours(enemy.cell):
			if neighbour != cell and reach.has(neighbour):
				return mate
	return null


## The stronger enemy this hex would let the pair strike, or null.
func pair_enemy(unit: Unit, cell: Vector2i, mine: Dictionary) -> Unit:
	for enemy in strong_neighbours(unit, cell):
		if mate_can_join(unit, enemy, cell, mine) != null:
			return enemy
	return null


## Keeps the promise a pair move made: brings the partner to another hex next to
## the same enemy. Empty when there is no promise or nobody can come.
func follow_up_move(mine: Dictionary) -> Dictionary:
	if pending_pair.is_empty():
		return {}
	# в паре мог погибнуть и враг, и первый юнит: сначала берём ссылки без типа,
	# иначе присваивание освобождённого узла ругается в консоль
	var enemy_ref: Variant = pending_pair.get("enemy", null)
	var first_ref: Variant = pending_pair.get("first", null)
	var taken: Vector2i = pending_pair.get("cell", Vector2i(-1, -1))
	pending_pair = {}
	if enemy_ref == null or not is_instance_valid(enemy_ref) \
			or first_ref == null or not is_instance_valid(first_ref):
		return {}
	var enemy: Unit = enemy_ref
	var first: Unit = first_ref
	var best := {}
	var best_distance := INF
	for key in mine:
		var unit: Unit = key
		if unit == first:
			continue
		var reach: Dictionary = mine[key]
		for neighbour in grid.neighbours(enemy.cell):
			if neighbour == taken or not reach.has(neighbour):
				continue
			var distance := _distance(unit.cell, [enemy.cell])
			if distance < best_distance:
				best_distance = distance
				best = {"unit": unit, "cell": neighbour}
	return best


## Враг, которого пора добивать: у него остались Светоч и не больше hunt_fighters
## боевых юнитов. Пока такой цели нет, бот играет осторожно, как раньше; когда
## есть - идёт на генерала напрямую, не жалея одиночного шага. Долгая возня без
## потерь (is_deadlocked) включает добивание и при живых бойцах: партия не
## должна тонуть в лимите ходов.
func hunt_target() -> Unit:
	if state == null:
		return null
	var general: Unit = null
	var fighters := 0
	for unit in state.units_of(1 - (faction % 2)):
		if unit.general:
			general = unit
		else:
			fighters += 1
	if general == null or (fighters > hunt_fighters and not is_deadlocked()):
		return null
	return general


## Считает ходы бота без потерь с обеих сторон: армии замерли - пора заканчивать.
## Вызывается в начале каждого хода бота.
func note_bloodshed() -> void:
	if state == null:
		return
	var alive := state.units_of(0).size() + state.units_of(1).size()
	if _last_seen_count == -1 or alive != _last_seen_count:
		_calm_turns = 0
	else:
		_calm_turns += 1
	_last_seen_count = alive


## Затянулась ли возня: столько ходов подряд никто не гибнет, что пора бросать
## осторожность и идти развязку делать.
func is_deadlocked() -> bool:
	return stalemate_turns > 0 and _calm_turns >= stalemate_turns


## Запомнить шаг юнита: с какого гекса он ушёл. В памяти держатся последние
## step_memory гексов, поэтому маятник между парой гексов виден сразу.
func note_step(unit: Unit, from: Vector2i) -> void:
	if unit == null:
		return
	var history: Array = step_history.get(unit, [])
	history.append(from)
	while history.size() > maxi(1, step_memory):
		history.remove_at(0)
	step_history[unit] = history


## Насколько свежий это возврат: 0 - гекса нет в памяти юнита, иначе номер шага
## с конца истории (1 - гекс, покинутый только что).
func back_step_depth(unit: Unit, cell: Vector2i) -> int:
	if unit == null:
		return 0
	var history: Array = step_history.get(unit, [])
	for index in history.size():
		if history[index] == cell:
			return history.size() - index
	return 0


## Пытается ли юнит вернуться на недавно покинутый гекс.
func is_back_step(unit: Unit, cell: Vector2i) -> bool:
	return back_step_depth(unit, cell) > 0


## Стоит ли вообще связываться с этим врагом парой: вместе бьём не слабее, чем
## он бьёт одного из нас. Две вилы против рыцарей (2 против 7) - не стоит.
func pair_is_worth_it(unit: Unit, enemy: Unit, cell: Vector2i, mine: Dictionary) -> bool:
	var mate := mate_can_join(unit, enemy, cell, mine)
	if mate == null:
		return false
	return pair_damage(unit, mate, enemy) >= enemy_damage(enemy, unit)


## Суммарный удар пары по врагу за раунд.
func pair_damage(unit: Unit, mate: Unit, enemy: Unit) -> float:
	if unit.stats == null or mate.stats == null or enemy.stats == null:
		return 0.0
	return unit.average_damage_against(enemy) + mate.average_damage_against(enemy)


## Сколько этот враг снимает с нашего юнита за удар.
func enemy_damage(enemy: Unit, unit: Unit) -> float:
	if enemy.stats == null or unit.stats == null:
		return 0.0
	return enemy.average_damage_against(unit)


## Кого бить: среди соседних врагов выбирает того, кого удар добивает или бьёт
## больнее всего. Пусто, когда бить некем или некого.
func choose_attack() -> Dictionary:
	if battle == null or state == null or movement == null or grid == null:
		return {}
	var best := {}
	var best_score := -INF
	for unit in state.units_of(faction):
		if unit.attacked or not movement.can_act(unit):
			continue
		for neighbour in grid.neighbours(unit.cell):
			var target := movement.unit_at(neighbour)
			if target == null or target.faction == faction:
				continue
			var flanked: bool = battle != null and battle.is_flanking(unit, target)
			var damage: int = unit.expected_health_damage(target)
			if flanked and unit.stats != null:
				# фланг идёт мимо брони: урон считается от полной силы удара
				damage = maxi(damage, int(float(unit.stats.attack) * (1.0 + battle.flank_bonus)))
			# добить раненого выгоднее: удар, снимающий последнее здоровье, лучший
			var score := 100.0 if damage >= target.health else float(damage) * 10.0 - float(target.health)
			# фланг бьёт мимо брони - за него стоит бороться
			if flanked:
				score += 30.0
			if score > best_score:
				best_score = score
				best = {"attacker": unit, "target": target}
	return best


## Печатает строку хода, если бот не в тихом режиме.
func _say(text: String) -> void:
	if not quiet:
		print(text)


## Walks the bot's units until its actions are used up, then gives the turn back.
func _play_turn() -> void:
	busy = true
	note_bloodshed()
	await _await_step(think_delay)
	var turn_started := Time.get_ticks_msec()
	while is_inside_tree() and state != null and state.current_faction == faction and state.can_side_act():
		if Time.get_ticks_msec() - turn_started > TURN_LIMIT_MS:
			# сторож: такой позиции бот не понял. Ход всё равно вернётся игроку
			_say("бот: ход затянулся, отдаю его назад (%s)" % _position_line())
			break
		# объединение вокруг Светоча: главная фишка, бот собирает перед маршем
		var gather := choose_gather()
		if not gather.is_empty():
			var leader: Unit = gather["unit"]
			_say("бот: Светоч объединяет отряд")
			if movement.gather_around(leader) == 0:
				break
			await _await_step(step_delay)
			continue
		# перед боем строй распускается: отпуск бесплатный, а в колонне юниты не ходят
		var release := choose_release()
		if not release.is_empty():
			var captain: Unit = release["unit"]
			_say("бот: отпускает отряд")
			if movement.release_squad(captain) == 0:
				break
			_gather_pause = gather_cooldown
			await _await_step(step_delay)
			continue
		# под угрозой гибели вилы уходят рывком: два гекса за два действия
		var escape := choose_escape()
		if not escape.is_empty():
			var runner: Unit = escape["unit"]
			var hideout: Vector2i = escape["cell"]
			_say("бот: вилы уходят рывком %s -> %s" % [str(runner.cell), str(hideout)])
			var ran_from := runner.cell
			if not movement.move_unit(runner, hideout):
				# рывок не прошёл: дальше искать нечего, иначе бот зациклится
				break
			if is_back_step(runner, hideout):
				repeat_steps += 1
			note_step(runner, ran_from)
			await _wait_for_walk(runner)
			await _await_step(step_delay)
			continue
		# раненый в бою встаёт в блок: половинный урон может его выручить
		var brace := choose_block()
		if not brace.is_empty():
			var guard: Unit = brace["unit"]
			_say("бот: %s встаёт в блок" % guard.stats.display_name)
			if not battle.block(guard):
				# блок не поставился: дальше искать нечего, иначе бот зациклится
				break
			await _await_step(step_delay)
			continue
		var strike := choose_attack()
		if not strike.is_empty():
			var striker: Unit = strike["attacker"]
			var victim: Unit = strike["target"]
			_say("бот бьёт: %s по %s" % [striker.stats.display_name, victim.stats.display_name])
			if not battle.attack(striker, victim):
				# удар не прошёл: дальше искать нечего, иначе бот зациклится
				break
			await _await_step(step_delay)
			continue
		var plan := choose_move()
		if plan.is_empty():
			break
		var unit: Unit = plan["unit"]
		var cell: Vector2i = plan["cell"]
		_say("бот: %s %s -> %s" % [unit.stats.display_name, str(unit.cell), str(cell)])
		var walked_from := unit.cell
		if not movement.move_unit(unit, cell):
			# ход не прошёл: дальше искать нечего, иначе бот зациклится
			break
		if is_back_step(unit, cell):
			repeat_steps += 1
		note_step(unit, walked_from)
		if plan.has("pair"):
			# следующее действие обязано привести второго к тому же врагу
			pending_pair = {"enemy": plan["pair"], "cell": cell, "first": unit}
		await _wait_for_walk(unit)
		await _await_step(step_delay)
	busy = false
	if not is_inside_tree():
		return
	pass_turn_if_needed()


## Ждёт секунды, пока сцена жива: бой может закончиться и сцена смениться,
## тогда дерева у узла уже нет — ждать нечего (иначе «data.tree is null»).
func _await_step(seconds: float) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	# таймер ждёт вместе с боем: пауза обучения или разговора держит и шаги бота
	await tree.create_timer(seconds, false).timeout


## Отдаёт ход, если он всё ещё наш. Вызывается в конце хода бота: даже когда сам
## бот думает, что стороне нечем играть, бой не должен виснуть на его ходу.
func pass_turn_if_needed() -> void:
	if state != null and state.current_faction == faction:
		state.end_turn()


## Строка позиции для консоли: чем занята карта, когда бот растерялся.
func _position_line() -> String:
	var text := "ход №%d, сторона %d, АС %d" % [
			state.turn_number, state.current_faction, state.moves_left]
	for unit in state.units_of(faction):
		text += " | %s@%s од%d оч%d" % [unit.stats.display_name, str(unit.cell),
				unit.moves_left, unit.actions_used]
	return text


func _on_turn_changed(turn_faction: int, _turn_number: int) -> void:
	if not enabled or busy or Engine.is_editor_hint():
		return
	if state == null or turn_faction != faction:
		return
	_gather_pause = maxi(0, _gather_pause - 1)
	pending_pair = {}
	_play_turn()


## Waits for the unit to finish walking: опрос с пределом времени. Раньше бот ждал
## сигнал walk_finished и мог застрять, если тот не приходил; теперь ход
## продолжается, даже если анимация шага оборвалась.
func _wait_for_walk(unit: Unit) -> void:
	if unit == null:
		return
	var deadline := Time.get_ticks_msec() + WALK_WAIT_MS
	while unit.walking and Time.get_ticks_msec() < deadline and is_inside_tree():
		await get_tree().process_frame


## What each of the bot's units can still reach, as { Unit: { Vector2i: cost } }.
func reach_by_unit() -> Dictionary:
	var result := {}
	for unit in state.units_of(faction):
		if unit.moves_left <= 0 or not state.can_activate(unit) \
				or (movement != null and movement.is_joined(unit)):
			continue
		var reach := movement.reachable_map(unit)
		if not reach.is_empty():
			result[unit] = reach
	return result


## Объединение вокруг Светоча: бот собирает отряд только под марш - когда после
## сбора у Светоча остаётся Действие на переход и он сам ещё не в бою. Иначе
## отряд стоит столбом и сторона мёртво простаивает (проверено замером).
func choose_gather() -> Dictionary:
	if not use_gather or movement == null or state == null:
		return {}
	if movement.gather_mode != 1:
		# под «свитой» отряд несёт Светоч, и бот теряет темп: собирается только под марш
		return {}
	if _gather_pause > 0:
		# недавно отпустил: повторный сбор ждёт, иначе выходит маятник
		return {}
	if state.current_faction != faction:
		return {}
	var leader := own_general()
	if leader == null or not movement.can_gather(leader):
		return {}
	# сбор стоит одну ОД, переход - ещё одну, поэтому бот собирается только тем,
	# кому хватает запаса на два дела разом
	if not movement.can_act_for(leader, 4):
		return {}
	if movement.in_contact(leader):
		return {}
	if nearest_enemy_distance(leader) < gather_min_distance:
		# короткая дорога: собираться некуда, отряд распустится сразу
		return {}
	if movement.gather_candidates(leader).size() < 2:
		return {}
	return {"unit": leader}


## Гексов до ближайшего врага от этого юнита: по нему бот решает, стоит ли
## собирать отряд. 9999, когда врагов нет.
func nearest_enemy_distance(unit: Unit) -> int:
	if unit == null or state == null or movement == null:
		return 9999
	var best := 9999
	for enemy in state.units_of(1 - (faction % 2)):
		best = mini(best, movement.hex_distance(unit.cell, enemy.cell))
	return best


## Отпускает отряд, когда враг уже близко: в строю юниты не ходят сами, и перед
## боем колонна только мешает. Отпуск бесплатный, поэтому бот им не дорожит.
func choose_release() -> Dictionary:
	if movement == null or state == null:
		return {}
	var leader := own_general()
	if leader == null:
		return {}
	if movement.joined_units(leader).is_empty():
		return {}
	if movement.in_contact(leader):
		return {"unit": leader}
	if nearest_enemy_distance(leader) <= 2:
		return {"unit": leader}
	return {}


## Бесстрашный ли юнит: такие идут в бой без поддержки и не ждут подкрепления.
func is_fearless(unit: Unit) -> bool:
	return unit != null and unit.stats != null and unit.stats.fearless


## Честно ли этот враг считается сильнее: его удар по нам больше нашего по нему.
func is_stronger(enemy: Unit, unit: Unit) -> bool:
	if enemy.stats == null or unit.stats == null:
		return false
	return enemy.average_damage_against(unit) > unit.average_damage_against(enemy)


## Кому из вил пора уходить: они в бою, и соседний враг добивает их одним ударом.
## Рывок стоит два действия, поэтому бот решается на него только под угрозой.
func choose_escape() -> Dictionary:
	if battle == null or movement == null or grid == null or state == null:
		return {}
	if state.moves_left <= 0:
		return {}
	for unit in state.units_of(faction):
		if unit.stats == null or not unit.stats.can_disengage:
			continue
		if not movement.in_contact(unit) or not movement.can_act_for(unit, 4):
			continue
		if not state.can_activate(unit):
			continue
		if not is_doomed(unit):
			continue
		for cell: Vector2i in movement.reachable_cells(unit):
			if not touches_enemy(unit, cell):
				return {"unit": unit, "cell": cell}
	return {}


## Добивает ли этого юнита кто-то из соседних врагов одним ударом.
func is_doomed(unit: Unit) -> bool:
	for neighbour in grid.neighbours(unit.cell):
		var enemy := movement.unit_at(neighbour)
		if enemy == null or enemy.faction == faction or enemy.attacked:
			continue
		if enemy.expected_health_damage(unit) >= unit.health:
			return true
	return false


## Останется ли юнит в бою, если встанет в этот гекс.
func touches_enemy(unit: Unit, cell: Vector2i) -> bool:
	for neighbour in grid.neighbours(cell):
		var other := movement.unit_at(neighbour)
		if other != null and other.faction != unit.faction:
			return true
	return false


## Кому из своих стоит встать в блок: юнит в бою, раненый настолько, что следующий
## удар может стать последним. Блок стоит действия и половины следующего хода,
## поэтому бот идёт на него только под угрозой. Мечник тут первый: брони у него
## больше всех, а блок режет удар вдвое.
func choose_block() -> Dictionary:
	if movement == null or state == null or grid == null:
		return {}
	for unit in state.units_of(faction):
		if unit.blocking or not movement.in_contact(unit) or not movement.can_act(unit):
			continue
		# в блок встают только мечи, и только там, где стойку не погасил бой (демо)
		if unit.stats == null or not unit.stats.can_block or not unit.block_enabled:
			continue
		# спутник Светоча в блок не встаёт: строй распустится прежде, чем блок сработает
		if movement.is_joined(unit):
			continue
		if not is_in_danger(unit):
			continue
		return {"unit": unit}
	return {}


## Опасно ли стоять: здоровья осталось мало, а соседний враг снимет половину или
## больше того, что ещё есть.
func is_in_danger(unit: Unit) -> bool:
	if unit.health * 3 > unit.max_health() * 2:
		return false
	for neighbour in grid.neighbours(unit.cell):
		var enemy := movement.unit_at(neighbour)
		if enemy == null or enemy.faction == faction:
			continue
		if enemy.expected_health_damage(unit) * 2 >= unit.health:
			return true
	return false


## Врага, которого удар с этого гекса застанет со спины, или null. По нему бот
## ищет обход: встав на такой гекс, юнит следующим действием бьёт во фланг.
func flank_target(cell: Vector2i) -> Unit:
	if battle == null or state == null or grid == null:
		return null
	for enemy in state.units_of(1 - (faction % 2)):
		if not grid.neighbours(cell).has(enemy.cell):
			continue
		if battle.flanks_from(cell, enemy):
			return enemy
	return null


## Positions of the other side's units.
func _target_positions() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null:
		return result
	for unit in state.units_of(1 - (faction % 2)):
		result.append(unit.cell)
	return result


## Поле расстояний: сколько шагов нужно пройти по проходимой земле от ближайшей из
## `targets` до каждого гекса. Считается обходом по карте один раз на ход, поэтому
## река отряд не запирает: путь идёт через броды, а не по прямой в воду.
func _distance_field(targets: Array) -> Dictionary:
	var field := {}
	var queue: Array[Vector2i] = []
	for target in targets:
		var cell: Vector2i = target
		if field.has(cell):
			continue
		field[cell] = 0
		queue.append(cell)
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var spent: int = field[cell]
		for next in grid.neighbours(cell):
			if field.has(next) or not grid.has_hex(next) or grid.move_cost_at(next) <= 0:
				continue
			field[next] = spent + 1
			queue.append(next)
	return field


## Расстояние гекса в поле. Гекс, до которого пути нет, получает большую цену.
func _field_distance(field: Dictionary, cell: Vector2i) -> int:
	return int(field.get(cell, 9999))


## Distance from a hex to the closest of `targets`, in the map's own pixels:
## close enough to steer by, and cheap to compute for every reachable hex.
func _distance(cell: Vector2i, targets: Array) -> float:
	var here := grid.hex_to_world(cell)
	var best := INF
	for target in targets:
		best = minf(best, here.distance_to(grid.hex_to_world(target)))
	return best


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
	if battle == null:
		battle = parent.get_node_or_null("Battle") as BattleController
