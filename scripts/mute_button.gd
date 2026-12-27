@tool
class_name MuteButton
extends Button

## Кнопка «Звук вкл/выкл» в меню: одним нажатием тихо или громко, как в
## Archive Keeper. Состояние живёт в GameSettings (user://settings.cfg, на вебе
## дублируется в localStorage браузера) и потому помнится между запусками; сам
## звук глушит шину Master, поэтому молчат и музыка, и шаги, и клики.
##
## Кнопка стоит в menu.tscn рядом с переключателем языка и работает при паузе
## титульного оверлея так же, как всё меню.

func _ready() -> void:
	Lang.screen_ready(self)
	focus_mode = Control.FOCUS_NONE
	_apply_style()
	_refresh_text()
	if not Engine.is_editor_hint() and not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)


## Та же пергаментная кнопка, что у меню и переключателя языка.
func _apply_style() -> void:
	UiStyle.style_button(self, 15)


## Надпись говорит, что со звуком сейчас и что будет по нажатию.
func _refresh_text() -> void:
	Lang.ensure_loaded()
	var on := not GameSettings.muted()
	text = Lang.l("Звук: вкл") if on else Lang.l("Звук: выкл")
	tooltip_text = Lang.l("Звук включён — нажми, чтобы выключить") if on \
			else Lang.l("Звук выключен — нажми, чтобы включить")


func _on_pressed() -> void:
	if Engine.is_editor_hint():
		return
	GameSettings.set_muted(not GameSettings.muted())
	_refresh_text()


## Язык переключён: надпись и подсказка собираются заново.
func _on_language_changed() -> void:
	_refresh_text()
