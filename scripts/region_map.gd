@tool
class_name RegionMap
extends Control

## Крупная карта одной земли: живопись снизу, точная география поверх (берег,
## реки, кромки лесов и хребтов чернилами, озёра и природные зоны), метки мест с
## гербами и тракты с днями пути. Клик по месту показывает, куда и сколько идти.
##
## Данные — тот же ресурс `GeoVariant`, что и у карты мира, поэтому земля лежит
## ровно там же, где и на мире, только крупнее: холст земли меньше по дням, и
## день пути на ней длиннее. По этой карте будут ходить между местами.

## Карта земли Волков и её живопись: подставляются, если в редакторе не заданы.
## Живопись можно сменить в инспекторе: рядом лежат ещё две.
const REGION_PATH := "res://data/maps/region_wolves.tres"
## Живопись земли — наша готическая карта, перерисованная со скрина автора 07.12.2026.
const PAINT_PATH := "res://assets/generated/author_wolves_gothic_3.png"
## Плашка светоча у столиц: тот же знак, что и на карте мира.
const STAR_PATH := "res://assets/units/general_star_plate.png"

## Цвета: стол вокруг листа, чернила подписей по роду места.
const DARK := Color(0.07, 0.08, 0.10, 1.0)
const PAPER := Color(0.90, 0.85, 0.71, 1.0)
const INK := Color(0.30, 0.19, 0.11, 1.0)
const CAPITAL_INK := Color(0.50, 0.34, 0.08, 1.0)
const CITY_INK := Color(0.36, 0.27, 0.17, 1.0)
const FREE_INK := Color(0.16, 0.27, 0.44, 1.0)
const HOME_INK := Color(0.53, 0.14, 0.09, 1.0)
const WATER_INK := Color(0.13, 0.30, 0.38, 1.0)
const TEMPLE_INK := Color(0.44, 0.33, 0.20, 1.0)
const ROAD_INK := Color(0.44, 0.31, 0.15, 0.9)
const PLATE := Color(0.95, 0.91, 0.80, 0.94)

## Отступы листа, высота верхней полосы, ширина панели места.
const MARGIN := Vector2(26.0, 16.0)
const TOP_BAR := 76.0
const PANEL_WIDTH := 430.0
## Шаг сетки в днях: на карте земли день длинный, поэтому клетка — полдня, и по
## размеру она такая же, как трёхдневная клетка карты мира.
const GRID_DAYS := 0.5
const MARK_SCALE := 1.35
## Радиус, в котором клик по карте считается кликом по метке.
const PICK_RADIUS := 58.0
## Смещение подписи дела от его точки: под гексом, шириной в две подписи места.
const SPOT_CAPTION_OFFSET := Vector2(-150.0, 62.0)
## Пометки автора на карте: файл, размер значка, радиус попадания и цвет.
const NOTE_PATH := "user://region_notes.json"
const NOTE_SIZE := 32.0
const NOTE_PICK := 32.0
const NOTE_INK := Color(0.72, 0.12, 0.10, 0.92)
## Шейдер тумана: облачная пелена с прорехами над делами.
const FOG_SHADER := preload("res://shaders/fog_of_war.gdshader")
## Чернила дел-точек: яркое золото начала уровня (просьба автора: гексы и
## подписи дел должны читаться с первого взгляда).
const LEVEL_INK := Color(0.88, 0.58, 0.07, 1.0)
## Кнопка языка: карта стирает детей и собирает их заново, поэтому кнопка
## создаётся прямо здесь.
const LangButtonScript := preload("res://scripts/lang_button.gd")

## Дела мест: где игрока ждёт уровень или сцена. Такие места карта обводит
## золотым гексом, и щелчок по гексу открывает дело. Настраивается в инспекторе
## `region_map.tscn`; по умолчанию расставлены уровни демо.
@export var spots: Array[MapSpot] = []:
	set(value):
		spots = value
		if is_inside_tree():
			_rebuild()
## Сцена боя, которую поднимает дело-уровень (`*.tres` в `target`).
@export_file("*.tscn") var battle_scene: String = "res://Main.tscn"
## Куда ведёт «Назад», когда карту позвали сценой (например, из меню демо):
## пусто — прежнее поведение (закрыться поверх или уйти на карту мира).
static var return_scene: String = ""
## Путь героя: если непусто, на карте открыто только это дело (*.tres),
## остальные ждут своей поры. Ставит плеер сцен перед боем (17.12.2026).
static var required_level: String = ""
## Кнопка «Пометки»: инструмент обсуждения карты (левый клик — поставить,
## правый — убрать). В демо её можно спрятать одним щелчком.
@export var show_notes: bool = true:
	set(value):
		show_notes = value
		if is_inside_tree():
			_refresh_notes_button()

## Карта земли: всё, что на ней нарисовано.
@export var variant: GeoVariant:
	set(value):
		variant = value
		if is_inside_tree():
			_rebuild()
## Живопись земли: если её нет, карта рисуется по данным.
@export var painting: Texture2D:
	set(value):
		painting = value
		_apply_painting()

@export_group("Fog of war")
## Пелена тумана над картой: игрок видит только светлые прорехи с делами.
@export var fog_enabled: bool = true:
	set(value):
		fog_enabled = value
		_apply_fog()
## Плотность пелены: ниже — карта проглядывает сильнее.
@export var fog_density: float = 0.94:
	set(value):
		fog_density = value
		_apply_fog()
## Радиус светлой прорехи у дела — в долях высоты карты.
@export var fog_clear: float = 0.14:
	set(value):
		fog_clear = maxf(value, 0.02)
		_apply_fog()
## Мелкость клочьев: больше — мельче облака.
@export var fog_grain: float = 4.0:
	set(value):
		fog_grain = value
		_apply_fog()
## Цвет пелены: холодный утренний туман.
@export var fog_colour: Color = Color(0.87, 0.90, 0.94, 1.0):
	set(value):
		fog_colour = value
		_apply_fog()

var _sheet: Control
var _view: TextureRect
var _geo: WorldGeo
var _grid: Control
var _routes: Control
var _markers: Control
var _spot_captions: Control
var _panel: PanelContainer
var _panel_title: Label
var _panel_text: Label
var _ruler: Label
var _ruler_line: Line2D
## Тракт на карте: две метки, линия и плашка дней пути.
var _road_lines: Array[Dictionary] = []
var _picked: WorldPlace = null
## Файл пометок: путь меняется в проверках, чтобы не трогать пометки автора.
var notes_path: String = NOTE_PATH
## Пометки в долях листа: номер — порядок в массиве, с первого.
var _notes: Array[Vector2] = []
var _notes_mode := false
var _notes_layer: Control
var _fog_layer: ColorRect
var _fog_material: ShaderMaterial
var _active_hex: Control = null
var _spot_hexes: Array[Dictionary] = []


func _ready() -> void:
	Lang.screen_ready(self)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_screen()
	if variant == null and ResourceLoader.exists(REGION_PATH):
		variant = load(REGION_PATH) as GeoVariant
	if painting == null:
		if ResourceLoader.exists(PAINT_PATH):
			painting = load(PAINT_PATH) as Texture2D
		elif FileAccess.file_exists(PAINT_PATH):
			# живопись ещё не прошла импорт редактора: читаем картинку напрямую
			var image := Image.load_from_file(PAINT_PATH)
			if image != null and not image.is_empty():
				painting = ImageTexture.create_from_image(image)
	_rebuild()
	_load_notes()
	_build_notes()
	_place_notes()


## Собирает карту заново: география, живопись, тракты, метки, панель.
func _rebuild() -> void:
	if _geo == null:
		return
	_geo.variant = variant
	_apply_painting()
	_build_roads()
	_build_markers()
	_apply_fog()
	_show_place(_picked)
	_apply_level_gate()
	_layout()


## Ставит живопись под географию и говорит слою географии, что она есть.
func _apply_painting() -> void:
	if _view == null:
		return
	_view.texture = painting
	_view.visible = painting != null
	if _geo != null:
		_geo.painting = painting != null
		# у карты земли берег чернилами не обводим: она вся внутри земли Волков,
		# и озеро не закрашиваем — оно уже нарисовано на живописи
		_geo.coast_ink = false
		_geo.painted_water = false


## Заголовок земли: имя карты над листом.
func region_title() -> String:
	if variant != null and variant.title != "":
		return variant.title
	return "Карта земли"


## Строит весь экран: стол, лист с живописью и географией, сетка, тракты, метки,
## верхняя полоса с заголовком и кнопкой возврата, панель места и линейка дней.
func _build_screen() -> void:
	for child in get_children():
		child.queue_free()
		remove_child(child)
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = DARK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_sheet = Control.new()
	_sheet.name = "Sheet"
	_sheet.clip_contents = true
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.gui_input.connect(_on_sheet_input)
	add_child(_sheet)
	_view = TextureRect.new()
	_view.name = "MapView"
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_view)
	_geo = WorldGeo.new()
	_geo.name = "Geo"
	_geo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_geo)
	_grid = Control.new()
	_grid.name = "Grid"
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.draw.connect(_draw_grid)
	_sheet.add_child(_grid)
	_routes = Control.new()
	_routes.name = "Routes"
	_routes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_routes)
	_markers = Control.new()
	_markers.name = "Markers"
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_markers)
	_fog_layer = ColorRect.new()
	_fog_layer.name = "Fog"
	_fog_layer.color = Color.WHITE
	_fog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = FOG_SHADER
	_fog_layer.material = _fog_material
	_sheet.add_child(_fog_layer)
	# подписи дел стоят НАД туманом (просьба автора 23.12): пелена лежала поверх,
	# и хвосты длинных подписей бледнели за краем светлой прорехи
	_spot_captions = Control.new()
	_spot_captions.name = "SpotCaptions"
	_spot_captions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_spot_captions)
	_notes_layer = Control.new()
	_notes_layer.name = "Notes"
	_notes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_notes_layer)
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.position = Vector2(MARGIN.x + 8.0, 14.0)
	bar.size = Vector2(600.0, 44.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var title := Label.new()
	title.name = "Title"
	title.text = Lang.l("Земли Волков")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.95, 0.87, 0.65, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.set_meta("title", true)
	bar.add_child(title)
	var back := Button.new()
	back.name = "BackButton"
	back.text = Lang.l("Назад")
	back.position = Vector2(size.x - 150.0, 14.0)
	back.size = Vector2(120.0, 40.0)
	back.pressed.connect(_on_back_pressed)
	add_child(back)
	var notes_button := Button.new()
	notes_button.name = "NotesButton"
	notes_button.toggle_mode = true
	notes_button.text = Lang.l("Пометки")
	notes_button.tooltip_text = Lang.l("Пометки на карте: левый клик — поставить, правый — убрать")
	notes_button.position = Vector2(size.x - 308.0, 14.0)
	notes_button.size = Vector2(150.0, 40.0)
	notes_button.toggled.connect(_on_notes_toggled)
	add_child(notes_button)
	_refresh_notes_button()
	var lang: Button = LangButtonScript.new()
	lang.name = "LangButton"
	add_child(lang)
	_ruler = Label.new()
	_ruler.name = "Ruler"
	_ruler.text = ""
	_ruler.add_theme_color_override("font_color", Color(0.93, 0.87, 0.72, 0.9))
	_ruler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ruler)
	_ruler_line = Line2D.new()
	_ruler_line.width = 3.0
	_ruler_line.default_color = Color(0.93, 0.87, 0.72, 0.9)
	add_child(_ruler_line)
	_panel = PanelContainer.new()
	_panel.name = "PlacePanel"
	_panel.position = Vector2(size.x - PANEL_WIDTH - MARGIN.x, MARGIN.y + TOP_BAR)
	_panel.size = Vector2(PANEL_WIDTH, 320.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var plate := StyleBoxFlat.new()
	plate.bg_color = PLATE
	plate.border_color = Color(0.36, 0.26, 0.14, 0.8)
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(10)
	plate.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", plate)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	_panel_title = Label.new()
	_panel_title.name = "PlaceTitle"
	_panel_title.add_theme_font_size_override("font_size", 22)
	_panel_title.add_theme_color_override("font_color", Color(0.24, 0.15, 0.07, 1.0))
	_panel_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_panel_title)
	_panel_text = Label.new()
	_panel_text.name = "PlaceText"
	_panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_text.custom_minimum_size = Vector2(PANEL_WIDTH - 44.0, 0.0)
	_panel_text.add_theme_font_size_override("font_size", 15)
	_panel_text.add_theme_color_override("font_color", Color(0.28, 0.20, 0.11, 1.0))
	_panel_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_panel_text)
	if not resized.is_connected(_layout):
		resized.connect(_layout)


## Раскладка: лист занимает всё окно под верхней полосой, как у карты мира, а
## панель места и линейка дней плывут поверх листа.
func _layout() -> void:
	if _sheet == null or variant == null:
		return
	var room := size - Vector2(MARGIN.x * 2.0, MARGIN.y * 2.0 + TOP_BAR)
	room.x = maxf(room.x, 300.0)
	room.y = maxf(room.y, 240.0)
	var aspect: float = variant.canvas_days.x / maxf(variant.canvas_days.y, 0.001)
	var sheet_size := Vector2(room.x, room.x / aspect)
	if sheet_size.y > room.y:
		sheet_size = Vector2(room.y * aspect, room.y)
	var rect := Rect2(Vector2(MARGIN.x, MARGIN.y + TOP_BAR) + (room - sheet_size) * 0.5, sheet_size)
	for layer in [_view, _geo, _grid, _routes, _markers, _fog_layer, _spot_captions, _notes_layer]:
		var node := layer as Control
		if node == null:
			continue
		node.position = Vector2.ZERO
		node.size = rect.size
	_sheet.position = rect.position
	_sheet.size = rect.size
	if _geo != null:
		_geo.set_map_rect(Rect2(Vector2.ZERO, rect.size))
	var title := get_node_or_null("TopBar/Title") as Label
	if title != null:
		title.text = Lang.l(region_title())
	var back := get_node_or_null("BackButton") as Button
	if back != null:
		back.position = Vector2(size.x - 150.0, 14.0)
	var notes_button := get_node_or_null("NotesButton") as Button
	if notes_button != null:
		notes_button.position = Vector2(size.x - 308.0, 14.0)
	var lang := get_node_or_null("LangButton") as Button
	if lang != null:
		lang.position = Vector2(size.x - 414.0, 14.0)
		lang.size = Vector2(96.0, 40.0)
	if _panel != null:
		_panel.position = Vector2(size.x - PANEL_WIDTH - MARGIN.x, MARGIN.y + TOP_BAR + 12.0)
		_panel.size = Vector2(PANEL_WIDTH, minf(size.y - MARGIN.y * 2.0 - TOP_BAR - 24.0, 430.0))
	var day := _day_pixels()
	var span := day * 2.0
	if span > rect.size.x * 0.4:
		span = rect.size.x * 0.4
	var bar_y := size.y - MARGIN.y - 18.0
	if _ruler_line != null:
		_ruler_line.points = PackedVector2Array([
			Vector2(MARGIN.x + 6.0, bar_y),
			Vector2(MARGIN.x + 6.0 + span, bar_y),
		])
	if _ruler != null:
		_ruler.position = Vector2(MARGIN.x + span + 20.0, bar_y - 21.0)
		var covered := span / maxf(day, 0.001)
		_ruler.text = Lang.l("%.0f %s пути верхом") % [covered, _days_word(covered)]
	_place_markers()
	_place_notes()
	_apply_fog()
	_grid.queue_redraw()


## Слово «день» в нужной форме: по-русски форма зависит от числа, по-английски
## хватает единственного и множественного.
static func _days_word(days: float) -> String:
	var value := int(roundf(days))
	if Lang.is_en():
		return "day" if value == 1 else "days"
	if value % 100 in [11, 12, 13, 14]:
		return "дней"
	match value % 10:
		1:
			return "день"
		2, 3, 4:
			return "дня"
		_:
			return "дней"


## Сколько пикселей экрана в одном дне пути на этой карте.
func _day_pixels() -> float:
	if variant == null or variant.canvas_days.x <= 0.0 or _sheet == null:
		return 0.0
	return _sheet.size.x / variant.canvas_days.x


## Сетка дней: по одному дню пути, чтобы расстояния читались на глаз.
func _draw_grid() -> void:
	if _grid == null or variant == null:
		return
	var step := _day_pixels() * GRID_DAYS
	if step < 8.0:
		return
	var color := Color(0.35, 0.26, 0.14, 0.16)
	var x := step
	while x < _grid.size.x - 1.0:
		_grid.draw_line(Vector2(x, 0.0), Vector2(x, _grid.size.y), color, 1.0)
		x += step
	var y := step
	while y < _grid.size.y - 1.0:
		_grid.draw_line(Vector2(0.0, y), Vector2(_grid.size.x, y), color, 1.0)
		y += step


## Тракты: линия между местами с изгибом и плашка дней пути посередине.
func _build_roads() -> void:
	for child in _routes.get_children():
		_routes.remove_child(child)
		child.queue_free()
	_road_lines.clear()
	if variant == null:
		return
	for road in variant.roads:
		if road == null:
			continue
		var from_place: WorldPlace = variant.place_at(road.from_place)
		var to_place: WorldPlace = variant.place_at(road.to_place)
		if from_place == null or to_place == null:
			continue
		var line := Line2D.new()
		line.name = "Road_%s_%s" % [road.from_place.replace(" ", "_"), road.to_place.replace(" ", "_")]
		line.width = 3.5
		line.default_color = ROAD_INK
		_routes.add_child(line)
		var days := Label.new()
		days.name = "Days_%d" % _road_lines.size()
		days.text = Lang.l(String(road.days))
		days.add_theme_font_size_override("font_size", 14)
		days.add_theme_color_override("font_color", Color(0.26, 0.17, 0.08, 1.0))
		days.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plate := StyleBoxFlat.new()
		plate.bg_color = PLATE
		plate.border_color = Color(0.45, 0.33, 0.18, 0.7)
		plate.set_border_width_all(1)
		plate.set_corner_radius_all(6)
		plate.set_content_margin_all(4)
		days.add_theme_stylebox_override("normal", plate)
		_routes.add_child(days)
		_road_lines.append({"from": from_place, "to": to_place, "line": line, "days": days, "bend": road.bend})


## Метки мест: светоч и точка у столиц, щит дома, подпись чернилами по роду.
func _build_markers() -> void:
	for child in _markers.get_children():
		_markers.remove_child(child)
		child.queue_free()
	if _spot_captions != null:
		for child in _spot_captions.get_children():
			_spot_captions.remove_child(child)
			child.queue_free()
	_spot_hexes.clear()
	_active_hex = null
	if variant == null:
		return
	for place in variant.places:
		if place == null:
			continue
		var ink := _ink_for(place.kind)
		var marker := Control.new()
		marker.name = "Place_%s" % place.title.replace(" ", "_")
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.set_meta("place", place)
		_markers.add_child(marker)
		var dot_size := _dot_size(place.kind)
		if place.kind == 1 or place.kind == 7:
			var star := TextureRect.new()
			star.name = "Star"
			star.texture = load(STAR_PATH) as Texture2D
			star.modulate = place.star_color
			star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			star.custom_minimum_size = Vector2(dot_size * 2.6, dot_size * 2.6)
			star.size = star.custom_minimum_size
			star.position = -star.size * 0.5
			star.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.add_child(star)
		if place.crest != null:
			var crest := TextureRect.new()
			crest.name = "Crest"
			crest.texture = place.crest
			crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			crest.custom_minimum_size = Vector2(52.0, 52.0)
			crest.size = crest.custom_minimum_size
			crest.position = Vector2(-26.0, -92.0)
			crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.add_child(crest)
		var dot := Panel.new()
		dot.name = "Dot"
		dot.custom_minimum_size = Vector2(dot_size, dot_size)
		dot.size = Vector2(dot_size, dot_size)
		dot.position = -dot.size * 0.5
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = ink
		style.border_color = Color(1.0, 0.97, 0.88, 0.85)
		style.set_border_width_all(2)
		style.set_corner_radius_all(int(dot_size * 0.5))
		dot.add_theme_stylebox_override("panel", style)
		marker.add_child(dot)
		var label := Label.new()
		label.name = "Caption"
		label.text = Lang.l(place.title)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 17 if place.kind == 0 else 15)
		label.add_theme_color_override("font_color", ink)
		label.add_theme_color_override("font_shadow_color", Color(1.0, 0.96, 0.85, 0.8))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
		# подпись уводим прочь от ближнего соседа: в гнезде Волков места стоят
		# в полутора днях друг от друга, и подписи иначе липнут
		label.position = Vector2(-150.0, -118.0) if _label_above(place) else Vector2(-150.0, 16.0)
		label.size = Vector2(300.0, 0.0)
		marker.add_child(label)
		var spot := spot_for(place.title)
		if spot != null:
			# гекс ложится на самое дно маркера: точка и подпись остаются поверх
			var hex := MapSpotHex.new()
			hex.name = "SpotHex"
			hex.spot = spot
			hex.ink = ink
			hex.chosen.connect(open_spot)
			marker.add_child(hex)
			marker.move_child(hex, 0)
			_spot_hexes.append({"hex": hex, "target": spot.target})
	# дела-точки: золотой гекс с подписью прямо по координатам, без метки места
	for i in spots.size():
		var spot := spots[i]
		if spot == null or spot.place != "" or spot.position == Vector2.ZERO:
			continue
		var marker := Control.new()
		marker.name = "Spot_%d" % (i + 1)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.set_meta("spot_position", spot.position)
		_markers.add_child(marker)
		var hex := MapSpotHex.new()
		hex.name = "SpotHex"
		hex.spot = spot
		hex.ink = LEVEL_INK
		# дело читается сразу: гекс в 1.5 раза больше прежнего (просьба автора)
		hex.radius = 54.0
		hex.stroke = 3.6
		hex.chosen.connect(open_spot)
		marker.add_child(hex)
		_spot_hexes.append({"hex": hex, "target": spot.target})
		var caption := Label.new()
		caption.name = "Caption"
		caption.text = Lang.l(spot.caption())
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# подпись дела крупнее и ярче (просьба автора): читается поверх тумана
		caption.add_theme_font_size_override("font_size", 22)
		caption.add_theme_color_override("font_color", LEVEL_INK)
		caption.add_theme_color_override("font_shadow_color", Color(1.0, 0.97, 0.88, 0.9))
		caption.add_theme_constant_override("shadow_offset_x", 1)
		caption.add_theme_constant_override("shadow_offset_y", 1)
		caption.position = spot.position * _sheet.size + SPOT_CAPTION_OFFSET
		caption.size = Vector2(300.0, 0.0)
		caption.set_meta("spot_position", spot.position)
		_spot_captions.add_child(caption)


## Ставит метки и тракты по долям карты: размеры листа могли измениться.
func _place_markers() -> void:
	if _markers == null or _sheet == null:
		return
	for child in _markers.get_children():
		if child.has_meta("place"):
			var place := child.get_meta("place") as WorldPlace
			if place != null:
				child.position = place.position * _sheet.size
			continue
		var spot_at: Vector2 = child.get_meta("spot_position", Vector2.ZERO)
		child.position = spot_at * _sheet.size
	if _spot_captions != null:
		for caption in _spot_captions.get_children():
			var spot_at: Vector2 = caption.get_meta("spot_position", Vector2.ZERO)
			caption.position = spot_at * _sheet.size + SPOT_CAPTION_OFFSET
	for road in _road_lines:
		var from_place: WorldPlace = road["from"]
		var to_place: WorldPlace = road["to"]
		var a := from_place.position * _sheet.size
		var b := to_place.position * _sheet.size
		var bend: Vector2 = road["bend"]
		var span := b - a
		var across := Vector2(-span.y, span.x).normalized() * bend.y
		var middle := a + span * (0.5 + bend.x) + across
		var line := road["line"] as Line2D
		if line != null:
			line.points = PackedVector2Array([a, middle, b])
		var days := road["days"] as Label
		if days != null:
			# плашку дней уводим вбок от дороги: иначе она ложится на подписи мест
			var aside := across.normalized() * 30.0
			if aside == Vector2.ZERO:
				aside = Vector2(0.0, -30.0)
			days.position = middle + aside + Vector2(-46.0, -12.0)
			days.size = Vector2(92.0, 0.0)
			days.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Клик по карте: ближняя метка становится выбранной, панель рассказывает о ней.
func _on_sheet_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	if variant == null:
		return
	# правый клик убирает ближнюю пометку — и в режиме пометок, и без него
	if button.button_index == MOUSE_BUTTON_RIGHT:
		remove_note_at(button.position / _sheet.size)
		return
	if _notes_mode:
		# режим пометок: левый клик ставит номер в этой точке
		if button.button_index == MOUSE_BUTTON_LEFT:
			add_note(button.position / _sheet.size)
		return
	if button.button_index != MOUSE_BUTTON_LEFT:
		return
	var best: WorldPlace = null
	var best_distance := PICK_RADIUS
	for place in variant.places:
		if place == null:
			continue
		var at := place.position * _sheet.size
		var distance := at.distance_to(button.position)
		if distance < best_distance:
			best_distance = distance
			best = place
	_show_place(best)


## Кнопка «Пометки»: включает и выключает режим пометок.
func _on_notes_toggled(pressed: bool) -> void:
	_notes_mode = pressed
	if _sheet != null:
		_sheet.mouse_default_cursor_shape = Control.CURSOR_CROSS if pressed \
				else Control.CURSOR_ARROW
	_refresh_notes_button()
	_show_place(_picked)


## Кнопка пометок: видна, когда инструмент разрешён, и подписана по режиму.
func _refresh_notes_button() -> void:
	var notes_button := get_node_or_null("NotesButton") as Button
	if notes_button == null:
		return
	notes_button.visible = show_notes
	notes_button.text = Lang.l("Пометки: вкл") if _notes_mode else Lang.l("Пометки")


## Есть ли сейчас режим пометок: для проверок и наладки.
func is_notes_mode() -> bool:
	return _notes_mode


## Читает пометки с диска: точки в долях листа.
func _load_notes() -> void:
	_notes.clear()
	if not FileAccess.file_exists(notes_path):
		return
	var file := FileAccess.open(notes_path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary) or not parsed.has("notes"):
		return
	var list: Array = parsed["notes"]
	for entry in list:
		if entry is Dictionary and entry.has("x") and entry.has("y"):
			var spot := Vector2(float(entry["x"]), float(entry["y"]))
			_notes.append(spot.clamp(Vector2.ZERO, Vector2.ONE))


## Пишет пометки на диск: номер — порядок, место — доли листа.
func _save_notes() -> void:
	var list: Array = []
	for note in _notes:
		list.append({"x": note.x, "y": note.y})
	var file := FileAccess.open(notes_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"notes": list}, "  "))


## Пересобирает значки пометок: алый круг с номером, как карандаш на карте.
func _build_notes() -> void:
	if _notes_layer == null:
		return
	for child in _notes_layer.get_children():
		_notes_layer.remove_child(child)
		child.queue_free()
	for i in _notes.size():
		var note := Panel.new()
		note.name = "Note_%d" % (i + 1)
		note.custom_minimum_size = Vector2(NOTE_SIZE, NOTE_SIZE)
		note.size = Vector2(NOTE_SIZE, NOTE_SIZE)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = NOTE_INK
		style.border_color = Color(1.0, 0.97, 0.88, 0.9)
		style.set_border_width_all(2)
		style.set_corner_radius_all(int(NOTE_SIZE * 0.5))
		note.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.name = "Number"
		label.text = str(i + 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = note.size
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
		note.add_child(label)
		_notes_layer.add_child(note)


## Ставит значки пометок по долям карты: размеры листа могли измениться.
func _place_notes() -> void:
	if _notes_layer == null or _sheet == null:
		return
	var children := _notes_layer.get_children()
	for i in _notes.size():
		if i >= children.size():
			break
		var node := children[i] as Control
		if node == null:
			continue
		node.position = _notes[i] * _sheet.size - node.size * 0.5


## Ставит пометку в долях карты и сохраняет её на диск.
func add_note(rel: Vector2, save := true) -> void:
	_notes.append(rel.clamp(Vector2.ZERO, Vector2.ONE))
	_build_notes()
	_place_notes()
	if save:
		_save_notes()
	if _notes_mode:
		_show_place(_picked)


## Убирает ближнюю пометку к точке (в долях карты): для правого клика.
func remove_note_at(rel: Vector2, save := true) -> bool:
	if _sheet == null or _notes.is_empty():
		return false
	var at := rel * _sheet.size
	var best := -1
	var best_distance := NOTE_PICK
	for i in _notes.size():
		var distance := (_notes[i] * _sheet.size).distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = i
	if best < 0:
		return false
	_notes.remove_at(best)
	_build_notes()
	_place_notes()
	if save:
		_save_notes()
	if _notes_mode:
		_show_place(_picked)
	return true


## Стирает все пометки карты.
func clear_notes(save := true) -> void:
	if _notes.is_empty():
		return
	_notes.clear()
	_build_notes()
	if save:
		_save_notes()
	if _notes_mode:
		_show_place(_picked)


## Пометки карты в долях листа: для проверок и разговора по номерам.
func notes() -> Array[Vector2]:
	return _notes.duplicate()


## Заполняет панель: кто здесь, что за место и куда отсюда идут тракты.
func _show_place(place: WorldPlace) -> void:
	_picked = place
	if _panel_title == null or _panel_text == null:
		return
	var lines := PackedStringArray()
	if place == null:
		_panel_title.text = Lang.l(region_title())
		lines.append(Lang.l("Нажми на метку — увидишь, какое это место и сколько дней идти до соседей."))
		if spot_count() > 0:
			lines.append(Lang.l("Золотые гексы — места, где ждёт дело: нажми и играй. Дел на карте: %d.")
					% spot_count())
		if variant != null and variant.note != "":
			lines.append("")
			lines.append(Lang.l(variant.note))
		lines.append("")
		lines.append(Lang.l("Мест на карте: %d, трактов: %d.") % [
			variant.places.size() if variant != null else 0,
			variant.roads.size() if variant != null else 0,
		])
		if _notes_mode:
			lines.append("")
			lines.append(Lang.l("Режим пометок: левый клик — поставить, правый — убрать. Пометок: %d.")
					% _notes.size())
		_panel_text.text = "\n".join(lines)
		return
	_panel_title.text = Lang.l(place.title)
	var kind := Lang.l(_kind_name(place.kind))
	if place.house != "":
		kind += Lang.l(", дом %s") % Lang.l(place.house)
	lines.append(kind)
	if place.note != "":
		lines.append(Lang.l(place.note))
	var spot := spot_for(place.title)
	if spot != null:
		lines.append("")
		lines.append(Lang.l("Ждёт дело: %s. Нажми на золотой гекс у метки.") % Lang.l(spot.caption()))
	var ways := _ways_of(place)
	lines.append("")
	if ways.size() > 0:
		lines.append(Lang.l("Отсюда идут тракты:"))
		for way in ways:
			lines.append("  • %s — %s" % [Lang.l(String(way[0])), Lang.l(String(way[1]))])
	else:
		lines.append(Lang.l("Трактов отсюда нет."))
	if _notes_mode:
		lines.append("")
		lines.append(Lang.l("Режим пометок: левый клик — поставить, правый — убрать. Пометок: %d.")
				% _notes.size())
	_panel_text.text = "\n".join(lines)


## Дело места, если оно расставлено на карте. Null — место живёт без дела.
func spot_for(place_title: String) -> MapSpot:
	for spot in spots:
		if spot != null and spot.place == place_title:
			return spot
	return null


## Имена мест, где ждёт дело: для проверок и подсказок.
func spot_titles() -> PackedStringArray:
	var names := PackedStringArray()
	for spot in spots:
		if spot != null:
			names.append(spot.place)
	return names


## Путь дела места: для проверок и панели. Пусто — дела нет.
func spot_target(place_title: String) -> String:
	var spot := spot_for(place_title)
	return spot.target if spot != null else ""


## Точки дел в долях листа: по имени места или по своей позиции.
func spot_positions() -> PackedVector2Array:
	var result := PackedVector2Array()
	for spot in spots:
		if spot == null:
			continue
		if spot.place != "" and variant != null:
			var place := variant.place_at(spot.place)
			if place != null:
				result.append(place.position)
				continue
		if spot.position != Vector2.ZERO:
			result.append(spot.position)
	return result


## Туман войны: пелена по полям и прорехи по точкам дел. Видно и в редакторе.
func _apply_fog() -> void:
	if _fog_layer == null or _fog_material == null:
		return
	_fog_layer.visible = fog_enabled
	_fog_material.set_shader_parameter("density", fog_density)
	_fog_material.set_shader_parameter("fog_colour", fog_colour)
	_fog_material.set_shader_parameter("grain", fog_grain)
	_fog_material.set_shader_parameter("clear", fog_clear)
	var holes := spot_positions()
	_fog_material.set_shader_parameter("spot_count", holes.size())
	_fog_material.set_shader_parameter("spots", holes)
	if _sheet != null and _sheet.size.y > 0.0:
		_fog_material.set_shader_parameter("stretch",
				Vector2(_sheet.size.x / _sheet.size.y, 1.0))


## Сколько дел расставлено на карте.
func spot_count() -> int:
	var count := 0
	for spot in spots:
		if spot != null:
			count += 1
	return count


## Щелчок по гексу: ведём игрока в дело места. `*.tres` — уровень (сцена боя
## поднимает его из `LevelData.pending`), `*.tscn` — сцена сама по себе.
func open_spot(spot: MapSpot) -> void:
	if Engine.is_editor_hint() or spot == null or spot.target.is_empty():
		return
	if required_level != "" and spot.target != required_level:
		# путь героя идёт мимо этого дела: честно говорим, а не молчим
		if _panel_title != null:
			_panel_title.text = spot.caption()
		if _panel_text != null:
			_panel_text.text = Lang.l("Дорога сюда ещё закрыта: сначала ближнее дело. Свечение золота укажет, куда идти.")
		return
	required_level = ""
	_active_hex = null
	if spot.target.ends_with(".tres"):
		var level := load(spot.target) as LevelData
		if level == null:
			return
		LevelData.pending = level
		get_tree().change_scene_to_file(battle_scene)
		return
	get_tree().change_scene_to_file(spot.target)


## Путь героя на карте: свечение ведёт к единственному открытому делу,
## чужие дела приглушены и честно отвечают «ещё закрыто» (17.12.2026).
func _apply_level_gate() -> void:
	_active_hex = null
	if required_level == "":
		for pair in _spot_hexes:
			var hex := pair["hex"] as Control
			if is_instance_valid(hex):
				hex.modulate = Color(1, 1, 1, 1)
		return
	for pair in _spot_hexes:
		var hex := pair["hex"] as Control
		if not is_instance_valid(hex):
			continue
		if String(pair["target"]) == required_level:
			hex.modulate = Color(1.08, 1.04, 0.94, 1.0)
			_active_hex = hex
		else:
			hex.modulate = Color(0.9, 0.9, 0.9, 0.45)
	if _panel_title == null or _panel_text == null:
		return
	var caption := ""
	for spot in spots:
		if spot != null and spot.target == required_level:
			caption = spot.caption()
	_panel_title.text = Lang.l("Дорога ведёт дальше")
	var lines := PackedStringArray()
	lines.append(Lang.l("Следующее дело: %s.") % Lang.l(caption) if caption != "" \
			else Lang.l("Следующее дело ждёт на карте."))
	lines.append(Lang.l("Оно светится: нажми на золотой гекс — и начнётся бой."))
	lines.append(Lang.l("Пройдёшь бой — герой вернётся к разговорам, и карта позовёт снова."))
	lines.append("")
	lines.append(Lang.l("Прочие дела откроются в свой черёд."))
	_panel_text.text = "\n".join(lines)


## Свечение открытого дела: карта дышит и сама показывает, куда идти.
func _process(_delta: float) -> void:
	if _active_hex == null or not is_instance_valid(_active_hex):
		return
	var t := Time.get_ticks_msec() / 1000.0
	_active_hex.modulate = Color(1.08, 1.04, 0.94, 0.72 + 0.28 * sin(t * 2.6))


## Куда и сколько идти от места: путь и дни с плашек трактов.
func _ways_of(place: WorldPlace) -> Array:
	var ways: Array = []
	if variant == null:
		return ways
	for road in variant.roads:
		if road == null:
			continue
		if road.from_place == place.title:
			ways.append([road.to_place, road.days])
		elif road.to_place == place.title:
			ways.append([road.from_place, road.days])
	return ways


## Имя рода места для панели.
func _kind_name(kind: int) -> String:
	match kind:
		0: return "земля"
		1: return "столица"
		2: return "город"
		3: return "вольный город"
		4: return "наше поместье"
		5: return "вода"
		6: return "храм"
		7: return "столица империи"
	return "место"


## Подписывать метку сверху или снизу: подпись уходит прочь от ближайшего соседа,
## поэтому у пары близких мест подписи встают по разные стороны от точек.
func _label_above(place: WorldPlace) -> bool:
	if variant == null:
		return false
	# у самого верха листа подпись ставим только снизу, иначе она уходит за край
	if place.position.y < 0.22:
		return false
	var closest := 1.6 / maxf(variant.canvas_days.x, 0.001)
	var nearest: WorldPlace = null
	var nearest_distance := closest
	for other in variant.places:
		if other == null or other == place:
			continue
		var distance := place.position.distance_to(other.position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = other
	if nearest == null:
		return false
	return nearest.position.y > place.position.y


## Размер точки метки по роду места: столицы крупнее, города мельче.
func _dot_size(kind: int) -> float:
	match kind:
		0: return 16.0
		1: return 22.0
		2: return 15.0
		3: return 19.0
		4: return 24.0
		5: return 18.0
		6: return 17.0
		7: return 24.0
	return 16.0


## Чернила подписи по роду места: те же, что на карте мира.
func _ink_for(kind: int) -> Color:
	match kind:
		0: return INK
		1: return CAPITAL_INK
		2: return CITY_INK
		3: return FREE_INK
		4: return HOME_INK
		5: return WATER_INK
		6: return TEMPLE_INK
		7: return CAPITAL_INK
	return INK


## Возврат: открытая поверх (родитель не корень) карта просто закрывается, а
## открытая сценой — возвращается в раздел «Карта».
func _on_back_pressed() -> void:
	required_level = ""
	_active_hex = null
	if return_scene != "":
		var back_to := return_scene
		return_scene = ""
		get_tree().change_scene_to_file(back_to)
		return
	var parent := get_parent()
	if parent != null and not (parent is Window):
		queue_free()
		return
	get_tree().change_scene_to_file("res://menu.tscn")


## Язык переключён: карта собрана кодом, поэтому собирается заново на новом языке.
func _on_language_changed() -> void:
	_build_screen()
	_rebuild()
	_build_notes()
	_place_notes()


## Что писать в панели: короткая выжимка для проверок и подсказок.
func panel_text() -> String:
	return _panel_text.text if _panel_text != null else ""


## Имена мест на карте: для проверок и для экранов, что зовут эту карту.
func place_titles() -> PackedStringArray:
	var names := PackedStringArray()
	if variant == null:
		return names
	for place in variant.places:
		if place != null:
			names.append(place.title)
	return names
