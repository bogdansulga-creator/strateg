@tool
class_name EndScreen
extends PanelContainer

## Экран победы и поражения: окно с итогом боя поверх карты.
## Победа: «Следующий уровень» (когда цепочка уровней есть) и «В меню».
## Поражение: «Переиграть» и «В меню».
##
## В живом бою панель сама следит за исходом: ждёт сигналов боя и хода, и как
## только выполнено условие уровня (цель или демо-правило «сломать 3/5»),
## показывает окно. Победа записывается в память кампании (CampaignProgress),
## поэтому «Продолжить» в меню вернёт в следующий бой.
##
## @tool: в редакторе окно показывает preview, чтобы его было видно и настраиваемо.

## Что показать в редакторе: 0 скрыто, 1 победа, 2 поражение.
@export_enum("Скрыто", "Победа", "Поражение") var preview: int = 0:
	set(value):
		preview = value
		if Engine.is_editor_hint():
			_show_screen(value)

@export_group("Тексты")
## Заголовок победы.
@export var win_title: String = "Победа!"
## Строка под заголовком победы. Враг может быть смят и с живым Светочем
## (демо-правило «сломать 3/5») — поэтому победу объявляем прямо (правка автора).
@export_multiline var win_text: String = "Вы победили противника."
## Заголовок поражения.
@export var lose_title: String = "Поражение"
## Строка под заголовком поражения.
@export_multiline var lose_text: String = "Ваш Светоч выведен из боя."
## Акценты исхода: короткий стингер звучит один раз, боевая тема умолкает.
@export_file("*.mp3", "*.wav", "*.ogg") var win_sting: String = "res://assets/generated/audio/sting_victory.mp3"
@export_file("*.mp3", "*.wav", "*.ogg") var lose_sting: String = "res://assets/generated/audio/sting_defeat.mp3"

@export_group("Связи")
## Match state: по нему виден исход боя. Находится сам, когда пусто.
@export var state: GameState
## Battle rules: сигнал удара подсказывает панели, что пора проверить исход.
@export var battle: BattleController
## Уровень кампании: его итог записывается в прогресс, его продолжение откроет
## кнопка «Следующий уровень».
@export var level: LevelData
## Панель уровня: из неё берётся уровень, когда свой не назначен.
@export var mission_panel: MissionPanel
## Экран выбора уровня для кнопки «К уровням».
@export_file("*.tscn") var levels_scene: String = ""
## Сценарий демо: по нему видно, какая сцена идёт после демо-боя (эпилог →
## бои → сцены), и «Следующий уровень» у демо ведёт в плеер сцен.
@export_file("*.tres") var demo_script_path: String = "res://data/demo_script.tres"
## Плеер сцен: в него ведёт «Дальше» после демо-боя.
@export_file("*.tscn") var scene_player_scene: String = "res://scene_player.tscn"
## Sounds of the interface. Находится от корня сцены.
@export var sfx: Sfx

var _title: Label
var _text: Label
var _next: Button
var _retry: Button
var _levels: Button
var _menu: Button
var _shown: bool = false
## Последний показанный исход: по нему окно перестраивается после смены языка.
var _last_result: int = 0
## Ходьба: по её сигналу ловится цель «дойти до гекса».
var movement: MoveController


func _ready() -> void:
	Lang.screen_ready(self)
	_resolve()
	_build()
	if Engine.is_editor_hint():
		_show_screen(preview)
		return
	visible = false
	if sfx != null:
		sfx.wire_ui(self)
	if battle != null and not battle.battle_changed.is_connected(_check):
		battle.battle_changed.connect(_check)
	if state != null and not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	if movement != null and not movement.unit_moved.is_connected(_on_unit_moved):
		movement.unit_moved.connect(_on_unit_moved)
	if _next != null:
		_next.pressed.connect(_on_next_pressed)
	if _retry != null:
		_retry.pressed.connect(_on_retry_pressed)
	if _levels != null:
		_levels.pressed.connect(_on_levels_pressed)
	if _menu != null:
		_menu.pressed.connect(_on_menu_pressed)


## Собирает окно: заголовок, строка и кнопки. Повторный вызов ничего не делает.
func _build() -> void:
	if get_node_or_null("Rows") != null:
		return
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 10)
	add_child(rows)
	_title = Label.new()
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", UiStyle.NAME_RED)
	rows.add_child(_title)
	_text = Label.new()
	_text.name = "Text"
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	rows.add_child(_text)
	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(spacer)
	_next = _make_button("NextButton", "",
			"")
	rows.add_child(_next)
	_retry = _make_button("RetryButton", "", "")
	rows.add_child(_retry)
	_levels = _make_button("LevelsButton", "",
			"")
	rows.add_child(_levels)
	_levels.visible = false  ## витрина демо: списка уровней нет
	_menu = _make_button("MenuButton", "", "")
	rows.add_child(_menu)
	# единый стиль панелей боя: тёмный перелив и кайма в тон панели (правка 16.12)
	add_theme_stylebox_override("panel", UiStyle.tutorial_plate(18.0, 16.0))
	_refresh_buttons()


func _make_button(node_name: String, text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = tooltip
	UiStyle.style_dusk_button(button)
	return button


## Подписи кнопок на текущем языке: собираются при сборке и после смены языка.
func _refresh_buttons() -> void:
	if _next != null:
		_next.tooltip_text = Lang.l("Бой за следующим уровнем кампании.")
		# у демо кнопка ведёт в сцену-продолжение: подписываем «Дальше»
		_next.text = Lang.l("Дальше") if _demo_following() >= 0 else Lang.l("Следующий уровень")
	if _retry != null:
		_retry.text = Lang.l("Переиграть")
		_retry.tooltip_text = Lang.l("Этот бой заново.")
	if _levels != null:
		_levels.text = Lang.l("К уровням")
		_levels.tooltip_text = Lang.l("Список уровней: выбрать любой бой кампании.")
	if _menu != null:
		_menu.text = Lang.l("В меню")
		_menu.tooltip_text = Lang.l("Главное меню.")


## Язык переключён: подписи и текст окна собираются заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	_refresh_buttons()
	if _last_result > 0:
		_show_screen(_last_result)


## Показывает окно исхода: 1 победа, 2 поражение. 0 прячет.
func _show_screen(result: int) -> void:
	if _title == null:
		return
	# стингер звучит один раз: смена языка окно перестраивает, а акцент — нет
	var first_show := result > 0 and (_last_result != result or not _shown)
	_shown = result > 0
	visible = result > 0
	if result == 0:
		_last_result = 0
		return
	_last_result = result
	var won := result == 1
	_title.text = Lang.l(win_title) if won else Lang.l(lose_title)
	var message: String = win_text if won else lose_text
	if won and level != null and not level.win_text.is_empty():
		message = level.win_text
	_text.text = Lang.l(message)
	_title.add_theme_color_override("font_color",
			UiStyle.WIN_TITLE if won else UiStyle.NAME_RED)
	if _next != null:
		_next.visible = won and (_demo_following() >= 0 \
				or (level != null and level.next_level != null))
		# у демо кнопка ведёт в сцену-продолжение: подписываем «Дальше»
		_next.text = Lang.l("Дальше") if _demo_following() >= 0 else Lang.l("Следующий уровень")
	if _retry != null:
		_retry.visible = not won
	if first_show:
		_play_sting(won)


## Акцент исхода: боевая тема умолкает, звучит стингер победы или поражения.
func _play_sting(won: bool) -> void:
	if sfx == null or Engine.is_editor_hint():
		return
	sfx.stop_music()
	var path := win_sting if won else lose_sting
	if not path.is_empty():
		sfx.play_once(path, -5.0)


## Проверяет исход боя: цель «дойти до гекса» (level.goal_cell), по демо-правилу
## «сломать 3/5» (level.win_share), по цели уровня «Светоч» (goal) или по
## разгрому стороны.
func _check() -> void:
	if level == null and mission_panel != null:
		level = mission_panel.level
	if _shown or state == null:
		return
	if level != null and level.goal_cell.x >= 0:
		# цель «дойти до гекса»: победа — юнит игрока встал на гекс-цель
		if state.has_lost(0):
			_show_screen(2)
		elif _goal_reached():
			_show_screen(1)
			_note_win()
		return
	if not state.had_two_armies:
		return
	if level != null and level.win_share > 0.0:
		# демо-правило «сломать 3/5»: победа по потерям боевого состава врага
		# (флаг foe_army_broken - по нему пойдёт сцена побега); свой Светоч
		# должен уцелеть
		if state.has_lost(0) or state.general_lost(0):
			_show_screen(2)
		elif state.general_lost(1) or state.foe_army_broken:
			_show_screen(1)
			_note_win()
		return
	if level != null and level.goal == 1:
		# цель уровня «Светоч»: чей Светоч пал первым, тот и проиграл
		if state.general_lost(0):
			_show_screen(2)
		elif state.general_lost(1):
			_show_screen(1)
			_note_win()
		return
	if state.has_lost(0):
		_show_screen(2)
	elif state.has_lost(1):
		_show_screen(1)
		_note_win()


## Стоит ли хоть один юнит игрока на гексе-цели уровня.
func _goal_reached() -> bool:
	if level == null or state == null:
		return false
	for unit in state.units_of(0):
		if unit.cell == level.goal_cell:
			return true
	return false


## Победа записывается в память кампании; демо-бой гасит бафф «Сытость», а
## сцену-продолжение «Продолжить» найдёт по последнему бою (demo_menu).
func _note_win() -> void:
	if level == null:
		return
	CampaignProgress.complete(level.id)
	StoryState.clear_flag(StoryState.SATIETY)


## Номер блока-сцены, идущего сразу после этого демо-боя. -1: бой не из демо.
func _demo_following() -> int:
	if level == null or not level.id.begins_with("demo_"):
		return -1
	var script := load(demo_script_path) as DemoScript
	if script == null:
		return -1
	return script.index_after_battle(level.id)


func _on_unit_moved(_unit: Unit) -> void:
	_check()


func _on_turn_changed(_faction: int, _turn_number: int) -> void:
	_check()


func _on_next_pressed() -> void:
	var following := _demo_following()
	if following >= 0:
		# демо-бой: плеер вернёт игрока на точное место блока — блок и шаг
		# лежат в StoryState (пишет _remember_spot_after). Памяти нет —
		# открываем сцену прямо после боя, как раньше (16.12.2026).
		var spot := StoryState.script_index()
		ScenePlayer.pending_index = spot if spot >= 0 else following
		get_tree().change_scene_to_file(scene_player_scene)
		return
	if level != null and level.next_level != null:
		LevelData.pending = level.next_level
	get_tree().reload_current_scene()


func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()


## «К уровням»: список уровней, откуда играется любой бой. Ведёт и после победы,
## и после поражения, чтобы кампанию можно было листать свободно.
func _on_levels_pressed() -> void:
	get_tree().change_scene_to_file(levels_scene)


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")


func _resolve() -> void:
	var node: Node = get_parent()
	while node != null and (state == null or battle == null or sfx == null \
			or mission_panel == null or movement == null):
		if state == null:
			state = node.get_node_or_null("GameState") as GameState
		if battle == null:
			battle = node.get_node_or_null("Battle") as BattleController
		if movement == null:
			movement = node.get_node_or_null("Movement") as MoveController
		if sfx == null:
			sfx = node.get_node_or_null("Sfx") as Sfx
		if mission_panel == null:
			mission_panel = node.get_node_or_null("Mission/Panel") as MissionPanel
		node = node.get_parent()