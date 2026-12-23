@tool
class_name HexGrid
extends TileMapLayer

## Emitted when a hex is clicked, and when a hex is hovered (cell = (-1, -1) then).
signal hex_clicked(cell: Vector2i)
## Emitted whenever `spawn_cells` changes, so previews can follow along.
signal spawn_cells_changed
## Emitted after the map was rebuilt and re-centered on (0, 0): гексы переехали,
## и юниты должны вернуться на центры своих клеток (иначе карта идёт «в разнобой»).
signal layout_changed

## Atlas coordinate that means "nothing to draw here".
const INVALID_TILE := Vector2i(-1, -1)
## Cell coordinate that means "no cell".
const INVALID_CELL := Vector2i(-1, -1)

## Наша базовая карта: чистое поле из травы и жёлтой середины плюс лес 3×3 по
## центру: на нём видно, как отряды проходят через лес. Из неё строится пресет
## «Базовая карта»: и в игре, и в конструкторе песочницы.
const BASE_LAYOUT: Array[String] = [
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"YYYYYYYFFFYYYYYYYY",
	"YYYYYYYFFFYYYYYYYY",
	"GGGGGGGFFFGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGG",
]

## Чистая карта песочницы: ровное зелёное поле по всем гексам - ни рек, ни леса,
## ни холмов, ни жёлтой середины. Это шаблон, с которого начинается сборка
## любого уровня (сброс 07.12.2026). Она же крупнее базовой: 24 столбца на 14
## рядов.
const CLEAN_LAYOUT: Array[String] = [
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
	"GGGGGGGGGGGGGGGGGGGGGGGG",
]

## Atlas source that holds every terrain tile (see the TileSet in Main.tscn).
@export var atlas_source_id: int = 0

## Character -> tile inside the atlas. This is DATA: add an entry here (or in the
## Inspector) and the new terrain type works - no code change needed.
@export var palette: Dictionary[String, Vector2i] = {
	"G": Vector2i(0, 0),  # green field
	"Y": Vector2i(1, 0),  # yellow central zone
	"F": Vector2i(2, 0),  # forest: пехоте цена та же, коннице дороже
	"H": Vector2i(3, 0),  # hill: подъём дороже, спуск дешевле
	"R": Vector2i(4, 0),  # river: непроходима
	"D": Vector2i(5, 0),  # ford: брод, цена 1.5
}

## Character that leaves a hex empty (or -1 = no cell at all).
@export var empty_char: String = "."

## Map rows, top to bottom - one character per hex, looked up in `palette`.
##
## THE MAP SIZE COMES FROM THIS ARRAY - nothing is hardcoded:
##   rows    = map_layout.size()
##   columns = length of the longest row
## Make a row longer (e.g. 20 characters) and the map grows wider; add or remove
## rows and it grows taller. Rows may differ in length: a short row simply stops
## early, and no character is ever read past the end of its own string.
@export var map_layout: Array[String] = BASE_LAYOUT.duplicate():
	set(value):
		map_layout = value
		if is_inside_tree():
			rebuild()

## Половина переда десяти готовых карт; вторая половина зеркалит первую, поэтому
## обе армии получают одинаковую землю. Вместе с базовой картой это одиннадцать
## пресетов: их строит кнопка ниже или панель конструктора в песочнице.
const PRESET_FRONTS: Array = [
	# 1 Двойная река: река ровно в два гекса, два брода
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGFFFGGGGGGGGGGGGG",
		"GGFFFHGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "RRRRDDRRRRDDDDRRRR"],
	# 2 Бродячая река: широкий разлив с островом-серединой
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG",
		"GGGFFFFFGGGGGGGGGG", "RRRRDDRRRRRRRRDDRR", "RRRRDDRRYYYYRRDDRR"],
	# 3 Лесная чаща: большой лес и холмы полосами
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGFFFFFFFFGGGGGGGG",
		"GGGGGGGGGGGGGGGGGG", "GGGGHHGGGGGGHHGGGG", "RRRDDRRRRRRRRDDRRR"],
	# 4 Теснина: узкий проход с лесной рощей и холмами по бокам
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGFFFFFGGGGGGGG",
		"GGHHGGGGGGGGGGHHGG", "GGGGGGGGGGGGGGGGGG", "GGGGRRRDDRRRGGGGGG"],
	# 5 Долгий брод: широкие броды по краям
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGFFFFFGGGGGGGG",
		"GGGGGGGGGGGGGGGGGG", "GGHHGGGGGGGGGGHHGG", "DDDDDDRRRRRRDDDDDD"],
	# 6 Разлив: две рощи и река с протокой
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG",
		"GGFFFFFFGGGGFFFFFF", "GGGGGGGGGRRRRGGGGG", "RRRRDDRRRRDDRRDDRR"],
	# 7 Поле и рощи: роща слева и холм справа
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGFFFFFGGGGGGGGGGG",
		"GGGGGGGGGGGGGGGGGG", "GGHHGGGGGGGGGGGGGG", "RRRRDDRRRRRRDDRRRR"],
	# 8 Высоты: гряды холмов и широкие броды
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG",
		"GGHHHHGGGGGGHHHHGG", "GGGGGGGGGGGGGGGGGG", "RRRDDDRRRRRRDDDRRR"],
	# 9 Переправа и чаща: лес и переправа ровно посередине
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGFFFFFFGGGGGGG",
		"GGGGGGGGGGGGGGGGGG", "GGGGGGRRRRRRGGGGGG", "RRRRDDRRRRRRDDRRRR"],
	# 10 Две реки: река слева, песчаная середина, броды по краям
	["GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGGGG",
		"GGGGFFFFFFGGGGGGGG", "RRRRDDRRRRGGGGGGGG", "YYYYYYYYYYYYYYYYYY"],
]

## Готовая карта: 0 - базовая, 1..10 - карты из PRESET_FRONTS. Кнопка ниже
## строит её целиком (переда зеркалятся), размер всегда 18 на 12.
@export_enum("Базовая карта", "1 Двойная река", "2 Бродячая река", "3 Лесная чаща",
		"4 Теснина", "5 Долгий брод", "6 Разлив", "7 Поле и рощи", "8 Высоты",
		"9 Переправа и чаща", "10 Две реки") var preset_map: int = 0
@export_tool_button("Построить готовую карту") var preset_action: Callable = apply_preset

@export_tool_button("Пересобрать карту") var rebuild_action: Callable = rebuild
@export_tool_button("Проверить карту") var check_action: Callable = report_layout

## Собирать карту из `map_layout` при загрузке. Выключено - слой показывает то,
## что сохранено в данных тайлов: так карту рисуют руками в редакторе и она
## остаётся такой же в запущенной игре. При включённом флаге строка `map_layout`
## всегда главнее нарисованного.
@export var rebuild_on_ready: bool = true

@export_group("Overlay")
## Atlas source that holds the overlay (highlight / selection) tile.
@export var overlay_source_id: int = 1
## Tile inside the overlay atlas used for the hover highlight and the selection.
@export var overlay_atlas: Vector2i = Vector2i(0, 0)
## Hovered hex. Set it by hand in the Inspector to tune the look without running
## the game; at runtime MapController keeps it under the mouse.
@export var highlight_cell: Vector2i = Vector2i(-1, -1):
	set(value):
		if highlight_cell == value:
			return
		highlight_cell = value
		if is_inside_tree():
			_refresh_overlay()
## Selected hex. (-1, -1) means nothing is selected.
@export var selected_cell: Vector2i = Vector2i(-1, -1):
	set(value):
		if selected_cell == value:
			return
		selected_cell = value
		if is_inside_tree():
			_refresh_overlay()
## Гекс-цель уровня «дойти до гекса»: сыгранный юнит игрока встаёт сюда, и бой
## выигран (туториалы «Подойти к коню», «Два шага» в лесу). (-1, -1) — цели
## нет. Ставит LevelLoader из LevelData.goal_cell; гекс обведён золотом.
@export var goal_cell: Vector2i = Vector2i(-1, -1):
	set(value):
		if goal_cell == value:
			return
		goal_cell = value
		if is_inside_tree():
			_refresh_overlay()

@export_group("Units")
## Optional hand-placed cells, drawn as markers and included in the army.
## The Units node places whole armies by itself; use this for scripted points.
@export var spawn_cells: Array[Vector2i] = []:
	set(value):
		if spawn_cells == value:
			return
		spawn_cells = value
		if is_inside_tree():
			_refresh_overlay()
			spawn_cells_changed.emit()

## Number of rows in `map_layout` - the built map is exactly this tall.
var rows: int:
	get:
		return map_layout.size()

## Number of columns: the length of the longest row in `map_layout`.
var columns: int:
	get:
		var widest := 0
		for row in map_layout:
			widest = maxi(widest, row.length())
		return widest

## Read-only readout in the Inspector, so the data and the drawn map can be compared.
var map_size_label: String:
	get:
		return "%d columns x %d rows  (%d tiles)" % [columns, rows, _tile_count]

var _tile_count := 0


func _ready() -> void:
	if rebuild_on_ready:
		rebuild()
	else:
		# карта нарисована руками: считаем тайлы и подкрашиваем оверлей, не трогая клетки
		_tile_count = get_used_cells().size()
		_refresh_overlay()


## Size of the map currently described by `map_layout`.
func map_size() -> Vector2i:
	return Vector2i(columns, rows)


## Rebuilds every tile from `map_layout`, then keeps the layer centered on (0, 0).
## Runs in the editor as well, so the map always matches the Inspector data.
## Does nothing when the layer already shows exactly this layout, so simply
## loading the scene never marks it as modified.
func rebuild() -> void:
	var wanted := _wanted_cells()
	_tile_count = wanted.size()
	if not _tiles_match(wanted):
		clear()
		for cell in wanted:
			set_cell(cell, atlas_source_id, wanted[cell])
	center_on_origin()
	_refresh_overlay()
	layout_changed.emit()
	if Engine.is_editor_hint():
		notify_property_list_changed.call_deferred()


## Строит карту по номеру preset_map: базовую или одну из десяти готовых.
## Работает и в редакторе: стройте и сравнивайте карты, не запуская игру.
func apply_preset() -> void:
	if preset_map <= 0 or preset_map > PRESET_FRONTS.size():
		map_layout = BASE_LAYOUT.duplicate()
		return
	var front: Array = PRESET_FRONTS[preset_map - 1]
	var full: Array[String] = []
	for row in front:
		full.append(str(row))
	for index in range(front.size() - 1, -1, -1):
		full.append(str(front[index]))
	map_layout = full


## Кисть конструктора: кладёт в клетку ландшафт по символу палитры ("F" - лес,
## "R" - река, "." - пусто). Клетки вне прямоугольника карты не трогаются, и
## нарисованное сразу становится текущей картой (map_layout): сохраните сцену в
## редакторе - карта останется. Возвращает true, когда кисть сработала.
func paint_cell(cell: Vector2i, letter: String) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= columns or cell.y >= rows:
		return false
	if letter == empty_char:
		erase_cell(cell)
	elif _tile_for_char(letter) != INVALID_TILE:
		set_cell(cell, atlas_source_id, _tile_for_char(letter))
	else:
		return false
	_tile_count = get_used_cells().size()
	map_layout = serialize_layout()
	_refresh_overlay()
	return true


## Символ палитры для тайла, или empty_char, когда такого тайла в палитре нет.
func char_for_tile(coords: Vector2i) -> String:
	for key in palette:
		if palette[key] == coords:
			return key
	return empty_char


## Текущая карта строками - тем же видом, что map_layout.
func serialize_layout() -> Array[String]:
	var result: Array[String] = []
	for y in rows:
		var line := ""
		for x in columns:
			var coords := tile_at(Vector2i(x, y))
			line += empty_char if coords == INVALID_TILE else char_for_tile(coords)
		result.append(line)
	return result


## Снять карту с поля: собрать нарисованное обратно в строки map_layout. Нужно
## после правок штатной кистью редактора (инструмент тайлов): нажмите, затем
## сохраните сцену - карта останется в сцене.
func capture_from_tiles() -> void:
	map_layout = serialize_layout()
	rebuild()


## Checks `map_layout` and returns a list of human-readable problems (empty = all good).
func validate_layout() -> PackedStringArray:
	var problems := PackedStringArray()
	if palette.is_empty():
		problems.append("palette is empty - every hex would be left blank.")
	if map_layout.is_empty():
		problems.append("map_layout is empty - nothing will be drawn.")
		return problems
	var widest := columns
	for row_index in map_layout.size():
		var row := map_layout[row_index]
		if row.is_empty():
			problems.append("row %d is empty - it will be left blank." % row_index)
			continue
		if row.length() != widest:
			problems.append("row %d has %d characters while the longest row has %d - the map will be ragged."
					% [row_index, row.length(), widest])
		var unknown := ""
		for column in row.length():
			var letter := row[column]
			if _tile_for_char(letter) == INVALID_TILE and letter != empty_char and not unknown.contains(letter):
				unknown += letter
		if not unknown.is_empty():
			problems.append("row %d uses characters that are not in the palette: '%s' - they are treated as empty."
					% [row_index, unknown])
	return problems


## Prints the map size and any layout problems to the editor Output panel.
func report_layout() -> void:
	print("HexGrid: %d columns x %d rows, %d tiles." % [columns, rows, _tile_count])
	var problems := validate_layout()
	if problems.is_empty():
		print("HexGrid: map_layout is valid.")
		return
	for problem in problems:
		push_warning("HexGrid: " + problem)


## Atlas tile drawn on `cell`, or INVALID_TILE for an empty/unknown cell.
func tile_at(cell: Vector2i) -> Vector2i:
	if get_cell_source_id(cell) != atlas_source_id:
		return INVALID_TILE
	return get_cell_atlas_coords(cell)


## Colour of the tile on `cell`, sampled from the middle of its atlas piece, so it
## matches what the player sees. The block dome is tinted with it, which is why it
## lives here and not in the unit.
func tile_colour(cell: Vector2i, fallback: Color = Color(0.55, 0.85, 0.6, 0.45)) -> Color:
	var coords := tile_at(cell)
	if coords == INVALID_TILE or tile_set == null:
		return fallback
	var source := get_cell_source_id(cell)
	var atlas := tile_set.get_source(source) as TileSetAtlasSource
	if atlas == null or atlas.texture == null:
		return fallback
	var image := atlas.texture.get_image()
	if image == null:
		return fallback
	var region := atlas.texture_region_size
	var half := Vector2i(int(region.x * 0.5), int(region.y * 0.5))
	var centre := coords * region + half
	if centre.x >= image.get_width() or centre.y >= image.get_height():
		return fallback
	return image.get_pixel(centre.x, centre.y)


## Custom data of the tile on `cell`, or null when the cell is empty.
func tile_data_at(cell: Vector2i) -> TileData:
	return get_cell_tile_data(cell)


## Terrain name stored in the TileSet custom data layer "terrain".
func terrain_at(cell: Vector2i) -> String:
	var data := tile_data_at(cell)
	return "" if data == null else String(data.get_custom_data("terrain"))


## Штатная цена входа в гекс из слоя данных "move_cost" (2 = ровная земля, 0 =
## непроходимо). Настоящие цены шага считает MoveController.step_cost: он смотрит
## на местность, класс юнита и правила «4 АС и 2 ОД».
func move_cost_at(cell: Vector2i) -> int:
	var data := tile_data_at(cell)
	return 0 if data == null else int(data.get_custom_data("move_cost"))


## Высота гекса из слоя данных "elevation": холм выше поля на единицу. Подъём и
## спуск считаются по разнице высот соседних гексов.
func elevation_at(cell: Vector2i) -> int:
	var data := tile_data_at(cell)
	return 0 if data == null else int(data.get_custom_data("elevation"))


## Selects `cell`: marks it and emits hex_clicked(). Selecting an empty cell
## clears the selection and stays silent - the map is the source of truth here.
func select(cell: Vector2i) -> void:
	if not has_hex(cell):
		selected_cell = INVALID_CELL
		return
	selected_cell = cell
	hex_clicked.emit(cell)


## Tile coordinates of the hex under a world-space point (e.g. get_global_mouse_position()).
func world_to_hex(world_position: Vector2) -> Vector2i:
	return local_to_map(to_local(world_position))


## World-space position of the centre of `cell` - the inverse of world_to_hex().
func hex_to_world(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))


## True if `cell` actually holds a tile.
func has_hex(cell: Vector2i) -> bool:
	return get_cell_source_id(cell) != -1


## The six cells that touch `cell`, derived geometrically so it works for any
## hex TileSet. Off-map neighbours are included - check has_hex() before use.
func neighbours(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if tile_set == null:
		return result
	var tile: Vector2i = tile_set.tile_size
	var step := Vector2(float(tile.x) * 0.75, float(tile.y) * 0.5)
	var centre := map_to_local(cell)
	var offsets: Array[Vector2] = [
		Vector2(step.x, step.y), Vector2(step.x, -step.y),
		Vector2(-step.x, step.y), Vector2(-step.x, -step.y),
		Vector2(0.0, float(tile.y)), Vector2(0.0, -float(tile.y)),
	]
	for offset in offsets:
		var other := local_to_map(centre + offset)
		if other != cell and not result.has(other):
			result.append(other)
	return result


## Bounding box of the drawn map, in world space.
func world_bounds() -> Rect2:
	var used := get_used_rect()
	if used.size == Vector2i.ZERO:
		return Rect2()
	var bounds := Rect2(map_to_local(used.position), Vector2.ZERO)
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			bounds = bounds.expand(map_to_local(Vector2i(x, y)))
	# a tile is drawn around its centre, so the drawn area is half a tile wider
	if tile_set != null:
		bounds = bounds.grow(float(tile_set.tile_size.x) * 0.5)
	return Rect2(position + bounds.position, bounds.size)


## Moves the layer so the middle of the built map sits on the world origin (0, 0).
func center_on_origin() -> void:
	var offset := Vector2.ZERO
	var used := get_used_rect()
	if used.size != Vector2i.ZERO:
		var bounds := Rect2(map_to_local(used.position), Vector2.ZERO)
		for y in range(used.position.y, used.end.y):
			for x in range(used.position.x, used.end.x):
				bounds = bounds.expand(map_to_local(Vector2i(x, y)))
		offset = -bounds.get_center()
	if not position.is_equal_approx(offset):
		position = offset


## Every cell `map_layout` asks for, as { Vector2i cell: Vector2i atlas coords }.
func _wanted_cells() -> Dictionary:
	var wanted := {}
	for row_index in map_layout.size():
		var row := map_layout[row_index]
		# The row's own length drives the loop, so a short row can never be read
		# past its end and a longer row is drawn in full.
		for column in row.length():
			var tile := _tile_for_char(row[column])
			if tile != INVALID_TILE:
				wanted[Vector2i(column, row_index)] = tile
	return wanted


## True when the layer already shows exactly `wanted` cells and nothing else.
func _tiles_match(wanted: Dictionary) -> bool:
	var current := get_used_cells()
	if current.size() != wanted.size():
		return false
	for cell in current:
		if wanted.get(cell, INVALID_TILE) != tile_at(cell):
			return false
	return true


## Palette lookup, case-insensitive: "g" works as well as "G".
func _tile_for_char(letter: String) -> Vector2i:
	if palette.has(letter):
		return palette[letter]
	var upper := letter.to_upper()
	if palette.has(upper):
		return palette[upper]
	return INVALID_TILE


## Draws (or clears) the markers on the overlay layers.
func _refresh_overlay() -> void:
	_draw_marker(get_node_or_null("Highlight") as TileMapLayer, highlight_cell)
	_draw_marker(get_node_or_null("Selection") as TileMapLayer, selected_cell)
	_draw_marker(get_node_or_null("Goal") as TileMapLayer, goal_cell)
	_draw_markers(get_node_or_null("SpawnMarkers") as TileMapLayer, spawn_cells)


## Idempotent: leaves the layer untouched when it already shows `cells`.
func _draw_markers(layer: TileMapLayer, cells: Array[Vector2i]) -> void:
	if layer == null:
		return
	var wanted := {}
	for cell in cells:
		if cell.x >= 0 and cell.y >= 0 and has_hex(cell):
			wanted[cell] = true
	for drawn in layer.get_used_cells():
		if not wanted.has(drawn):
			layer.erase_cell(drawn)
	for cell in wanted:
		if layer.get_cell_source_id(cell) != overlay_source_id \
				or layer.get_cell_atlas_coords(cell) != overlay_atlas:
			layer.set_cell(cell, overlay_source_id, overlay_atlas)


## Idempotent: leaves the layer untouched when it already shows `cell`.
func _draw_marker(layer: TileMapLayer, cell: Vector2i) -> void:
	if layer == null:
		return
	var wanted := cell if (cell.x >= 0 and cell.y >= 0 and has_hex(cell)) else INVALID_CELL
	for drawn in layer.get_used_cells():
		if drawn != wanted:
			layer.erase_cell(drawn)
	if wanted == INVALID_CELL:
		return
	if layer.get_cell_source_id(wanted) != overlay_source_id \
			or layer.get_cell_atlas_coords(wanted) != overlay_atlas:
		layer.set_cell(wanted, overlay_source_id, overlay_atlas)


func _get_property_list() -> Array[Dictionary]:
	return [{
		"name": "map_size_label",
		"type": TYPE_STRING,
		"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
	}]