@tool
class_name UnitStats
extends Resource

## Name shown in the UI.
@export var display_name: String = "Unit"
## Icon drawn on the hex.
@export var icon: Texture2D
## True for the army commander ("Светоч"): one per army, placed in the middle
## of its band and used as the rally point.
@export var is_general := false

@export_group("Combat")
## Health points (Здоровье).
@export var health: int = 5
## Damage of one attack (Атака).
@export var attack: int = 4
## Flat damage reduction (Броня). 0 = no armour. Под ударами броня осыпается, и
## когда её не осталось, удары идут по здоровью целиком (see Unit.take_hit()).
@export var armour: int = 0

## Щит: пока юнит стоит в блоке, его броня не осыпается вообще. Есть только у
## мечников - щит закрывает доспех, поэтому в обороне они держат лучше всех.
@export var shield_holds_armour: bool = false
## Право вставать в блок: щит есть только у мечей, поэтому и оборону держат
## только они. Остальные отряды в блок не встают вовсе.
@export var can_block: bool = false
## Cells moved per turn (Скорость).
@export var speed: int = 1
## May walk away from a hex that touches an enemy (Отход из боя). Everyone else
## is held in place once the lines meet, so choosing to engage is final - the
## militia is the only unit that can slip back out.
@export var can_disengage: bool = false
## Конница: вход и выход в лес стоят по две ОД, спуск с холма бонуса не даёт.
@export var is_cavalry: bool = false
## Легконогие: вилам в лесу даётся лишняя ОД (в лесу у них три ОД). Бонус
## действует, пока юнит стоит в лесу.
@export var forest_bonus: bool = false
## Бесстрашные: рыцари не боятся превосходящих сил. Бот ведёт их в бой даже без
## соседа рядом, и они ходят по одиночке, не дожидаясь подкрепления.
@export var fearless: bool = false

@export_group("Notes")
## Ability text from the design table.
@export_multiline var ability: String = ""


## Сколько урона удар снимает с брони цели: целая половина атаки. Вилы и меч -
## по 2, Светоч и рыцари - по 3.
func armour_damage() -> int:
	return maxi(1, int(float(attack) / 2.0))


## Сколько ударов нужно, чтобы уничтожить юнита с такими данными: сначала броня
## трещит (по armour_damage за удар), потом удары идут по здоровью целиком.
func hits_to_kill_from(attacker: UnitStats) -> int:
	var break_hits := ceili(float(armour) / float(attacker.armour_damage()))
	var health_left := maxi(1, health - break_hits)
	return break_hits + ceili(float(health_left) / float(attacker.attack))


## Средний урон за удар: считает и фазу, когда броня только трещит, и фазу, когда
## удар идёт по здоровью. Оценка для ИИ и сводок, а не точная цифра.
func average_damage_against(target: UnitStats) -> float:
	if target == null:
		return float(attack)
	var break_hits := ceili(float(target.armour) / float(armour_damage()))
	if break_hits <= 0:
		return float(attack)
	var health_left := maxi(1, target.health - break_hits)
	var total := break_hits + ceili(float(health_left) / float(attack))
	return float(target.health) / float(total)


## Short one-line summary for tooltips and debug output.
func summary() -> String:
	return "%s  hp %d  atk %d  arm %d  spd %d" % [display_name, health, attack, armour, speed]