@tool
class_name DemoMenu
extends Control

## Меню демо: та же сцена, что и титульное меню, но кнопки — только игрока.
## «Продолжить» — с последнего уровня демо, «Начать сначала» — с первого,
## «Выход» — закрыть игру. Кнопка «В главное меню» — рабочая: её прячет поле
## «Кнопка разработки».
## Выглядит так же в редакторе: цвета, размеры и тексты — экспортируемые поля
## и применяются сразу.

## Готовые обложки: выбор полем «Обложка».
const COVERS: Array[String] = [
	"res://assets/generated/cover_1_chancery.png",
	"res://assets/generated/cover_2_hall.png",
	"res://assets/generated/cover_3_secret.png",
	"res://assets/generated/cover_4_table.png",
	"res://assets/generated/cover_5_vista.png",
]
## Имена обложек для поля выбора.
const COVER_NAMES: Array[String] = [
	"Канцелярия", "Зал гербов", "Тайный слой", "Стол с гекс-полем", "Панорама империи",
]

@export_group("Look")
## Цвет затемнения поверх обложки, чтобы надпись и кнопки читались.
@export var backdrop_colour: Color = Color(0.04, 0.05, 0.08, 0.55):
	set(value):
		backdrop_colour = value
		_apply_look()
## Название на экране. Отдельный слой поверх картинки, поэтому буквы всегда ровные.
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
@export var tagline_text: String = "демо: дорога, деревня и засада на ночном тракте":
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
## Своя картинка обложки: не пусто — берётся она, а не готовый вариант.
@export_file("*.png", "*.jpg", "*.webp") var cover_custom: String = "":
	set(value):
		cover_custom = value
		_apply_look()

@export_group("Scenes")
## Первый уровень демо: с него начинается «Начать сначала».
@export_file("*.tres") var demo_level: String = "res://data/levels/demo_01.tres":
	set(value):
		demo_level = value
		_refresh_buttons()
## Сцена боя: её поднимают «Продолжить» и «Начать сначала».
@export_file("*.tscn") var game_scene: String = "res://Main.tscn"
## Сцена, которую открывает кнопка «Карта Волков»: карта земли с местами-делами.
@export_file("*.tscn") var region_scene: String = "res://region_map.tscn"
## Плеер сцен: «Начать сначала» и «Продолжить» идут через сцены сценария.
@export_file("*.tscn") var scene_player_scene: String = "res://scene_player.tscn"
## Пролог-видеоряд: кнопка «Пролог»; после просмотра сцена сама вернёт в это меню.
@export_file("*.tscn") var prologue_scene: String = "res://prologue_2d.tscn"
## Сцена, которую открывает кнопка «В главное меню».
@export_file("*.tscn") var menu_scene: String = "res://menu.tscn"

@export_group("Work")
## «В главное меню» — кнопка разработки: игрок её не увидит.
@export var show_dev_button: bool = true:
	set(value):
		show_dev_button = value
		_refresh_buttons()


## Время для живых штрихов: дрейф обложки и мерцание названия.
var _look_time: float = 0.0


func _ready() -> void:
	Lang.screen_ready(self)
	_apply_look()
	# «Продолжить» живёт по памяти демо: состояние видно и в редакторе
	_refresh_buttons()
	if Engine.is_editor_hint():
		return
	# звук меню: тема и клики по кнопкам; сам узел Sfx лежит в сцене
	var sfx := get_node_or_null("Sfx") as Sfx
	if sfx != null:
		sfx.wire_ui(self)
	var resume := _button("ContinueButton")
	if resume != null:
		resume.pressed.connect(_on_resume)
	var prologue := _button("PrologueButton")
	if prologue != null:
		prologue.pressed.connect(_on_prologue)
	var start := _button("StartButton")
	if start != null:
		start.pressed.connect(_on_start)
		start.grab_focus()
	var map_button := _button("MapButton")
	if map_button != null:
		map_button.pressed.connect(_on_map)
	var quit_button := _button("QuitButton")
	if quit_button != null:
		quit_button.pressed.connect(_quit)
	var dev := _button("DevMenuButton")
	if dev != null:
		dev.pressed.connect(_open.bind(menu_scene))


## Кнопка на полке меню демо по имени.
func _button(button_name: String) -> Button:
	return get_node_or_null("Column/Buttons/" + button_name) as Button


## Применяет внешний вид из экспортируемых полей: и в редакторе, и в игре.
func _apply_look() -> void:
	var cover := get_node_or_null("Cover") as TextureRect
	if cover != null:
		cover.texture = _cover_texture()
	var backdrop := get_node_or_null("Backdrop") as ColorRect
	if backdrop != null:
		backdrop.color = backdrop_colour
	var emblem := get_node_or_null("Column/Emblem") as TextureRect
	if emblem != null:
		emblem.custom_minimum_size = Vector2(emblem_size, emblem_size)
	var title: RichTextLabel = get_node_or_null("Column/Title") as RichTextLabel
	if title != null:
		title.add_theme_font_size_override("normal_font_size", title_font_size)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
		title.add_theme_constant_override("outline_size", 10)
	_refresh_title()
	var tagline := get_node_or_null("Column/Tagline") as Label
	if tagline != null:
		tagline.text = Lang.l(tagline_text)
		tagline.add_theme_font_size_override("font_size", 18)
		tagline.add_theme_color_override("font_color", Color(0.82, 0.78, 0.68, 1.0))


## Кнопки по состоянию демо: «Продолжить» спит, пока демо не начато;
## рабочую кнопку прячет поле «Кнопка разработки». Видно и в редакторе.
func _refresh_buttons() -> void:
	if not is_inside_tree():
		return
	var resume := _button("ContinueButton")
	if resume != null:
		var last := _last_demo_level()
		var started := last != null or StoryState.script_index() > 0
		var hint := Lang.l("Демо ещё не начато: жми «Начать сначала»")
		if last != null:
			hint = Lang.l("Демо: продолжить с рубежа «%s»") % last.id
		elif started:
			hint = Lang.l("Демо: продолжить с места в сценарии")
		resume.disabled = not started
		resume.tooltip_text = hint
	var prologue := _button("PrologueButton")
	if prologue != null:
		prologue.disabled = prologue_scene.is_empty()
		prologue.tooltip_text = Lang.l("Видео-пролог: засада на лесной дороге") \
				if not prologue.disabled else Lang.l("Сцена пролога не назначена")
	var start := _button("StartButton")
	if start != null:
		start.disabled = scene_player_scene.is_empty()
		start.tooltip_text = Lang.l("Демо: играть с начала — дорога и деревня") \
				if not start.disabled else Lang.l("Плеер сцен не назначен")
	var dev := _button("DevMenuButton")
	if dev != null:
		dev.visible = show_dev_button


## Язык переключён: статические подписи переводит Lang, живые — этот пересбор.
func _on_language_changed() -> void:
	Lang.apply(self)
	_apply_look()
	_refresh_buttons()


## Обновляет надпись: буквы с бегущим золотым отливом.
func _refresh_title() -> void:
	var title := get_node_or_null("Column/Title") as RichTextLabel
	if title == null:
		return
	title.text = "[center]%s[/center]" % _title_markup()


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


## Название: буквы окрашены от светлого золота к тёмной бронзе, отлив бежит.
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


## «Продолжить»: плеер сцен открывается на месте из памяти демо; если память
## остановилась на пройденном демо-бое, берётся сцена сразу после него.
func _on_resume() -> void:
	var index := StoryState.script_index()
	var last := _last_demo_level()
	if last != null:
		var script := load("res://data/demo_script.tres") as DemoScript
		if script != null:
			var battle := script.battle_index(last.id)
			if battle >= 0 and index <= battle:
				index = maxi(0, script.index_after_battle(last.id))
	ScenePlayer.pending_index = index
	_open(scene_player_scene)


## «Пролог»: катсцена-видеоряд; в конце сцена сама вернёт в это меню.
func _on_prologue() -> void:
	_open(prologue_scene)


## «Карта Волков»: карта земли, на ней — места-дела; «Назад» вернёт в это меню.
func _on_map() -> void:
	RegionMap.return_scene = scene_file_path if not scene_file_path.is_empty() \
			else "res://demo_menu.tscn"
	_open(region_scene)


## «Начать сначала»: память демо стирается, сценарий играется с заставки.
func _on_start() -> void:
	if scene_player_scene.is_empty():
		return
	StoryState.reset()
	ScenePlayer.pending_index = 0
	_open(scene_player_scene)


## Последний уровень демо из памяти кампании: id начинается на «demo_».
func _last_demo_level() -> LevelData:
	var last := CampaignProgress.last_id()
	if last.is_empty() or not last.begins_with("demo_"):
		return null
	return _find_level(last)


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


func _quit() -> void:
	get_tree().quit()
