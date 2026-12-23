@tool
class_name MapController
extends Node2D

## Emitted when the player selects a hex that holds a tile.
signal cell_selected(cell: Vector2i)
## Emitted when the player asks for the next turn.
signal end_turn_pressed
## Emitted when a selection frame is drawn: the squad it covers.
signal squad_selected(rect: Rect2)

## The map this controller drives. Resolved automatically from the child named
## "HexGrid" when left empty.
@export var hex_grid: HexGrid
## Camera that follows the player's input. Resolved from the child named
## "Camera2D" when left empty.
@export var camera: Camera2D
## Правила движения: из них берутся юниты отряда для рамки. Находится у ребёнка
## "Movement", если поле пустое.
@export var movement: MoveController

@export_group("Camera")
## Pixels per second at zoom 1.
@export var pan_speed := 900.0
## How much one wheel notch changes the zoom.
@export var zoom_step := 1.1
@export var zoom_min := 0.4
@export var zoom_max := 2.5
## Keep the camera inside the map. The limits show up in the editor's 2D view.
@export var limit_to_map := true

@export_group("Input")
## Keep the hover highlight under the mouse while the game runs.
@export var hover_enabled := true
## Режим конструктора: клики по карте достаются палитре конструктора, а выбор
## юнитов и рамка отряда выключены. Камера и зум работают как обычно, а конец
## хода молчит: пустая песочница иначе сразу проигрывала бы сама себе.
@export var constructor_mode := false

@export_group("Squad frame")
## Цвет рамки выделения отрядом.
@export var drag_colour: Color = Color(0.55, 0.85, 1.0, 0.8)
## Цвет кольца вокруг юнита, попавшего в отряд.
@export var squad_colour: Color = Color(0.55, 0.85, 1.0, 0.9)
## Насколько нужно протянуть мышь, чтобы это считалось рамкой, а не щелчком.
@export var drag_threshold: float = 8.0

## Текущая рамка выделения, в мировых координатах.
var drag_rect: Rect2 = Rect2()
## Где началась протяжка мыши.
var drag_start: Vector2 = Vector2.ZERO
## Тянут ли рамку прямо сейчас.
var dragging: bool = false


func _ready() -> void:
	_resolve_nodes()
	_apply_camera_limits()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_pan(delta)
	if hover_enabled and hex_grid != null:
		hover_at(get_global_mouse_position())
	# кольца отряда едут вместе с юнитами, пока те идут
	if movement != null and not movement.squad.is_empty():
		queue_redraw()


## Marks the cell under `world_position` as hovered, or clears it when off the map.
func hover_at(world_position: Vector2) -> void:
	if hex_grid == null:
		return
	var cell := hex_grid.world_to_hex(world_position)
	hex_grid.highlight_cell = cell if hex_grid.has_hex(cell) else HexGrid.INVALID_CELL


func _pan(delta: float) -> void:
	if camera == null:
		return
	var direction := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	if direction == Vector2.ZERO:
		return
	# dividing by the zoom keeps the pan speed constant on screen
	camera.position += direction * pan_speed * delta / maxf(camera.zoom.x, 0.01)


## Zooms around the mouse cursor, so the hex under it stays put.
func zoom_by(factor: float) -> void:
	if camera == null:
		return
	var before := get_global_mouse_position()
	var zoom := clampf(camera.zoom.x * factor, zoom_min, zoom_max)
	if is_equal_approx(zoom, camera.zoom.x):
		return
	camera.zoom = Vector2(zoom, zoom)
	camera.force_update_scroll()
	camera.position += before - get_global_mouse_position()


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event.is_action_pressed("zoom_in"):
		zoom_by(zoom_step)
	elif event.is_action_pressed("zoom_out"):
		zoom_by(1.0 / zoom_step)
	elif event is InputEventMouseMotion and dragging:
		_update_drag(_event_world(event))
	elif not constructor_mode and event.is_action_pressed("select"):
		_begin_drag(_event_world(event))
	elif not constructor_mode and event.is_action_released("select"):
		_finish_drag(_event_world(event))
	elif event.is_action_pressed("cancel"):
		dragging = false
		drag_rect = Rect2()
		queue_redraw()
		if hex_grid != null:
			hex_grid.selected_cell = HexGrid.INVALID_CELL
	elif not constructor_mode and event.is_action_pressed("end_turn"):
		# в конструкторе конец хода молчит: поле ещё не расставлено
		end_turn_pressed.emit()


## Marks the cell under `world_position` as selected and emits cell_selected().
## Off the map it just clears the selection.
func select_at(world_position: Vector2) -> void:
	if hex_grid == null:
		return
	var cell := hex_grid.world_to_hex(world_position)
	if not hex_grid.has_hex(cell):
		hex_grid.selected_cell = HexGrid.INVALID_CELL
		return
	hex_grid.selected_cell = cell
	cell_selected.emit(cell)


## Мировая точка события мыши: у клика берётся его собственная позиция (она точнее
## глобальной, которая может отставать на кадр).
func _event_world(event: InputEvent) -> Vector2:
	var mouse := event as InputEventMouse
	if mouse != null:
		return get_canvas_transform().affine_inverse() * mouse.position
	return get_global_mouse_position()


## Начало протяжки: рамка пойдёт от этой точки.
func _begin_drag(world_position: Vector2) -> void:
	drag_start = world_position
	drag_rect = Rect2(world_position, Vector2.ZERO)
	dragging = true
	queue_redraw()


## Протяжка: рамка тянется от точки нажатия до курсора.
func _update_drag(world_position: Vector2) -> void:
	if not dragging:
		return
	drag_rect = Rect2(drag_start, Vector2.ZERO).expand(world_position)
	queue_redraw()


## Отпускание: короткая протяжка считается щелчком, длинная - выделением отряда.
func _finish_drag(world_position: Vector2) -> void:
	if not dragging:
		return
	dragging = false
	var rect := drag_rect
	drag_rect = Rect2()
	queue_redraw()
	if rect.size.length() < drag_threshold:
		select_at(world_position)
		return
	squad_selected.emit(rect)


## Рисует рамку выделения и кольца вокруг юнитов отряда.
func _draw() -> void:
	if dragging and drag_rect.size.length() > 0.0:
		draw_rect(Rect2(drag_rect.position, drag_rect.size),
				Color(drag_colour, drag_colour.a * 0.15), true)
		draw_rect(Rect2(drag_rect.position, drag_rect.size), drag_colour, false, 2.0)
	if movement == null:
		return
	for unit in movement.squad:
		if is_instance_valid(unit):
			draw_arc(unit.global_position, 26.0, 0.0, TAU, 28, squad_colour, 2.0)


func _resolve_nodes() -> void:
	if hex_grid == null:
		hex_grid = get_node_or_null("HexGrid") as HexGrid
	if camera == null:
		camera = get_node_or_null("Camera2D") as Camera2D
	if movement == null:
		movement = get_node_or_null("Movement") as MoveController


## Clamps the camera to the drawn map. Runs in the editor too, so the limits are
## visible in the 2D view while the scene is being edited.
func _apply_camera_limits() -> void:
	if camera == null or hex_grid == null:
		return
	if not limit_to_map:
		camera.limit_left = -10000000
		camera.limit_top = -10000000
		camera.limit_right = 10000000
		camera.limit_bottom = 10000000
		return
	var bounds := hex_grid.world_bounds()
	if bounds.size == Vector2.ZERO:
		return
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)