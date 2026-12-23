@tool
class_name Lang
extends RefCounted

## RU/EN switch for the demo, the same approach as in the Archive Keeper:
## Russian stays the source of truth in data and scenes, English lives in a
## RU -> EN dictionary (res://locale/lang_en.gd) and is applied at display
## time. The chosen language is kept in user://settings.cfg; the default comes
## from the system locale (a Russian system gives RU, anything else EN).
##
## How to use:
##  - call Lang.screen_ready(self) in a screen's _ready() (runtime only);
##  - wrap display strings with Lang.l(...) where they are composed:
##    Lang.l("Ход: %s  |  ход №%d  |  АС: %d/%d") % [name, turn, left, per];
##  - screens with live texts implement _on_language_changed(): the language
##    button calls it through the group after the switch;
##  - Lang.apply(node) walks a subtree and translates static texts in place.

const RU := "ru"
const EN := "en"
## Group of screens the language button asks to refresh.
const RELOAD_GROUP := "lang_refresh"
## The dictionary itself: preloaded by path, so it works before the editor
## class cache knows the LangEn name.
const _EN := preload("res://locale/lang_en.gd")

## File the choice lives in. Tests point it at their own file.
static var settings_path: String = "user://settings.cfg"
const SETTINGS_SECTION := "ui"
const SETTINGS_KEY := "language"

## Current language: "" until _ensure() reads the settings.
static var language: String = ""
static var _loaded := false


## Reads the language once: settings file first, system locale as the default.
## In the editor the language is always RU: the author works with Russian texts.
static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	if Engine.is_editor_hint():
		language = RU
		return
	var code := ""
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		code = String(config.get_value(SETTINGS_SECTION, SETTINGS_KEY, ""))
	if code != RU and code != EN:
		var system := OS.get_locale_language().to_lower()
		code = RU if system.begins_with("ru") else EN
	language = code


## Forgets the cached language: for tests that change the settings file.
static func reset_cache() -> void:
	_loaded = false
	language = ""


## Public name for the lazy read: the language button needs the current
## language even before anything has been translated.
static func ensure_loaded() -> void:
	_ensure()


## Is English chosen now.
static func is_en() -> bool:
	_ensure()
	return language == EN


## The main lookup: an exact Russian string -> its English text in EN,
## the same string in RU. Unknown strings come back untouched.
static func l(text: String) -> String:
	if text.is_empty():
		return text
	_ensure()
	if language != EN:
		return text
	if _EN.STRINGS.has(text):
		return String(_EN.STRINGS[text])
	return text


## Switches to the other language and saves the choice.
static func toggle() -> void:
	_ensure()
	set_language(EN if language == RU else RU)


## Applies and saves a language. Unknown codes fall back to RU.
static func set_language(code: String) -> void:
	_ensure()
	var wanted := EN if code == EN else RU
	if wanted == language:
		return
	language = wanted
	_save_language()


static func _save_language() -> void:
	if Engine.is_editor_hint():
		return
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, language)
	config.save(settings_path)


## Called by a screen's _ready(): reads the language once, translates the
## static texts of the screen when EN is on, and puts the screen into the
## reload group when it has _on_language_changed().
static func screen_ready(screen: Node) -> void:
	_ensure()
	if Engine.is_editor_hint():
		return
	if language == EN:
		apply(screen)
	if screen.has_method("_on_language_changed") and not screen.is_in_group(RELOAD_GROUP):
		screen.add_to_group(RELOAD_GROUP)


## Walks a subtree and translates (EN) or restores (RU) static texts of
## Labels and Buttons in place. Strings set by code live in _on_language_changed.
static func apply(root: Node) -> void:
	_ensure()
	if root == null or Engine.is_editor_hint():
		return
	_walk(root)


static func _walk(node: Node) -> void:
	_swap(node)
	for child in node.get_children():
		_walk(child)


static func _swap(node: Node) -> void:
	if node is Button:
		_swap_property(node, "text")
		_swap_property(node, "tooltip_text")
	elif node is Label:
		_swap_property(node, "text")


static func _swap_property(node: Node, property: String) -> void:
	var current := String(node.get(property))
	if current.is_empty():
		return
	var meta := "lang_ru_" + property
	if language == EN:
		if _EN.STRINGS.has(current):
			node.set_meta(meta, current)
			node.set(property, String(_EN.STRINGS[current]))
	else:
		if node.has_meta(meta):
			var ru := String(node.get_meta(meta))
			if current == String(_EN.STRINGS.get(ru, "")):
				node.set(property, ru)
