class_name CampaignProgress
extends RefCounted

## Память кампании между запусками: какие уровни пройдены и на каком игрок
## остановился. Живёт в user://campaign_progress.json, чтобы «Продолжить» в меню
## возвращало в последний бой, а не в начало.
##
## Путь параметром: тесты пишут в свой файл и не трогают сохранение игрока.

const PATH := "user://campaign_progress.json"


## Пройденные уровни и последний открытый: {"completed": [...], "last": "..."}.
static func load_data(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"completed": [], "last": ""}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"completed": [], "last": ""}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"completed": [], "last": ""}
	return parsed


## Записывает пройденный уровень: он попадает в список, «последний» обновляется.
static func complete(level_id: String, path: String = PATH) -> void:
	if level_id.is_empty():
		return
	var data := load_data(path)
	var done: Array = data.get("completed", [])
	if not done.has(level_id):
		done.append(level_id)
	data["completed"] = done
	data["last"] = level_id
	_save(data, path)


## Идентификатор последнего пройденного уровня. Пусто: кампания не начата.
static func last_id(path: String = PATH) -> String:
	return String(load_data(path).get("last", ""))


## Список пройденных уровней по порядку прохождения.
static func completed(path: String = PATH) -> Array:
	return load_data(path).get("completed", [])


static func _save(data: Dictionary, path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))