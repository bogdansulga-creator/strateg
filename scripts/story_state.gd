class_name StoryState
extends RefCounted

## Память демо между сценами и боями: флаги выборов (похоронил коня, сытный
## ужин), монеты и предметы, а также место игрока в сценарии (номер блока).
## Живёт в user://demo_state.json, чтобы плеер сцен и бои читали одни данные.
##
## Путь параметром: тесты пишут в свой файл и не трогают сохранение игрока.
## Файл — один словарь: {"flags": [...], "coins": 0, "items": [...],
## "script_index": 0, "script_step": -1}.

const PATH := "user://demo_state.json"

## Имя флага «похоронил коня»: по нему Ирма даёт мясо без денег.
const HORSE_BURIED := "horse_buried"
## Имя флага «сытный ужин»: бафф «Сытость» на следующий бой.
const SATIETY := "satiety"


## Свежая память: демо ещё не начато.
static func empty_state() -> Dictionary:
	return {"flags": [], "coins": 0, "items": [], "script_index": 0, "script_step": -1}


## Читает память. Битый или пропавший файл — свежая память.
static func load_data(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return empty_state()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return empty_state()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return empty_state()
	var data: Dictionary = parsed
	var fresh := empty_state()
	for key in fresh.keys():
		if not data.has(key):
			data[key] = fresh[key]
			continue
		var want := typeof(fresh[key])
		var got := typeof(data[key])
		# JSON читает все числа как float: монеты и номер блока возвращаем в int
		if want == TYPE_INT and got == TYPE_FLOAT:
			data[key] = int(data[key])
		elif want != got:
			data[key] = fresh[key]
	return data


## Записывает память целиком.
static func save_data(data: Dictionary, path: String = PATH) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))


## Имена взведённых флагов.
static func flag_names(path: String = PATH) -> Array:
	return load_data(path).get("flags", [])


## Взведён ли флаг.
static func has_flag(name: String, path: String = PATH) -> bool:
	return flag_names(path).has(name)


## Взводит флаг: второй раз ничего не меняет.
static func set_flag(name: String, path: String = PATH) -> void:
	if name.is_empty():
		return
	var data := load_data(path)
	var list: Array = data.get("flags", [])
	if not list.has(name):
		list.append(name)
	data["flags"] = list
	save_data(data, path)


## Гасит флаг. Флага нет — файл не трогается.
static func clear_flag(name: String, path: String = PATH) -> void:
	var data := load_data(path)
	var list: Array = data.get("flags", [])
	if not list.has(name):
		return
	list.erase(name)
	data["flags"] = list
	save_data(data, path)


## Снимает флаг и говорит, был ли он: так одноразовые баффы живут ровно один бой.
static func consume_flag(name: String, path: String = PATH) -> bool:
	if not has_flag(name, path):
		return false
	clear_flag(name, path)
	return true


## Монеты героя.
static func coins(path: String = PATH) -> int:
	return int(load_data(path).get("coins", 0))


## Начисляет (delta) монет: долг ниже нуля не уходит.
static func add_coins(delta: int, path: String = PATH) -> int:
	var data := load_data(path)
	var total: int = maxi(0, int(data.get("coins", 0)) + delta)
	data["coins"] = total
	save_data(data, path)
	return total


## Предметы героя: «Кожаное седло» и прочее.
static func items(path: String = PATH) -> Array:
	return load_data(path).get("items", [])


## Кладёт предмет в заплечную сумку: второй раз ничего не меняет.
static func add_item(item: String, path: String = PATH) -> void:
	if item.is_empty():
		return
	var data := load_data(path)
	var list: Array = data.get("items", [])
	if not list.has(item):
		list.append(item)
	data["items"] = list
	save_data(data, path)


## Номер блока сценария, на котором остановился игрок (для «Продолжить»).
static func script_index(path: String = PATH) -> int:
	return int(load_data(path).get("script_index", 0))


## Запоминает место в сценарии.
static func set_script_index(index: int, path: String = PATH) -> void:
	var data := load_data(path)
	data["script_index"] = maxi(0, index)
	save_data(data, path)


## Номер шага внутри блока, после которого игрок ушёл в бой или катсцену.
## -1: шага нет, блок играется с начала. Возврат из боя продолжает блок
## с этого места — развилка у коня после мини-боя больше не теряется.
static func script_step(path: String = PATH) -> int:
	return int(load_data(path).get("script_step", -1))


## Запоминает шаг внутри блока (-1: шага нет).
static func set_script_step(step: int, path: String = PATH) -> void:
	var data := load_data(path)
	data["script_step"] = step
	save_data(data, path)


## Забывает всё: демо начинается с чистого листа.
static func reset(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
