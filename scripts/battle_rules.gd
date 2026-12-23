@tool
class_name BattleRules
extends Resource

## Числа новых правил движения и боя «4 АС и 2 ОД» (решение автора 12.12.2026).
## Один ресурс на все числа: крутите их в инспекторе или в data/battle_rules.tres,
## а код читает их на каждом шаге. Старая модель полшага сохранена черновиком в
## docs/design.md, раздел 5.1.
##
## Движение считается в полу-ОД: 2 полу-ОД = одна ОД. Полу-ОД - целые числа,
## поэтому позиция юнита всегда стоит в центре гекса, а дробных мест на карте не
## бывает. 2 полу-ОД - гекс поля пехоте; коннице гекс поля стоит 1 полу-ОД.

## Сколько полу-ОД в одной ОД.
const POINTS_PER_OD := 2

## Общий набор чисел, закэшированный на запуск: его читают и GameState, и юнит
## без сцены.
static var _default: BattleRules


## Общий набор чисел: res://data/battle_rules.tres.
static func default_rules() -> BattleRules:
	if _default == null:
		_default = load("res://data/battle_rules.tres") as BattleRules
	return _default


## Полу-ОД словами: «0.5», «1», «2». Для подсказок цены и счётчиков ОД.
static func od_text(points: int) -> String:
	if points <= 0:
		return "0"
	if points % POINTS_PER_OD == 0:
		@warning_ignore("integer_division")
		return str(points / POINTS_PER_OD)
	return "%.1f" % (float(points) / float(POINTS_PER_OD))


@export_group("Ход")
## АС (активации солдата) за ход: столько юнитов сторона задействует.
@export var activations_per_turn: int = 4
## ОД (очки действия) у одного юнита за ход.
@export var od_per_unit: int = 2

@export_group("Лес")
## Лишние ОД вилам, если они начинают ход в лесу: в лесу у вил три ОД. Третья
## ОД тратится только на ходы внутри чащи - из леса за ход видно не больше
## обычных двух ОД; вход в лес посреди хода бонуса не даёт.
@export var villager_forest_bonus_od: int = 1
## Вход и выход кавалерии в лес: столько ОД стоит пересечь границу леса.
@export var cavalry_forest_border_od: int = 2

@export_group("Река")
## Вход в реку.
@export var river_enter_od: int = 1
## Выход из реки на берег.
@export var river_exit_od: int = 1
## Ход вдоль реки за гекс.
@export var river_step_od: int = 1
## Доля здоровья: ниже неё юнит в воде гибнет («уносит река»).
@export_range(0.05, 0.95, 0.05) var river_death_share: float = 0.3
## Надбавка удару с суши по юниту в воде: +25%.
@export_range(0.0, 1.0, 0.05) var land_to_water_bonus: float = 0.25

@export_group("Холмы")
## Вход поле-холм.
@export var hill_enter_od: int = 2
## Ход внутри холма и холм-вершина.
@export var hill_step_od: int = 2
## Сход с холма на поле: весь спуск за это число ОД.
@export var hill_descent_od: int = 1
