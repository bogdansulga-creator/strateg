@tool
class_name GameMenu
extends Control

## Титульная сцена: эмблема, название с золотым орнаментом и две полки кнопок.
## Слева «Игра»: чем играют (продолжение, новая игра, карта, деревня, песочница,
## выход).
## Справа «Рабочее»: наши инструменты (демо, сценарий демо, сцены, диалоги,
## список уровней).
## Выглядит так же в редакторе: цвета, размеры и тексты - экспортируемые поля
## и применяются сразу.

## Готовые обложки главного экрана: выбор полем «Обложка».
const COVERS: Array[String] = [
	"res://assets/generated/cover_1_chancery.png",
	"res://assets/generated/cover_2_hall.png",
	"res://assets/generated/cover_3_secret.png",
	"res://assets/generated/cover_4_table.png",
	"res://assets/generated/cover_5_vista.png",
]
## Имена обложек для поля выбора и кнопки «Сменить фон».
const COVER_NAMES: Array[String] = [
	"Канцелярия", "Зал гербов", "Тайный слой", "Стол с гекс-полем", "Панорама империи",
]

@export_group("Look")
## Цвет затемнения поверх обложки, чтобы надпись и кнопки читались.
@export var backdrop_colour: Color = Color(0.04, 0.05, 0.08, 0.55):
	set(value):
		backdrop_colour = value
		_apply_look()
## Название игры. Отдельный слой поверх картинки, поэтому буквы всегда ровные.
@export var title_text: String = "Strateg":
	set(value):
		title_text = value
		_apply_look()
## Светлый цвет названия: буквы идут от него к тёмной бронзе.
@export var title_colour: Color = Color(0.98, 0.85, 0.45, 1.0):
	set(value):
		title_colour = value
		_apply_look()
## Размер букв названия.
@export var title_font_size: int = 84:
	set(value):
		title_font_size = value
		_apply_look()
## Строка под названием.
@export var tagline_text: String = "гексовая стратегия: строй, манёвр, местность":
	set(value):
		tagline_text = value
		_apply_look()
## Сторона квадрата эмблемы в пикселях.
@export var emblem_size: float = 300.0:
	set(value):
		emblem_size = maxf(value, 32.0)
		_apply_look()
## Обложка медленно плывёт на фоне.
@export var cover_drift: bool = true
## Буквы названия переливаются золотом.
@export var title_shimmer: bool = true

@export_group("Cover")
## Какая обложка стоит на фоне: пять готовых, по умолчанию «Зал гербов».
@export_enum("Канцелярия", "Зал гербов", "Тайный слой", "Стол с гекс-полем",
		"Панорама империи") var cover_variant: int = 1:
	set(value):
		cover_variant = value
		_apply_look()
## Своя картинка обложки: не пусто - берётся она, а не готовый вариант.
@export_file("*.png", "*.jpg", "*.webp") var cover_custom: String = "":
	set(value):
		cover_custom = value
		_apply_look()

@export_group("Scenes")
## Сцена, которую открывает кнопка «Новая игра».
@export_file("*.tscn") var game_scene: String = "res://Main.tscn"
## Сцена, которую открывает кнопка «Уровни»: рабочий список уровней.
@export_file("*.tscn") var levels_scene: String = ""
## Сцена, которую открывает кнопка «Диалоги»: полка сцен и разговоров героя.
@export_file("*.tscn") var dialogues_scene: String = ""
## Сцена, которую открывает кнопка «Сценарий демо»: сцены и диалоги демо
## текстом, с листанием.
@export_file("*.tscn") var demo_script_scene: String = ""
## Сцена, которую открывает кнопка «Карта»: карта мира с метками земель.
@export_file("*.tscn") var map_scene: String = ""
## Сцена, которую открывает кнопка «Деревня»: состояние дел удела (Аридум).
@export_file("*.tscn") var village_scene: String = ""
## Сцена, которую открывает кнопка «Песочница».
@export_file("*.tscn") var sandbox_scene: String = ""

## Сцена, которую открывает кнопка «Начать Демо»: меню демо с кнопками игрока.
@export_file("*.tscn") var demo_menu_scene: String = "res://demo_menu.tscn":
	set(value):
		demo_menu_scene = value
		_refresh_demo_button()


## Время для живых штрихов: дрейф обложки и мерцание названия.
var _look_time: float = 0.0


func _ready() -> void:
	Lang.screen_ready(self)
	GameSettings.apply_all()
	_apply_look()
	var cover_button := get_node_or_null("CoverSwitch") as Button
	if cover_button != null and not cover_button.pressed.is_connected(_on_cover_pressed):
		cover_button.pressed.connect(_on_cover_pressed)
	# «Начать Демо» открывает меню демо: состояние видно и в редакторе
	_refresh_demo_button()
	if Engine.is_editor_hint():
		return
	# звук меню: тема и клики по кнопкам; сам узел Sfx лежит в сцене
	var sfx := get_node_or_null("Sfx") as Sfx
	if sfx != null:
		sfx.wire_ui(self)
	var play := get_node_or_null("Column/Columns/GameColumn/PlayButton") as Button
	if play != null:
		play.pressed.connect(_open.bind(game_scene))
		play.grab_focus()
	# «Продолжить» живая только когда кампания уже начата: ведёт в последний бой
	var resume := get_node_or_null("Column/Columns/GameColumn/ContinueButton") as Button
	if resume != null:
		resume.disabled = CampaignProgress.last_id().is_empty()
		_refresh_resume_hint()
		resume.pressed.connect(_on_resume)
	var levels := get_node_or_null("Column/Columns/WorkColumn/LevelsButton") as Button
	if levels != null:
		levels.pressed.connect(_open.bind(levels_scene))
	var dialogues := get_node_or_null("Column/Columns/WorkColumn/DialoguesButton") as Button
	if dialogues != null:
		dialogues.pressed.connect(_open.bind(dialogues_scene))
	var script_button := get_node_or_null("Column/Columns/WorkColumn/ScriptButton") as Button
	if script_button != null:
		script_button.pressed.connect(_open.bind(demo_script_scene))
	var map_button := get_node_or_null("Column/Columns/GameColumn/MapButton") as Button
	if map_button != null:
		map_button.pressed.connect(_open.bind(map_scene))
	var village_button := get_node_or_null("Column/Columns/GameColumn/VillageButton") as Button
	if village_button != null:
		village_button.pressed.connect(_open.bind(village_scene))
	var sandbox := get_node_or_null("Column/Columns/GameColumn/SandboxButton") as Button
	if sandbox != null:
		sandbox.pressed.connect(_open.bind(sandbox_scene))
	var quit_button := get_node_or_null("Column/Columns/GameColumn/QuitButton") as Button
	if quit_button != null:
		quit_button.pressed.connect(_quit)
	var settings_button := get_node_or_null("Column/Columns/GameColumn/SettingsButton") as Button
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)


## Применяет внешний вид из экспортируемых полей: и в редакторе, и в игре.
func _apply_look() -> void:
	var cover := get_node_or_null("Cover") as TextureRect
	if cover != null:
		cover.texture = _cover_texture()
	var backdrop := get_node_or_null("Backdrop") as ColorRect
	if backdrop != null:
		backdrop.color = backdrop_colour
	var cover_button := get_node_or_null("CoverSwitch") as Button
	if cover_button != null:
		cover_button.text = Lang.l("Фон: %s") % Lang.l(_cover_name())
	var emblem := get_node_or_null("Column/Emblem") as TextureRect
	if emblem != null:
		emblem.custom_minimum_size = Vector2(emblem_size, emblem_size)
	_refresh_title()
	var tagline := get_node_or_null("Column/Tagline") as Label
	if tagline != null:
		tagline.text = Lang.l(tagline_text)
		tagline.add_theme_font_size_override("font_size", 18)
		tagline.add_theme_color_override("font_color", Color(0.82, 0.78, 0.68, 1.0))


## Обновляет надпись: буквы с бегущим золотым отливом.
func _refresh_title() -> void:
	var title := get_node_or_null("Column/Title") as RichTextLabel
	if title == null:
		return
	title.text = "[center]%s[/center]" % _title_markup()
	title.add_theme_font_size_override("normal_font_size", title_font_size)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	title.add_theme_constant_override("outline_size", 10)


## Живые штрихи меню: обложка плывёт, золото на буквах переливается.
func _process(delta: float) -> void:
	_look_time += delta
	var cover := get_node_or_null("Cover") as TextureRect
	if cover != null and cover_drift:
		cover.pivot_offset = cover.size * 0.5
		cover.scale = Vector2.ONE * (1.04 + 0.03 * sin(_look_time * 0.09))
	if title_shimmer:
		_refresh_title()


## Картинка обложки: своя (`cover_custom`) или готовый вариант из `COVERS`.
func _cover_texture() -> Texture2D:
	if not cover_custom.is_empty():
		var own := load(cover_custom) as Texture2D
		if own != null:
			return own
	var index := clampi(cover_variant, 0, COVERS.size() - 1)
	return load(COVERS[index]) as Texture2D


## Название игры: буквы окрашены от светлого золота к тёмной бронзе, отлив бежит.
func _title_markup() -> String:
	var deep := title_colour.darkened(0.45)
	var last := maxi(title_text.length() - 1, 1)
	var wave := sin(_look_time * 0.9) * 0.16 if title_shimmer else 0.0
	var parts: Array[String] = []
	for i in title_text.length():
		var step := clampf(float(i) / float(last) + wave + sin(_look_time * 0.4) * 0.08,
				0.0, 1.0)
		var tint := title_colour.lerp(deep, step)
		parts.append("[color=#%s]%s[/color]" % [tint.to_html(false), title_text[i]])
	return "".join(parts)


func _open(path: String) -> void:
	if path.is_empty():
		return
	get_tree().change_scene_to_file(path)


## «Продолжить»: последний пройденный уровень кладётся в LevelData.pending,
## и бой поднимает его при загрузке вместо обычной карты.
func _on_resume() -> void:
	var last := CampaignProgress.last_id()
	if last.is_empty():
		return
	var level := _find_level(last)
	if level != null:
		LevelData.pending = level
	_open(game_scene)


## Кнопка «Начать Демо»: живая, когда меню демо назначено. Видно и в редакторе.
func _refresh_demo_button() -> void:
	if not is_inside_tree():
		return
	var demo := get_node_or_null("Column/Columns/WorkColumn/DemoButton") as Button
	if demo == null:
		return
	demo.disabled = demo_menu_scene.is_empty()
	demo.tooltip_text = Lang.l("Демо: меню демо — начать или продолжить") if not demo.disabled \
			else Lang.l("Меню демо ещё не собрано")
	if not Engine.is_editor_hint() and not demo.pressed.is_connected(_on_demo_pressed):
		demo.pressed.connect(_on_demo_pressed)


## «Настройки»: панель живёт прямо в меню и открывается поверх него.
func _on_settings_pressed() -> void:
	var panel := get_node_or_null("SettingsPanel") as SettingsPanel
	if panel != null:
		panel.open()


## «Начать Демо»: открывает меню демо — кнопки игрока (начать, продолжить, выход).
func _on_demo_pressed() -> void:
	_open(demo_menu_scene)


## Подсказка «Продолжить»: по состоянию кампании и на текущем языке.
func _refresh_resume_hint() -> void:
	var resume := get_node_or_null("Column/Columns/GameColumn/ContinueButton") as Button
	if resume == null:
		return
	resume.tooltip_text = Lang.l("Вернуться в последний бой кампании") if not resume.disabled \
			else Lang.l("Кампания ещё не начата: начни с «Новая игра»")


## Язык переключён: статические подписи переводит Lang, живые — этот пересбор.
func _on_language_changed() -> void:
	Lang.apply(self)
	_apply_look()
	_refresh_resume_hint()
	_refresh_demo_button()


## Ищет файл уровня по id среди data/levels. Null, когда такого уровня нет.
func _find_level(level_id: String) -> LevelData:
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		return null
	for file in dir.get_files():
		var entry := String(file).trim_suffix(".remap")
		if not entry.ends_with(".tres"):
			continue
		var data := load("res://data/levels/" + entry) as LevelData
		if data != null and data.id == level_id:
			return data
	return null


## Имя обложки для кнопки: своя картинка или готовый вариант.
func _cover_name() -> String:
	if not cover_custom.is_empty():
		return cover_custom.get_file()
	return COVER_NAMES[clampi(cover_variant, 0, COVER_NAMES.size() - 1)]


## Кнопка «Сменить фон»: следующий вариант из пяти (своя картинка уступает).
func _on_cover_pressed() -> void:
	cover_custom = ""
	cover_variant = (cover_variant + 1) % COVERS.size()


func _quit() -> void:
	get_tree().quit()