@tool
class_name LangButton
extends Button

## Corner EN/RU language switch, the same button as in the Archive Keeper:
## it shows the language the game speaks now (RU or EN) and on press it
## switches to the other one, saves the choice to user://settings.cfg and
## asks every screen in Lang.RELOAD_GROUP to re-read its texts.
##
## The button lives in menu.tscn, demo_menu.tscn, scene_player.tscn,
## Main.tscn, level_select.tscn, prologue_2d.tscn; region_map and the village
## add it themselves, because those screens rebuild their children.

func _ready() -> void:
	Lang.ensure_loaded()
	focus_mode = Control.FOCUS_NONE
	_apply_style()
	_refresh_text()
	if not Engine.is_editor_hint() and not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)


## Same parchment button as the menus and the village use.
func _apply_style() -> void:
	UiStyle.style_button(self, 15)


## The label says which language the game speaks now: RU or EN.
func _refresh_text() -> void:
	Lang.ensure_loaded()
	text = "EN" if Lang.language == Lang.RU else "RU"
	tooltip_text = "Switch the language to English" if Lang.language == Lang.RU \
			else "Переключить язык на русский"


func _on_pressed() -> void:
	if Engine.is_editor_hint():
		return
	Lang.toggle()
	_refresh_text()
	var tree := get_tree()
	if tree != null:
		tree.call_group(Lang.RELOAD_GROUP, "_on_language_changed")
