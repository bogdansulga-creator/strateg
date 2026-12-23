@tool
class_name DemoScript
extends Resource

## Сценарий демо: блоки от эпилога до конца демо, по порядку — эпилог, сцены и
## бои главы 0. Это данные: заголовок и текст каждого блока автор правит в
## инспекторе, экран «Сценарий демо» показывает блоки списком и листает их.
## Диалоги живут прямо в тексте блока: когда реплики написаны и утверждены, они
## просто лягут сюда, без сцен и картинок.

## Виды блока: 0 - глава-заголовок, 1 - сцена, 2 - бой, 3 - эпилог.
enum Kind { CHAPTER, SCENE, BATTLE, EPILOGUE }

## Как называть вид блока в списке и читалке.
const KIND_NAMES: Array[String] = ["Глава", "Сцена", "Бой", "Эпилог"]

## У блока-боя: текст — план сборки для автора, а не реплики игроку; плеер
## показывает такую карточку с кнопкой «В бой». Статус плана — служебный слой.
const BATTLE_STATUS := "План"

## Блоки сценария по порядку. Каждый: {"kind": int, "title": String,
## "status": String, "text": String, "level_id": String}. status — «План»,
## «Черновик» или «Утверждено»; у боёв заполнен level_id — он ведёт к
## собранному уровню в data/levels (пусто: бой ещё не собран). У сцен level_id
## может вести к мини-бою обучения («Подойти к коню», «2–3 шага»): плеер сцен
## играет такой бой прямо посреди сцены и возвращается к тексту.
@export var entries: Array[Dictionary] = []


## Сколько блоков в сценарии.
func count() -> int:
	return entries.size()


## Номер блока с этим level_id: бой кампании или мини-бой обучения внутри
## сцены. -1: блока с таким уровнем нет.
func battle_index(level_id: String) -> int:
	if level_id.is_empty():
		return -1
	for i in entries.size():
		if level_id_at(i) == level_id:
			return i
	return -1


## Блок, который играется сразу после боя с этим level_id: сцена-продолжение
## или следующий бой. -1: бой последний или не найден.
func index_after_battle(level_id: String) -> int:
	var battle := battle_index(level_id)
	if battle < 0 or battle + 1 >= entries.size():
		return -1
	return battle + 1


## Блок номером index (0...count-1). Пусто: такого номера нет.
func entry_at(index: int) -> Dictionary:
	if index < 0 or index >= entries.size():
		return {}
	return entries[index]


## Вид блока номером index: Kind. По умолчанию — сцена.
func kind_at(index: int) -> int:
	return int(entry_at(index).get("kind", Kind.SCENE))


## Подпись вида блока: «Сцена», «Бой» и так далее.
func kind_name(index: int) -> String:
	return KIND_NAMES[clampi(kind_at(index), 0, KIND_NAMES.size() - 1)]


## Заголовок блока.
func title_at(index: int) -> String:
	return String(entry_at(index).get("title", ""))


## Текст блока: описание сцены и диалог.
func text_at(index: int) -> String:
	return String(entry_at(index).get("text", ""))


## id собранного уровня у боя. Пусто: бой ещё не собран.
func level_id_at(index: int) -> String:
	return String(entry_at(index).get("level_id", ""))


## Статус текста блока: «План», «Черновик» или «Утверждено». Пусто — «План».
func status_at(index: int) -> String:
	var value := String(entry_at(index).get("status", ""))
	return value if not value.is_empty() else "План"
