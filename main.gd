extends Node2D

const ARENA := Rect2(24.0, 88.0, 1104.0, 536.0)
const PLAYER_RADIUS := 14.0
const GEM_RADIUS := 9.0
const ENEMY_HALF_SIZE := 12.0
const MOVE_SPEED := 260.0
const DASH_SPEED := 850.0
const DASH_DURATION := 0.16
const DASH_COOLDOWN := 1.0
const ENEMY_SPEED := 115.0
const BLUE := Color("42a5ff")
const GREEN := Color("50ed98")
const RED := Color("ff5264")

var player := Vector2(576.0, 356.0)
var facing := Vector2.RIGHT
var dash_direction := Vector2.RIGHT
var dash_remaining := 0.0
var cooldown := 0.0
var time_left := 60.0
var score := 0
var gem_clock := 0.0
var enemy_clock := 0.0
var gems: Array[Vector2] = []
var enemies: Array[Vector2] = []
var ended := false
var random := RandomNumberGenerator.new()
var score_label: Label
var time_label: Label
var dash_label: Label
var dash_bar: ProgressBar
var game_over_layer: ColorRect
var final_label: Label
var restart_button: Button


func _ready() -> void:
	random.randomize()
	register_action("move_left", [KEY_A, KEY_LEFT])
	register_action("move_right", [KEY_D, KEY_RIGHT])
	register_action("move_up", [KEY_W, KEY_UP])
	register_action("move_down", [KEY_S, KEY_DOWN])
	register_action("dash", [KEY_SPACE])
	register_action("restart", [KEY_R])
	build_hud()
	restart()


func register_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)


func make_label(text: String, position: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.position = position
	label.add_theme_font_size_override("font_size", font_size)
	return label


func build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(make_label("GEM DASH", Vector2(24, 18), 28))
	score_label = make_label("", Vector2(300, 23), 22)
	canvas.add_child(score_label)
	time_label = make_label("", Vector2(510, 23), 22)
	canvas.add_child(time_label)
	dash_label = make_label("", Vector2(760, 14), 18)
	canvas.add_child(dash_label)
	dash_bar = ProgressBar.new()
	dash_bar.position = Vector2(760, 44)
	dash_bar.size = Vector2(368, 10)
	dash_bar.max_value = DASH_COOLDOWN
	dash_bar.show_percentage = false
	dash_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(dash_bar)
	game_over_layer = ColorRect.new()
	game_over_layer.size = Vector2(1152, 648)
	game_over_layer.color = Color(0.02, 0.025, 0.04, 0.92)
	canvas.add_child(game_over_layer)
	var title := make_label("GAME OVER", Vector2(326, 202), 48)
	title.size.x = 500
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_layer.add_child(title)
	final_label = make_label("", Vector2(326, 280), 26)
	final_label.size = Vector2(500, 85)
	final_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_layer.add_child(final_label)
	restart_button = Button.new()
	restart_button.text = "Restart"
	restart_button.position = Vector2(466, 392)
	restart_button.size = Vector2(220, 56)
	restart_button.add_theme_font_size_override("font_size", 24)
	restart_button.pressed.connect(restart)
	game_over_layer.add_child(restart_button)


func restart() -> void:
	player = ARENA.get_center()
	facing = Vector2.RIGHT
	dash_direction = Vector2.RIGHT
	dash_remaining = 0.0
	cooldown = 0.0
	time_left = 60.0
	score = 0
	gem_clock = 0.0
	enemy_clock = 0.0
	gems.clear()
	enemies.clear()
	ended = false
	game_over_layer.hide()
	restart_button.release_focus()
	update_hud()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and not event.is_echo():
		restart()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if ended:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		finish("Time's up!")
		return
	cooldown = maxf(0.0, cooldown - delta)
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if movement != Vector2.ZERO:
		facing = movement.normalized()
	if Input.is_action_just_pressed("dash") and cooldown <= 0.0:
		dash_direction = facing
		dash_remaining = DASH_DURATION
		cooldown = DASH_COOLDOWN
	var previous_player := player
	if dash_remaining > 0.0:
		var dash_step := minf(delta, dash_remaining)
		player += dash_direction * DASH_SPEED * dash_step
		dash_remaining = maxf(0.0, dash_remaining - delta)
		player += movement * MOVE_SPEED * (delta - dash_step)
	else:
		player += movement * MOVE_SPEED * delta
	player = player.clamp(ARENA.position + Vector2.ONE * PLAYER_RADIUS, ARENA.end - Vector2.ONE * PLAYER_RADIUS)
	gem_clock += delta
	enemy_clock += delta
	while gem_clock >= 1.5:
		gem_clock -= 1.5
		spawn_gem()
	while enemy_clock >= 2.0:
		enemy_clock -= 2.0
		spawn_enemy()
	for index in range(gems.size() - 1, -1, -1):
		var closest := Geometry2D.get_closest_point_to_segment(gems[index], previous_player, player)
		if closest.distance_squared_to(gems[index]) <= pow(PLAYER_RADIUS + GEM_RADIUS, 2):
			gems.remove_at(index)
			score += 1
			time_left += 2.0
	for index in range(enemies.size()):
		var previous_enemy := enemies[index]
		enemies[index] = previous_enemy.move_toward(player, ENEMY_SPEED * delta)
		var relative_start := previous_player - previous_enemy
		var relative_end := player - enemies[index]
		if hits_enemy(relative_start, relative_end):
			finish("Caught by an enemy!")
			return
	update_hud()
	queue_redraw()


func hits_enemy(start: Vector2, end: Vector2) -> bool:
	var bounds := Rect2(Vector2.ONE * -ENEMY_HALF_SIZE, Vector2.ONE * ENEMY_HALF_SIZE * 2.0)
	if bounds.has_point(start) or bounds.has_point(end):
		return true
	var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	for index in range(4):
		var edge_start: Vector2 = corners[index]
		var edge_end: Vector2 = corners[(index + 1) % 4]
		if Geometry2D.segment_intersects_segment(start, end, edge_start, edge_end) != null:
			return true
		var closest_start := Geometry2D.get_closest_point_to_segment(start, edge_start, edge_end)
		var closest_end := Geometry2D.get_closest_point_to_segment(end, edge_start, edge_end)
		var closest_corner := Geometry2D.get_closest_point_to_segment(edge_start, start, end)
		if minf(minf(start.distance_to(closest_start), end.distance_to(closest_end)), edge_start.distance_to(closest_corner)) <= PLAYER_RADIUS:
			return true
	return false


func spawn_gem() -> void:
	var margin := Vector2.ONE * (GEM_RADIUS + 8.0)
	var position := Vector2(random.randf_range(ARENA.position.x + margin.x, ARENA.end.x - margin.x), random.randf_range(ARENA.position.y + margin.y, ARENA.end.y - margin.y))
	gems.append(position)


func spawn_enemy() -> void:
	var position := Vector2.ZERO
	match random.randi_range(0, 3):
		0:
			position = Vector2(ARENA.position.x, random.randf_range(ARENA.position.y, ARENA.end.y))
		1:
			position = Vector2(ARENA.end.x, random.randf_range(ARENA.position.y, ARENA.end.y))
		2:
			position = Vector2(random.randf_range(ARENA.position.x, ARENA.end.x), ARENA.position.y)
		3:
			position = Vector2(random.randf_range(ARENA.position.x, ARENA.end.x), ARENA.end.y)
	enemies.append(position)


func update_hud() -> void:
	score_label.text = "SCORE  %d" % score
	time_label.text = "TIME  %02d" % int(ceil(time_left))
	time_label.modulate = RED if time_left <= 10.0 else Color.WHITE
	dash_label.text = "DASH  READY" if cooldown <= 0.0 else "DASH  %.1fs" % cooldown
	dash_label.modulate = BLUE if cooldown <= 0.0 else Color.WHITE
	dash_bar.value = DASH_COOLDOWN - cooldown


func finish(reason: String) -> void:
	ended = true
	update_hud()
	final_label.text = "%s\nFinal score: %d" % [reason, score]
	game_over_layer.show()
	restart_button.grab_focus()
	queue_redraw()


func _draw() -> void:
	draw_rect(ARENA, Color("101b25"))
	for grid_x in range(24, 1129, 40):
		draw_line(Vector2(grid_x, 88), Vector2(grid_x, 624), Color(0.12, 0.21, 0.25, 0.35))
	for grid_y in range(88, 625, 40):
		draw_line(Vector2(24, grid_y), Vector2(1128, grid_y), Color(0.12, 0.21, 0.25, 0.35))
	draw_rect(ARENA, Color("34515e"), false, 2.0)
	for gem in gems:
		draw_circle(gem, GEM_RADIUS + 4.0, Color(0.3, 0.95, 0.6, 0.12))
		draw_colored_polygon(PackedVector2Array([gem + Vector2(0, -GEM_RADIUS), gem + Vector2(GEM_RADIUS, 0), gem + Vector2(0, GEM_RADIUS), gem + Vector2(-GEM_RADIUS, 0)]), GREEN)
	for enemy in enemies:
		draw_rect(Rect2(enemy - Vector2.ONE * ENEMY_HALF_SIZE, Vector2.ONE * ENEMY_HALF_SIZE * 2.0), RED)
	if dash_remaining > 0.0:
		draw_line(player - dash_direction * 44.0, player, Color(0.26, 0.65, 1.0, 0.4), PLAYER_RADIUS * 1.5, true)
	draw_circle(player, PLAYER_RADIUS + 4.0, Color(0.26, 0.65, 1.0, 0.15))
	draw_circle(player, PLAYER_RADIUS, BLUE)
	draw_circle(player + facing * 6.0, 3.0, Color.WHITE)