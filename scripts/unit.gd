@tool
class_name Unit
extends Node2D

## Plate colours per faction: 0 = player (blue), 1 = enemy (red).
## Deliberately muted: the plate marks the side without shouting over the terrain.
const FACTION_COLOURS: Array[Color] = [
	Color(0.62, 0.72, 0.86),
	Color(0.86, 0.68, 0.64),
]
## Colours of the block mark: the same sides, but saturated, so the mark reads as
## a sign of the team instead of a tint of the terrain.
const BLOCK_COLOURS: Array[Color] = [
	Color(0.42, 0.68, 1.0),
	Color(1.0, 0.46, 0.36),
]

## Plate drawn under ordinary units - the light hexagon with a dark rim.
@export var plate_texture: Texture2D = preload("res://assets/tiles/plate_light.png")
## Plate drawn under the general - the outline of the star itself, so the
## commander is told apart by its own shape instead of by the hex.
@export var general_plate_texture: Texture2D = preload("res://assets/units/general_star_plate.png")
## Width of the icon in pixels. Kept just inside the plate, so the chip stays
## smaller than its hex and the colour of the terrain still shows around it.
@export var icon_width: float = 37.0:
	set(value):
		icon_width = maxf(value, 1.0)
		_apply_icon()
## Width of the ordinary plate in pixels. A map hex is 64 px wide: the plate fills
## it up to the health strip, so the colour of the faction is seen at once and a
## sliver of the terrain still shows around the strip.
@export var plate_width: float = 52.0
## Width of the general's star plate in pixels. It follows the icon, and the star
## outline inside the texture is already wider than the star itself, so a rim of
## the faction colour shows along the icon's outline.
@export var general_plate_width: float = 50.0
## Width of the health ring in pixels. Units hands this down together with the
## plate style, so the ring keeps following the plate when that changes. Together
## with the plate width it puts the strip right along the edge of the map hex.
@export var ring_width: float = 57.0:
	set(value):
		ring_width = maxf(value, 1.0)
		_apply_ring_width()

## How the block is shown: 0 - dome, 1 - shield, 2 - sparks. The value comes from
## the Units node, so a whole army changes its marks in one place.
@export_enum("Купол", "Щит", "Искры") var block_style: int = 0:
	set(value):
		block_style = value
		_apply_block_shield()

## What this unit is - pick one of the resources in res://data/units/.
@export var stats: UnitStats:
	set(value):
		stats = value
		_apply_stats()

## Светоч партии: юнит со stats.is_general носит звезду под фишкой, а бот бережёт
## своего Светоча и охотится за чужим. Исход боя звание не решает: сторона
## проигрывает, только когда все её юниты выведены из боя (решение автора
## 12.12.2026). Экспортировано, чтобы звание было видно в инспекторе.
@export var general: bool = false:
	set(value):
		general = value
		_apply_plate()

## 0 = player (blue plate), 1 = enemy (red plate).
@export var faction: int = 0:
	set(value):
		faction = value
		_apply_colours()

## Cell this unit stands on. Set it in the Inspector and the unit snaps to the
## hex centre in the editor as well.
@export var cell: Vector2i = Vector2i.ZERO:
	set(value):
		cell = value
		_snap_to_cell()

## Emitted when the walk animation reaches its hex.
signal walk_finished

## Seconds the unit spends gliding over one hex. 0 makes it snap at once.
@export var walk_duration: float = 0.4
## True while the walk animation is running.
var walking: bool = false

## Map the unit stands on. Resolved from the scene when left empty.
@export var grid: HexGrid
## Щиты в этом бою: встроенный щит юнита в блоке бережёт броню. Демо гасит щиты
## уровнем (LevelData.shields_enabled, ставит Units): тогда броня осыпается и у
## меча, а встроенная броня юнита остаётся (просьба автора 12.12.2026).
@export var shields_work: bool = true
## Стойка «Защита» в этом бою: меч может вставать в блок. Демо гасит стойку
## уровнем (LevelData.block_enabled, ставит Units), и тогда мечи в блок не
## встают и знака защиты нет (просьба автора 12.12.2026).
@export var block_enabled: bool = true

## Health left. Filled from the stats when they are assigned, and free to tweak in
## the Inspector to see the ring at different levels while editing.
@export var health: int = 0:
	set(value):
		health = maxi(value, 0)
		_apply_health()

## Walk animation, kept so a second move can take it over cleanly.
var _walk_tween: Tween

## Остаток хода, в полу-ОД (2 = одна ОД). Наполняется на свой ход и убывает на
## каждое действие; шаг, удар и блок платят своими ценами в полу-ОД. Считается
## как «полный запас минус потраченное» (см. refresh_od()).
var moves_left: int = 0:
	set(value):
		moves_left = maxi(value, 0)

## Бонусная ОД вил: выдаётся на весь ход, только если вилы начинают его в лесу.
## Вход в лес посреди хода бонуса не даёт - он придёт со следующего хода
## (уточнение автора 12.12.2026). Третья ОД тратится только на ходы внутри
## чащи: как только путь покидает лес, за ход разрешены обычные две ОД
## (см. MoveController._walk_fields).
var forest_od_active: bool = false
## Полу-ОД, потраченные на перемещения за этот ход: лесной потолок вил считает
## их вместе с новым путём. Удар и блок идут в общий счёт actions_used, сюда не
## попадают.
var move_points_used: int = 0


## Запас хода за ход, в полу-ОД: правило даёт две ОД, а вилам, начавшим ход в
## лесу, - лишнюю ОД (три; см. forest_od_active). Штраф блока оставляет одну ОД.
## Числа берутся из data/battle_rules.tres (правила «4 АС и 2 ОД», решение
## автора 12.12.2026).
func od_points() -> int:
	var rules := BattleRules.default_rules()
	var points: int = 4
	if rules != null:
		points = rules.od_per_unit * BattleRules.POINTS_PER_OD
		if forest_od_active and stats != null and stats.forest_bonus:
			points += rules.villager_forest_bonus_od * BattleRules.POINTS_PER_OD
	if block_penalty:
		# штраф блока: следующий ход стоит одной ОД
		points = BattleRules.POINTS_PER_OD
	return points


## Стоят ли вилы прямо сейчас в лесу.
func in_forest() -> bool:
	return stats != null and stats.forest_bonus and grid != null \
			and grid.terrain_at(cell) == "forest"


## Начало хода стороны: свежий счёт трат и решение о лесном бонусе. Лишнюю ОД
## вилы получают, только если начинают ход в лесу; вход в лес посреди хода даст
## бонус лишь на следующем ходу (уточнение автора 12.12.2026).
func begin_turn_od() -> void:
	forest_od_active = in_forest()
	move_points_used = 0
	moves_left = maxi(0, od_points())


## Пересчитывает остаток хода после трат: запас всегда «полный минус потраченное».
## Лесной бонус - состояние начала хода (forest_od_active), поэтому посреди хода
## он не появляется и не пропадает.
func refresh_od() -> void:
	moves_left = maxi(0, od_points() - actions_used)

## Полу-ОД, потраченные за этот ход. GameState обнуляет счётчик, когда ход
## стороны приходит снова, а MoveController отказывает юниту, когда запас ОД
## исчерпан (см. moves_left и od_points()). Сеттер сразу пересчитывает остаток:
## moves_left всегда «полный запас минус потраченное».
var actions_used: int = 0:
	set(value):
		actions_used = value
		moves_left = maxi(0, od_points() - actions_used)

## Ход стороны, потраченный на этого юнита: первое Действие юнита в ходу
## списывает один Ход стороны, второе идёт без него. GameState сбрасывает флаг,
## когда ход стороны приходит снова.
var activated: bool = false

## Светоч, объединивший этого юнита: пока ссылка жива, юнит ничего не тратит,
## идёт только вместе с ним и не бьёт. Связь снимается ударом по отряду, распадом
## после марша или гибелью Светоча.
var joined_to: Unit = null:
	set(value):
		if joined_to == value:
			return
		joined_to = value
		_apply_join_glow()


## Показывает или гасит золотое кольцо отряда: узел JoinGlow заводится на юните
## при первом объединении, дальше только включается и выключается.
func _apply_join_glow() -> void:
	var glow: JoinGlow = get_node_or_null("JoinGlow") as JoinGlow
	if joined_to != null and glow == null:
		glow = JoinGlow.new()
		glow.name = "JoinGlow"
		# кольцо идёт за плитой юнита, но поверх тайлов карты: show_behind_parent
		glow.show_behind_parent = true
		add_child(glow)
	if glow != null:
		glow.visible = joined_to != null

## Attack spent this turn: a unit strikes once. Cleared with the other counters.
var attacked: bool = false
## True while the unit is braced: blows land at half strength until its own next
## turn comes round. Купол над отрядом загорается вместе с этим флагом.
var blocking: bool = false:
	set(value):
		if blocking == value:
			return
		blocking = value
		_apply_block_shield()
## True on the turn that follows a block: that turn has only one action.
var block_penalty: bool = false
## Share of an incoming blow a braced unit still takes.
@export var block_multiplier: float = 0.5


func _ready() -> void:
	_snap_to_cell()
	_apply_stats()
	_apply_colours()
	_apply_ring_width()
	_apply_icon()
	_apply_block_shield()


## Health of an untouched unit, or 0 when no stats were assigned.
func max_health() -> int:
	return 0 if stats == null else stats.health


func speed() -> int:
	return 0 if stats == null else stats.speed


## Броня, которая ещё держится. Пока она цела, удар только царапает юнита, и лишь
## когда броня осыпалась, удары идут по здоровью целиком.
var armour_left: int = 0:
	set(value):
		armour_left = maxi(value, 0)


## Полный запас брони по данным юнита - для шкал и сводок.
func max_armour() -> int:
	return 0 if stats == null else stats.armour


## Удар другого юнита. Фланговый удар идёт мимо брони: обход стоит дорого, и
## доспех от него не спасает. Обычный удар сперва трещит броне (целая половина
## силы удара), и пока она держится, здоровье теряет только единицу. У мечника в
## блоке щит закрывает доспех: броня не осыпается вовсе - но только спереди
## (пока уровень не погасил щиты, как это делает демо).
## `power` - сила удара с учётом фланга, −1 значит "как есть".
## Возвращает снятую броню и здоровье.
func take_hit(attacker: Unit, power: int = -1, flanked: bool = false) -> Dictionary:
	if attacker == null or attacker.stats == null:
		return {"armour": 0, "health": 0}
	# удар по обороне оставляет короткую рябь по знаку блока
	if blocking:
		_flash_block_mark()
	return apply_hit(attacker.stats.attack if power < 0 else power, flanked)


## Что снимет удар этой силы: сколько брони и сколько здоровья, закроет ли удар
## щит. Тот же расчёт ведёт apply_hit, поэтому прогноз урона не может разойтись с
## настоящим ударом - по нему рисуется подсказка при наведении.
func hit_result(power: int, flanked: bool = false) -> Dictionary:
	var hit_power := maxi(power, 1)
	# фланг бьёт мимо брони: она не осыпается, а удар идёт по здоровью целиком
	if flanked:
		return {"armour": 0, "health": incoming_damage(hit_power), "shield": false}
	if armour_left > 0:
		if stats != null and stats.shield_holds_armour and shields_work and blocking:
			return {"armour": 0, "health": incoming_damage(1), "shield": true}
		var chipped := mini(armour_left, maxi(1, int(float(hit_power) / 2.0)))
		return {"armour": chipped, "health": incoming_damage(1), "shield": false}
	return {"armour": 0, "health": incoming_damage(hit_power), "shield": false}


## Применяет удар и возвращает те же числа, что обещает hit_result().
func apply_hit(power: int, flanked: bool = false) -> Dictionary:
	var result := hit_result(power, flanked)
	armour_left -= int(result["armour"])
	health -= int(result["health"])
	return result


## Сколько здоровья дойдёт до юнита: блок режет удар вдвое, а больше своего
## здоровья юнит не теряет - ровно это число вернёт take_damage().
func incoming_damage(amount: int) -> int:
	var incoming := maxi(amount, 0)
	if blocking and incoming > 0:
		incoming = maxi(1, ceili(float(incoming) * block_multiplier))
	return mini(incoming, health)


## Короткая рябь по знаку блока: юнит получил удар, стоя в обороне.
func _flash_block_mark() -> void:
	var shield := get_node_or_null("BlockShield") as BlockShield
	if shield != null:
		shield.flash()


## Applies damage, never below zero. A braced unit takes half of the blow, which
## is what makes entering a fight and waiting for the strike worth it. Returns
## how much was really taken, so the log tells the truth about blocked blows.
func take_damage(amount: int) -> int:
	var taken := incoming_damage(amount)
	health = maxi(0, health - taken)
	return taken


## Средний урон этого юнита по другому - оценка для ИИ, а не точная цифра.
func average_damage_against(other: Unit) -> float:
	if stats == null or other == null or other.stats == null:
		return 0.0
	return stats.average_damage_against(other.stats)


## Сколько здоровья снимет один удар этого юнита по цели: пока у той цела броня -
## единица, иначе вся атака целиком. По этому числу бот решает, добивает ли удар.
func expected_health_damage(other: Unit) -> int:
	if other != null and other.armour_left > 0:
		return 1
	return 0 if stats == null else stats.attack


## True when the unit has nothing left to fight with.
func is_dead() -> bool:
	return health <= 0


func _snap_to_cell() -> void:
	if grid == null:
		grid = _find_grid()
	if grid == null or not is_inside_tree():
		return
	global_position = grid.hex_to_world(cell)


func _apply_stats() -> void:
	# звание Светоча приходит из статов; способности у юнита свои
	general = stats != null and stats.is_general
	_apply_plate()
	# a fresh unit starts untouched; a value set in the Inspector is kept
	if health <= 0:
		health = max_health()
	if armour_left <= 0:
		armour_left = max_armour()
	_apply_health()
	var body := get_node_or_null("Body") as Sprite2D
	if body == null:
		return
	body.texture = null if stats == null else stats.icon
	_apply_icon()
	# kept for debug output and tests: "Светоч  hp 12  atk 6  arm 6  spd 1"
	set_meta("summary", "" if stats == null else stats.summary())


## Passes the health left to the ring around the icon.
func _apply_health() -> void:
	var ring := get_node_or_null("HealthRing") as HealthRing
	if ring == null:
		return
	ring.set_health(health, max_health())


## Passes the ring width down to the health ring around the icon.
func _apply_ring_width() -> void:
	var ring := get_node_or_null("HealthRing") as HealthRing
	if ring != null:
		ring.width = ring_width


## Glides the unit along `points` - the whole path, starting with the hex it came
## from. The rules have already moved `cell` and spent its ОД: the board updates
## at once, and only the picture lags behind, so a freed hex can be taken by the
## second action while the first unit is still visibly walking.
func animate_walk(points: Array[Vector2i], from_world: Vector2) -> void:
	if _walk_tween != null and _walk_tween.is_valid():
		_walk_tween.kill()
	walking = false
	if grid == null or walk_duration <= 0.0 or points.size() < 2 or not is_inside_tree():
		if grid != null:
			global_position = grid.hex_to_world(cell)
		walk_finished.emit()
		return
	global_position = from_world
	walking = true
	_walk_tween = create_tween()
	_walk_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for index in range(1, points.size()):
		_walk_tween.tween_property(self, "global_position", grid.hex_to_world(points[index]), walk_duration)
	_walk_tween.finished.connect(_on_walk_finished)


func _on_walk_finished() -> void:
	walking = false
	walk_finished.emit()


## Scales the icon so it sits inside the plate.
func _apply_icon() -> void:
	var body := get_node_or_null("Body") as Sprite2D
	if body == null or body.texture == null:
		return
	body.scale = Vector2.ONE * (icon_width / float(body.texture.get_width()))


## The general gets a star-shaped plate, everyone else the hexagon. Both keep
## the faction colour, and the plate is scaled so it matches the map hex.
func _apply_plate() -> void:
	var plate := get_node_or_null("Plate") as Sprite2D
	if plate == null:
		return
	var star: bool = general
	var texture: Texture2D = general_plate_texture if star else plate_texture
	var width: float = general_plate_width if star else plate_width
	plate.texture = texture
	if texture != null and width > 0.0:
		plate.scale = Vector2.ONE * (width / float(texture.get_width()))


func _apply_colours() -> void:
	var plate := get_node_or_null("Plate") as Sprite2D
	if plate == null:
		return
	plate.modulate = FACTION_COLOURS[faction % FACTION_COLOURS.size()]


## Block mark: it burns while the unit holds the block, in the colour of its own
## team. The dome, the shield or the sparks are chosen by `block_style`, and the
## mark appears with a short turn.
func _apply_block_shield() -> void:
	var shield := get_node_or_null("BlockShield") as BlockShield
	if shield == null:
		return
	shield.style = block_style as BlockShield.Style
	shield.colour = BLOCK_COLOURS[faction % BLOCK_COLOURS.size()]
	shield.visible = blocking
	if not blocking:
		return
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	shield.scale = Vector2(0.35, 0.35)
	var tween := create_tween()
	tween.tween_property(shield, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _find_grid() -> HexGrid:
	var node: Node = get_parent()
	while node != null:
		var found := node.get_node_or_null("HexGrid") as HexGrid
		if found != null:
			return found
		node = node.get_parent()
	return null