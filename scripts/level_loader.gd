@tool
class_name LevelLoader
extends Node

## Собирает бой из данных уровня LevelData: карта, строй, армия, ходы и тексты
## панели уровня. Без назначенного уровня ничего не трогает: обычный бой как был.
##
## Если в LevelData.pending лежит уровень (его ставит меню «Продолжить» или
## экран победы «Следующий уровень»), бой подхватывает его при загрузке.
##
## В редакторе карта не пересобирается: назначенный уровень сразу показывает
## свои тексты на панели уровня, чтобы уровень было видно и править в инспекторе.

## Уровень, который развернуть при запуске. Пусто: обычный бой.
@export var level: LevelData
## Map. Resolved from the sibling "HexGrid" when empty.
@export var grid: HexGrid
## Armies. Resolved from the sibling "Units" when empty.
@export var units: Units
## Match state. Resolved from the sibling "GameState" when empty.
@export var state: GameState
## Movement rules: уровень гасит или включает сбор отряда Светочом. Находится
## у соседа "Movement", когда пусто.
@export var movement: MoveController
## Панель уровня. Находится под корнем сцены, когда пусто.
@export var panel: MissionPanel
## Панель действий: ей уровень говорит, живёт ли в бою стойка «Защита».
## Находится под корнем сцены («Actions/Panel»), когда пусто.
@export var action_panel: ActionPanel
## Экран исхода боя: ему передаётся уровень, чтобы кнопка «Следующий уровень»
## и запись прогресса знали, куда вести. Находится под корнем сцены, когда пусто.
@export var end_screen: EndScreen
## Окно диалога: им открывается разговор уровня (LevelData.dialogue). Находится
## под корнем сцены («Dialogue/Panel»), когда пусто.
@export var dialogue_panel: DialoguePanel
## Карточка обучения: ей уровень отдаёт свои тексты (title, objective, hint),
## и при подъёме уровня она показывает их прямо на карте боя. Находится под
## корнем сцены («Tutorial/Card»), когда пусто.
@export var tutorial: TutorialCard

## Доля «Сытости»: сытный ужин из трактира лечит героя на 15% в следующем бою
## (решение автора 14.12.2026; механика из сценария, блок «Трактир»).
const SATIETY_BONUS := 0.15


func _ready() -> void:
	_resolve()
	if Engine.is_editor_hint():
		# в редакторе показываем только тексты уровня: карту собирает его хозяин
		if panel != null and level != null:
			panel.level = level
		return
	if LevelData.pending != null:
		level = LevelData.pending
		LevelData.pending = null
	if level == null:
		return
	apply_level(level)


## Разворачивает уровень: карта, строй, армия, ходы, тексты панели.
func apply_level(data: LevelData) -> void:
	if data == null:
		return
	level = data
	if grid != null:
		if not data.map_layout.is_empty():
			# поле собрано кистями песочницы: поднимаем его строки как есть
			grid.map_layout = data.map_layout.duplicate()
		elif data.preset_index >= 0:
			grid.preset_map = data.preset_index
			grid.apply_preset()
		# цель «дойти до гекса»: гекс обводится золотом на карте
		grid.goal_cell = data.goal_cell
	if units != null:
		# уровень решает, берегут ли щиты броню в блоке, живёт ли стойка
		# «Защита» (демо гасит и то и другое) и с какой раной входит игрок
		units.shields_work = data.shields_enabled
		units.block_enabled = data.block_enabled
		units.start_health_share = data.start_health_share
		# «Сытость» из памяти демо: бафф действует, пока не сгорит победой в бою
		# (флаг гасит экран исхода, когда бой выигран)
		if StoryState.has_flag(StoryState.SATIETY):
			units.satiety_bonus = SATIETY_BONUS
		else:
			units.satiety_bonus = 0.0
		if not data.units.is_empty():
			# стоят ровно те отряды, что расставил автор
			units.clear()
			for entry in data.units:
				var stats: Variant = entry.get("stats", null)
				if stats is UnitStats:
					var cell: Vector2i = entry.get("cell", Vector2i(-1, -1))
					var faction: int = int(entry.get("faction", 0))
					units.place_unit(stats as UnitStats, cell, faction)
		else:
			if not data.army.is_empty():
				units.army = data.army
			units.deployment = data.deployment
			units.refresh()
	if state != null:
		if data.moves_per_turn > 0:
			state.moves_per_turn = data.moves_per_turn
		state.break_share = data.win_share
		state.block_enabled = data.block_enabled
		state.reset()
	if movement != null:
		# уровень решает, собирает ли Светоч отряд (в демо сбор выключен)
		movement.gather_enabled = data.gather_enabled
	if panel != null:
		panel.level = data
		panel.refresh()
	if action_panel != null:
		# в демо стойки нет: панель прячет кнопку блока и не обещает клавишу
		action_panel.refresh_buttons()
	if end_screen != null:
		end_screen.level = data
	if dialogue_panel != null and data.dialogue != null:
		dialogue_panel.open(data.dialogue)
	if tutorial != null:
		# карточка обучения читается перед боем: что надо сделать и как
		tutorial.open_for(data)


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
	if panel == null:
		panel = parent.get_node_or_null("Mission/Panel") as MissionPanel
	if action_panel == null:
		action_panel = parent.get_node_or_null("Actions/Panel") as ActionPanel
	if end_screen == null:
		end_screen = parent.get_node_or_null("End/Panel") as EndScreen
	if dialogue_panel == null:
		dialogue_panel = parent.get_node_or_null("Dialogue/Panel") as DialoguePanel
	if tutorial == null:
		tutorial = parent.get_node_or_null("Tutorial/Card") as TutorialCard