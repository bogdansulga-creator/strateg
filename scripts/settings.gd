@tool
class_name GameSettings
extends RefCounted

## Настройки игрока: громкость музыки и звуков, полный экран. Живут в том же
## файле, что выбор языка (user://settings.cfg), поэтому все настройки лежат в
## одном месте. Читаются лениво, пишутся сразу при правке; смена громкости
## слышна на месте — узлы Sfx из группы AUDIO_GROUP перечитывают её.
##
## How to use:
##  - GameSettings.apply_all() в _ready меню: чтение и полный экран при старте;
##  - GameSettings.music_volume()/sfx_volume() — доли 0..1, по умолчанию 1.0
##    (текущий микс не меняется, пока игрок не тронул ползунки);
##  - music_gain_db()/sfx_gain_db() — прибавка в дБ к базовой громкости;
##  - тесты направляют поле path в свой файл, как и Lang.settings_path.

const DEFAULT_PATH := "user://settings.cfg"
## Файл настроек. Тесты подменяют его своим.
static var path: String = DEFAULT_PATH

const AUDIO_SECTION := "audio"
const MUSIC_KEY := "music"
const SFX_KEY := "sfx"
const VIDEO_SECTION := "video"
const FULLSCREEN_KEY := "fullscreen"
## Громкость тише этой считаем выключенным звуком: -80 дБ.
const SILENCE_DB := -80.0
## Группа узлов Sfx: им говорим применить новую громкость.
const AUDIO_GROUP := "audio_refresh"

static var _loaded := false
static var _music: float = 1.0
static var _sfx: float = 1.0
static var _fullscreen: bool = false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	_music = clampf(float(config.get_value(AUDIO_SECTION, MUSIC_KEY, 1.0)), 0.0, 1.0)
	_sfx = clampf(float(config.get_value(AUDIO_SECTION, SFX_KEY, 1.0)), 0.0, 1.0)
	_fullscreen = bool(config.get_value(VIDEO_SECTION, FULLSCREEN_KEY, false))


## Забывает прочитанное: для тестов, меняющих файл настроек.
static func reset_cache() -> void:
	_loaded = false
	_music = 1.0
	_sfx = 1.0
	_fullscreen = false


## Громкость музыки: доля 0..1, 1.0 — микс композитора как есть.
static func music_volume() -> float:
	_ensure()
	return _music


## Громкость звуков: доля 0..1, 1.0 — микс композитора как есть.
static func sfx_volume() -> float:
	_ensure()
	return _sfx


## Полный экран включён.
static func fullscreen() -> bool:
	_ensure()
	return _fullscreen


## Прибавка громкости музыки к базовой, дБ: 0 дБ на полной доле.
static func music_gain_db() -> float:
	_ensure()
	return SILENCE_DB if _music <= 0.001 else linear_to_db(_music)


## Прибавка громкости звуков к базовой, дБ.
static func sfx_gain_db() -> float:
	_ensure()
	return SILENCE_DB if _sfx <= 0.001 else linear_to_db(_sfx)


static func set_music_volume(value: float) -> void:
	_ensure()
	_music = clampf(value, 0.0, 1.0)
	_save()
	_announce()


static func set_sfx_volume(value: float) -> void:
	_ensure()
	_sfx = clampf(value, 0.0, 1.0)
	_save()
	_announce()


static func set_fullscreen(on: bool) -> void:
	_ensure()
	_fullscreen = on
	_save()
	apply_window()


## Применяет полный экран к окну: в редакторе и в безголовых прогонах молчит.
static func apply_window() -> void:
	_ensure()
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if _fullscreen \
			else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


## Читает настройки и применяет окно: зовётся при старте игры.
static func apply_all() -> void:
	_ensure()
	apply_window()


static func _save() -> void:
	if Engine.is_editor_hint():
		return
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(AUDIO_SECTION, MUSIC_KEY, _music)
	config.set_value(AUDIO_SECTION, SFX_KEY, _sfx)
	config.set_value(VIDEO_SECTION, FULLSCREEN_KEY, _fullscreen)
	config.save(path)


## Смена громкости слышна сразу: узлы Sfx перечитывают её.
static func _announce() -> void:
	if Engine.is_editor_hint():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group(AUDIO_GROUP, "apply_volumes")
