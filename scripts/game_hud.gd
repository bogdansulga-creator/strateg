@tool
class_name GameHud
extends Label

## Shows whose turn it is and how many moves are left, so the turn order can be
## followed in the running game instead of in the Inspector. Lives under the
## CanvasLayer in res://Main.tscn and is refreshed from the match signals.

## Match state. Resolved from the scene root when empty.
@export var state: GameState
## Battle rules, for the last event line. Resolved from the scene root when empty.
@export var battle: BattleController
## Movement rules, for the line about the held unit. Resolved from the scene root.
@export var movement: MoveController


func _ready() -> void:
	Lang.screen_ready(self)
	_resolve()
	if state != null:
		if not state.turn_changed.is_connected(_on_state_changed):
			state.turn_changed.connect(_on_state_changed)
		if not state.moves_changed.is_connected(_on_moves_changed):
			state.moves_changed.connect(_on_moves_changed)
	if battle != null and not battle.battle_changed.is_connected(refresh):
		battle.battle_changed.connect(refresh)
	if movement != null:
		if not movement.selection_changed.is_connected(_on_selection_changed):
			movement.selection_changed.connect(_on_selection_changed)
		if not movement.unit_moved.is_connected(_on_unit_moved):
			movement.unit_moved.connect(_on_unit_moved)
	refresh()


## Rebuilds the line from the match state. Second line - the held unit with its
## health and the armour that is left, so it is clear what it can still take.
func refresh() -> void:
	if state == null:
		text = ""
		return
	var line := Lang.l("Ход: %s  |  ход №%d  |  АС: %d/%d") % [
		Lang.l(state.faction_name(state.current_faction)),
		state.turn_number,
		state.moves_left,
		state.moves_per_turn,
	]
	# пустое или одностороннее поле песочницы не объявляет исход
	if state.had_two_armies and state.has_lost(0):
		line += Lang.l("  |  ПОРАЖЕНИЕ: наш отряд разбит")
	elif state.had_two_armies and state.has_lost(1):
		line += Lang.l("  |  ПОБЕДА: противник разбит")
	var picked: Unit = movement.selected if movement != null else null
	if picked != null and is_instance_valid(picked) and picked.stats != null:
		line += Lang.l("\nвыбран: %s  |  здоровье %d, броня %d  |  ОД: %s из %s") % [
			Lang.l(picked.stats.display_name), picked.health, picked.armour_left,
			BattleRules.od_text(picked.moves_left), BattleRules.od_text(picked.od_points())]
		# щит юнита (если данные его дают и уровень не погасил) бережёт броню
		# только в блоке и только спереди
		if picked.stats.shield_holds_armour and picked.shields_work:
			if picked.blocking:
				line += Lang.l("  |  щит держит броню спереди")
			else:
				line += Lang.l("  |  в блоке щит удержит броню")
	if battle != null and not battle.last_event.is_empty():
		line += "\n%s" % battle.last_event
	text = line


func _on_selection_changed(_unit: Unit) -> void:
	refresh()


func _on_unit_moved(_unit: Unit) -> void:
	refresh()


func _on_state_changed(_faction: int, _turn_number: int) -> void:
	refresh()


func _on_moves_changed(_left: int) -> void:
	refresh()


## Язык переключён: строка собирается заново на новом языке.
func _on_language_changed() -> void:
	refresh()


func _resolve() -> void:
	if state != null and battle != null and movement != null:
		return
	# the label sits under a CanvasLayer, so walk up until the scene root
	var node: Node = get_parent()
	while node != null and (state == null or battle == null or movement == null):
		if state == null:
			state = node.get_node_or_null("GameState") as GameState
		if battle == null:
			battle = node.get_node_or_null("Battle") as BattleController
		if movement == null:
			movement = node.get_node_or_null("Movement") as MoveController
		node = node.get_parent()
