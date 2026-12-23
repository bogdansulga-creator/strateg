@tool
class_name DialoguePanel
extends Control

## Диалоговое окно: портреты собеседника и нашего героя по краям, а текст общий:
## внизу одна широкая плашка показывает ОДНУ реплику за раз: имя говорящего и его
## слова. Говорящая сторона светлее молчащей.
##
## Разговоры приходят данными (`Dialogue`): окно ведёт реплику за репликой,
## пропускает реплики с несостоявшимся условием, ходит по переходам и закрывается
## на последней. В игре можно включить паузу боя и тихую музыку разговора.
##
## @tool: окно видно и правится прямо в редакторе: назначь поле «Разговор», и
## покажется его первая реплика.

## Разговор дочитан: окно закрылось на последней реплике.
signal dialogue_finished

@export_group("Текст разговора")
## Имя говорящего для редактора: при игре его подставляет реплика.
@export var speaker: String = "Граф":
	set(value):
		speaker = value
		_apply()
## Реплика для редактора: одна за раз, как в игре.
@export_multiline var text: String = "Если ты так хорош на поле боя, покажи, чего стоишь за доской.":
	set(value):
		text = value
		_apply()

@export_group("Портреты")
## Портрет собеседника (слева). Пусто: портрет из сцены.
@export var left_portrait: Texture2D:
	set(value):
		left_portrait = value
		_apply()
## Портрет нашего героя (справа). Пусто: портрет из сцены.
@export var right_portrait: Texture2D:
	set(value):
		right_portrait = value
		_apply()

@export_group("Разговор")
## Разговор для редактора и по умолчанию: показывается его первая реплика.
## В игре диалоги открываются методом open().
@export var preview_dialogue: Dialogue:
	set(value):
		preview_dialogue = value
		if Engine.is_editor_hint() and value != null and not value.lines.is_empty():
			show_line(value.lines[0])
## Ставить бой на паузу, пока идёт разговор. Для игры; в просмотре выключено.
@export var pause_game: bool = false
## Тихая музыка разговора: играет, пока окно открыто. Пусто: музыку не трогать.
@export_file("*.wav") var music_path: String = "res://FinalMusicPackFolder/FireflyField.wav"
## Sounds of the game. Находится у корня сцены.
@export var sfx: Sfx

@export_group("Look")
## Затемнение поля за окном: 0 прозрачный фон, 1 чёрный.
@export_range(0.0, 1.0, 0.05) var dim: float = 0.65:
	set(value):
		dim = value
		_apply()

var _dialogue: Dialogue
var _index: int = -1
var _next_button: Button
var _hidden_layers: Array[CanvasLayer] = []
## Флаги разговора: реплики с условием звучат, только когда их флаг взведён,
## а реплики с последствием флаги взводят. Ветки и узлы собираются из этого.
var flags: Dictionary = {}


func _ready() -> void:
	Lang.screen_ready(self)
	_resolve()
	_next_button = get_node_or_null("NextButton") as Button
	if _next_button != null:
		_next_button.pressed.connect(advance)
	var backdrop := get_node_or_null("Backdrop") as ColorRect
	if backdrop != null and not backdrop.gui_input.is_connected(_on_backdrop_input):
		# клик по затемнению тоже листает разговор, как в визуальных романах
		backdrop.gui_input.connect(_on_backdrop_input)
	_apply()
	if _next_button != null:
		_next_button.visible = _dialogue != null


## Открывает разговор с первой реплики. Флаги можно передать заранее: по ним
## сразу выбираются ветки (DialogueLine.condition).
func open(source: Dialogue, initial_flags: Dictionary = {}) -> void:
	if source == null or source.lines.is_empty():
		return
	_dialogue = source
	_index = -1
	flags = initial_flags.duplicate()
	visible = true
	if not Engine.is_editor_hint():
		if pause_game and is_inside_tree():
			get_tree().paused = true
		_hide_game_ui()
		if sfx != null and not music_path.is_empty():
			sfx.play_track(music_path)
	advance()


## Листает разговор: следующая реплика; после последней окно закрывается.
## Реплики с несостоявшимся условием пропускаются, переходы ведут к своим узлам,
## а последствия взводят флаги: так собираются ветки.
func advance() -> void:
	if _dialogue == null:
		close()
		return
	while true:
		_index += 1
		if _index >= _dialogue.lines.size():
			close()
			return
		var line: DialogueLine = _dialogue.lines[_index]
		if not _passes(line):
			continue
		show_line(line)
		if not line.effect.is_empty():
			flags[line.effect] = true
		if line.next >= 1:
			# переход: дальше разговор идёт к реплике с этим номером (счёт с 1)
			_index = line.next - 2
		if _next_button != null:
			_next_button.visible = true
			_next_button.text = Lang.l("Закончить") if not _has_more() else Lang.l("Дальше")
		return


## Подходит ли реплика по условию: пустое условие всегда проходит, «!имя» значит
## «флага нет».
func _passes(line: DialogueLine) -> bool:
	if line.condition.is_empty():
		return true
	if line.condition.begins_with("!"):
		return not flags.has(line.condition.substr(1))
	return flags.has(line.condition)


## Есть ли после текущей реплики хоть одна, что пройдёт по условию.
func _has_more() -> bool:
	if _dialogue == null:
		return false
	for i in range(_index + 1, _dialogue.lines.size()):
		if _passes(_dialogue.lines[i]):
			return true
	return false


## Номер текущей реплики (с нуля) или -1: экран «Диалоги» показывает по нему шаг.
func current_index() -> int:
	return _index


## Сколько всего реплик в открытом разговоре.
func lines_count() -> int:
	return _dialogue.lines.size() if _dialogue != null else 0


## Текущая реплика или null: по ней экран «Диалоги» показывает связи.
func current_line() -> DialogueLine:
	if _dialogue == null or _index < 0 or _index >= _dialogue.lines.size():
		return null
	return _dialogue.lines[_index]


## Закрывает окно: пауза снимается, музыка возвращается к теме сцены.
func close() -> void:
	_dialogue = null
	_index = -1
	flags.clear()
	visible = false
	if _next_button != null:
		_next_button.visible = false
	if not Engine.is_editor_hint():
		if pause_game and is_inside_tree():
			get_tree().paused = false
		_show_game_ui()
		if sfx != null and not music_path.is_empty():
			sfx.play_track("")
	dialogue_finished.emit()


## Ставит реплику на общую плашку: имя говорящего и его слова. Пустой портрет
## реплики не трогает портрет, что уже стоит.
func show_line(line: DialogueLine) -> void:
	if line == null:
		return
	speaker = line.speaker
	text = line.text
	if line.right_side:
		if line.portrait != null:
			right_portrait = line.portrait
	else:
		if line.portrait != null:
			left_portrait = line.portrait
	_set_side_bright(line.right_side)


## Приглушает портрет стороны, которая сейчас молчит.
func _set_side_bright(right_speaks: bool) -> void:
	for pair in [["LeftPortrait", false], ["RightPortrait", true]]:
		var face := get_node_or_null(String(pair[0])) as Control
		if face != null:
			var speaks: bool = pair[1] == right_speaks
			face.modulate = Color(1.0, 1.0, 1.0, 1.0 if speaks else 0.72)


## Разносит поля по узлам: имя, реплика, портреты, затемнение.
func _apply() -> void:
	_set_label("Plate/Rows/NameBox/Name", Lang.l(speaker))
	_set_label("Plate/Rows/Text", Lang.l(text))
	var left := get_node_or_null("LeftPortrait") as TextureRect
	if left != null and left_portrait != null:
		# пустое поле не трогает портрет из сцены: сцена задаёт своего по умолчанию
		left.texture = left_portrait
	var right := get_node_or_null("RightPortrait") as TextureRect
	if right != null and right_portrait != null:
		right.texture = right_portrait
	var backdrop := get_node_or_null("Backdrop") as ColorRect
	if backdrop != null:
		backdrop.color = Color(0.05, 0.04, 0.04, dim)


func _set_label(path: String, value: String) -> void:
	var label := get_node_or_null(path) as Label
	if label != null:
		label.text = value


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		advance()


## Прячет органы игры, пока идёт разговор с паузой: сцена остаётся диалогу.
## Прячутся только соседние CanvasLayer: карта и отряды остаются за затемнением.
func _hide_game_ui() -> void:
	_hidden_layers.clear()
	if not pause_game or not is_inside_tree():
		return
	var holder := get_parent() as CanvasLayer
	var host: Node = holder.get_parent() if holder != null else null
	if host == null:
		return
	for child in host.get_children():
		if child is CanvasLayer and child.visible and child != holder:
			_hidden_layers.append(child as CanvasLayer)
			(child as CanvasLayer).visible = false


## Возвращает органы игры как они были.
func _show_game_ui() -> void:
	for layer in _hidden_layers:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden_layers.clear()


func _resolve() -> void:
	if sfx != null:
		return
	var node: Node = get_parent()
	while node != null:
		var found := node.get_node_or_null("Sfx") as Sfx
		if found != null:
			sfx = found
			return
		node = node.get_parent()


## Язык переключён: имя, реплика и подпись кнопки собираются заново.
func _on_language_changed() -> void:
	Lang.apply(self)
	_apply()
	if _dialogue != null and _index >= 0 and _index < _dialogue.lines.size():
		show_line(_dialogue.lines[_index])
		if _next_button != null:
			_next_button.text = Lang.l("Закончить") if not _has_more() else Lang.l("Дальше")