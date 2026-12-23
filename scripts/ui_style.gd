class_name UiStyle
extends RefCounted

## Единый стиль интерфейса «пергамент и золото»: тёплая бумага, тонкая золотая
## рамка, чернильный текст. Те же цвета носит диалоговое окно
## (`dialogue_panel.tscn`): панель уровня и окно исхода берут цвета отсюда, чтобы
## игра говорила одним голосом. Цвета видны и правятся в редакторе: панели
## @tool и собираются кодом.

## Бумага плиты: тёплый пергамент.
const PARCH := Color(0.88, 0.81, 0.68, 0.97)
## Бумага кнопки под мышкой: светлее обычной.
const PARCH_BRIGHT := Color(0.94, 0.87, 0.73, 0.98)
## Бумага плашки имени: темнее плиты.
const PARCH_NAME := Color(0.8, 0.7, 0.52, 1.0)
## Тонкая золотая кромка.
const GOLD := Color(0.55, 0.42, 0.2, 1.0)
## Кромка под мышкой: ярче обычной.
const GOLD_BRIGHT := Color(0.72, 0.56, 0.28, 1.0)
## Чернила: основной текст.
const INK := Color(0.23, 0.17, 0.11, 1.0)
## Приглушённые чернила: подсказки и служебные строки.
const INK_SOFT := Color(0.38, 0.31, 0.22, 1.0)
## Тёмно-красный: имена говорящих и заголовки.
const NAME_RED := Color(0.45, 0.15, 0.1, 1.0)
## Победа в окне исхода: тёмное золото по бумаге.
const WIN_TITLE := Color(0.45, 0.32, 0.1, 1.0)


## Плита панели: пергамент с золотой рамкой.
static func plate(margin_h: float = 12.0, margin_v: float = 10.0,
		radius: int = 8, border: int = 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PARCH
	box.border_color = GOLD
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Плашка имени: тёмная бумага с тонкой кромкой.
static func name_plate() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PARCH_NAME
	box.border_color = GOLD
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box


## Кнопка в общем стиле: обычная и под мышкой.
static func button_box(bright: bool = false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PARCH_BRIGHT if bright else PARCH
	box.border_color = GOLD_BRIGHT if bright else GOLD
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


## Красит кнопку в общий стиль: бумага, золото, чернила.
## `font_size` 0: размер шрифта не трогать.
static func style_button(button: Button, font_size: int = 0) -> void:
	button.add_theme_stylebox_override("normal", button_box(false))
	button.add_theme_stylebox_override("hover", button_box(true))
	button.add_theme_stylebox_override("pressed", button_box(true))
	button.add_theme_stylebox_override("focus", button_box(false))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	if font_size > 0:
		button.add_theme_font_size_override("font_size", font_size)


## Разделитель: тонкая полупрозрачная золотая линия.
static func separator() -> StyleBoxLine:
	var line := StyleBoxLine.new()
	line.color = Color(0.55, 0.42, 0.2, 0.55)
	line.thickness = 1
	return line


## Холодный перелив утверждённого стиля сцен (эталон `scene_epilogue_road_v2`):
## тёмно-синий, тёмный изумруд, тёмно-серый. Этим же голосом говорят плашки
## диалогов плеера сцен; панель уровня и карточка обучения повторяют его в бою.
const DUSK_BLUE := Color(0.1, 0.15, 0.23, 1.0)
const DUSK_EMERALD := Color(0.09, 0.18, 0.16, 1.0)
const DUSK_GREY := Color(0.13, 0.14, 0.16, 1.0)

## Плита боевых панелей: тёмный перелив, а по краю — кайма из картинки
## ui_tutorial_panel_v2 (16.12: кайма перекрашена в тон панели — тёмно-сине-
## зелёный, чуть ярче фона, решение автора). Картинки нет: тот же перелив
## без каймы, панель не сломается.
const TUTORIAL_PANEL_PATH := "res://assets/generated/ui_tutorial_panel_v2.png"

## Панель-обучение: тёмный перелив в духе диалогов сцен с пергаментной каймой.
## Отступы контента не меньше каймы, иначе текст ляжет прямо на неё.
static func tutorial_plate(margin_h: float = 30.0, margin_v: float = 26.0) -> StyleBox:
	var box: StyleBox
	if ResourceLoader.exists(TUTORIAL_PANEL_PATH):
		var framed := StyleBoxTexture.new()
		framed.texture = load(TUTORIAL_PANEL_PATH)
		# кайма картинки ~50 px из 512: ставим 1:1, иначе остаток рамки размажется
		framed.set_texture_margin_all(50.0)
		box = framed
	else:
		box = dusk_box(1.0, 0.96)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Плашка холодного перелива: тёмный градиент по лёгкой диагонали.
static func dusk_box(brightness: float = 1.0, alpha: float = 1.0) -> StyleBoxTexture:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([
			Color(DUSK_BLUE.r, DUSK_BLUE.g, DUSK_BLUE.b, alpha),
			Color(DUSK_EMERALD.r, DUSK_EMERALD.g, DUSK_EMERALD.b, alpha),
			Color(DUSK_GREY.r, DUSK_GREY.g, DUSK_GREY.b, alpha)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 512
	texture.height = 128
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 0.4)
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.modulate_color = Color(brightness, brightness, brightness, 1.0)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


## Кнопка в холодном переливе: светлый текст, ярче под мышкой.
static func style_dusk_button(button: Button, font_size: int = 0) -> void:
	if button == null:
		return
	button.add_theme_stylebox_override("normal", dusk_box(0.88))
	button.add_theme_stylebox_override("hover", dusk_box(1.5))
	button.add_theme_stylebox_override("pressed", dusk_box(1.25))
	button.add_theme_stylebox_override("focus", dusk_box(0.88))
	button.add_theme_color_override("font_color", PARCH)
	button.add_theme_color_override("font_hover_color", PARCH_BRIGHT)
	button.add_theme_color_override("font_pressed_color", PARCH_BRIGHT)
	button.add_theme_color_override("font_focus_color", PARCH)
	if font_size > 0:
		button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_NONE


## Разделитель на тёмном переливе: тонкая светлая линия.
static func dusk_separator() -> StyleBoxLine:
	var line := StyleBoxLine.new()
	line.color = Color(0.72, 0.68, 0.58, 0.4)
	line.thickness = 1
	return line