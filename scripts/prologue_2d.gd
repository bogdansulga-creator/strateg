@tool
class_name Prologue2D
extends Control
## 2D-катсцена «Пролог: Засада»: 14 кадров, ~33 секунды. Дыхание камеры,
## наплывы, вспышка и моргание, дрейфующий туман поверх, зерно и виньетка.
## Финал: герой со спины, затемнение, «Чёртов север» и эмблема игры на
## геральдическом фоне. Видна в редакторе (первый кадр), играет в прогоне.


@export var shots: Array[Texture2D] = []
@export var caption: String = "Посмотрим, что будет дальше"
## Часть пролога: 0 — целиком (кнопка «Пролог» в меню), 1 — дорога и засада
## (падаем с лошади), 2 — герой идёт дальше. В игре части разделяет бой.
@export_range(0, 2) var part: int = 0
## Куда вернуться после финала. Пусто: остаться на последнем кадре.
@export_file("*.tscn") var return_scene: String = "res://demo_menu.tscn"
## Фразы героя поверх кадров первой части: «секунда|текст». Плашка выезжает
## в свой момент; пустой текст («17.4|») гасит плашку. 17.12: убрана шутка
## «пиво им наливать не надо» — плашка про меч и коня уходит раньше на 1.5 с,
## а следующая держится эти же 1.5 с дольше (правка автора).
@export var lines: Array[String] = [
	"1.5|Двадцать лет войны. Я видел, как падают империи, и как умирают друзья. Пора завязывать.",
	"6.75|Если продать наградной меч и коня, хватит на конюшню. Лошади, по крайней мере, не предают.",
	"10.5|Жаль только, что северяне называют пивом какую-то ослиную мочу. Но говорят, на ярмарке в столице Волков будет настоящее пиво со всех земель. Может, хоть там не отравлюсь...",
	"17.4|",
]
## Фразы второй части (герой хромает по дороге): «секунда|текст». Кадр героя
## держится дольше ради этих строк; перед надписью «Посмотрим…» плашка гаснет.
@export var lines_part2: Array[String] = [
	"1.2|Идти больно. Но если я останусь здесь, то стану ужином для местных волков.",
	"4.8|Двадцать лет войны... Я клялся, что больше не влезу в чужую драку. Но, видимо, чёрт бы побрал этот Север, я не умею иначе.",
]

## Часть и путь возврата, назначенные плеером сцен: он ставит их перед уходом
## сюда, а катсцена читает в _ready и сразу очищает.
static var pending_part: int = 0
static var pending_return: String = ""

var _shot: TextureRect
var _shot_back: TextureRect
var _fog1: TextureRect
var _fog2: TextureRect
var _flash: ColorRect
var _black: ColorRect
var _fade: ColorRect
var _caption: Label
var _line_plate: PanelContainer
var _line_label: Label
## Сырая (русская) фраза плашки: по ней плашка переводится после смены языка.
var _last_line_raw: String = ""
## Кнопка «Пропустить»: уводит из катсцены сразу, не дожидаясь 34 секунд.
var _skip: Button
var _emblem_screen: Control
var _emblem_bg: TextureRect
var _emblem: TextureRect
var _whoosh: AudioStreamPlayer
var _click: AudioStreamPlayer
var _neigh: AudioStreamPlayer
var _forest: AudioStreamPlayer
var _music: AudioStreamPlayer
var _wounded: AudioStreamPlayer
var _branch: AudioStreamPlayer
var _saddle: AudioStreamPlayer
var _playing := false
var _breath_t := 0.0
var _fog_t := 0.0
var _shake_power := 0.0


func _ready() -> void:
	Lang.screen_ready(self)
	_shot = get_node_or_null("Shot") as TextureRect
	_shot_back = get_node_or_null("ShotBack") as TextureRect
	_fog1 = get_node_or_null("Fog1") as TextureRect
	_fog2 = get_node_or_null("Fog2") as TextureRect
	_flash = get_node_or_null("Flash") as ColorRect
	_black = get_node_or_null("Black") as ColorRect
	_fade = get_node_or_null("Fade") as ColorRect
	_caption = get_node_or_null("Caption") as Label
	_line_plate = get_node_or_null("LinePlate") as PanelContainer
	_line_label = get_node_or_null("LinePlate/Line") as Label
	_emblem_screen = get_node_or_null("EmblemScreen") as Control
	_emblem_bg = get_node_or_null("EmblemScreen/EmblemBg") as TextureRect
	_emblem = get_node_or_null("EmblemScreen/Emblem") as TextureRect
	_whoosh = get_node_or_null("Whoosh") as AudioStreamPlayer
	_click = get_node_or_null("Click") as AudioStreamPlayer
	_neigh = get_node_or_null("Neigh") as AudioStreamPlayer
	_forest = get_node_or_null("Forest") as AudioStreamPlayer
	_music = get_node_or_null("Music") as AudioStreamPlayer
	_wounded = get_node_or_null("Wounded") as AudioStreamPlayer
	_branch = get_node_or_null("Branch") as AudioStreamPlayer
	_saddle = get_node_or_null("Saddle") as AudioStreamPlayer
	_skip = get_node_or_null("SkipButton") as Button
	if _skip != null:
		UiStyle.style_dusk_button(_skip, 15)
		_skip.text = Lang.l("Пропустить")
		_skip.tooltip_text = Lang.l("Пропустить пролог (Esc)")
		_skip.pressed.connect(skip)
	if _caption != null:
		_caption.text = Lang.l(caption)
	_style_line_plate()
	# часть и возврат от игры: плеер ставит их перед уходом сюда
	if pending_part != 0:
		part = pending_part
		pending_part = 0
	if not pending_return.is_empty():
		return_scene = pending_return
		pending_return = ""
	if Engine.is_editor_hint():
		if _shot != null and not shots.is_empty():
			_shot.texture = shots[0]
		_editor_line_sample()
		return
	if _shot != null and not shots.is_empty():
		_shot.texture = shots[0]
	if _music != null:
		# громкость музыки из настроек игрока
		_music.volume_db += GameSettings.music_gain_db()
	_play()


## Дыхание камеры, затухающая тряска и дрейф тумана.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_breath_t += delta
	_fog_t += delta
	if _shot != null:
		_shake_power = maxf(_shake_power - delta * 26.0, 0.0)
		var breath := Vector2(sin(_breath_t * 1.1) * 3.0, sin(_breath_t * 1.7 + 1.3) * 2.0)
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_power
		_shot.position = breath + jitter
	if _fog1 != null:
		# слои тумана лежат на весь кадр: мягкие края картинки больше не режутся
		# прямоугольником — полос и границ нет (правка 16.12)
		_fog1.position.x = -150.0 + sin(_fog_t * 0.10) * 90.0
		_fog1.position.y = sin(_fog_t * 0.23) * 12.0
	if _fog2 != null:
		_fog2.position.x = -230.0 + sin(_fog_t * 0.07 + 2.0) * 120.0
		_fog2.position.y = sin(_fog_t * 0.19 + 1.0) * 10.0


## Маршрут: часть 1 — дорога, тревога, удар и земля; часть 2 — герой уходит,
## надпись и дорога в тумане; полный пролог из меню добавляет эмблему.
## Каждая часть закрывается затемнением и сама ведёт дальше.
func _play() -> void:
	if _playing:
		return
	_playing = true
	if part != 2:
		_run_lines(lines)
		await _play_part_one()
		if part == 1:
			_hide_line()
			await _fade_color(_fade, 1.0, 1.5)
			_leave()
			return
	await _play_part_two()
	if part == 0:
		await _show_emblem()
	_leave()


## Часть 1: мирная дорога (0-6), тревога и удар (6-10), мир на боку (10-17),
## прощание и уход (17-23.5) — до земли и тишины.
func _play_part_one() -> void:
	_play_sound(_forest)
	_play_sound(_music)
	_zoom(3.0, 1.0, 1.05)
	await _wait(3.0)
	await _set_shot(1, 1.02, true)
	_zoom(3.0, 1.02, 1.06)
	await _wait(3.0)
	await _set_shot(2, 1.03, true)
	_play_sound(_branch)
	_zoom(1.5, 1.03, 1.06)
	await _wait(1.5)
	await _set_shot(3, 1.04)
	await _wait(1.2)
	await _set_shot(4, 1.05)
	_zoom(1.1, 1.05, 1.09)
	await _wait(1.1)
	_play_sound(_whoosh)
	_shake(10.0)
	await _wait(0.6)
	_play_sound(_click)
	_flash_once()
	await _wait(0.2)
	await _set_shot(5, 1.04)
	_play_sound(_neigh)
	_stop_sound(_forest)
	_stop_sound(_music)
	_shake(16.0)
	_zoom(2.4, 1.04, 1.0)
	await _wait(2.4)
	await _set_shot(6, 1.02)
	_shake(8.0)
	await _wait(1.6)
	await _set_shot(7, 1.02, true)
	_play_sound(_saddle)
	_zoom(2.4, 1.02, 1.0)
	await _wait(2.4)
	await _set_shot(8, 1.0)
	_play_sound(_wounded)
	await _blink(2)
	await _wait(0.6)
	await _set_shot(9, 1.02)
	_zoom(2.0, 1.02, 1.05)
	await _wait(2.0)
	await _set_shot(10, 1.06, true)
	_zoom(2.5, 1.06, 1.02)
	await _wait(2.5)
	_stop_sound(_wounded)
	await _set_shot(11, 1.04)
	await _wait(1.5)


## Часть 2: герой со спины, надпись «Посмотрим…», дорога в тумане и затемнение.
func _play_part_two() -> void:
	if part == 2 and _fade != null:
		# из боя экран приходит из чёрного: проявляем кадр
		_fade.color.a = 1.0
	await _set_shot(12, 1.03, true)
	_run_lines(lines_part2)
	if part == 2:
		await _fade_color(_fade, 0.0, 1.2)
	_play_sound(_forest)
	# герой идёт медленно: кадр держится дольше, чтобы фразы успели прочитаться
	_zoom(6.6, 1.03, 1.09)
	await _wait(6.6)
	if _caption != null:
		_hide_line()
		_caption.visible = true
		var cap_tween := create_tween()
		cap_tween.tween_property(_caption, "modulate:a", 1.0, 1.2)
	await _fade_color(_fade, 0.55, 1.5)
	await _wait(0.5)
	await _set_shot(13, 1.02)
	await _fade_color(_fade, 1.0, 1.5)
	_stop_sound(_forest)


## Финал полного пролога: эмблема игры на геральдическом фоне.
func _show_emblem() -> void:
	if _emblem_screen != null:
		_emblem_screen.visible = true
	if _emblem_bg != null:
		_emblem_bg.modulate.a = 0.0
		var bg_tween := create_tween()
		bg_tween.tween_property(_emblem_bg, "modulate:a", 1.0, 0.9)
	if _emblem != null:
		_emblem.pivot_offset = _emblem.size / 2.0
		_emblem.modulate.a = 0.0
		_emblem.scale = Vector2(0.88, 0.88)
		var em_tween := create_tween()
		em_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		em_tween.tween_property(_emblem, "modulate:a", 1.0, 1.3)
		em_tween.parallel().tween_property(_emblem, "scale", Vector2.ONE, 1.6)
	await _wait(3.2)


## Уход из катсцены: куда сказано, а если не сказано — остаёмся на кадре.
func _leave() -> void:
	if get_tree() != null and not return_scene.is_empty():
		get_tree().change_scene_to_file(return_scene)


## Пропустить пролог: кнопка «Пропустить» или Esc — сразу к сцене возврата.
## Просьба автора 23.12.2026: повторный просмотр 34 секунд утомляет.
func skip() -> void:
	if Engine.is_editor_hint() or not _playing:
		return
	_playing = false
	for player in [_forest, _music, _wounded, _branch, _saddle, _whoosh, _click, _neigh]:
		_stop_sound(player)
	_leave()


## Esc пропускает катсцену: та же дорога, что у кнопки «Пропустить».
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		skip()


## Ведёт фразы героя: плашка проявляется в свой момент, пустой текст гасит её.
func _run_lines(entries: Array[String]) -> void:
	if _line_plate == null or entries.is_empty():
		return
	var schedule: Array = []
	for entry in entries:
		var sep := entry.find("|")
		if sep <= 0:
			continue
		schedule.append([maxf(float(entry.substr(0, sep)), 0.0),
				entry.substr(sep + 1).strip_edges()])
	if schedule.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	for item in schedule:
		var target: float = item[0]
		while (Time.get_ticks_msec() - t0) / 1000.0 < target:
			await _wait(0.1)
		if String(item[1]).is_empty():
			_hide_line()
			continue
		_show_line(String(item[1]))


## Показывает фразу героя: плавно проявляет плашку.
func _show_line(text: String) -> void:
	if _line_plate == null or _line_label == null:
		return
	_last_line_raw = text
	_line_label.text = Lang.l(text)
	_line_plate.visible = true
	_line_plate.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_line_plate, "modulate:a", 1.0, 0.35)


## Гасит плашку фразы: по смене кадра или перед финальной надписью.
func _hide_line() -> void:
	if _line_plate == null or not _line_plate.visible:
		return
	var tween := create_tween()
	tween.tween_property(_line_plate, "modulate:a", 0.0, 0.35)
	tween.tween_callback(func() -> void: _line_plate.visible = false)


## Стиль плашки фраз: тёмный перелив диалогов со светлым текстом.
func _style_line_plate() -> void:
	if _line_plate != null:
		_line_plate.add_theme_stylebox_override("panel", UiStyle.dusk_box(0.92, 0.88))
	if _line_label != null:
		_line_label.add_theme_font_size_override("font_size", 19)
		_line_label.add_theme_constant_override("line_spacing", 6)
		_line_label.add_theme_color_override("font_color", UiStyle.PARCH_BRIGHT)


## Образец фразы в редакторе: первая строка «lines» на месте плашки.
func _editor_line_sample() -> void:
	if _line_plate == null or _line_label == null:
		return
	if lines.is_empty():
		_line_plate.visible = false
		return
	var first := String(lines[0])
	var sep := first.find("|")
	_line_label.text = first.substr(sep + 1).strip_edges() if sep > 0 else first
	_line_plate.visible = true
	_line_plate.modulate.a = 1.0


## Язык переключён: подпись и текущая плашка собираются заново на новом языке.
func _on_language_changed() -> void:
	Lang.apply(self)
	if _caption != null:
		_caption.text = Lang.l(caption)
	if _line_plate != null and _line_plate.visible and _line_label != null:
		_line_label.text = Lang.l(_last_line_raw)
	if _skip != null:
		_skip.text = Lang.l("Пропустить")
		_skip.tooltip_text = Lang.l("Пропустить пролог (Esc)")


func _play_sound(player: AudioStreamPlayer) -> void:
	if player != null:
		player.play()


func _stop_sound(player: AudioStreamPlayer) -> void:
	if player != null:
		player.stop()


func _wait(seconds: float) -> void:
	if get_tree() == null:
		return
	await get_tree().create_timer(maxf(seconds, 0.0)).timeout


## Медленный наезд камеры (Ken Burns): масштаб от from к to.
func _zoom(duration: float, from: float, to: float) -> void:
	if _shot == null:
		return
	_shot.pivot_offset = _shot.size / 2.0
	_shot.scale = Vector2(from, from)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_shot, "scale", Vector2(to, to), duration)


## Смена кадра: резкая или наплывом (dissolve) через нижний слой.
func _set_shot(index: int, start_scale: float, dissolve: bool = false) -> void:
	if _shot == null or index < 0 or index >= shots.size():
		return
	if dissolve and _shot_back != null:
		_shot_back.texture = shots[index]
		_shot_back.pivot_offset = _shot_back.size / 2.0
		_shot_back.scale = Vector2(start_scale, start_scale)
		_shot.modulate.a = 1.0
		var tween := create_tween()
		tween.tween_property(_shot, "modulate:a", 0.0, 0.7)
		await tween.finished
		_shot.texture = shots[index]
		_shot.scale = Vector2(start_scale, start_scale)
		_shot.pivot_offset = _shot.size / 2.0
		_shot.modulate.a = 1.0
		_shot_back.texture = null
		return
	_shot.texture = shots[index]
	_shot.pivot_offset = _shot.size / 2.0
	_shot.scale = Vector2(start_scale, start_scale)


## Тряска камеры: сила подхватывается _process и сама затухает.
func _shake(amplitude: float) -> void:
	_shake_power = amplitude


## Короткая серая вспышка — момент щелчка арбалета.
func _flash_once() -> void:
	if _flash == null:
		return
	var tween := create_tween()
	tween.tween_property(_flash, "color:a", 0.55, 0.06)
	tween.tween_property(_flash, "color:a", 0.0, 0.2)


## Моргание героя: короткие чёрные шторки после падения.
func _blink(times: int) -> void:
	for i in times:
		if _black == null:
			return
		_black.color.a = 0.85
		await _wait(0.10)
		var tween := create_tween()
		tween.tween_property(_black, "color:a", 0.0, 0.22)
		await tween.finished
		await _wait(0.14)


## Плавная установка непрозрачности цветного слоя.
func _fade_color(rect: ColorRect, target: float, duration: float) -> void:
	if rect == null:
		return
	var tween := create_tween()
	tween.tween_property(rect, "color:a", target, duration)
	await tween.finished
