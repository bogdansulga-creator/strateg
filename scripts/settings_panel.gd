@tool
class_name SettingsPanel
extends Control

## Окно настроек поверх меню: громкость музыки и звуков, полный экран.
## Панель лежит прямо в menu.tscn и открывается кнопкой «Настройки»; правки
## сразу попадают в user://settings.cfg и слышны на месте — Sfx из группы
## GameSettings.AUDIO_GROUP перечитывает громкость.
##
## @tool: в редакторе панель показывает галочка «Показать в редакторе».

## Показывать панель в редакторе: автор смотрит вёрстку, не запуская игру.
@export var open_in_editor: bool = false:
	set(value):
		open_in_editor = value
		if is_inside_tree():
			_apply_editor_visibility()

var _backdrop: ColorRect
var _plate: PanelContainer
var _title: Label
var _music_title: Label
var _music_slider: HSlider
var _music_value: Label
var _sfx_title: Label
var _sfx_slider: HSlider
var _sfx_value: Label
var _fullscreen: CheckButton
var _hint: Label
var _back: Button


func _ready() -> void:
	Lang.screen_ready(self)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_refresh_texts()
	_refresh_values()
	_apply_editor_visibility()


## Показывает окно: кнопка «Настройки» в меню.
func open() -> void:
	visible = true
	_refresh_values()


## Прячет окно: кнопка «Назад».
func close() -> void:
	visible = false


## Открыто ли окно сейчас: для проверок.
func is_open() -> bool:
	return visible


## Собирает окно из узлов: затемнение, плита, ползунки и подписи.
func _build() -> void:
	if _plate != null:
		return
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = Color(0.03, 0.04, 0.06, 0.78)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)
	_plate = PanelContainer.new()
	_plate.name = "Plate"
	_plate.anchor_left = 0.5
	_plate.anchor_top = 0.5
	_plate.anchor_right = 0.5
	_plate.anchor_bottom = 0.5
	_plate.offset_left = -310.0
	_plate.offset_top = -220.0
	_plate.offset_right = 310.0
	_plate.offset_bottom = 220.0
	_plate.add_theme_stylebox_override("panel", UiStyle.tutorial_plate(36.0, 30.0))
	add_child(_plate)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 14)
	_plate.add_child(rows)
	_title = _make_label("Title", 28)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
	rows.add_child(_title)
	rows.add_child(_make_separator())
	# музыка: подпись слева, ползунок в центре, проценты справа
	var music_row := HBoxContainer.new()
	music_row.name = "MusicRow"
	music_row.add_theme_constant_override("separation", 14)
	rows.add_child(music_row)
	_music_title = _make_label("MusicTitle", 18)
	_music_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_title.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	music_row.add_child(_music_title)
	_music_slider = _make_slider("MusicSlider")
	music_row.add_child(_music_slider)
	_music_value = _make_label("MusicValue", 16)
	_music_value.custom_minimum_size = Vector2(64.0, 0.0)
	_music_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_music_value.add_theme_color_override("font_color", UiStyle.PARCH)
	music_row.add_child(_music_value)
	# звуки: та же строка
	var sfx_row := HBoxContainer.new()
	sfx_row.name = "SfxRow"
	sfx_row.add_theme_constant_override("separation", 14)
	rows.add_child(sfx_row)
	_sfx_title = _make_label("SfxTitle", 18)
	_sfx_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_title.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	sfx_row.add_child(_sfx_title)
	_sfx_slider = _make_slider("SfxSlider")
	sfx_row.add_child(_sfx_slider)
	_sfx_value = _make_label("SfxValue", 16)
	_sfx_value.custom_minimum_size = Vector2(64.0, 0.0)
	_sfx_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sfx_value.add_theme_color_override("font_color", UiStyle.PARCH)
	sfx_row.add_child(_sfx_value)
	# полный экран: галка во всю строку
	_fullscreen = CheckButton.new()
	_fullscreen.name = "Fullscreen"
	_fullscreen.focus_mode = Control.FOCUS_NONE
	_fullscreen.add_theme_font_size_override("font_size", 18)
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	rows.add_child(_fullscreen)
	rows.add_child(_make_separator())
	_hint = _make_label("Hint", 13)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_color_override("font_color", UiStyle.PARCH)
	rows.add_child(_hint)
	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(spacer)
	_back = Button.new()
	_back.name = "BackButton"
	_back.focus_mode = Control.FOCUS_NONE
	UiStyle.style_button(_back, 17)
	_back.pressed.connect(_on_back_pressed)
	rows.add_child(_back)


func _make_label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _make_slider(node_name: String) -> HSlider:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(240.0, 0.0)
	slider.focus_mode = Control.FOCUS_NONE
	if node_name == "MusicSlider":
		slider.value_changed.connect(_on_music_changed)
	else:
		slider.value_changed.connect(_on_sfx_changed)
	return slider


func _make_separator() -> HSeparator:
	var line := HSeparator.new()
	line.add_theme_stylebox_override("separator", UiStyle.dusk_separator())
	return line


func _on_music_changed(value: float) -> void:
	GameSettings.set_music_volume(value)
	_refresh_values()


func _on_sfx_changed(value: float) -> void:
	GameSettings.set_sfx_volume(value)
	_refresh_values()


func _on_fullscreen_toggled(pressed: bool) -> void:
	GameSettings.set_fullscreen(pressed)


func _on_back_pressed() -> void:
	close()


## Подписи на текущем языке: собираются после смены языка.
func _refresh_texts() -> void:
	if _title == null:
		return
	_title.text = Lang.l("Настройки")
	_music_title.text = Lang.l("Музыка")
	_sfx_title.text = Lang.l("Звуки")
	_fullscreen.text = Lang.l("Полный экран")
	_hint.text = Lang.l("Громкость музыки и звуков хранится в файле настроек игры — вместе с выбором языка.")
	_back.text = Lang.l("Назад")
	_back.tooltip_text = Lang.l("Закрыть настройки и вернуться в меню.")


## Значения из GameSettings: ползунки, проценты и галка.
func _refresh_values() -> void:
	if _music_slider == null:
		return
	_music_slider.set_value_no_signal(GameSettings.music_volume())
	_sfx_slider.set_value_no_signal(GameSettings.sfx_volume())
	_music_value.text = "%d%%" % int(round(GameSettings.music_volume() * 100.0))
	_sfx_value.text = "%d%%" % int(round(GameSettings.sfx_volume() * 100.0))
	_fullscreen.set_pressed_no_signal(GameSettings.fullscreen())


## В редакторе окно показывает галочка «Показать в редакторе».
func _apply_editor_visibility() -> void:
	if Engine.is_editor_hint():
		visible = open_in_editor


## Язык переключён: подписи собираются заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	_refresh_texts()
