@tool
class_name ActionPanel
extends PanelContainer

## Кнопки действий под рукой: ход, блок, атака. Панель живёт прямо в Main.tscn,
## поэтому её видно и в редакторе, и в игре, а подписи на кнопках сразу говорят,
## что кнопка делает и какая клавиша делает то же самое. Нажатие повторяет
## обычное управление: клавишу хода, клавишу блока и клик по врагу.
##
## Строка «Настройки ввода» собирается из InputMap, поэтому подписи в ней не
## устареют, если клавиши переназначат в настройках проекта.

## Действия в том порядке, в каком они попадают в подсказку, вместе с подписью.
const HINT_GROUPS: Array[Dictionary] = [
	{"actions": ["camera_left", "camera_right", "camera_up", "camera_down"], "label": "камера"},
	{"actions": ["zoom_in", "zoom_out"], "label": "зум"},
	{"actions": ["select"], "label": "выбрать"},
	{"actions": ["cancel"], "label": "отмена"},
	{"actions": ["end_turn"], "label": "конец хода"},
	{"actions": ["block"], "label": "блок"},
]
## Как называть мышь в подсказке.
const MOUSE_NAMES := {1: "ЛКМ", 2: "ПКМ", 4: "колесо", 5: "колесо"}
## Как называть клавиши, чьё системное имя в подсказке длинновато.
const KEY_NAMES := {
	"Escape": "Esc",
	"Up": "стрелка ↑",
	"Down": "стрелка ↓",
	"Left": "стрелка ←",
	"Right": "стрелка →",
}
## Буквы, которые в подсказке схлопываются в одно слово.
const SINGLE_LETTERS: Array[String] = ["W", "A", "S", "D"]

## Match state, for the end-turn button.
@export var state: GameState
## Movement rules, for the block button.
@export var movement: MoveController
## Battle rules, for the attack button.
@export var battle: BattleController
## Map, so the attack button can look at the neighbours of the chosen unit.
@export var grid: HexGrid
## Хозяин сцены: в конструкторе песочницы кнопка хода молчит (пустое поле иначе
## сразу проигрывало бы само себе). Находится от корня сцены.
@export var controller: MapController
## Sounds of the interface: clicks on the panel's buttons. Находится от корня сцены.
@export var sfx: Sfx


func _ready() -> void:
	Lang.screen_ready(self)
	_resolve()
	_apply_style()
	_apply_hints()
	refresh_buttons()
	# в редакторе кнопки только показываются: нажимать их там нечего
	if Engine.is_editor_hint():
		return
	_wire("EndTurnButton", _on_end_turn)
	_wire("BlockButton", _on_block)
	_wire("AttackButton", _on_attack)
	# ход бота кнопкой не прервать: гаснет и снова живая по сигналу хода
	if state != null and not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	_refresh_end_turn()
	if sfx != null:
		# кнопки панели щёлкают так же, как кнопки меню
		sfx.wire_ui(self)


## Стиль панели и кнопок: тёмный перелив сцен (решение автора 16.12.2026) —
## панель действий говорит тем же голосом, что плашки диалогов.
func _apply_style() -> void:
	add_theme_stylebox_override("panel", UiStyle.tutorial_plate(52.0, 48.0))
	for button_name in ["EndTurnButton", "BlockButton", "AttackButton"]:
		var button := find_child(button_name, true, false) as Button
		if button != null:
			UiStyle.style_dusk_button(button, 15)


func _wire(node_name: String, handler: Callable) -> void:
	# кнопки живут в "Rows" под панелью: ищем по всей панели, а не только в детях
	var button := find_child(node_name, true, false) as Button
	if button == null:
		return
	if not button.pressed.is_connected(handler):
		button.pressed.connect(handler)


## Кнопка «блок» живёт, только пока стойку не погасил бой: демо выключает её
## уровнем (LevelData.block_enabled → GameState.block_enabled). Зовёт LevelLoader
## после разворота уровня; подсказка ввода тогда про блок тоже молчит.
func refresh_buttons() -> void:
	var button := find_child("BlockButton", true, false) as Button
	if button != null:
		button.visible = state == null or state.block_enabled
	_apply_hints()


## Тот же результат, что у пробела: ход переходит другой стороне. В конструкторе
## песочницы кнопка молчит, как и клавиша: поле там ещё не расставлено. Ход
## стороны, которую ведёт бот, кнопка прервать не может (GameState сам решает).
func _on_end_turn() -> void:
	if state == null or (controller != null and controller.constructor_mode):
		return
	state.player_end_turn()


## Ход бота: кнопка «Конец хода» гаснет, чтобы щелчок не отбирал ход у противника.
func _refresh_end_turn() -> void:
	var button := find_child("EndTurnButton", true, false) as Button
	if button == null:
		return
	button.disabled = state != null and state.bot_plays_side >= 0 \
			and state.current_faction == state.bot_plays_side


func _on_turn_changed(_faction: int, _turn_number: int) -> void:
	_refresh_end_turn()


## Тот же результат, что у клавиши B: выбранный меч встаёт в блок.
func _on_block() -> void:
	if movement != null:
		movement.try_block()


## То же, что клик по врагу: бьёт первого соседнего врага выбранного отряда.
func _on_attack() -> void:
	if battle == null or movement == null or grid == null:
		return
	var unit: Unit = movement.selected
	if unit == null or not is_instance_valid(unit):
		return
	for cell in grid.neighbours(unit.cell):
		var target := movement.unit_at(cell)
		if target != null and battle.can_attack(unit, target):
			battle.attack(unit, target)
			movement.refresh_selection()
			return


## Текст подсказки: сколько действий в проекте и какими кнопками они делаются.
func hint_text() -> String:
	var parts: Array[String] = []
	var total := 0
	for group: Dictionary in HINT_GROUPS:
		# стойка «Защита» погашена боем (демо): и клавишу блока не обещаем
		if state != null and not state.block_enabled and group["actions"].has("block"):
			continue
		var keys: Array[String] = []
		for action in group["actions"]:
			var action_name := String(action)
			if not InputMap.has_action(action_name):
				continue
			total += 1
			for event in InputMap.action_get_events(action_name):
				var key := key_name(event)
				if key != "" and not keys.has(key):
					keys.append(key)
		if keys.is_empty():
			continue
		parts.append("%s — %s" % [Lang.l(_joined(keys)), Lang.l(String(group["label"]))])
	return Lang.l("%d действий: %s") % [total, ", ".join(parts)]


## Имя одной кнопки или клавиши для подсказки. Пусто, если событие не кнопка.
func key_name(event: InputEvent) -> String:
	var button := event as InputEventMouseButton
	if button != null:
		return String(MOUSE_NAMES.get(button.button_index, ""))
	var key := event as InputEventKey
	if key == null:
		return ""
	var code := key.physical_keycode if key.physical_keycode != 0 else key.keycode
	var text := OS.get_keycode_string(code)
	return String(KEY_NAMES.get(text, text))


## Кнопки одного действия: буквы схлопываются в WASD, стрелки - в одно слово.
func _joined(keys: Array[String]) -> String:
	var letters: Array[String] = []
	var arrows: Array[String] = []
	var others: Array[String] = []
	for key in keys:
		if SINGLE_LETTERS.has(key):
			letters.append(key)
		elif key.begins_with("стрелка"):
			arrows.append(key)
		else:
			others.append(key)
	var result: Array[String] = []
	if letters.size() >= 2:
		result.append("WASD")
	else:
		result.append_array(letters)
	if arrows.size() >= 2:
		result.append("стрелки")
	else:
		result.append_array(arrows)
	result.append_array(others)
	if result.size() == 2 and not result.has("WASD") and not result.has("стрелки"):
		return Lang.l("%s и %s") % [Lang.l(result[0]), Lang.l(result[1])]
	var localized: Array[String] = []
	for token in result:
		localized.append(Lang.l(token))
	return " + ".join(localized)


func _apply_hints() -> void:
	var label := get_node_or_null("Rows/Hints") as Label
	if label != null:
		label.text = hint_text()


## Язык переключён: подсказка ввода собирается заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	_apply_hints()


func _resolve() -> void:
	var node: Node = get_parent()
	while node != null and (state == null or movement == null or battle == null or grid == null or sfx == null or controller == null):
		if state == null:
			state = node.get_node_or_null("GameState") as GameState
		if movement == null:
			movement = node.get_node_or_null("Movement") as MoveController
		if battle == null:
			battle = node.get_node_or_null("Battle") as BattleController
		if grid == null:
			grid = node.get_node_or_null("HexGrid") as HexGrid
		if controller == null:
			controller = node as MapController
		if sfx == null:
			sfx = node.get_node_or_null("Sfx") as Sfx
		node = node.get_parent()