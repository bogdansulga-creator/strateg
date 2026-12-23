@tool
class_name TutorialCard
extends Control

## Карточка «Обучение»: при подъёме уровня выезжает на карту боя и говорит
## игроку прямо в кадре, что надо сделать и как. Тексты берутся из поднятого
## уровня (LevelData.title, objective, hint), а страницы `tutorial_pages`
## добавляют уроки об отрядах: крупная эмблема, характеристики и способность.
## Листается кликом, пробелом или Enter; последняя страница закрывает карточку.
## Пока карточка открыта, бой стоит на паузе и органы игры спрятаны (как в
## разговоре): пробел и клики листают только обучение, противники не ходят —
## бой продолжается отдельно, когда обучение закрыто.
##
## @tool: в редакторе карточку видно при включённом «preview»: по ней
## примеряются цвета и размеры, не запуская игру. Стиль — холодный перелив
## сцен (UiStyle.tutorial_plate): тот же голос, что у плашек диалогов.

## Показывать карточку при подъёме уровня. Выключено: игра начинается сразу.
@export var enabled: bool = true
## Строка-звание над названием уровня.
@export var heading: String = "Обучение"
## Подсказка внизу на последней странице: как закрыть карточку.
@export var dismiss_hint: String = "Кликни или нажми пробел — и в бой"
## Подсказка на страницах, за которыми есть ещё одна.
@export var page_hint: String = "Пробел или клик — дальше"
## Ставить бой на паузу, пока карточка открыта, и прятать органы игры: бой
## ждёт, пока игрок прочитает обучение. Для игры включено.
@export var pause_game: bool = false
## Показ карточки в редакторе, чтобы её было видно и править без запуска игры.
@export var preview: bool = false:
	set(value):
		preview = value
		if Engine.is_editor_hint():
			_show_preview(value)

const PREVIEW_TITLE := "Обучение: подойти к коню"
const PREVIEW_OBJECTIVE := "Цель: подойти к телу Тайфуна — гекс обведён золотом."
const PREVIEW_HINT := "Жми по герою, потом по золотому гексу. Шаг тратит одну ОД."
## Размер эмблемы отряда на странице-уроке: крупный план, видный сразу.
const EMBLEM_SIZE := 260.0

var _heading: Label
var _title: Label
var _objective: Label
var _hint: Label
var _dismiss: Label
var _image: TextureRect
## Страницы карточки: {"title": String, "objective": String, "hint": String,
## "image": Texture2D}. Первая — вводная по уровню, дальше уроки об отрядах.
var _pages: Array[Dictionary] = []
var _page: int = 0
## Карточку уже открывал уровень: _ready не прячет показанное.
var _opened: bool = false
## Уровень открытой карточки: по нему страницы собираются заново после
## переключения языка.
var _level: LevelData = null
## Пауза на счету этой карточки: чужую паузу (разговор) она не снимает.
var _paused_by_card: bool = false
## Слои игры, спрятанные на время карточки: возвращаются при закрытии.
var _hidden_layers: Array[CanvasLayer] = []


func _ready() -> void:
	Lang.screen_ready(self)
	if pause_game:
		# карточка листается и на паузе: она ведёт бой, пока тот спит
		process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	if Engine.is_editor_hint():
		_show_preview(preview)
		return
	if not _opened:
		visible = false


## Показывает карточку по данным уровня. Пустых текстов и целой головы нет —
## карточка не выходит и бою не мешает.
func open_for(level: LevelData) -> void:
	if not enabled or level == null or Engine.is_editor_hint():
		return
	if level.title.is_empty() and level.objective.is_empty() \
			and level.hint.is_empty() and level.start_health_share >= 1.0 \
			and level.tutorial_pages.is_empty():
		return
	_build()
	_opened = true
	_level = level
	_pages = _pages_for(level)
	_show_page(0)
	visible = true
	if pause_game and is_inside_tree():
		if not get_tree().paused:
			_paused_by_card = true
		get_tree().paused = true
		_hide_game_ui()


## Страницы карточки: вводная по уровню и уроки об отрядах из `tutorial_pages`.
func _pages_for(level: LevelData) -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var lines: Array[String] = []
	if not level.hint.is_empty():
		# подсказка уровня идёт в словарь отдельно от строки про рану ниже:
		# _show_page переводит СКЛЕЕННЫЙ текст одной строкой, а такого ключа нет
		lines.append(Lang.l(level.hint))
	if level.start_health_share < 1.0:
		lines.append(Lang.l("Герой входит в бой раненым: у него %d%% здоровья. Остальные отдохнули.") \
				% int(round(level.start_health_share * 100.0)))
	pages.append({"title": level.title, "objective": level.objective,
			"hint": "\n".join(lines), "image": null})
	for raw in level.tutorial_pages:
		var page: Dictionary = raw if raw is Dictionary else {}
		var unit: UnitStats = page.get("unit") as UnitStats
		var objective := String(page.get("objective", ""))
		var hint := String(page.get("hint", ""))
		var image: Texture2D = page.get("image") as Texture2D
		var title := String(page.get("title", ""))
		if unit != null:
			if objective.is_empty():
				objective = "\n".join(_unit_lines(unit))
			if hint.is_empty():
				hint = unit.ability
			if image == null:
				image = unit.icon
			if title.is_empty():
				title = unit.display_name
		pages.append({"title": title, "objective": objective,
				"hint": hint, "image": image})
	return pages


## Характеристики отряда для страницы-урока: цифры из его же данных.
func _unit_lines(unit: UnitStats) -> Array[String]:
	var lines: Array[String] = []
	lines.append(Lang.l("Здоровье: %d") % unit.health)
	lines.append(Lang.l("Атака: %d") % unit.attack)
	lines.append(Lang.l("Броня: %d") % unit.armour if unit.armour > 0 else Lang.l("Броня: нет"))
	lines.append(Lang.l("Скорость: %d%s") % [unit.speed,
			Lang.l(" (в лесу быстрее)") if unit.forest_bonus else ""])
	return lines


## Показывает страницу номером index; эмблема — крупно, если она у страницы есть.
func _show_page(index: int) -> void:
	if index < 0 or index >= _pages.size():
		return
	_page = index
	var page: Dictionary = _pages[index]
	_heading.text = Lang.l(heading)
	_title.text = Lang.l(String(page.get("title", "")))
	_objective.text = Lang.l(String(page.get("objective", "")))
	_hint.text = Lang.l(String(page.get("hint", "")))
	var image: Texture2D = page.get("image") as Texture2D
	if _image != null:
		_image.visible = image != null
		_image.texture = image
	_dismiss.text = Lang.l(dismiss_hint) if index == _pages.size() - 1 else Lang.l(page_hint)


## Сколько страниц у карточки.
func page_count() -> int:
	return _pages.size()


## Номер показанной страницы.
func current_page() -> int:
	return _page


## Дальше: листает страницы, последняя закрывает карточку.
func next_page() -> void:
	if not visible:
		return
	if _page + 1 < _pages.size():
		_show_page(_page + 1)
		return
	close_card()


## Закрывает карточку: клик, пробел или Enter. Пауза снимается, органы игры
## возвращаются — бой продолжается с того же места.
func close_card() -> void:
	if not visible:
		return
	visible = false
	_release_pause()


## Снимает паузу, если её ставила карточка, и возвращает органы игры.
func _release_pause() -> void:
	if not pause_game:
		return
	_show_game_ui()
	if not _paused_by_card:
		return
	_paused_by_card = false
	var tree := get_tree()
	if tree != null:
		tree.paused = false


## Карточка ушла из сцены, не закрывшись (смена сцены, конец прогона): её пауза
## не остаётся висеть на дереве.
func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	_release_pause()


## Идёт ли показ карточки: по этому видно, что игрок ещё читает.
func is_open() -> bool:
	return visible


## Язык переключён: открытая страница собирается заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	if visible and _level != null and not _pages.is_empty():
		_pages = _pages_for(_level)
		_show_page(mini(_page, _pages.size() - 1))


## Собирает карточку из узлов. Повторный вызов ничего не делает.
func _build() -> void:
	if get_node_or_null("Backdrop") != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.05, 0.06, 0.55)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var plate := PanelContainer.new()
	plate.name = "Plate"
	plate.custom_minimum_size = Vector2(640.0, 0.0)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", UiStyle.tutorial_plate(62.0, 56.0))
	center.add_child(plate)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 10)
	plate.add_child(rows)

	# эмблема отряда: крупный план по центру; у вводной страницы её нет
	_image = TextureRect.new()
	_image.name = "Image"
	_image.visible = false
	_image.custom_minimum_size = Vector2(EMBLEM_SIZE, EMBLEM_SIZE)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_image)

	_heading = _make_label("Heading", 15, UiStyle.GOLD_BRIGHT)
	rows.add_child(_heading)
	_title = _make_label("Title", 27, UiStyle.PARCH_BRIGHT)
	rows.add_child(_title)
	_objective = _make_label("Objective", 18, UiStyle.PARCH_BRIGHT)
	rows.add_child(_objective)
	_hint = _make_label("Hint", 16, UiStyle.PARCH)
	rows.add_child(_hint)
	_dismiss = _make_label("Dismiss", 13, Color(0.72, 0.71, 0.66, 1.0))
	rows.add_child(_dismiss)


func _make_label(node_name: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


## Клик в любом месте карточки листает её, как клик по сцене в диалогах.
func _on_backdrop_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		next_page()


## Пробел и Enter листают карточку: тот же ключ, что листает сцены. Событие
## съедается, чтобы тот же пробел не сработал ещё и в бою.
func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not visible:
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		next_page()


## Прячет органы игры, пока карточка открыта: доска остаётся за затемнением,
## а панели не выглядят живыми, пока бой спит (то же делает разговор).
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


## Образец в редакторе: карточка с текстами мини-боя у коня.
func _show_preview(visible_now: bool) -> void:
	if not is_inside_tree():
		return
	_build()
	if visible_now:
		_heading.text = heading
		_title.text = PREVIEW_TITLE
		_objective.text = PREVIEW_OBJECTIVE
		_hint.text = PREVIEW_HINT
		_dismiss.text = dismiss_hint
	visible = visible_now
