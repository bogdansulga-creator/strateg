@tool
class_name Sfx
extends Node

## Звук игры: шаги, удар, гибель, блок, клики и музыка. Узел сам находит
## соседей Movement и Battle и вешает звуки на их сигналы: бой даёт боевую тему,
## сцена без боя (меню) - тему меню. Файлы лежат в addons/ (паки магазина) и в
## корне проекта (музыкальные лупы); точки и правила имён описаны в
## docs/sounds.md и assets/audio/README.md.
##
## В редакторе темы выбираются выпадающими списками и включаются при запуске:
## так звук настраивается без правки кода.

@export_group("Звуки")
## Шаги юнитов.
@export var play_steps: bool = true
## Удары, гибель и блок.
@export var play_battle: bool = true
## Клики и наведение в интерфейсе (см. wire_ui()).
@export var play_ui: bool = true

@export_group("Музыка")
## Тема меню. «Тишина» выключает музыку.
@export_enum("Тишина", "Древние залы", "Дрейф", "Крокус", "Светлячковое поле", "Фэнтези 1", "Фэнтези 3") var menu_theme: int = 1
## Боевая тема. Играет в сценах, где есть бой.
@export_enum("Тишина", "Бой 1", "Бой 2", "Бой 3", "Бой 4", "Бой 5", "Средневековье 1", "Средневековье 2", "Средневековье 3", "Бой демо") var battle_theme: int = 1
## Мирная сцена (песочница): музыка берётся из списка меню, даже когда рядом есть
## бой. Так под сборкой карты играет спокойная тема, а не боевая.
@export var peaceful: bool = false
## Своя мелодия: путь к любому файлу проекта (например трек из папок музыки).
## Пусто: тема из списков меню или боя. Кнопка «Музыка» в песочнице ставит сюда
## путь на время запуска; чтобы закрепить выбор, впиши путь в это поле.
@export var music_override: String = ""
## Громкость музыки в децибелах.
@export var music_db: float = -12.0

## Map and rules for the hooks. Resolved from the scene when empty.
@export var movement: MoveController
@export var battle: BattleController

const STEP_SOUNDS: Array[String] = [
	"res://addons/soundza_game_sfx_starter/footsteps/footstep_on_dirt_and_gravel.wav",
	"res://addons/soundza_game_sfx_starter/footsteps/grass_footsteps.wav",
]
const HIT_SOUND := "res://addons/soundza_game_sfx_starter/swords_melee/heavy_sword_impact.wav"
const DEATH_SOUND := "res://addons/soundza_game_sfx_starter/hits_impacts/body_fall_impact.wav"
const BLOCK_SOUND := "res://addons/soundza_game_sfx_starter/swords_melee/metal_armor_clank.wav"
const CLICK_SOUND := "res://addons/pulselite_ui/sounds/click/click_03.wav"
const HOVER_SOUND := "res://addons/pulselite_ui/sounds/hover/hover_01.wav"
## Темы меню и боя: паки магазина лежат на диске, но не в git (см. .gitignore).
const MENU_THEMES: Array[String] = [
	"",
	"res://FinalMusicPackFolder/AncientHalls.wav",
	"res://FinalMusicPackFolder/Drift.wav",
	"res://FinalMusicPackFolder/Crocus.wav",
	"res://FinalMusicPackFolder/FireflyField.wav",
	"res://Fantasy & Adventure Music Loops/Fantasy & Adventure Game Music Loop #1.wav",
	"res://Fantasy & Adventure Music Loops/Fantasy & Adventure Game Music Loop #3.wav",
]
const BATTLE_THEMES: Array[String] = [
	"",
	"res://Battle Music Loops/Battle Music Loop #1.wav",
	"res://Battle Music Loops/Battle Music Loop #2.wav",
	"res://Battle Music Loops/Battle Music Loop #3.wav",
	"res://Battle Music Loops/Battle Music Loop #4.wav",
	"res://Battle Music Loops/Battle Music Loop #5.wav",
	"res://Medieval & Ancient Music Loops/Medieval & Ancient Music Loop #1.wav",
	"res://Medieval & Ancient Music Loops/Medieval & Ancient Music Loop #2.wav",
	"res://Medieval & Ancient Music Loops/Medieval & Ancient Music Loop #3.wav",
	"res://assets/generated/music/battle_theme.mp3",
]

var _shots: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _last_step: int = 0


func _ready() -> void:
	_resolve()
	add_to_group(GameSettings.AUDIO_GROUP)
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		# в редакторе и в безголовых прогонах (тесты, замеры) звук не заводится
		return
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	add_child(_music)
	if battle != null:
		if not battle.unit_struck.is_connected(_on_unit_struck):
			battle.unit_struck.connect(_on_unit_struck)
		if not battle.unit_blocked.is_connected(_on_unit_blocked):
			battle.unit_blocked.connect(_on_unit_blocked)
	if movement != null and not movement.unit_moved.is_connected(_on_unit_moved):
		movement.unit_moved.connect(_on_unit_moved)
	if TitleGate.gate_pending:
		# титульный оверлей ждёт жеста игрока: музыка заиграет после него
		return
	_play_music()


## Вешает клик и наведение на все кнопки под узлом: сцена меню зовёт это сама,
## чтобы звук интерфейса не приходилось подключать к каждой кнопке руками.
func wire_ui(root: Node) -> void:
	if not play_ui or root == null:
		return
	for child in root.get_children():
		var button := child as Button
		if button != null:
			if not button.pressed.is_connected(_on_click):
				button.pressed.connect(_on_click)
			if not button.mouse_entered.is_connected(_on_hover):
				button.mouse_entered.connect(_on_hover)
		wire_ui(child)


## Проигрывает один звук из пула плееров, чтобы выстрелы не резали друг друга.
func play_once(path: String, db: float = -8.0, pitch: float = 1.0) -> void:
	if not is_inside_tree() or path.is_empty():
		return
	var stream: AudioStream = load(path)
	if stream == null:
		return
	var player: AudioStreamPlayer = null
	for shot in _shots:
		if not shot.playing:
			player = shot
			break
	if player == null:
		player = AudioStreamPlayer.new()
		_shots.append(player)
		add_child(player)
	player.stream = stream
	player.volume_db = db + GameSettings.sfx_gain_db()
	player.pitch_scale = pitch
	player.play()


func _on_click() -> void:
	play_once(CLICK_SOUND)


## Меняет мелодию на ходу: кнопка «Музыка» в песочнице зовёт это с путём файла.
## Пустой путь возвращает тему из списков.
func play_track(path: String) -> void:
	if _music == null:
		return
	_music.stop()
	if path.is_empty():
		_play_music()
		return
	var stream := _looped_stream(path)
	if stream == null:
		return
	_music.stream = stream
	_music.volume_db = music_db + GameSettings.music_gain_db()
	_music.play()


## Обрывает музыку: исход боя гасит боевую тему и уступает место стингеру.
func stop_music() -> void:
	if _music != null:
		_music.stop()


## Применяет настройки громкости к играющей музыке: зовут ползунки настроек.
func apply_volumes() -> void:
	if _music != null:
		_music.volume_db = music_db + GameSettings.music_gain_db()


## Заводит музыку после жеста игрока: титульный оверлей зовёт это, когда снимает
## паузу. Если музыка уже играет или звука нет, молчит.
func start_audio() -> void:
	if _music == null or _music.playing:
		return
	_play_music()


func _on_hover() -> void:
	play_once(HOVER_SOUND, -14.0)


func _on_unit_moved(unit: Unit) -> void:
	if not play_steps or unit == null:
		return
	# шаги не строчат: не чаще, чем раз в 90 мс
	var now := Time.get_ticks_msec()
	if now - _last_step < 90:
		return
	_last_step = now
	play_once(STEP_SOUNDS[randi() % STEP_SOUNDS.size()], -10.0, randf_range(0.92, 1.08))


func _on_unit_struck(_striker: Unit, _victim: Unit, killed: bool) -> void:
	if not play_battle:
		return
	play_once(HIT_SOUND, -6.0, randf_range(0.96, 1.04))
	if killed:
		play_once(DEATH_SOUND, -5.0)


func _on_unit_blocked(_unit: Unit) -> void:
	if play_battle:
		play_once(BLOCK_SOUND, -8.0)


func _play_music() -> void:
	if _music == null:
		return
	var path := music_override
	if path.is_empty():
		if battle != null and not peaceful:
			path = BATTLE_THEMES[clampi(battle_theme, 0, BATTLE_THEMES.size() - 1)]
		else:
			path = MENU_THEMES[clampi(menu_theme, 0, MENU_THEMES.size() - 1)]
	if path.is_empty():
		return
	var stream := _looped_stream(path)
	if stream == null:
		return
	_music.stream = stream
	_music.volume_db = music_db + GameSettings.music_gain_db()
	_music.play()


## Крутит WAV или OGG по кругу: настройка прямо у загруженного потока, импорт не
## нужен. Музыки магазина в веб-сборке нет в WAV (в пресете Web она исключена),
## там рядом лежит OGG с тем же именем — его и берём.
func _looped_stream(path: String) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	elif path.ends_with(".wav"):
		var ogg := path.get_basename() + ".ogg"
		if ResourceLoader.exists(ogg):
			stream = load(ogg)
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		var bytes := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = floori(float(wav.data.size()) / float(bytes * channels))
	elif stream is AudioStreamOggVorbis:
		var vorbis: AudioStreamOggVorbis = stream
		vorbis.loop = true
	return stream


func _resolve() -> void:
	var parent := get_parent()
	if parent == null:
		return
	if movement == null:
		movement = parent.get_node_or_null("Movement") as MoveController
	if battle == null:
		battle = parent.get_node_or_null("Battle") as BattleController