@tool
class_name TitleGate
extends Control

## Титульный оверлей запуска, как в Archive Keeper: пока он на экране, под ним
## затемнение, игра стоит на паузе, а звук ещё не заведён. Первый жест игрока —
## клик в любом месте или любая клавиша, кроме Esc и F11 — закрывает оверлей,
## снимает паузу и разрешает музыку. На вебе этот жест и есть разрешение
## браузера на звук (Web Audio resume): без него автоплей заблокирован, и игра
## молчит, пока игрок не тронет мышь или клавиатуру.
##
## How it works:
##  - узел лежит в menu.tscn последним ребёнком (поверх всего) и сам зовёт
##    Lang.screen_ready(), поэтому надписи переводятся вместе с меню;
##  - _enter_tree() выставляет TitleGate.gate_pending ещё до того, как соседний
##    Sfx прочитает флаг в своём _ready() (сначала вход в дерево у всех узлов,
##    потом готовность) — поэтому музыка честно ждёт жеста;
##  - close() снимает паузу, прячет затемнение и зовёт start_audio() у узлов
##    группы GameSettings.AUDIO_GROUP;
##  - в редакторе оверлей виден, но ничего не блокирует; в безголовых прогонах
##    (тесты, замеры) паузы нет — оверлей остаётся открытым только для проверок;
##  - повторный вход в меню оверлей не повторяет: shown_once на весь запуск.

const GATE_GROUP := "title_gate"
## Ждёт ли запуск жеста игрока: Sfx читает это в _ready(), чтобы не заводить
## музыку до первого действия.
static var gate_pending: bool = false
## Оверлей показан один раз за запуск игры: возврат в меню его не повторяет.
static var shown_once: bool = false

@export_group("Тексты")
## Главная надпись: и на кнопке, и смысл всего оверлея.
@export var start_text: String = "Нажмите, чтобы начать":
	set(value):
		start_text = value
		if is_inside_tree():
			_apply_look()
## Вторая строка: игрок понимает, что делать и что будет со звуком.
@export var hint_text: String = "Клик в любом месте или любая клавиша — игра начнётся, и зазвучит музыка":
	set(value):
		hint_text = value
		if is_inside_tree():
			_apply_look()

@export_group("Вид")
## Показывать оверлей при запуске игры. Снято: меню стартует сразу, со звуком.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if is_inside_tree():
			_apply_look()
## Цвет затемнения под надписью: игра за ним скрыта, но угадывается.
@export var shade_colour: Color = Color(0.02, 0.02, 0.04, 0.92):
	set(value):
		shade_colour = value
		if is_inside_tree():
			_apply_look()

var _open: bool = false


func _enter_tree() -> void:
	add_to_group(GATE_GROUP)
	if Engine.is_editor_hint():
		return
	# жеста ждём только при запуске игры и только один раз за сессию
	gate_pending = enabled and not shown_once


func _ready() -> void:
	Lang.screen_ready(self)
	# оверлей ловит первое действие даже на паузе
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_look()
	if Engine.is_editor_hint():
		return
	_open = gate_pending
	if not _open:
		visible = false
		return
	shown_once = true
	visible = true
	# игра ждёт жеста: поле под оверлеем стоит на месте
	if DisplayServer.get_name() != "headless":
		var waiting := get_tree()
		if waiting != null:
			waiting.paused = true
	var button := get_node_or_null("Center/StartButton") as Button
	if button != null and not button.pressed.is_connected(close):
		button.pressed.connect(close)


## Открыт ли оверлей сейчас: для проверок и для соседей.
func is_open() -> bool:
	return _open


## Ждёт ли запуск жеста игрока: Sfx спрашивает это в своём _ready().
static func waiting_for_gesture() -> bool:
	return gate_pending


## Закрывает оверлей: снимает паузу, прячет затемнение и разрешает звук.
## Зовётся первым действием игрока и кнопкой; повторный вызов молчит.
func close() -> void:
	if not _open:
		return
	_open = false
	gate_pending = false
	var tree := get_tree()
	if tree == null:
		visible = false
		return
	if tree.paused:
		tree.paused = false
	visible = false
	tree.call_group(GameSettings.AUDIO_GROUP, "start_audio")


## Первое действие игрока: клик в любом месте или любая клавиша, кроме Esc и F11.
## Событие гасится (set_input_as_handled): иначе та же клавиша или клик заодно
## нажимали бы кнопку меню под оверлеем — например, Space сразу уводил в бой.
func _input(event: InputEvent) -> void:
	if not _open or Engine.is_editor_hint():
		return
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			_swallow()
			close()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and not _is_system_key(key):
			_swallow()
			close()


## Помечает событие обработанным: меню его больше не получит.
func _swallow() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


## Esc и F11 игру не начинают: это системные клавиши, а не жест игрока.
func _is_system_key(event: InputEventKey) -> bool:
	return event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE \
			or event.keycode == KEY_F11 or event.physical_keycode == KEY_F11


## Надписи на текущем языке и цвет затемнения: собираются в редакторе и в игре.
func _apply_look() -> void:
	var shade := get_node_or_null("Shade") as ColorRect
	if shade != null:
		shade.color = shade_colour
	var button := get_node_or_null("Center/StartButton") as Button
	if button != null:
		button.text = Lang.l(start_text)
		button.tooltip_text = Lang.l(hint_text)
		button.focus_mode = Control.FOCUS_NONE
	var hint := get_node_or_null("Center/Hint") as Label
	if hint != null:
		hint.text = Lang.l(hint_text)
	if Engine.is_editor_hint():
		visible = enabled


## Язык переключён: надписи собираются заново на новом языке.
func _on_language_changed() -> void:
	_apply_look()
