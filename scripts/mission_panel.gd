@tool
class_name MissionPanel
extends PanelContainer

## Экран уровня, вариант 2 «Правая колонна»: боковая панель справа прямо в бою.
## Сверху вниз: название уровня, цель, счётчик «Ходы стороне», отряд Светоча,
## карточка выделенного юнита, кнопки «Собрать отряд» / «Отпустить отряд»,
## подсказка о строе, «Конец хода» и «Меню».
##
## Тексты живут в прокрутке, а «Конец хода» и «Меню» закреплены внизу панели:
## на низком окне середина прокручивается, а кнопки видны всегда.
##
## Панель @tool: её видно и правится прямо в редакторе, а тексты задаются @export.
## В игре счётчики живые: они приходят из GameState, MoveController и Units и
## обновляются по сигналам хода, выбора и объединения.

@export_group("Тексты уровня")
## Название уровня в верхней строке.
@export var mission_title: String = "Уровень 1: Первые шаги":
	set(value):
		mission_title = value
		_refresh_texts()
## Цель уровня: что нужно сделать, чтобы победить.
@export_multiline var mission_objective: String = "Цель: вывести из боя Светоча противника.":
	set(value):
		mission_objective = value
		_refresh_texts()
## Подсказка о строе Светоча: появляется под кнопками отряда.
@export_multiline var squad_hint: String = "Пока спутник идёт со Светочом, он не тратит ни Хода, ни Действий и не ходит сам, но бьёт с места. Удар по любому спутнику рвёт строй, а «Отпустить отряд» распускает его добровольно и бесплатно.":
	set(value):
		squad_hint = value
		_refresh_texts()

@export_group("Вид")
## Архив прежней пергаментной плиты: палитра переехала в UiStyle.tutorial_plate
## (тёмный перелив + пергаментная кайма, решение автора 16.12.2026).
@export var panel_color: Color = Color(0.88, 0.81, 0.68, 0.97)
## Архив прежней золотой кромки (см. выше).
@export var border_color: Color = Color(0.55, 0.42, 0.2, 1)

@export_group("Связи")
## Match state: живой счётчик Ходов. Находится сама, когда пусто.
@export var state: GameState
## Movement rules: объединение и выбор юнита. Находится сама, когда пусто.
@export var movement: MoveController
## Sounds of the interface. Находится от корня сцены.
@export var sfx: Sfx
## Уровень кампании: его название, цель и подсказка замещают тексты выше.
@export var level: LevelData:
	set(value):
		level = value
		_refresh_texts()

var _title: Label
var _objective: Label
var _moves: Label
var _squad: Label
var _unit: Label
var _hint: Label
var _gather: Button
var _release: Button
var _mode: OptionButton
var _end_turn: Button
var _menu: Button
## Кнопка «Правила» и её сводка: короткая памятка на время боя.
var _rules: Button
var _rules_text: Label


func _ready() -> void:
	Lang.screen_ready(self)
	_resolve()
	_build()
	_apply_style()
	_refresh_texts()
	_refresh_counters()
	_refresh_end_turn()
	if Engine.is_editor_hint():
		return
	if state != null and not state.moves_changed.is_connected(_on_moves_changed):
		state.moves_changed.connect(_on_moves_changed)
	if state != null and not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	if movement != null and not movement.selection_changed.is_connected(_on_selection_changed):
		movement.selection_changed.connect(_on_selection_changed)
	if movement != null and not movement.squad_changed.is_connected(_refresh_counters):
		movement.squad_changed.connect(_refresh_counters)
	if movement != null and not movement.gathered.is_connected(_on_gathered):
		movement.gathered.connect(_on_gathered)
	if _gather != null and not _gather.pressed.is_connected(_on_gather_pressed):
		_gather.pressed.connect(_on_gather_pressed)
	if _release != null and not _release.pressed.is_connected(_on_release_pressed):
		_release.pressed.connect(_on_release_pressed)
	if _mode != null and not _mode.item_selected.is_connected(_on_mode_selected):
		_mode.item_selected.connect(_on_mode_selected)
	if movement != null and _mode != null:
		_mode.selected = movement.gather_mode
	if _end_turn != null and not _end_turn.pressed.is_connected(_on_end_turn_pressed):
		_end_turn.pressed.connect(_on_end_turn_pressed)
	if _rules != null and not _rules.pressed.is_connected(_on_rules_pressed):
		_rules.pressed.connect(_on_rules_pressed)
	if _menu != null and not _menu.pressed.is_connected(_on_menu_pressed):
		_menu.pressed.connect(_on_menu_pressed)
	if sfx != null:
		sfx.wire_ui(self)


## Собирает панель из узлов: строки, разделители и кнопки. Повторный вызов
## ничего не делает, поэтому _ready можно звать сколько угодно раз.
func _build() -> void:
	if get_node_or_null("Scroll") != null or get_node_or_null("Rows") != null:
		return
	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)
	# прокрутка держит тексты, нижние кнопки стоят отдельно и не уезжают за экран
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	_title = _make_label("Title", 19)
	_title.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
	rows.add_child(_title)
	_objective = _make_label("Objective", 15)
	_objective.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	rows.add_child(_objective)
	rows.add_child(_make_separator())
	_moves = _make_label("Moves", 16)
	_moves.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	rows.add_child(_moves)
	_squad = _make_label("Squad", 13)
	_squad.add_theme_color_override("font_color", Color(0.72, 0.71, 0.66, 1.0))
	rows.add_child(_squad)
	rows.add_child(_make_separator())
	_unit = _make_label("UnitCard", 14)
	_unit.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	rows.add_child(_unit)
	_gather = _make_button("GatherButton", "",
			"")
	rows.add_child(_gather)
	_release = _make_button("ReleaseButton", "",
			"")
	rows.add_child(_release)
	# режим строя: «свита» ведёт отряд дальше, «марш» распускает его после хода
	_mode = OptionButton.new()
	_mode.name = "ModeButton"
	_mode.add_item("", 0)
	_mode.add_item("", 1)
	UiStyle.style_dusk_button(_mode)
	rows.add_child(_mode)
	_hint = _make_label("Hint", 13)
	_hint.add_theme_color_override("font_color", Color(0.72, 0.71, 0.66, 1.0))
	rows.add_child(_hint)
	# «Конец хода» и «Меню» стоят вне прокрутки: их всегда видно внизу панели
	layout.add_child(_make_separator())
	_rules = _make_button("RulesButton", "", "")
	layout.add_child(_rules)
	_rules_text = _make_label("RulesText", 13)
	_rules_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_text.visible = false
	_rules_text.add_theme_color_override("font_color", Color(0.72, 0.71, 0.66, 1.0))
	layout.add_child(_rules_text)
	_end_turn = _make_button("EndTurnButton", "",
			"")
	layout.add_child(_end_turn)
	_menu = _make_button("MenuButton", "Меню", "Выход из боя в главное меню.")
	layout.add_child(_menu)
	_localize_buttons()


func _make_label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _make_button(node_name: String, text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = tooltip
	UiStyle.style_dusk_button(button, 15)
	return button


## Разделитель строк: тонкая светлая линия на тёмном переливе.
func _make_separator() -> HSeparator:
	var line := HSeparator.new()
	line.add_theme_stylebox_override("separator", UiStyle.dusk_separator())
	return line


## Плита панели: тёмный перелив сцен с пергаментной каймой (решение автора
## 16.12.2026): панель уровня говорит тем же голосом, что плашки диалогов.
func _apply_style() -> void:
	add_theme_stylebox_override("panel", UiStyle.tutorial_plate(62.0, 56.0))


func _refresh_texts() -> void:
	if _title == null:
		return
	var title := Lang.l(mission_title)
	var objective := Lang.l(mission_objective)
	var hint := Lang.l(squad_hint)
	if level != null:
		if not level.title.is_empty():
			title = Lang.l(level.title)
		if not level.objective.is_empty():
			objective = Lang.l(level.objective)
		if not level.hint.is_empty():
			hint = Lang.l(level.hint)
		if level.start_health_share < 1.0:
			# рана демо: герой входит в бой не с полным здоровьем
			var share := int(round(level.start_health_share * 100.0))
			hint = Lang.l("%s\nГерой входит в бой раненым: у него %d%% здоровья. Остальные отдохнули.") % [hint, share]
	_title.text = title
	_objective.text = objective
	_hint.text = hint


## Подписи кнопок панели на текущем языке: собираются при сборке и после
## переключения языка.
func _localize_buttons() -> void:
	if _gather != null:
		_gather.text = Lang.l("Собрать отряд (Светоч)")
		_gather.tooltip_text = Lang.l("Светоч берёт до шести своих в двух гексах: они идут с ним, не тратя Ходов и Действий. Из боя брать нельзя.")
	if _release != null:
		_release.text = Lang.l("Отпустить отряд")
		_release.tooltip_text = Lang.l("Распускает строй бесплатно: спутники снова ходят, бьют и блокируют сами.")
	if _mode != null:
		_mode.set_item_text(0, Lang.l("Строй: свита (идут дальше)"))
		_mode.set_item_text(1, Lang.l("Строй: марш (распад после хода)"))
		_mode.tooltip_text = Lang.l("Свита: отряд идёт за Светочом, пока его не разобьют или не отпустят. Марш: строй распадается после первого перехода.")
	if _end_turn != null:
		_end_turn.text = Lang.l("Конец хода (Space)")
		_end_turn.tooltip_text = Lang.l("Ход переходит противнику: он двигает и бьёт свои отряды.")
	if _rules != null:
		_rules.text = Lang.l("Правила")
		_rules.tooltip_text = Lang.l("Короткая сводка правил боя: АС, ОД, блок, фланг и вода.")
	if _menu != null:
		_menu.text = Lang.l("Меню")
		_menu.tooltip_text = Lang.l("Выход из боя в главное меню.")


## Полный пересбор панели: тексты и живые строки. LevelLoader зовёт его после
## применения уровня, чтобы панель сразу учла гашение сбора отряда.
func refresh() -> void:
	_refresh_texts()
	_refresh_counters()


## Живые счётчики: АС стороны, отряд Светоча и карточка выделенного юнита.
func _refresh_counters() -> void:
	if _moves == null:
		return
	var per := state.moves_per_turn if state != null else 4
	var left := state.moves_left if state != null else per
	_moves.text = Lang.l("АС стороне: %d из %d") % [left, per]
	# уровень может гасить сбор отряда (в демо он выключен): прячем его строку
	# и кнопки, чтобы не предлагать игроку выключенную механику
	var gathering := movement == null or movement.gather_enabled
	if _squad != null:
		_squad.visible = gathering
	if _gather != null:
		_gather.visible = gathering
	if _release != null:
		_release.visible = gathering
	if _mode != null:
		_mode.visible = gathering
	_refresh_unit_card()


func _refresh_unit_card() -> void:
	if _unit == null:
		return
	var leader := _leader()
	if _squad != null:
		var joined := movement.joined_units(leader).size() if movement != null else 0
		_squad.text = Lang.l("Отряд Светоча: %d из %d") % [joined, movement.gather_limit] if joined > 0 \
				else Lang.l("Отряд Светоча: не собран")
	var unit: Unit = movement.selected if movement != null else null
	if unit == null or not is_instance_valid(unit):
		_unit.text = Lang.l("Выбор: клик по своему юниту.")
		return
	_unit.text = Lang.l("Выбран: %s | здоровье %d из %d | ОД: %s из %s") % [
		Lang.l(unit.stats.display_name), unit.health, unit.max_health(),
		BattleRules.od_text(unit.moves_left), BattleRules.od_text(unit.od_points())]


## Светоч, о котором говорит панель: выбранный, иначе свой на карте.
func _leader() -> Unit:
	var unit: Unit = movement.selected if movement != null else null
	if unit != null and is_instance_valid(unit) and unit.stats != null and unit.stats.is_general:
		return unit
	return _own_general()


## Свой Светоч на карте: цель всей партии. Null, когда его нет.
func _own_general() -> Unit:
	if movement == null or movement.units == null:
		return null
	for unit in movement.units.units_of(0):
		if unit.stats != null and unit.stats.is_general:
			return unit
	return null


func _on_gather_pressed() -> void:
	var leader := _leader()
	if leader != null and movement != null and movement.gather_around(leader) > 0:
		_refresh_counters()


func _on_release_pressed() -> void:
	var leader := _leader()
	if leader != null and movement != null and movement.release_squad(leader) > 0:
		_refresh_counters()


## Режим строя: «свита» или «марш». Игрок выбирает прямо в бою.
func _on_mode_selected(index: int) -> void:
	if movement != null:
		movement.gather_mode = index


func _on_end_turn_pressed() -> void:
	if state != null:
		state.player_end_turn()


## «Правила»: показать или спрятать сводку боя под кнопкой.
func _on_rules_pressed() -> void:
	if _rules_text == null:
		return
	_rules_text.visible = not _rules_text.visible
	_refresh_rules()


## Сводка правил боя: числа берутся из ресурса правил, поэтому правка
## data/battle_rules.tres видна и здесь.
func _refresh_rules() -> void:
	if _rules_text == null:
		return
	var rules: BattleRules = state.rules if state != null and state.rules != null \
			else BattleRules.default_rules()
	var lines: Array[String] = []
	if rules != null:
		lines.append(Lang.l("Стороне дают %d АС в ход; юнит несёт до %d ОД.") % [
				rules.activations_per_turn, rules.od_per_unit])
		lines.append(Lang.l("С берега по юниту в воде удар сильнее на %d%%.") % [
				int(round(rules.land_to_water_bonus * 100.0))])
	lines.append(Lang.l("Шаг, удар и блок тратят ОД — панель юнита следит за запасом."))
	lines.append(Lang.l("Меч в блоке получает вдвое меньше урона до своего следующего хода."))
	lines.append(Lang.l("Удар во фланг идёт мимо брони."))
	_rules_text.text = "\n".join(lines)


## Ход бота: кнопка «Конец хода» гаснет, чтобы щелчок не отбирал ход у
## противника (баг автора 23.12.2026).
func _refresh_end_turn() -> void:
	if _end_turn == null:
		return
	_end_turn.disabled = state != null and state.bot_plays_side >= 0 \
			and state.current_faction == state.bot_plays_side


func _on_menu_pressed() -> void:
	if Engine.is_editor_hint():
		return
	get_tree().change_scene_to_file("res://menu.tscn")


## Язык переключён: тексты и подписи собираются заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	_localize_buttons()
	_refresh_texts()
	_refresh_counters()
	_refresh_rules()


func _on_moves_changed(_left: int) -> void:
	_refresh_counters()


func _on_turn_changed(_faction: int, _turn_number: int) -> void:
	_refresh_counters()
	_refresh_end_turn()


func _on_selection_changed(_changed: Unit) -> void:
	_refresh_unit_card()


func _on_gathered(_who: Unit, _count: int) -> void:
	_refresh_counters()


func _resolve() -> void:
	var node: Node = get_parent()
	while node != null and (state == null or movement == null or sfx == null):
		if state == null:
			state = node.get_node_or_null("GameState") as GameState
		if movement == null:
			movement = node.get_node_or_null("Movement") as MoveController
		if sfx == null:
			sfx = node.get_node_or_null("Sfx") as Sfx
		node = node.get_parent()