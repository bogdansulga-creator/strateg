@tool
class_name ScenePlayer
extends Control

## Плеер сцен демо: играет блоки data/demo_script.tres по порядку — заставку
## главы, эпилог, сцены и бои. Текст блока разбирается на шаги: реплики встают
## на плашку с именем, мысли — отдельными плашками без имени, развилки — рядом
## кнопок, служебные строки («Фон (Заказ для арта)», «Служебное:», «Ремарка…»)
## игроку не показываются. Слои видны автору: включите «Служебное» и
## «Авторское» в инспекторе, и рабочие строки встанут в текст серым.
##
## Место в сценарии пишется в память демо (StoryState): «Продолжить» вернёт
## сюда же. Выборы ставят флаги (похоронил коня, сытный ужин), монеты и
## предметы. Бои: кнопка «В бой» кладёт уровень в LevelData.pending; после
## победы EndScreen вернёт в плеер на следующий блок.
##
## В редакторе видно сразу: полем «Начальный блок» выберите сцену и правьте
## тексты в data/demo_script.tres — экран покажет её первым шагом.

## Ставрит место открытия: «Начать сначала» ставит 0, «Продолжить» и финал
## боя — номер блока. -1: плеер сам читает место из памяти демо. Живёт до _ready.
static var pending_index: int = -1

@export var script_data: DemoScript
@export_file("*.tres") var script_path: String = "res://data/demo_script.tres"
## С какого блока открыться (в игре главнее память демо и pending_index).
@export var start_index: int = 0:
	set(value):
		start_index = maxi(0, value)
		_editor_preview()
## Показывать служебные строки («Фон», «Служебное») — для правки сцен.
@export var show_service: bool = false:
	set(value):
		show_service = value
		_editor_preview()
## Показывать авторские строки («Ремарка игрока», «Ремарка геймдизайнера»).
@export var show_author: bool = false:
	set(value):
		show_author = value
		_editor_preview()
@export_file("*.tscn") var demo_menu_scene: String = "res://demo_menu.tscn"
@export_file("*.tscn") var battle_scene: String = "res://Main.tscn"
## Перед каждым боем открывать карту Волков: игрок сам ведёт героя к делу
## (клик по золотому гексу). Выключают тесты и замеры (17.12.2026).
@export var map_before_battles: bool = true
## Карта земли Волков: её открывает плеер перед каждым боем.
@export_file("*.tscn") var region_map_scene: String = "res://region_map.tscn"
## Куда ведёт «Назад» с карты-хаба: путь героя прерывается в меню демо.
@export_file("*.tscn") var map_back_scene: String = "res://demo_menu.tscn"
## Бои-обучения вне карты: мини-бой у коня играется прямо посреди сцены.
@export var map_skip_levels: PackedStringArray = ["demo_move_horse"]
## Катсцена пролога: её запускает строка «Видео: prologue_1» служебного слоя.
@export_file("*.tscn") var prologue_scene: String = "res://prologue_2d.tscn"
## Куда катсцена вернёт игрока: тот же плеер, он продолжит блок с места.
@export_file("*.tscn") var cutscene_return_scene: String = "res://scene_player.tscn"
## Писать место в сценарии в память демо. Выключают тесты и замеры.
@export var save_progress: bool = true
## Фон сцен по умолчанию: картина для блоков без своего фона.
## Пусто: тёмный зал, как было.
@export var background: Texture2D:
	set(value):
		background = value
		_apply_background()
## Заставка (шаги «title» и «chapter»): фон и герб — как в главном меню.
@export var title_background: Texture2D = preload("res://assets/generated/cover_3_secret.png")
## Герб заставки: тот же, что на экране меню.
@export var title_emblem: Texture2D = preload("res://assets/generated/emblem_strateg.png")
## Стиль диалога: 0 — портреты говорящих, 1 — фигуры в сцене, 2 — и то и другое.
@export_enum("Портреты", "Фигуры", "Портреты + фигуры") var dialogue_style: int = 0:
	set(value):
		dialogue_style = value
		_editor_preview()
## Фигуры собеседников: ключ — полное имя говорящего («Граф (Хальгар)»),
## значение — фигура (Texture2D). Пусто — у говорящего фигуры нет.
@export var actor_portraits: Dictionary = {}
## Фигуры, стоящие на сцене в блоке: {номер блока: [кто справа, кто слева рядом]}.
## Пусто — как раньше: на сцене только говорящий. Видно и правится в инспекторе.
@export var block_figures: Dictionary = {}:
	set(value):
		block_figures = value
		if is_inside_tree():
			_update_actors(_last_speaker)
## Плечо героя на переднем плане: в режиме фигур видно в диалоговых сценах.
@export var hero_shoulder: Texture2D = preload("res://assets/generated/hero_shoulder.png")
## Иконки вариантов выбора: ключ — слово из подписи кнопки («седло»), значение —
## картинка. Вариант без совпадения остаётся текстовым (правка 16.12).
@export var choice_icons: Dictionary = {}
## Фоны по блокам: индекс = номер блока сценария, null — общий фон.
## Пусто: работает реестр по умолчанию (DEFAULT_BLOCK_BACKGROUNDS).
@export var block_backgrounds: Array[Texture2D] = []:
	set(value):
		block_backgrounds = value
		_apply_background()
## Музыка по блокам (индекс = блок): тема сцены играет петлёй, пусто — тишина.
@export var block_music: Array[AudioStream] = []:
	set(value):
		block_music = value
		_apply_block_sound()
## Петли-атмосферы по блокам: лес, звон после боя и прочее; пусто — тишина.
@export var block_ambience: Array[AudioStream] = []:
	set(value):
		block_ambience = value
		_apply_block_sound()
## Громкость темы сцены и атмосферы, дБ. Атмосферы и акценты — на максимум.
@export var scene_music_db: float = -10.0
@export var scene_ambience_db: float = 0.0
## Портреты говорящих: «Роль (Имя)» → картинка. Пусто: реестр DEFAULT_PORTRAITS.
@export var portraits: Dictionary = {}:
	set(value):
		portraits = value
		if is_inside_tree():
			_apply_portrait(_name_label.text if _name_label != null else "")
## Плашка ранения: включается служебной строкой сценария с этим маркером (блок 2).
@export var wound_marker: String = "Легкое ранение"
@export var wound_title: String = "Легкое ранение":
	set(value):
		wound_title = value
		if is_inside_tree():
			_refresh_wound_notice()
@export var wound_value: String = "Здоровье: 75%":
	set(value):
		wound_value = value
		if is_inside_tree():
			_refresh_wound_notice()
@export var wound_notice_portrait: Texture2D:
	set(value):
		wound_notice_portrait = value
		if is_inside_tree():
			_refresh_wound_notice()
@export var wound_notice_tint: Color = Color(1.0, 0.84, 0.66):
	set(value):
		wound_notice_tint = value
		if is_inside_tree():
			_refresh_wound_notice()
## Ссылки финала демо: страница в Steam (список желаемого) и канал Telegram.
## Пусто — кнопка на финале спрятана: заглушка, в которую нельзя кликнуть, хуже
## её отсутствия (решение 23.12.2026). Со ссылкой кнопка живая и открывает её.
@export var steam_url: String = "":
	set(value):
		steam_url = value
		if is_inside_tree():
			_refresh_final_buttons()
@export var telegram_url: String = "":
	set(value):
		telegram_url = value
		if is_inside_tree():
			_refresh_final_buttons()

const THOUGHT_PREFIX := "[Мысли героя]"
const AUTHOR_TEXT_PREFIX := "[Текст от автора]"
const REMARK_PREFIX := "Ремарка"
const TEACH_MARKERS: Array[String] = ["Обучение:", "Туториал движения:"]
## Маркер видео-вставки: «Видео: prologue_1» — плеер уходит в катсцену.
const VIDEO_PREFIX := "Видео:"
## Катсцена пролога: статические поля части и возврата ставятся перед уходом.
const Prologue := preload("res://scripts/prologue_2d.gd")
const SERVICE_PREFIXES: Array[String] = [
	"Фон", "Звук/Музыка:", "Звук:", "Музыка:", "Визуал:", "Портреты:",
	"Звуковой акцент:", "Служебное:", "Триггер", "Экран затемняется", "экран",
	"Затемнение", "Кнопки:", "На поле:", "Первый бой:", "После боя"]
## Короткое имя говорящего -> полное (формат «Роль (Имя)», решение автора).
const FULL_NAMES: Dictionary = {
	"Ирма": "Дочка (Ирма)",
	"Хальгар": "Граф (Хальгар)",
	"Рейнальд": "Лис (Рейнальд)",
}
## Портреты говорящих («Роль (Имя)»): реестр, пока поле portraits пусто.
const DEFAULT_PORTRAITS := {
	"Дочка (Ирма)": "res://assets/generated/irma_1b.png",
	"Лис (Рейнальд)": "res://assets/generated/fox_reynald_1c.png",
	"Граф (Хальгар)": "res://assets/generated/count_khalgar_3.png",
	"Мужик-возница": "res://assets/generated/carrier_1a.png",
}
const END_TITLE := "Конец демо"
## Имя героя в репликах: у него нет портрета и нет фигуры — только плечо.
const HERO_NAME := "Ольгерд"
const STEAM_HINT := "Кнопка-заглушка: ссылка на страницу в Steam появится перед публикацией."
const TELEGRAM_HINT := "Ждём адрес канала от автора: подставим — и кнопка оживёт."

var _top_title: Label
var _pocket: Label
var _background: TextureRect
var _title_emblem: TextureRect
## Заставка сейчас одета в вид меню: фон сменён, герб виден.
var _title_look := false
var _note_label: Label
var _thought_mark: ColorRect
var _actor_right: TextureRect
var _actor_left: TextureRect
var _actor_mid: TextureRect
## Наклонный шрифт мыслей и ремарок: собирается один раз из шрифта темы.
var _italic_font: FontVariation
## Последний показанный собеседник: стоит в кадре, пока говорит герой.
var _last_actor: Texture2D
## Последний говорящий: поле фигур в редакторе перестраивает сцену по нему.
var _last_speaker: String = ""
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _plate: PanelContainer
var _name_box: Control
var _name_label: Label
var _portrait: TextureRect
var _portrait_frame: PanelContainer
var _wound_notice: PanelContainer
var _wound_title: Label
var _wound_value: Label
var _wound_portrait: TextureRect
var _text_label: Label
var _choices: VBoxContainer
var _next: Button
var _counter: Label
var _title_card: VBoxContainer
var _title_main: Label
var _title_sub: Label
var _title_button: Button
var _end_card: Control
var _end_logo: Label
## Итог демо на финале: монеты, выборы и вещи из памяти StoryState.
var _end_summary: Label

## Шаги текущего блока, номер шага и номер блока.
var _steps: Array[Dictionary] = []
var _step: int = -1
var _block: int = 0


func _ready() -> void:
	Lang.screen_ready(self)
	_collect()
	if not Engine.is_editor_hint() and _note_label != null:
		# подсказка макета «(ремарка)» живёт для вёрстки: в прогоне её место
		# занимает ремарка шага
		_note_label.text = ""
	_refresh_wound_notice()
	_style()
	_apply_background()
	if script_data == null:
		script_data = load(script_path) as DemoScript
	if Engine.is_editor_hint():
		_editor_preview()
		return
	var start := start_index
	if pending_index >= 0:
		start = pending_index
		pending_index = -1
	elif save_progress:
		start = maxi(start, StoryState.script_index())
	open_block(start)
	var sfx := get_node_or_null("Sfx") as Sfx
	if sfx != null:
		sfx.wire_ui(self)


func _collect() -> void:
	_top_title = get_node_or_null("Margin/Column/TopBar/PageTitle") as Label
	_pocket = get_node_or_null("Margin/Column/TopBar/Pocket") as Label
	_background = get_node_or_null("Background") as TextureRect
	_title_emblem = get_node_or_null("TitleEmblem") as TextureRect
	_music = get_node_or_null("Music") as AudioStreamPlayer
	_ambience = get_node_or_null("Ambience") as AudioStreamPlayer
	_plate = get_node_or_null("Margin/Column/Plate") as PanelContainer
	_name_box = get_node_or_null("Margin/Column/Plate/Rows/NameBox") as Control
	_name_label = get_node_or_null("Margin/Column/Plate/Rows/NameBox/Name") as Label
	_portrait = get_node_or_null("Margin/Column/PortraitFrame/Portrait") as TextureRect
	_portrait_frame = get_node_or_null("Margin/Column/PortraitFrame") as PanelContainer
	_wound_notice = get_node_or_null("WoundNotice") as PanelContainer
	_wound_title = get_node_or_null("WoundNotice/Rows/Texts/Title") as Label
	_wound_value = get_node_or_null("WoundNotice/Rows/Texts/Value") as Label
	_wound_portrait = get_node_or_null("WoundNotice/Rows/Image") as TextureRect
	# клик по фону листает сцену, как в диалогах; плашку ранения закрывает первым
	for path in ["Background", "Backdrop"]:
		var clickable := get_node_or_null(path) as Control
		if clickable != null and not clickable.gui_input.is_connected(_on_backdrop_input):
			clickable.gui_input.connect(_on_backdrop_input)
	_text_label = get_node_or_null("Margin/Column/Plate/Rows/TextRow/Text") as Label
	_note_label = get_node_or_null("Margin/Column/Plate/Rows/Note") as Label
	_thought_mark = get_node_or_null("Margin/Column/Plate/Rows/TextRow/Mark") as ColorRect
	_actor_right = get_node_or_null("ActorRight") as TextureRect
	_actor_left = get_node_or_null("ActorLeft") as TextureRect
	_actor_mid = get_node_or_null("ActorMid") as TextureRect
	_choices = get_node_or_null("Margin/Column/Stage/Choices") as VBoxContainer
	_next = get_node_or_null("Margin/Column/Plate/Rows/NavRow/NextButton") as Button
	_counter = get_node_or_null("Margin/Column/Plate/Rows/NavRow/Counter") as Label
	_title_card = get_node_or_null("Margin/Column/Stage/TitleCard") as VBoxContainer
	_title_main = get_node_or_null("Margin/Column/Stage/TitleCard/Main") as Label
	_title_sub = get_node_or_null("Margin/Column/Stage/TitleCard/Sub") as Label
	_title_button = get_node_or_null("Margin/Column/Stage/TitleCard/TitleButton") as Button
	_end_card = get_node_or_null("EndCard") as Control
	_end_logo = get_node_or_null("EndCard/Center/Rows/Logo") as Label
	_end_summary = get_node_or_null("EndCard/Center/Rows/Summary") as Label
	var steam := get_node_or_null("EndCard/Center/Rows/SteamButton") as Button
	if steam != null and not steam.pressed.is_connected(_on_steam_pressed):
		steam.pressed.connect(_on_steam_pressed)
	var telegram := get_node_or_null("EndCard/Center/Rows/TelegramButton") as Button
	if telegram != null and not telegram.pressed.is_connected(_on_telegram_pressed):
		telegram.pressed.connect(_on_telegram_pressed)
	if _next != null and not _next.pressed.is_connected(_on_next_pressed):
		_next.pressed.connect(_on_next_pressed)
	if _title_button != null and not _title_button.pressed.is_connected(_on_next_pressed):
		_title_button.pressed.connect(_on_next_pressed)
	var back := get_node_or_null("Margin/Column/TopBar/BackButton") as Button
	if back != null and not back.pressed.is_connected(_on_back_pressed):
		back.pressed.connect(_on_back_pressed)
	var restart := get_node_or_null("EndCard/Rows/RestartButton") as Button
	if restart != null and not restart.pressed.is_connected(_on_restart_pressed):
		restart.pressed.connect(_on_restart_pressed)
	var menu := get_node_or_null("EndCard/Rows/MenuButton") as Button
	if menu != null and not menu.pressed.is_connected(_on_back_pressed):
		menu.pressed.connect(_on_back_pressed)


## Реестр фонов по блокам, пока поле не заполнено: что уже нарисовано.
## Ключ — номер блока сценария; остальные блоки получат свои картины по мере
## генерации (реестр сцен — docs/scenes.md). Дорога — эталон стиля 13.12.
const DEFAULT_BLOCK_BACKGROUNDS := {
	1: "res://assets/generated/scene_epilogue_road_v2.png",
	2: "res://assets/generated/scene_epilogue_road_v2.png",
	3: "res://assets/generated/scene_forest_glow.png",
	4: "res://assets/generated/scene_battlefield.png",
	5: "res://assets/generated/scene_village_burning_v2.png",
	6: "res://assets/generated/scene_battlefield.png",
	7: "res://assets/generated/scene_burning_alley.png",
	8: "res://assets/generated/scene_night_square.png",
	9: "res://assets/generated/scene_tavern_v2.png",
	10: "res://assets/generated/scene_epilogue_road_v2.png",
	11: "res://assets/generated/scene_battlefield.png",
	12: "res://assets/generated/scene_after_skirmish.png",
	13: "res://assets/generated/scene_burning_valley.png",
}

## Реестр музыки и атмосфер по блокам, пока поля не заполнены (как у фона).
const DEFAULT_BLOCK_MUSIC := {
	1: "res://assets/generated/music/epilogue_road.mp3",
	5: "res://assets/generated/music/graf_theme.mp3",
	8: "res://assets/generated/music/lis_theme.mp3",
	9: "res://assets/generated/music/tavern_lute.mp3",
	10: "res://assets/generated/music/road_morning.mp3",
	12: "res://assets/generated/music/dread_rising.mp3",
	13: "res://assets/generated/music/dread_rising.mp3",
	14: "res://FinalMusicPackFolder/AncientHalls.wav",
}
const DEFAULT_BLOCK_AMBIENCE := {
	1: "res://assets/generated/audio/amb_forest_v3.mp3",
	2: "res://assets/generated/audio/amb_wounded.mp3",
	3: "res://assets/generated/audio/amb_approach_battle.mp3",
	5: "res://assets/generated/audio/amb_village_burning2.mp3",
	7: "res://assets/generated/audio/amb_battle_fading.mp3",
	9: "res://assets/generated/audio/amb_tavern_v2.mp3",
	10: "res://assets/generated/audio/amb_cart_v2.mp3",
	12: "res://assets/generated/audio/amb_aftermath_v2.mp3",
	13: "res://assets/generated/audio/amb_fire_v2.mp3",
}
## Звуковые акценты: ключ — слова служебной строки сценария, значение — файл.
const SOUND_CUES := {
	"щелчок арбалета": "res://assets/generated/audio/sfx_crossbow_click.mp3",
	"свист": "res://addons/soundza_game_sfx_starter/whooshes_swings/fast_metal_whoosh.wav",
	"ржание": "res://assets/generated/audio/sfx_horse_scream_v2.mp3",
	"лязг": "res://assets/generated/audio/sfx_sword_clash.mp3",
	"дальний бой": "res://assets/generated/audio/sfx_distant_battle.mp3",
}
## Пауза между акцентами одной строки, секунды: щелчок, свист, ржание — по очереди.
const CUE_STEP_DELAY := 0.8


## Картина для блока: своя из поля, иначе реестр по умолчанию; null — общий фон.
func _background_for(block: int) -> Texture2D:
	if not block_backgrounds.is_empty():
		if block >= 0 and block < block_backgrounds.size():
			return block_backgrounds[block]
		return null
	var path := String(DEFAULT_BLOCK_BACKGROUNDS.get(block, ""))
	if path.is_empty():
		return null
	return load(path) as Texture2D


## Фон сцены: картина блока, иначе общая; текстура узла — последняя опора.
func _apply_background() -> void:
	if _background == null:
		return
	var picture := _background_for(_block)
	if picture == null:
		picture = background
	if picture != null:
		_background.texture = picture
	_background.visible = _background.texture != null


## Тема блока: своя из поля, иначе реестр; пусто — тишина.
func _music_for(block: int) -> String:
	if not block_music.is_empty():
		if block >= 0 and block < block_music.size() and block_music[block] != null:
			return (block_music[block] as AudioStream).resource_path
		return ""
	return String(DEFAULT_BLOCK_MUSIC.get(block, ""))


## Петля-атмосфера блока: своя из поля, иначе реестр; пусто — тишина.
func _ambience_for(block: int) -> String:
	if not block_ambience.is_empty():
		if block >= 0 and block < block_ambience.size() and block_ambience[block] != null:
			return (block_ambience[block] as AudioStream).resource_path
		return ""
	return String(DEFAULT_BLOCK_AMBIENCE.get(block, ""))


## Портрет говорящего: ресурс из поля сцены, иначе файл из реестра. Null — нет.
func _portrait_for(speaker: String) -> Texture2D:
	if speaker.is_empty():
		return null
	if not portraits.is_empty():
		var from_scene: Variant = portraits.get(speaker, null)
		if from_scene is Texture2D:
			return from_scene
		if from_scene is String and not (from_scene as String).is_empty():
			return load(from_scene as String)
		return null
	if DEFAULT_PORTRAITS.has(speaker):
		var path: String = DEFAULT_PORTRAITS[speaker]
		return load(path)
	return null


## Портрет говорящего над плашкой: скрыт, когда говорит герой, автор или экран.
func _apply_portrait(speaker: String) -> void:
	# в режиме «Фигуры» портрет не показывается: говорит фигура в сцене
	if dialogue_style == 1:
		speaker = ""
	if _portrait == null:
		return
	var texture := _portrait_for(speaker)
	_portrait.texture = texture
	_portrait.visible = texture != null
	if _portrait_frame != null:
		_portrait_frame.visible = _portrait.visible


## Служебная строка про ранение (блок 2: «Визуал: … красная плашка …»)?
func _mentions_wound(text: String) -> bool:
	if wound_marker.is_empty():
		return false
	return text.to_lower().contains(wound_marker.to_lower())


## Плашка ранения: показывает или убирает уведомление поверх кадра.
func _set_wound_notice(on: bool) -> void:
	if _wound_notice != null:
		_wound_notice.visible = on


## Наливает плашку ранения текстом, портретом героя и красной пеленой.
func _refresh_wound_notice() -> void:
	if _wound_title != null:
		_wound_title.text = Lang.l(wound_title)
	if _wound_value != null:
		_wound_value.text = Lang.l(wound_value)
	if _wound_portrait != null:
		_wound_portrait.texture = wound_notice_portrait
		_wound_portrait.modulate = wound_notice_tint


## Поток для сцен: грузит файл и включает петлю (MP3/WAV). Null — не загрузился.
func _scene_stream(path: String) -> AudioStream:
	var stream: AudioStream = load(path)
	if stream == null:
		return null
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		var bytes := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = floori(float(wav.data.size()) / float(bytes * channels))
	return stream


## Звук сцены: тема и атмосфера блока. В редакторе и безголовых прогонах — тишина.
func _apply_block_sound() -> void:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	if _music != null:
		var track := _music_for(_block)
		if track.is_empty():
			_music.stop()
			_music.stream = null
		else:
			var music_stream := _scene_stream(track)
			if music_stream != null and _music.stream != music_stream:
				_music.stream = music_stream
				_music.volume_db = scene_music_db
				_music.play()
			elif music_stream == null:
				push_warning("[звук] музыка не загрузилась: " + track)
	if _ambience != null:
		var ambience_path := _ambience_for(_block)
		if ambience_path.is_empty():
			_ambience.stop()
			_ambience.stream = null
		else:
			var ambience_stream := _scene_stream(ambience_path)
			if ambience_stream != null and _ambience.stream != ambience_stream:
				_ambience.stream = ambience_stream
				_ambience.volume_db = scene_ambience_db
				_ambience.play()
			elif ambience_stream == null:
				push_warning("[звук] атмосфера не загрузилась: " + ambience_path)


## Пути звуковых акцентов из служебной строки сценария, по порядку появления.
## Чистая функция — её проверяют тесты.
static func sound_cue_paths(text: String) -> PackedStringArray:
	var low := text.to_lower()
	var found: Array = []
	for key in SOUND_CUES:
		var pos := low.find(String(key))
		if pos >= 0:
			found.append([pos, String(SOUND_CUES[key])])
	for i in found.size():
		for j in range(i + 1, found.size()):
			if found[j][0] < found[i][0]:
				var swap: Array = found[i]
				found[i] = found[j]
				found[j] = swap
	var paths := PackedStringArray()
	for pair in found:
		paths.append(String(pair[1]))
	return paths


## Играет акценты, зашитые в служебную строку («Звуковой акцент: …»):
## несколько — по очереди, с шагом CUE_STEP_DELAY.
func _play_sound_cues(text: String) -> void:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	if not is_inside_tree():
		return
	var sfx := get_node_or_null("Sfx") as Sfx
	if sfx == null:
		return
	var paths := sound_cue_paths(text)
	for i in paths.size():
		var cue: String = paths[i]
		if i == 0:
			sfx.play_once(cue, 0.0)
		else:
			var timer := get_tree().create_timer(CUE_STEP_DELAY * float(i))
			timer.timeout.connect(sfx.play_once.bind(cue, 0.0))


## Холодный перелив утверждённого стиля сцен (эталон `scene_epilogue_road_v2`):
## тёмно-синий, тёмный изумруд, тёмно-серый — тихий, как туман над лесом.
const DUSK_BLUE := Color(0.1, 0.15, 0.23, 1.0)
const DUSK_EMERALD := Color(0.09, 0.18, 0.16, 1.0)
const DUSK_GREY := Color(0.13, 0.14, 0.16, 1.0)

## Фигуры диалога: говорит — светится, слушает — притушен.
const ACTOR_BRIGHT := Color(0.87, 0.94, 0.95)
const ACTOR_DIM := Color(0.5, 0.56, 0.61)


## Плашка и кнопка холодного перелива: тёмный градиент по лёгкой диагонали.
## `brightness` больше единицы — подсветка; углы прямые, тон мягкий.
func _dusk_box(alpha: float, brightness: float = 1.0,
		margin_h: float = 18.0, margin_v: float = 12.0) -> StyleBoxTexture:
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
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Кнопка плеера в холодном переливе: светлый текст, ярче под мышкой.
## Общий стиль «пергамент и золото» остаётся бою, деревне и меню.
func _style_dusk_button(button: Button, font_size: int = 0) -> void:
	if button == null:
		return
	button.add_theme_stylebox_override("normal", _dusk_box(0.88, 1.0, 14.0, 8.0))
	button.add_theme_stylebox_override("hover", _dusk_box(0.88, 1.5, 14.0, 8.0))
	button.add_theme_stylebox_override("pressed", _dusk_box(0.88, 1.25, 14.0, 8.0))
	button.add_theme_stylebox_override("focus", _dusk_box(0.88, 1.0, 14.0, 8.0))
	button.add_theme_color_override("font_color", UiStyle.PARCH)
	button.add_theme_color_override("font_hover_color", UiStyle.PARCH_BRIGHT)
	button.add_theme_color_override("font_pressed_color", UiStyle.PARCH_BRIGHT)
	button.add_theme_color_override("font_focus_color", UiStyle.PARCH)
	if font_size > 0:
		button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_NONE


## Стиль сцен: холодный тёмный — плашка и кнопки переливом, текст светлый.
func _style() -> void:
	if _top_title != null:
		_top_title.add_theme_font_size_override("font_size", 22)
		_top_title.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
	if _pocket != null:
		_pocket.add_theme_font_size_override("font_size", 15)
		_pocket.add_theme_color_override("font_color", UiStyle.PARCH)
	if _title_emblem != null and title_emblem != null:
		_title_emblem.texture = title_emblem
	if _note_label != null:
		_note_label.add_theme_font_size_override("font_size", 15)
		_note_label.add_theme_color_override("font_color", Color(0.62, 0.66, 0.63, 1.0))
	if _plate != null:
		_plate.add_theme_stylebox_override("panel", _dusk_box(0.92, 1.0, 18.0, 14.0))
	if _name_label != null:
		_name_label.add_theme_font_size_override("font_size", 18)
		_name_label.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
	if _text_label != null:
		_text_label.add_theme_font_size_override("font_size", 18)
		_text_label.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
		_text_label.add_theme_constant_override("line_spacing", 8)
	if _counter != null:
		_counter.add_theme_font_size_override("font_size", 14)
		_counter.add_theme_color_override("font_color", UiStyle.PARCH)
	if _title_main != null:
		_title_main.add_theme_font_size_override("font_size", 72)
		_title_main.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
	if _title_sub != null:
		_title_sub.add_theme_font_size_override("font_size", 24)
		_title_sub.add_theme_color_override("font_color", UiStyle.PARCH)
	if _title_button != null:
		_style_dusk_button(_title_button, 22)
	if _next != null:
		_style_dusk_button(_next)
	_style_dusk_button(get_node_or_null("Margin/Column/TopBar/BackButton") as Button)
	_style_dusk_button(get_node_or_null("Margin/Column/TopBar/LangButton") as Button)
	for node_name in ["EndCard/Center/Rows/RestartButton", "EndCard/Center/Rows/MenuButton",
			"EndCard/Center/Rows/SteamButton", "EndCard/Center/Rows/TelegramButton"]:
		var button := get_node_or_null(node_name) as Button
		if button != null:
			UiStyle.style_button(button)
			button.focus_mode = Control.FOCUS_NONE
	if _end_card != null:
		var logo := get_node_or_null("EndCard/Center/Rows/Logo") as Label
		if logo != null:
			logo.add_theme_font_size_override("font_size", 64)
			logo.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
		var text := get_node_or_null("EndCard/Center/Rows/Text") as Label
		if text != null:
			text.add_theme_font_size_override("font_size", 17)
			text.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
		var steam := get_node_or_null("EndCard/Center/Rows/SteamButton") as Button
		if steam != null:
			steam.tooltip_text = Lang.l(STEAM_HINT)
		var telegram := get_node_or_null("EndCard/Center/Rows/TelegramButton") as Button
		if telegram != null:
			telegram.tooltip_text = Lang.l(TELEGRAM_HINT)
		_refresh_final_buttons()
		if _end_summary != null:
			_end_summary.add_theme_font_size_override("font_size", 16)
			_end_summary.add_theme_color_override("font_color", UiStyle.PARCH)

## Сценарий: назначенный полем или из файла.
func data() -> DemoScript:
	if script_data == null:
		script_data = load(script_path) as DemoScript
	return script_data


## Сколько блоков в сценарии.
func block_count() -> int:
	var loaded := data()
	return 0 if loaded == null else loaded.count()


## Номер открытого блока.
func current_block() -> int:
	return _block


## Номер показанного шага: -1 до первого.
func current_step() -> int:
	return _step


## Текст плашки сейчас (пусто: плашка спрятана).
func plate_text() -> String:
	if _plate == null or not _plate.visible or _text_label == null:
		return ""
	return _text_label.text


## Имя на плашке сейчас.
func plate_speaker() -> String:
	if _name_box == null or not _name_box.visible or _name_label == null:
		return ""
	return _name_label.text


## Идёт ли сейчас выбор: на экране кнопки вариантов.
func is_choice() -> bool:
	return _choices != null and _choices.visible and _choices.get_child_count() > 0


## Подписи кнопок выбора по порядку.
func choice_labels() -> Array[String]:
	var labels: Array[String] = []
	if _choices == null:
		return labels
	for child in _choices.get_children():
		var button := child as Button
		if button != null:
			labels.append(button.text)
	return labels


## Открывает блок номером index: собирает шаги и показывает первый.
func open_block(index: int) -> void:
	var loaded := data()
	if loaded == null or loaded.count() == 0:
		return
	_block = clampi(index, 0, loaded.count() - 1)
	_steps = parse_block(loaded, _block)
	_step = -1
	_last_actor = null
	if save_progress and not Engine.is_editor_hint():
		# «Продолжить» после боя или катсцены: блок идёт с шага после них —
		# но только когда память указывает на этот же блок. Место из чужого
		# блока не переносится: блок начинается с нуля (16.12.2026).
		if StoryState.script_index() == _block:
			_step = StoryState.script_step()
		StoryState.set_script_index(_block)
		StoryState.set_script_step(-1)
	_apply_background()
	_apply_block_sound()
	_apply_portrait("")
	_set_wound_notice(false)
	_refresh_head()
	_advance()


## Клик по игровому полю или кнопке «Дальше».
func next() -> void:
	# плашка ранения закрывается первым кликом/пробелом и сцену не листает
	if _dismiss_wound():
		return
	if _step >= 0 and _step < _steps.size():
		var step: Dictionary = _steps[_step]
		if String(step.get("type", "")) == "battle":
			_start_battle(step)
			return
	_advance()
## Игрок выбрал вариант номером index.
func pick_option(index: int) -> void:
	if Engine.is_editor_hint():
		return
	if _step < 0 or _step >= _steps.size():
		return
	var step: Dictionary = _steps[_step]
	if String(step.get("type", "")) != "choice":
		return
	var options: Array = step.get("options", [])
	if index < 0 or index >= options.size():
		return
	var option: Dictionary = options[index]
	_apply_effects(option.get("effects", {}))
	var branch: Array = (option.get("steps", []) as Array).duplicate()
	var rest := _steps.slice(_step + 1)
	_steps = _steps.slice(0, _step + 1)
	for s in branch:
		_steps.append(s)
	if bool(step.get("both", false)):
		# «спросить оба»: заданный вопрос вычёркивается, развилка возвращается
		# с оставшимися — обе ветки играются подряд (просьба автора).
		var remaining: Array = []
		for i in options.size():
			if i != index:
				remaining.append(options[i])
		if not remaining.is_empty():
			var again: Dictionary = step.duplicate(true)
			again["options"] = remaining
			_steps.append(again)
	for s in rest:
		_steps.append(s)
	_advance()


## Следующий шаг: пустые и условные (по флагу) пропускаются, конец блока ведёт
## к следующему блоку сценария.
func _advance() -> void:
	var guard := 0
	while true:
		guard += 1
		if guard > 2000:
			return
		_step += 1
		if _step >= _steps.size():
			_open_following()
			return
		var step: Dictionary = _steps[_step]
		var kind := String(step.get("type", ""))
		if kind == "service":
			var service_text := String(step.get("text", ""))
			_play_sound_cues(service_text)
			if _mentions_wound(service_text):
				_set_wound_notice(true)
			if not show_service:
				continue
		if kind == "author" and not show_author:
			continue
		var flag := String(step.get("if_flag", ""))
		if not flag.is_empty() and not StoryState.has_flag(flag):
			continue
		_show_step(step)
		return


## Блок доигран: открываем следующий. Последний блок — экран конца.
func _open_following() -> void:
	var loaded := data()
	if loaded != null and _block + 1 < loaded.count():
		open_block(_block + 1)
		return
	_show_end()


## Показывает шаг по его виду.
func _show_step(step: Dictionary) -> void:
	if _title_look:
		_show_title_look(false)
	match String(step.get("type", "say")):
		"choice":
			_show_choice(step)
		"battle":
			if _battle_opens_map(String(step.get("level_id", ""))):
				# карта-хаб: дело на карте начнёт бой само
				_start_battle(step)
				return
			_show_battle(step)
		"cutscene":
			_start_cutscene(step)
		"title":
			_show_title("Strateg", String(step.get("subtitle", "")), "Дальше")
		"chapter":
			_show_title("Strateg", String(step.get("title", "")), "Начать")
		"end":
			_show_end()
		_:
			_show_say(step)


## Реплика, мысль или авторская строка на плашке.
func _show_say(step: Dictionary) -> void:
	_clear_choices()
	_hide_card()
	if _plate != null:
		_plate.visible = true
	var kind := String(step.get("type", "say"))
	var speaker := String(step.get("speaker", ""))
	if _name_box != null:
		_name_box.visible = not speaker.is_empty()
	if _name_label != null:
		_name_label.text = Lang.l(speaker)
	_apply_portrait(speaker)
	_update_actors(speaker)
	if _italic_font == null and _text_label != null:
		_italic_font = FontVariation.new()
		_italic_font.base_font = _text_label.get_theme_font("font")
		_italic_font.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.28, 1.0), Vector2())
	var note := ""
	var body := String(step.get("text", ""))
	if kind == "say":
		note = _take_note(body)
		if not note.is_empty():
			body = body.substr(note.length()).strip_edges()
	if _note_label != null:
		_note_label.visible = not note.is_empty()
		_note_label.text = Lang.l(note)
		if not note.is_empty() and _italic_font != null:
			_note_label.add_theme_font_override("font", _italic_font)
	var slanted := kind == "narr"
	if _thought_mark != null:
		_thought_mark.visible = kind == "thought"
	if _text_label != null:
		_text_label.text = Lang.l(body)
		var ink := UiStyle.PARCH_BRIGHT
		if kind == "thought":
			ink = Color(0.7, 0.74, 0.72, 1.0)
		elif kind == "narr":
			ink = UiStyle.PARCH
		elif kind == "service":
			ink = Color(0.72, 0.71, 0.66, 1.0)
		elif kind == "author":
			ink = Color(0.7, 0.78, 0.73, 1.0)
		_text_label.add_theme_color_override("font_color", ink)
		if slanted and _italic_font != null:
			_text_label.add_theme_font_override("font", _italic_font)
		else:
			_text_label.remove_theme_font_override("font")
	if _next != null:
		_next.visible = true
		_next.text = Lang.l("Дальше")


## Ремарка в начале реплики: «(вытирает лицо) …» → «(вытирает лицо)»; иначе пусто.
## Словами ремарку не трогаем — она уходит отдельной тусклой курсивной строкой.
static func _take_note(text: String) -> String:
	if not text.begins_with("("):
		return ""
	var close := text.find(")")
	if close <= 0:
		return ""
	return text.substr(0, close + 1)


## Реестр фигур по блокам, пока поле не заполнено: «Знакомство с Лисом» — Граф
## справа, Лис слева рядом (просьба автора). Правится в инспекторе полем.
const DEFAULT_BLOCK_FIGURES := {
	8: ["Граф (Хальгар)", "Лис (Рейнальд)"],
}


## Фигуры сцены из поля `block_figures`: имена стоящих. Пусто — реестр по
## умолчанию; пуст и он — один говорящий, как раньше.
func _figures_for(block: int) -> PackedStringArray:
	var cast := PackedStringArray()
	var raw: Variant = null
	if block_figures.has(block):
		raw = block_figures[block]
	elif DEFAULT_BLOCK_FIGURES.has(block):
		raw = DEFAULT_BLOCK_FIGURES[block]
	if raw is PackedStringArray:
		cast = raw
	elif raw is Array:
		for one in raw:
			cast.append(String(one))
	return cast


## Фигуры диалога (16.12): справа стоит тот, кто говорит (actor_portraits по
## имени), слева — плечо героя. Говорящий чуть подсвечен, слушающий приглушён.
## Фигуры всегда мягко тонированы в сине-зелень: яркие картинки выбивались бы
## из тёмной живописи фонов (просьба автора).
## Правка автора: блок со списком в `block_figures` держит ДВУХ собеседников
## сразу — справа и рядом слева; горит тот, чья реплика, второй притушен.
func _update_actors(speaker: String) -> void:
	_last_speaker = speaker
	var cast := _figures_for(_block)
	var cast_on := dialogue_style != 0 and cast.size() >= 2 \
			and actor_portraits.has(cast[0]) and actor_portraits.has(cast[1])
	if _actor_mid != null:
		_actor_mid.visible = cast_on
		if cast_on:
			_actor_mid.texture = actor_portraits[cast[1]]
			_actor_mid.modulate = ACTOR_BRIGHT if speaker == cast[1] else ACTOR_DIM
	var figure: Texture2D = null
	if cast_on:
		figure = actor_portraits[cast[0]]
		_last_actor = figure
		if _actor_right != null:
			_actor_right.visible = true
			_actor_right.texture = figure
			_actor_right.modulate = ACTOR_BRIGHT if speaker == cast[0] else ACTOR_DIM
	else:
		if actor_portraits.has(speaker):
			figure = actor_portraits[speaker]
			_last_actor = figure
		elif _last_actor != null:
			figure = _last_actor
		var figures_on := dialogue_style != 0 and figure != null
		if _actor_right != null:
			_actor_right.visible = figures_on
			if figures_on:
				_actor_right.texture = figure
				_actor_right.modulate = ACTOR_BRIGHT \
						if not speaker.is_empty() and speaker != HERO_NAME else ACTOR_DIM
	if _actor_left != null:
		_actor_left.visible = dialogue_style != 0 and hero_shoulder != null
		if _actor_left.visible:
			_actor_left.texture = hero_shoulder
			_actor_left.modulate = Color(1.0, 1.0, 1.0) \
					if speaker.is_empty() or speaker == HERO_NAME else Color(0.72, 0.74, 0.78)


## Прячет фигуры диалога: титры, бой, финал и катсцены играют без них.
func _hide_actors() -> void:
	if _actor_right != null:
		_actor_right.visible = false
	if _actor_left != null:
		_actor_left.visible = false
	if _actor_mid != null:
		_actor_mid.visible = false


## Выбор: кнопки вариантов слева, «Дальше» молчит до выбора.
func _show_choice(step: Dictionary) -> void:
	if _plate != null:
		_plate.visible = false
	_hide_card()
	_clear_choices()
	if _choices == null:
		return
	var options: Array = step.get("options", [])
	for i in options.size():
		var option: Dictionary = options[i]
		var button := Button.new()
		button.name = "Option_%d" % (i + 1)
		# иконка ищется по русской подписи: словарь иконок живёт в русских
		# ключах, а на кнопке стоит переведённый текст
		var label := String(option.get("label", "…"))
		button.text = Lang.l(label)
		for key in choice_icons:
			if label.to_lower().contains(String(key).to_lower()):
				button.icon = choice_icons[key] as Texture2D
				button.add_theme_constant_override("icon_max_width", 52)
				button.add_theme_constant_override("h_separation", 12)
				# картинки нарисованы в тёмных тонах: чуть пересвечиваем на кнопке
				button.add_theme_color_override("icon_normal_color", Color(1.3, 1.25, 1.15))
				button.add_theme_color_override("icon_hover_color", Color(1.45, 1.4, 1.3))
				break
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(0.0, 44.0)
		button.pressed.connect(pick_option.bind(i))
		_style_dusk_button(button, 17)
		_choices.add_child(button)
	_choices.visible = true
	if _next != null:
		_next.visible = false


## Карточка боя: заголовок, цель и кнопка «В бой».
func _show_battle(step: Dictionary) -> void:
	_hide_actors()
	_clear_choices()
	_hide_card()
	_apply_portrait("")
	if _plate != null:
		_plate.visible = true
	if _name_box != null:
		_name_box.visible = true
	if _name_label != null:
		_name_label.text = Lang.l("Бой")
	var level_id := String(step.get("level_id", ""))
	var level := _find_level(level_id)
	var lines: Array[String] = []
	var title := String(step.get("title", ""))
	if not title.is_empty():
		lines.append(Lang.l(title))
	if level != null:
		if not level.objective.is_empty():
			lines.append(Lang.l(level.objective))
		if not level.hint.is_empty():
			lines.append(Lang.l(level.hint))
	else:
		lines.append(Lang.l("Бой ещё не собран — можно идти дальше."))
	if _text_label != null:
		_text_label.text = "\n".join(lines)
		# карточка боя — на тёмной плашке: чернила на ней не читались, светлый
		# пергамент пришёл им на смену (просьба автора по скриншоту)
		_text_label.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)
	if _note_label != null:
		# у карточки боя ремарки нет: гасим строку и подсказку макета
		_note_label.visible = false
		_note_label.text = ""
	if _next != null:
		_next.visible = true
		_next.text = Lang.l("В бой") if level != null else Lang.l("Дальше")


## Заставка надевается как главное меню: фон «Тайный слой» и герб; шаг вперёд
## снимает вид и возвращает фон блока (решение автора 16.12).
func _show_title_look(on: bool) -> void:
	_title_look = on
	if _title_emblem != null:
		_title_emblem.visible = on
		if on and _title_emblem.texture == null:
			_title_emblem.texture = title_emblem
	if on:
		if _background != null and title_background != null:
			_background.texture = title_background
			_background.visible = true
	else:
		_apply_background()


## Заставка: фон и крупное золотое имя игры; кнопка «Начать» стоит в центре
## прямо под подписью главы, нижней плашки на заставке нет (просьба автора).
func _show_title(main: String, sub: String, button_text: String) -> void:
	_hide_actors()
	_clear_choices()
	if _plate != null:
		_plate.visible = false
	if _name_box != null:
		_name_box.visible = false
	_apply_portrait("")
	_set_wound_notice(false)
	if _text_label != null:
		_text_label.text = ""
	if _end_card != null:
		_end_card.visible = false
	if _title_card != null:
		_title_card.visible = true
	if _title_main != null:
		_title_main.text = main
	if _title_sub != null:
		_title_sub.text = Lang.l(sub)
	if _title_button != null:
		_title_button.visible = true
		_title_button.text = Lang.l(button_text)
	if _next != null:
		_next.visible = true
		_next.text = Lang.l(button_text)
	_show_title_look(true)


## Экран «Конец демо»: логотип, благодарность и кнопки.
func _show_end() -> void:
	_hide_actors()
	_clear_choices()
	_apply_portrait("")
	_set_wound_notice(false)
	if _plate != null:
		_plate.visible = false
	if _title_card != null:
		_title_card.visible = false
	if _end_card != null:
		_end_card.visible = true
	if _counter != null:
		_counter.text = ""
	if _next != null:
		_next.visible = false
	if _end_summary != null:
		_end_summary.text = _demo_summary_text()
	if _end_logo != null:
		_play_logo_rise(_end_logo)


## Кнопки финала: без ссылок прячутся — на последнем экране демо кликать в
## пустоту хуже всего. Со ссылкой кнопка живая и открывает страницу.
func _refresh_final_buttons() -> void:
	var steam := get_node_or_null("EndCard/Center/Rows/SteamButton") as Button
	if steam != null:
		steam.visible = not steam_url.is_empty()
		steam.disabled = steam_url.is_empty()
		if not steam_url.is_empty():
			steam.tooltip_text = Lang.l("Открыть страницу игры в Steam: добавь её в список желаемого.")
	var telegram := get_node_or_null("EndCard/Center/Rows/TelegramButton") as Button
	if telegram != null:
		telegram.visible = not telegram_url.is_empty()
		telegram.disabled = telegram_url.is_empty()
		if not telegram_url.is_empty():
			telegram.tooltip_text = Lang.l("Открыть канал игры в Telegram.")


func _on_steam_pressed() -> void:
	if not steam_url.is_empty():
		OS.shell_open(steam_url)


func _on_telegram_pressed() -> void:
	if not telegram_url.is_empty():
		OS.shell_open(telegram_url)


## Итог демо: что игрок унёс из истории. Собирается из памяти StoryState —
## выборы и кошель видны на финале, а не только в бою.
func _demo_summary_text() -> String:
	var parts: Array[String] = []
	parts.append(Lang.l("Монет в кошеле: %d.") % StoryState.coins())
	if StoryState.has_flag(StoryState.HORSE_BURIED):
		parts.append(Lang.l("Тайфун похоронен с честью."))
	var items := StoryState.items()
	if not items.is_empty():
		var names: Array[String] = []
		for item in items:
			names.append(Lang.l(String(item)))
		parts.append(Lang.l("С собой из демо: %s.") % ", ".join(names))
	return " ".join(parts)


## Логотип на финале: стартует прозрачным и всплывает на 12 px за 1.5 с —
## финал встречает игрока, а не появляется мгновенной надписью (правка 16.12).
func _play_logo_rise(logo: Label) -> void:
	logo.modulate.a = 0.0
	if Engine.is_editor_hint() or not is_inside_tree():
		logo.modulate.a = 1.0
		return
	# два кадра ждём раскладку: узел только что стал видимым
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(logo):
		return
	var home := logo.position
	logo.position = home + Vector2(0.0, 12.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(logo, "modulate:a", 1.0, 1.5)
	tween.tween_property(logo, "position", home, 1.5) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _hide_card() -> void:
	if _title_card != null:
		_title_card.visible = false
	if _end_card != null:
		_end_card.visible = false


func _clear_choices() -> void:
	if _choices == null:
		return
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_choices.visible = false


## Заголовок, счётчик и копилка в верхней строке.
func _refresh_head() -> void:
	var loaded := data()
	if _counter != null and loaded != null:
		_counter.text = Lang.l("Блок %d из %d") % [_block + 1, loaded.count()]
	if _top_title != null and loaded != null:
		_top_title.text = Lang.l("Демо: %s") % Lang.l(loaded.title_at(_block))
	_refresh_pocket()


## Копилка: монеты и предметы из памяти демо. В редакторе не шумит.
func _refresh_pocket() -> void:
	if _pocket == null:
		return
	if Engine.is_editor_hint():
		_pocket.text = ""
		return
	var parts: Array[String] = []
	var coins := StoryState.coins()
	parts.append(Lang.l("%d монет") % coins)
	for item in StoryState.items():
		parts.append(Lang.l(String(item)))
	if StoryState.has_flag(StoryState.HORSE_BURIED):
		parts.append(Lang.l("конь похоронен"))
	_pocket.text = Lang.l("Копилка: ") + ", ".join(parts)


## Выборы: монеты, предметы и флаги в памяти демо.
func _apply_effects(effects: Dictionary) -> void:
	if Engine.is_editor_hint():
		return
	var coins := int(effects.get("coins", 0))
	if coins != 0:
		StoryState.add_coins(coins)
	for item in effects.get("items", []):
		StoryState.add_item(String(item))
	for flag in effects.get("flags", []):
		StoryState.set_flag(String(flag))
	_refresh_pocket()


## «В бой»: уровень кладётся в LevelData.pending, память демо держит место
## сразу после боя. Перед боем открывается карта Волков: дело на ней кликает
## сам игрок (17.12.2026), а после победы плеер продолжит диалоги блока.
func _start_battle(step: Dictionary) -> void:
	var level := _find_level(String(step.get("level_id", "")))
	if level == null or Engine.is_editor_hint():
		_advance()
		return
	LevelData.pending = level
	if save_progress:
		_remember_spot_after(_step)
	if _battle_opens_map(level.id):
		# карта-хаб: бой начнёт само дело, кликнутое на карте
		RegionMap.required_level = level.resource_path
		RegionMap.return_scene = map_back_scene
		_change_scene(region_map_scene)
		return
	_change_scene(battle_scene)


## Бой, что начинается с карты Волков: игрок сам кликает дело. Мини-бои
## обучения играются на месте, без дороги по карте.
func _battle_opens_map(level_id: String) -> bool:
	var level := _find_level(level_id)
	if level == null:
		return false
	return map_before_battles and not map_skip_levels.has(level.id)


## Смена сцены через кадр: безопасна и из _ready, и из обработчика шага —
## узел не занят добавлением детей в момент вызова.
func _change_scene(path: String) -> void:
	get_tree().call_deferred("change_scene_to_file", path)


## Запоминает место возврата из боя или катсцены: не последний шаг — игрок
## продолжит этот же блок с шага после него; последний — следующий блок.
## Так мини-бой посреди сцены не съедает её продолжение (16.12.2026).
func _remember_spot_after(step_index: int) -> void:
	if step_index + 1 < _steps.size():
		StoryState.set_script_index(_block)
		StoryState.set_script_step(step_index)
		return
	StoryState.set_script_index(_block + 1)
	StoryState.set_script_step(-1)


## «Видео: prologue_1»: уводит в катсцену пролога и возвращает в плеер на то
## же место блока. Часть и путь возврата ждут катсцену в статических полях.
func _start_cutscene(step: Dictionary) -> void:
	_hide_actors()
	if Engine.is_editor_hint():
		_advance()
		return
	Prologue.pending_part = int(step.get("part", 0))
	Prologue.pending_return = cutscene_return_scene
	if save_progress:
		_remember_spot_after(_step)
	get_tree().change_scene_to_file(prologue_scene)


## Уровень по id среди data/levels. Null: такого уровня нет.
func _find_level(level_id: String) -> LevelData:
	if level_id.is_empty():
		return null
	var dir := DirAccess.open("res://data/levels")
	if dir == null:
		return null
	for file in dir.get_files():
		var entry := String(file).trim_suffix(".remap")
		if not entry.ends_with(".tres"):
			continue
		var found := load("res://data/levels/" + entry) as LevelData
		if found != null and found.id == level_id:
			return found
	return null


## Предпросмотр в редакторе: первый шаг выбранного блока, без записей.
func _editor_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	var loaded := data()
	if loaded == null or loaded.count() == 0:
		return
	_block = clampi(start_index, 0, loaded.count() - 1)
	_steps = parse_block(loaded, _block)
	_step = 0
	_apply_background()
	_refresh_head()
	if _steps.is_empty():
		return
	_show_step(_steps[0])


## Закрывает читающуюся плашку ранения первым кликом/пробелом. True: клик съеден.
func _dismiss_wound() -> bool:
	if _wound_notice == null or not _wound_notice.visible:
		return false
	_set_wound_notice(false)
	return true


## Клик по фону сцены: плашку ранения закрывает, иначе листает, как «Дальше».
func _on_backdrop_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if not _dismiss_wound() and not is_choice():
			next()


func _on_next_pressed() -> void:
	if Engine.is_editor_hint():
		return
	next()


## Пробел и Enter листают сцену, как кнопка «Дальше»; на выборе молчат:
## там решение за игроком.
func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event.is_action_pressed("ui_accept") and not is_choice():
		next()


func _on_back_pressed() -> void:
	if Engine.is_editor_hint():
		return
	get_tree().change_scene_to_file(demo_menu_scene)


## «Начать заново»: память демо стирается, плеер идёт с первого блока.
func _on_restart_pressed() -> void:
	if Engine.is_editor_hint():
		return
	StoryState.reset()
	open_block(0)


## Язык переключён: статические подписи переводит Lang, живые строки —
## повторный показ текущего шага (бой и место в сценарии не трогаются).
func _on_language_changed() -> void:
	Lang.apply(self)
	_refresh_wound_notice()
	_refresh_pocket()
	_refresh_head()
	_refresh_final_buttons()
	if _step < 0 or _step >= _steps.size():
		return
	var step: Dictionary = _steps[_step]
	var kind := String(step.get("type", "say"))
	if kind == "choice":
		_show_choice(step)
	elif kind == "battle":
		_show_battle(step)
	elif kind == "title":
		_show_title("Strateg", String(step.get("subtitle", "")), "Дальше")
	elif kind == "chapter":
		_show_title("Strateg", String(step.get("title", "")), "Начать")
	elif kind != "end":
		_show_say(step)


## Разбор блока на шаги. Чистая функция от данных: её проверяют тесты.
## Шаги: {"type": "say"|"thought"|"narr"|"choice"|"battle"|"title"|"chapter"|
## "end", "speaker": String, "text": String, "options": Array, "level_id":
## String, "if_flag": String}.
static func parse_block(script: DemoScript, index: int) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if script == null or index < 0 or index >= script.count():
		return steps
	var kind := script.kind_at(index)
	if kind == DemoScript.Kind.CHAPTER:
		steps.append({"type": "chapter", "title": script.title_at(index)})
		return steps
	if kind == DemoScript.Kind.BATTLE:
		steps.append({"type": "battle", "level_id": script.level_id_at(index),
				"title": script.title_at(index)})
		return steps
	if script.title_at(index) == END_TITLE:
		steps.append({"type": "end"})
		return steps
	return _parse_scene_text(script.text_at(index), script.level_id_at(index))


## Текст сцены в шаги: реплики, мысли, развилки, служебные слои.
static func _parse_scene_text(text: String, level_id: String) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var choice: Dictionary = {}
	var option: Dictionary = {}
	var in_choice := false
	var want_both := false
	for raw in text.split("\n"):
		var line := String(raw).strip_edges()
		if line.is_empty():
			continue
		# маркеры развилки: «Развилка (…)» и «После выбора:»
		if line.begins_with("Развилка"):
			var tail := _author_tail(line)
			if not tail.is_empty():
				steps.append({"type": "narr", "text": tail})
			in_choice = true
			# «Развилка (спросить оба):» — обе ветки играются подряд
			want_both = line.contains("спросить оба")
			choice = {}
			option = {}
			continue
		if line.begins_with("После выбора"):
			in_choice = false
			want_both = false
			choice = {}
			option = {}
			continue
		# видео-вставка: «Видео: prologue_1» — плеер покажет катсцену и вернётся
		if line.begins_with(VIDEO_PREFIX):
			steps.append({"type": "cutscene", "part": _video_part(line)})
			continue
		# обучение: служебная строка, в которой спрятан мини-бой уровня
		var teach := _teach_marker(line)
		if not teach.is_empty():
			steps.append({"type": "service", "text": line})
			if not level_id.is_empty():
				steps.append({"type": "battle", "level_id": level_id, "title": ""})
			continue
		# служебные строки: игроку не видно; строка про логотип играет титр
		if _is_service(line):
			steps.append({"type": "service", "text": line})
			if line.contains("логотип STRATEG"):
				steps.append({"type": "title", "subtitle": _subtitle_of(line)})
			continue
		if line.begins_with(REMARK_PREFIX):
			steps.append({"type": "author", "text": line})
			continue
		# условная реплика из скобки: «(Если … , Ирма добавляет: «…»)» —
		# развилку она закрывает и встаёт в общий поток
		if line.begins_with("(Если"):
			in_choice = false
			want_both = false
			choice = {}
			option = {}
			var conditional := _conditional_reply(line)
			if not conditional.is_empty():
				steps.append(conditional)
			continue
		if line.begins_with("("):
			# скобка-эффект: монеты, предмет, флаг — у текущего варианта
			if in_choice and not option.is_empty():
				_collect_effects(line, option["effects"])
			continue
		# вариант развилки: «[Заголовок]» или «Выбор «Заголовок» — Имя: «…”»
		if line.begins_with("[") and not line.begins_with(THOUGHT_PREFIX) \
				and not line.begins_with(AUTHOR_TEXT_PREFIX):
			if choice.is_empty():
				choice = {"type": "choice", "options": []}
				if want_both:
					choice["both"] = true
				steps.append(choice)
			var close := line.find("]")
			var label := line.substr(1, maxi(close - 1, 0)) if close > 0 else line.substr(1)
			option = _new_option(label)
			(choice["options"] as Array).append(option)
			in_choice = true
			continue
		if line.begins_with("Выбор «"):
			if choice.is_empty():
				choice = {"type": "choice", "options": []}
				if want_both:
					choice["both"] = true
				steps.append(choice)
			option = _inline_option(line)
			(choice["options"] as Array).append(option)
			in_choice = true
			continue
		# мысли
		if line.begins_with(THOUGHT_PREFIX):
			var tail := line.substr(THOUGHT_PREFIX.length()).strip_edges()
			if tail.begins_with("("):
				tail = ""
			elif tail.begins_with(":"):
				tail = tail.substr(1).strip_edges()
			if not tail.is_empty():
				_append(steps, in_choice, option, {"type": "thought", "text": tail})
			continue
		if line.begins_with(AUTHOR_TEXT_PREFIX):
			var tail := line.substr(AUTHOR_TEXT_PREFIX.length()).strip_edges()
			tail = tail.trim_prefix(":").strip_edges()
			if not tail.is_empty():
				_append(steps, in_choice, option, {"type": "narr", "text": _unwrap_quote(tail)})
			continue
		if line.begins_with("—"):
			_append(steps, in_choice, option,
					{"type": "thought", "text": line.substr(1).strip_edges()})
			continue
		# реплика «Имя: текст»
		var reply := _speaker_line(line)
		if not reply.is_empty():
			_append(steps, in_choice, option,
					{"type": "say", "speaker": reply[0], "text": _unwrap_quote(reply[1])})
			continue
		# общий текст: развилку закрывает и читается как строка от автора
		in_choice = false
		want_both = false
		choice = {}
		option = {}
		steps.append({"type": "narr", "text": _unwrap_quote(line)})
	return steps


## Кладёт шаг в текущий вариант развилки или в общий поток.
static func _append(steps: Array[Dictionary], in_choice: bool, option: Dictionary,
		step: Dictionary) -> void:
	if in_choice and not option.is_empty():
		(option["steps"] as Array).append(step)
	else:
		steps.append(step)


## Новый вариант развилки с пустой копилкой эффектов.
static func _new_option(label: String) -> Dictionary:
	return {"label": label.strip_edges(), "steps": [],
			"effects": {"coins": 0, "items": [], "flags": []}}


## Вариант в форме «Выбор «Забрать седло» — Ольгерд: «…” (Система: …)».
static func _inline_option(line: String) -> Dictionary:
	var close := line.find("»", 7)
	var label := line.substr(7, maxi(close - 7, 0)) if close > 0 else line.substr(7)
	var option := _new_option(label)
	var rest := line.substr(close + 1).strip_edges() if close > 0 else ""
	var sys_begin := rest.find("(Система")
	if sys_begin >= 0:
		var sys_end := rest.find(")", sys_begin)
		var sys_text := rest.substr(sys_begin, sys_end - sys_begin + 1)
		_collect_effects(sys_text, option["effects"])
		rest = rest.substr(0, sys_begin).strip_edges()
	rest = rest.trim_prefix("—").strip_edges()
	var reply := _speaker_line(rest)
	if not reply.is_empty():
		(option["steps"] as Array).append({"type": "say", "speaker": reply[0],
				"text": _unwrap_quote(reply[1])})
	return option


## Строка «Имя: текст» -> [имя, текст]; пусто: не реплика.
static func _speaker_line(line: String) -> Array:
	var colon := line.find(":")
	if colon <= 0 or colon > 32:
		return []
	var head := line.substr(0, colon)
	if head.begins_with("[") or head.begins_with("(") or head.begins_with("—"):
		return []
	if head.contains("«") or head.contains("»") or head.contains("."):
		return []
	var tail := line.substr(colon + 1).strip_edges()
	if tail.is_empty():
		return []
	var first := tail.substr(0, 1)
	if first != first.to_upper() and first != "«" and first != "\"" and first != "(":
		return []
	return [head, tail]


## Номер части пролога из строки «Видео: prologue_1»: «…_1» → 1, иначе 0.
static func _video_part(line: String) -> int:
	var tail := line.substr(VIDEO_PREFIX.length()).strip_edges()
	var underscore := tail.rfind("_")
	if underscore >= 0:
		return int(tail.substr(underscore + 1))
	return 0


## Служебная ли строка (игроку не видно).
static func _is_service(line: String) -> bool:
	for prefix in SERVICE_PREFIXES:
		if line.begins_with(prefix):
			return true
	return false


## Маркер обучения в служебной строке («Обучение:», «Туториал движения:»).
static func _teach_marker(line: String) -> String:
	for prefix in TEACH_MARKERS:
		if line.begins_with(prefix):
			return prefix
	return ""


## Подпись титра из строки про логотип: «…шрифтом: «Глава 0. …”».
static func _subtitle_of(line: String) -> String:
	var fallback := "Глава 0. Дорога и деревня"
	var pos := line.find("шрифтом:")
	if pos < 0:
		return fallback
	var open := line.find("«", pos)
	var close := line.find("»", open + 1) if open >= 0 else -1
	if open < 0 or close < 0:
		return fallback
	return line.substr(open + 1, close - open - 1)


## Хвост «[Текст от автора]: …» у строки-маркера; пусто: хвоста нет.
static func _author_tail(line: String) -> String:
	var pos := line.find(AUTHOR_TEXT_PREFIX)
	if pos < 0:
		return ""
	var tail := line.substr(pos + AUTHOR_TEXT_PREFIX.length()).strip_edges()
	tail = tail.trim_prefix(":").strip_edges()
	return _unwrap_quote(tail)


## Условная реплика из строки «(Если … добавляет: «…”»».
static func _conditional_reply(line: String) -> Dictionary:
	var marker := "добавляет:"
	var pos := line.find(marker)
	if pos < 0:
		return {}
	var head := line.substr(0, pos).strip_edges().trim_prefix("(").strip_edges()
	var comma := head.rfind(",")
	var speaker := head.substr(comma + 1).strip_edges() if comma >= 0 else ""
	speaker = String(FULL_NAMES.get(speaker, speaker))
	var flag := StoryState.HORSE_BURIED if line.contains("Похоронить") else ""
	var text := _unwrap_quote(line.substr(pos + marker.length()).strip_edges())
	if text.is_empty():
		return {}
	return {"type": "say", "speaker": speaker, "text": text, "if_flag": flag}


## Снимает кавычки-ёлочки и хвостовой мусор: «текст» -> текст.
static func _unwrap_quote(text: String) -> String:
	var t := text.strip_edges()
	if t.begins_with("«"):
		var close := t.find("»", 1)
		if close > 0:
			var inner := t.substr(1, close - 1)
			var tail := t.substr(close + 1).strip_edges()
			tail = tail.trim_prefix("\"").strip_edges()
			while tail.begins_with(".") or tail.begins_with(")"):
				tail = tail.substr(1).strip_edges()
			if not tail.is_empty():
				inner += " " + tail
			return inner.strip_edges()
	return t


## Копилка эффектов из текста «(Система: …)»: монеты, предмет, флаг, бафф.
static func _collect_effects(text: String, effects: Dictionary) -> void:
	if text.contains("монет"):
		var re := RegEx.new()
		re.compile("([+\\-−]?\\s?\\d+)\\s*монет")
		var found := re.search(text)
		if found != null:
			var number := found.get_string(1).replace("−", "-").replace(" ", "")
			effects["coins"] = int(effects.get("coins", 0)) + int(number)
	if text.contains("предмет «"):
		var item := _between(text, "предмет «")
		if not item.is_empty():
			(effects["items"] as Array).append(item)
	if text.contains("флаг «") and text.contains("Похоронил"):
		(effects["flags"] as Array).append(StoryState.HORSE_BURIED)
	if text.contains("бафф «") and text.contains("Сытость"):
		(effects["flags"] as Array).append(StoryState.SATIETY)


## Кусок текста между «ключом» и закрывающей ёлочкой.
static func _between(text: String, key: String) -> String:
	var pos := text.find(key)
	if pos < 0:
		return ""
	var start := pos + key.length()
	var close := text.find("»", start)
	if close < 0:
		return ""
	return text.substr(start, close - start).strip_edges()
