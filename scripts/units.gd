@tool
class_name Units
extends Node2D

## Unit types to place, in any order - the same type may appear several times.
## Left empty, the default company from the design table is used:
## 1 general, 6 pitchforks, 4 swords, 2 knights (13 units).
## Строй: вилы стеной в первом ряду, мечи и Светоч во втором, конница по флангам.
@export var army: Array[UnitStats] = []:
	set(value):
		army = value
		if is_inside_tree():
			refresh()

## Rows that belong to the player (the bottom green band of the map).
@export var player_rows := Vector2i(8, 11)
## Rows that belong to the enemy (the top green band of the map).
@export var enemy_rows := Vector2i(0, 3)
## Seed for the army layout. 0 means a fresh random arrangement on every run, so
## matches do not all open with the same picture. Set a number to repeat one
## arrangement - useful in tests and when a scene is being checked.
@export var layout_seed: int = 0
## Как строится расстановка: сплошной строй стеной (как раньше), три группы или
## четыре группы. Группы стоят с проходами в полосе: у армии есть место для
## манёвра, а не одна сплошная стена.
@export_enum("Строй стеной", "Три группы", "Четыре группы") var deployment: int = 0
## Seed the layout is built from when layout_seed is 0. Filled on first use, so
## one match keeps one arrangement.
var _random_seed: int = 0
## Щиты в этом бою: встроенный щит юнита в блоке бережёт броню. Уровень может
## погасить их (демо гасит — решение автора 12.12.2026), тогда броня осыпается и
## у мечей, а встроенная броня юнита остаётся.
@export var shields_work: bool = true
## Стойка «Защита» в этом бою. Уровень может погасить её (демо гасит — решение
## автора 12.12.2026): мечи не встают в блок.
@export var block_enabled: bool = true
## Доля здоровья героя на старте боя: демо (0.75) входит в бой раненым — рана
## героя после засады (решение автора 13.12.2026). Рана ложится ровно на один
## свой меч (герой); остальные мечи, вилы и светочи отдохнули.
@export_range(0.1, 1.0, 0.05) var start_health_share: float = 1.0
## Бафф «Сытость»: доля здоровья, которую сытный ужин добавляет раненому герою
## на один бой (решение автора 14.12.2026). Ставит LevelLoader, когда в памяти
## демо (StoryState) взведён флаг «satiety»; флаг сгорает победой в бою.
## Герой с раной 0.75 и сытостью 0.15 входит в бой с 0.90 здоровья.
@export_range(0.0, 0.5, 0.05) var satiety_bonus: float = 0.0
## Scene instantiated for every unit.
@export var unit_scene: PackedScene
## Map to place the armies on. Resolved from the sibling "HexGrid" when empty.
@export var grid: HexGrid
## Place both armies when the game starts.
@export var spawn_on_ready := true
## Also show the armies in the editor. These previews are never saved into the scene.
@export var preview_in_editor := true

@export_group("Plate style")
## Faction plate handed to every unit this node creates. Keeping the style here
## changes the look of a whole army from one place.
@export var plate_texture: Texture2D = preload("res://assets/tiles/plate_light.png")
## Plate handed to the general - the star outline instead of the hexagon.
@export var general_plate_texture: Texture2D = preload("res://assets/units/general_star_plate.png")
## Width of the icon in pixels, kept just inside the plate.
@export var icon_width: float = 37.0
## Width of the ordinary plate in pixels. A map hex is 64 px wide: the plate fills
## it up to the health strip, so the colour of the faction shows at once and a
## sliver of the terrain still shows around the strip.
@export var plate_width: float = 52.0
## Width of the general's star plate in pixels.
@export var general_plate_width: float = 50.0
## The health ring is this many pixels wider than the plate, so the strip runs
## along the plate's outline. Change the plate width and the ring follows along.
@export var ring_margin: float = 5.0

## How the block is shown on every unit of the army: 0 - dome, 1 - shield,
## 2 - sparks. One place to change the mark of the whole army.
@export_enum("Купол", "Щит", "Искры") var block_style: int = 0
## Seconds a unit spends gliding over one hex. Bigger values make the moves
## easier to follow; 0 makes units jump to their hex at once.
@export var walk_duration: float = 0.4

const UNIT_GENERAL := preload("res://data/units/general.tres")
const UNIT_PITCHFORK := preload("res://data/units/pitchfork.tres")
const UNIT_SWORD := preload("res://data/units/sword.tres")
const UNIT_KNIGHT := preload("res://data/units/knight.tres")

## Ранен ли уже герой в этом бою: рана ложится ровно на один свой меч.
var _hero_wounded := false


func _ready() -> void:
	if grid == null:
		grid = get_node_or_null("../HexGrid") as HexGrid
	if grid != null and not grid.spawn_cells_changed.is_connected(_on_grid_changed):
		grid.spawn_cells_changed.connect(_on_grid_changed)
	if grid != null and not grid.layout_changed.is_connected(_on_grid_layout_changed):
		# смена карты двигает гексы: фишки возвращаются на их центры
		grid.layout_changed.connect(_on_grid_layout_changed)
	if Engine.is_editor_hint():
		if preview_in_editor:
			refresh()
		return
	if spawn_on_ready:
		refresh()


## The company from the design table: 1 general, 6 pitchforks, 4 swords, 2 knights.
func default_army() -> Array[UnitStats]:
	var result: Array[UnitStats] = [UNIT_GENERAL]
	for i in 6:
		result.append(UNIT_PITCHFORK)
	for i in 4:
		result.append(UNIT_SWORD)
	for i in 2:
		result.append(UNIT_KNIGHT)
	return result


## Rebuilds both armies: the player in the bottom band, the enemy in the top one.
func refresh() -> void:
	if not is_inside_tree():
		return
	clear()
	_hero_wounded = false
	var list := army if not army.is_empty() else default_army()
	_place_army(0, player_rows, list)
	_place_army(1, enemy_rows, list)


## Every unit currently on the map.
func all_units() -> Array[Unit]:
	var result: Array[Unit] = []
	for child in get_children():
		var unit := child as Unit
		if unit != null:
			result.append(unit)
	return result


## Units of one faction only.
func units_of(faction: int) -> Array[Unit]:
	return all_units().filter(func(unit: Unit) -> bool: return unit.faction == faction)


## Юнит, стоящий на `cell`, или null.
func unit_at_cell(cell: Vector2i) -> Unit:
	for unit in all_units():
		if unit.cell == cell:
			return unit
	return null


## Кладёт одного юнита по щелчку конструктора: клетка должна быть на карте,
## проходимой и свободной. Возвращает созданного юнита или null.
func place_unit(stats: UnitStats, cell: Vector2i, faction: int) -> Unit:
	if grid == null or unit_scene == null or stats == null:
		return null
	if not grid.has_hex(cell) or grid.move_cost_at(cell) <= 0:
		return null
	if unit_at_cell(cell) != null:
		return null
	return _spawn(stats, cell, faction)


## Убирает юнита с клетки: True, когда кто-то стоял. Для конструктора, без
## эффектов гибели: это правка расстановки, а не бой.
func remove_unit_at(cell: Vector2i) -> bool:
	var unit := unit_at_cell(cell)
	if unit == null:
		return false
	remove_child(unit)
	unit.queue_free()
	return true


## Removes every spawned unit.
func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _on_grid_changed() -> void:
	if Engine.is_editor_hint():
		if preview_in_editor:
			refresh()
	elif spawn_on_ready:
		refresh()


## Карта поехала: слой центрируется заново при смене раскладки, и фишки без
## этого остаются на старых местах - карта с отрядами идёт «в разнобой»
## (грабли песочницы, замечены автором).
func _on_grid_layout_changed() -> void:
	snap_to_cells()


## Возвращает всех юнитов на центры их гексов.
func snap_to_cells() -> void:
	if grid == null:
		return
	for unit in all_units():
		unit.global_position = grid.hex_to_world(unit.cell)


## Seed the layout is built from: the exported one, or a random one when it is 0.
## The random seed is picked once per run, so a whole match keeps its arrangement
## while every new launch looks different.
func active_seed() -> int:
	if layout_seed != 0:
		return layout_seed
	if _random_seed == 0:
		_random_seed = randi()
	return _random_seed


## Эталонная ширина карты, под которую заданы колонки строя. На карте шире
## строй сдвигается к центру: колонки сдвигаются на половину разницы.
const REFERENCE_COLUMNS := 18

## Места строя: колонки, которые занимает каждый ряд. Первый ряд - сплошная стена
## вил, второй - мечи и Светоч в центре, конница по краям.
const FRONT_COLUMNS: Array[int] = [6, 7, 8, 9, 10, 11]
const MID_COLUMNS: Array[int] = [5, 6, 7, 8, 9, 10, 11]
## Задачи групп в порядке «конница, вилы, мечи, Светоч»: сколько кого стоит в
## каждой группе при расстановке в три и в четыре группы. Суммы сходятся с
## составом из 13 юнитов.
const GROUP_PLANS: Array = [
	[[1, 2, 0, 0], [0, 2, 4, 1], [1, 2, 0, 0]],
	[[1, 2, 0, 0], [0, 1, 2, 1], [0, 2, 2, 0], [1, 1, 0, 0]],
]
## Колонки каждой группы: отряды разнесены, между ними остаются проходы в
## несколько гексов, чтобы армия разворачивалась свободно.
const GROUP_COLUMNS: Array = [
	[[2, 3], [7, 8, 9], [14, 15]],
	[[1, 2], [6, 7], [10, 11], [15, 16]],
]
## Индекс центрального места второго ряда (колонка 8) - там стоит Светоч.
const MID_CENTRE := 3
## Края второго ряда - места конницы.
const MID_FLANKS: Array[int] = [0, 6]
## Места мечей во втором ряду: вокруг Светоча.
const MID_HEAVY: Array[int] = [1, 2, 4, 5]


## Строй: вилы стеной первым рядом, мечи и Светоч вторым, конница по флангам.
## Весь строй сдвигается на гекс по зерну раскладки: партии начинаются по-разному,
## а обе стороны получают один и тот же сдвиг и стоят в равных условиях.
func _place_army(faction: int, rows: Vector2i, list: Array[UnitStats]) -> void:
	if grid == null or unit_scene == null:
		push_warning("Units: grid or unit_scene is not set - nothing was placed.")
		return

	var band_min := mini(rows.x, rows.y)
	var band_max := maxi(rows.x, rows.y)
	var centre := float(grid.rows - 1) * 0.5
	# строй стоит лицом к середине карты, а резерв уходит вглубь своей полосы
	var front := rows.x if float(rows.x) > centre else rows.y
	var step := 1 if front == rows.x else -1
	var shift := (active_seed() % 3) - 1
	# карта шире эталонной: строй сдвигается к её середине
	var col_shift := maxi(0, int((grid.columns - REFERENCE_COLUMNS) / 2.0))

	var generals: Array[UnitStats] = []
	var light: Array[UnitStats] = []
	var heavy: Array[UnitStats] = []
	var riders: Array[UnitStats] = []
	for stats in list:
		if stats == null:
			continue
		if stats.is_general:
			generals.append(stats)
		elif stats.is_cavalry:
			riders.append(stats)
		elif stats.armour <= 0:
			light.append(stats)
		else:
			heavy.append(stats)

	var used := {}
	# боевые места из конструктора: армия сперва встаёт на метки (по их порядку),
	# а остаток достраивается обычным строем
	var marks := _marked_cells(band_min, band_max)
	if not marks.is_empty():
		_place_on_marks(marks, light, heavy, riders, generals, faction, used)
	# группы: армия расходится отрядами, между ними остаются проходы
	if deployment != 0:
		_place_groups(faction, generals, light, heavy, riders, front, step, shift,
				col_shift, band_min, band_max, used)
		return
	_place_lane(generals, MID_COLUMNS, [MID_CENTRE], front + step, shift, col_shift, used, band_min, band_max, faction)
	_place_lane(riders, MID_COLUMNS, MID_FLANKS, front + step, shift, col_shift, used, band_min, band_max, faction)
	_place_lane(light, FRONT_COLUMNS, [], front, shift, col_shift, used, band_min, band_max, faction)
	_place_lane(heavy, MID_COLUMNS, MID_HEAVY, front + step, shift, col_shift, used, band_min, band_max, faction)


## Расставляет отряд по местам ряда: сперва свои места, потом любые свободные места
## того же ряда, и лишь затем свободный гекс полосы - строй держится даже при
## нестандартном составе армии.
func _place_lane(units_list: Array[UnitStats], columns: Array[int], preferred: Array[int],
		row: int, shift: int, col_shift: int, used: Dictionary, band_min: int, band_max: int,
		faction: int) -> void:
	if units_list.is_empty():
		return
	var order: Array[int] = preferred.duplicate()
	for index in columns.size():
		if not order.has(index):
			order.append(index)
	for stats in units_list:
		var cell := _take_slot(columns, order, row, shift, col_shift, used)
		if cell == Vector2i(-1, -1):
			cell = _free_cell(band_min, band_max, used)
		if cell == Vector2i(-1, -1):
			continue
		used[cell] = true
		_spawn(stats, cell, faction)


## Первое свободное место ряда из списка, или (-1, -1).
func _take_slot(columns: Array[int], order: Array[int], row: int, shift: int,
		col_shift: int, used: Dictionary) -> Vector2i:
	for index in order:
		if index < 0 or index >= columns.size():
			continue
		var cell := Vector2i(columns[index] + shift + col_shift, row)
		if grid.has_hex(cell) and not used.has(cell) and grid.move_cost_at(cell) > 0:
			return cell
	return Vector2i(-1, -1)


## Первый свободный гекс полосы, или (-1, -1), когда полоса занята.
func _free_cell(band_min: int, band_max: int, used: Dictionary) -> Vector2i:
	for y in range(band_min, band_max + 1):
		for x in grid.columns:
			var cell := Vector2i(x, y)
			if grid.has_hex(cell) and not used.has(cell) and grid.move_cost_at(cell) > 0:
				return cell
	return Vector2i(-1, -1)


func _spawn(stats: UnitStats, cell: Vector2i, faction: int) -> Unit:
	var unit := unit_scene.instantiate() as Unit
	unit.grid = grid
	# the plate style comes from this node, so it is changed in one place
	unit.plate_texture = plate_texture
	unit.general_plate_texture = general_plate_texture
	unit.icon_width = icon_width
	unit.plate_width = plate_width
	unit.general_plate_width = general_plate_width
	unit.ring_width = plate_width + ring_margin
	unit.block_style = block_style
	unit.walk_duration = walk_duration
	# щиты боя: демо гасит их уровнем, и тогда броня осыпается и у мечей
	unit.shields_work = shields_work
	# стойка «Защита»: демо гасит её уровнем, и мечи в бой не встают
	unit.block_enabled = block_enabled
	unit.stats = stats
	# рана демо: ранен ровно ОДИН свой меч — герой (решение автора 13.12.2026);
	# остальные мечи, вилы и светочи входят в бой отдохнувшими
	if faction == 0 and not _hero_wounded and start_health_share < 1.0 \
			and unit.stats != null and unit.stats.can_block and unit.max_health() > 0:
		# «Сытость» лечит рану героя на эту долю (одноразовый бафф демо)
		var share := clampf(start_health_share + satiety_bonus, 0.1, 1.0)
		unit.health = maxi(1, roundi(float(unit.max_health()) * share))
		_hero_wounded = true
	unit.faction = faction
	unit.cell = cell
	add_child(unit)
	unit.global_position = grid.hex_to_world(cell)
	return unit


## Расставляет армию группами: каждая группа занимает свои колонки и уходит в
## глубину полосы на столько рядов, сколько нужно её составу. Впереди стоят вилы
## и конница, за ними мечи, Светоч оказывается в самом глубоком ряду своей
## группы. Между группами остаются проходы, чтобы армии было где развернуться.
func _place_groups(faction: int, generals: Array[UnitStats], light: Array[UnitStats],
		heavy: Array[UnitStats], riders: Array[UnitStats], front: int, step: int,
		shift: int, col_shift: int, band_min: int, band_max: int, used: Dictionary) -> void:
	var plans: Array = GROUP_PLANS[deployment - 1]
	var columns: Array = GROUP_COLUMNS[deployment - 1]
	for group_index in plans.size():
		var plan: Array = plans[group_index]
		var group_columns: Array = columns[group_index]
		var members: Array[UnitStats] = []
		members.append_array(_take_from(riders, int(plan[0])))
		members.append_array(_take_from(light, int(plan[1])))
		members.append_array(_take_from(heavy, int(plan[2])))
		members.append_array(_take_from(generals, int(plan[3])))
		if members.is_empty():
			continue
		var depth := maxi(1, ceili(float(members.size()) / float(group_columns.size())))
		# резерв уходит вглубь своей полосы, но не дальше её края
		depth = mini(depth, maxi(1, band_max - band_min + 1))
		var free: Array[Vector2i] = []
		for row_index in depth:
			var row := front + row_index * step
			if row < band_min or row > band_max:
				continue
			for column in group_columns:
				var cell := Vector2i(int(column) + shift + col_shift, row)
				if grid.has_hex(cell) and not used.has(cell) and grid.move_cost_at(cell) > 0:
					free.append(cell)
		var next_cell := 0
		for stats in members:
			var cell := Vector2i(-1, -1)
			if next_cell < free.size():
				cell = free[next_cell]
				next_cell += 1
			else:
				cell = _free_cell(band_min, band_max, used)
			if cell == Vector2i(-1, -1):
				continue
			used[cell] = true
			_spawn(stats, cell, faction)


## Берёт из пула не больше `count` юнитов, забирая их с начала списка. Пул
## меняется на месте, поэтому следующая группа получает уже других.
func _take_from(pool: Array[UnitStats], count: int) -> Array[UnitStats]:
	var taken: Array[UnitStats] = []
	var take := mini(count, pool.size())
	for i in take:
		taken.append(pool[i])
	for i in take:
		pool.remove_at(0)
	return taken


## Боевые места конструктора: метки в полосе этой стороны, куда можно встать.
func _marked_cells(band_min: int, band_max: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if grid == null:
		return result
	for cell in grid.spawn_cells:
		if cell.y < band_min or cell.y > band_max:
			continue
		if grid.has_hex(cell) and grid.move_cost_at(cell) > 0:
			result.append(cell)
	return result


## Ставит армию на боевые места: клетки заполняются по составу (вилы, мечи,
## конница, Светоч), кому метки не досталось - встают обычным строем позади.
func _place_on_marks(marks: Array[Vector2i], light: Array[UnitStats], heavy: Array[UnitStats],
		riders: Array[UnitStats], generals: Array[UnitStats], faction: int, used: Dictionary) -> void:
	var pools: Array = [light, heavy, riders, generals]
	for cell in marks:
		var placed := false
		for pool in pools:
			var waiting: Array[UnitStats] = pool
			if waiting.is_empty():
				continue
			var stats: UnitStats = waiting[0]
			waiting.remove_at(0)
			used[cell] = true
			_spawn(stats, cell, faction)
			placed = true
			break
		if not placed:
			break


