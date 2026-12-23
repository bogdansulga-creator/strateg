class_name MapSpot
extends Resource

## Дело места на карте земли: где игрока ждёт уровень или сцена.
## Карта обводит такое место золотым гексом, и щелчок по гексу открывает дело.
## Расставляется в инспекторе `region_map.tscn` — место, цель и подпись.

## Имя места на карте: точь-в-точь как подпись места в данных земли. Пусто —
## дело ставится точкой по полю `position`.
@export var place: String = ""
## Точка дела на листе в долях (0…1), когда оно не привязано к месту.
@export var position: Vector2 = Vector2.ZERO
## Дело места: `*.tres` — уровень (`LevelData`, играет через сцену боя),
## `*.tscn` — сцена сама по себе.
@export_file("*.tres", "*.tscn") var target: String = ""
## Подпись дела для панели и подсказки. Пусто — возьмётся имя файла.
@export var note: String = ""


## Подпись дела: своя или из имени файла-цели.
func caption() -> String:
	if note != "":
		return note
	return target.get_file().get_basename()
