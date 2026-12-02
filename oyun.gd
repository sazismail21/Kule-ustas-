extends Control

enum Screen { HOME, PLAY, PAUSE, RESULT }

const INITIAL_WIDTH := 210.0
const BLOCK_HEIGHT := 54.0
const DROP_GAP := 80.0
const DROP_DURATION := 0.18
const PERFECT_TOLERANCE := 2.0
const SAVE_FILE := "user://rekor.cfg"
const TILE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/cini-0.png"),
	preload("res://assets/cini-1.png"),
	preload("res://assets/cini-2.png"),
	preload("res://assets/cini-3.png"),
]

var screen := Screen.HOME
var tower: Array[Dictionary] = []
var falling_pieces: Array[Dictionary] = []
var score := 0
var record := 0
var perfect_streak := 0
var motif_height := -1
var phase := 0.0
var camera := 0.0
var banner_time := 0.0
var landing_time := 0.0
var new_record := false
var background: Texture2D
var plinth: Texture2D

var card: PanelContainer
var card_title: Label
var card_detail: Label
var primary: Button
var secondary: Button
var counter: Label
var pause_button: Button

func _ready() -> void:
	resized.connect(queue_redraw)
	background = load("res://assets/teras.jpg") if ResourceLoader.exists("res://assets/teras.jpg") else null
	plinth = load("res://assets/kaide.png") if ResourceLoader.exists("res://assets/kaide.png") else null
	var save := ConfigFile.new()
	if save.load(SAVE_FILE) == OK:
		record = maxi(0, int(save.get_value("oyun", "rekor", 0)))
	build_interface()
	reset_tower()
	show_screen(Screen.HOME)

func build_interface() -> void:
	var hud := MarginContainer.new()
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	for side in ["left", "right", "top"]:
		hud.add_theme_constant_override("margin_" + side, 20)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	hud.add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter = Label.new()
	counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counter.add_theme_font_size_override("font_size", 20)
	counter.add_theme_constant_override("outline_size", 9)
	counter.add_theme_color_override("font_outline_color", Color("#163e42"))
	row.add_child(counter)
	pause_button = make_button("Ⅱ", Color("#106467"))
	pause_button.custom_minimum_size.x = 54
	row.add_child(pause_button)
	pause_button.pressed.connect(func(): show_screen(Screen.PAUSE))

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card = PanelContainer.new()
	card.custom_minimum_size.x = 300
	card.add_theme_stylebox_override("panel", style(Color("#fff3d9"), 24, 22))
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	card_title = make_label(column, 35)
	card_detail = make_label(column, 18)
	primary = make_button("", Color("#b84431"))
	secondary = make_button("Ana sayfa", Color("#106467"))
	column.add_child(primary)
	column.add_child(secondary)
	primary.pressed.connect(func():
		if screen == Screen.PAUSE:
			show_screen(Screen.PLAY)
		else:
			start_round()
	)
	secondary.pressed.connect(func():
		reset_tower()
		show_screen(Screen.HOME)
	)

func make_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#163e42"))
	parent.add_child(label)
	return label

func make_button(title: String, color: Color) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_stylebox_override("normal", style(color, 12, 7))
	button.add_theme_stylebox_override("hover", style(color.lightened(0.1), 12, 7))
	button.add_theme_stylebox_override("pressed", style(color.darkened(0.13), 12, 7))
	return button

func style(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.shadow_color = Color(0.1, 0.09, 0.06, 0.35)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 4)
	return box

func show_screen(next: Screen) -> void:
	screen = next
	card.visible = screen != Screen.PLAY
	pause_button.visible = screen == Screen.PLAY
	counter.visible = screen == Screen.PLAY
	secondary.visible = screen != Screen.HOME
	match screen:
		Screen.HOME:
			card_title.text = "Kule Ustası"
			card_detail.text = "Rekorun  %d kat" % record
			primary.text = "Oyna"
		Screen.PAUSE:
			card_title.text = "Duraklatıldı"
			card_detail.text = "%d kat" % score
			primary.text = "Devam et"
		Screen.RESULT:
			card_title.text = "Yeni rekor!" if new_record else "Tur bitti"
			card_detail.text = "%d kat   ·   Rekor %d" % [score, record]
			primary.text = "Tekrar oyna"
	update_counter()
	queue_redraw()

func reset_tower() -> void:
	tower.assign([{"x": -INITIAL_WIDTH / 2.0, "width": INITIAL_WIDTH, "offset": 0.0, "tile": 1}])
	falling_pieces.clear()
	score = 0
	perfect_streak = 0
	phase = 0.0
	camera = 0.0
	banner_time = 0.0
	landing_time = 0.0
	motif_height = -1
	new_record = false

func start_round() -> void:
	reset_tower()
	show_screen(Screen.PLAY)

func update_counter() -> void:
	counter.text = "%d kat   ·   Rekor %d" % [score, record]

func speed_for_layer(layer: int) -> float:
	return minf(145.0 + float(maxi(0, layer - 5)) * 9.0, 365.0)

func moving_x() -> float:
	var width: float = tower.back().width
	var travel := size.x / 2.0 - 10.0 + width * 0.2
	var progress := 1.0 - absf(fposmod(phase / (2.0 * travel), 2.0) - 1.0)
	var start := -1.0 if score % 2 == 0 else 1.0
	return start * travel * (1.0 - 2.0 * progress) - width / 2.0

func _process(delta: float) -> void:
	if screen == Screen.PAUSE or screen == Screen.HOME:
		return
	if screen == Screen.PLAY:
		if landing_time > 0.0:
			landing_time = maxf(0.0, landing_time - delta)
		else:
			phase += delta * speed_for_layer(score + 1)
		banner_time = maxf(0.0, banner_time - delta)
	var camera_target := maxf(0.0, (float(score + 2) * BLOCK_HEIGHT + DROP_GAP) - size.y * 0.49)
	camera = lerpf(camera, camera_target, 1.0 - exp(-delta * 12.0))
	for i in range(falling_pieces.size() - 1, -1, -1):
		var piece := falling_pieces[i]
		piece.age += delta
		if piece.age > 1.35:
			falling_pieces.remove_at(i)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and screen == Screen.PLAY:
		show_screen(Screen.PAUSE)

func _unhandled_input(event: InputEvent) -> void:
	if screen != Screen.PLAY:
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE
	if (click or key) and landing_time <= 0.0:
		place_at(moving_x())
		get_viewport().set_input_as_handled()

func place_at(x: float) -> void:
	var top: Dictionary = tower.back()
	var width: float = top.width
	var tile := (score + 2) % TILE_TEXTURES.size()
	var perfect := absf(x - float(top.x)) <= minf(PERFECT_TOLERANCE, width * 0.1)
	if perfect:
		x = top.x
	var left := maxf(x, top.x)
	var right := minf(x + width, float(top.x) + width)
	if right <= left:
		add_piece(x, width, top.offset, score + 1, tile, DROP_GAP)
		show_screen(Screen.RESULT)
		return
	if x < left:
		add_piece(x, left - x, top.offset, score + 1, tile, DROP_GAP)
	if x + width > right:
		add_piece(right, x + width - right, float(top.offset) + right - x, score + 1, tile, DROP_GAP)
	tower.append({"x": left, "width": right - left, "offset": float(top.offset) + left - x, "tile": tile})
	score += 1
	landing_time = DROP_DURATION
	phase = 0.0
	perfect_streak = perfect_streak + 1 if perfect else 0
	if perfect_streak > 0 and perfect_streak % 3 == 0:
		banner_time = 1.3
		motif_height = score
	if score > record:
		record = score
		new_record = true
		var save := ConfigFile.new()
		save.set_value("oyun", "rekor", record)
		if save.save(SAVE_FILE) != OK:
			push_warning("Rekor cihazda saklanamadı.")
	update_counter()

func add_piece(x: float, width: float, offset: float, layer: int, tile: int, gap := 0.0) -> void:
	falling_pieces.append({"x": x, "width": width, "offset": offset, "layer": layer, "tile": tile, "gap": gap, "age": 0.0})

func _draw() -> void:
	if tower.is_empty():
		return
	if background:
		var scale_factor := maxf(size.x / background.get_width(), size.y / background.get_height())
		var image_size := background.get_size() * scale_factor
		draw_texture_rect(background, Rect2((size - image_size) * 0.5, image_size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1596ad"))
	var ground := size.y * 0.82 + camera
	var center := size.x / 2.0
	if plinth:
		draw_texture_rect(plinth, Rect2(center - 150.0, ground - 12.0, 300.0, 90.0), false)
	else:
		draw_rect(Rect2(center - 150.0, ground, 300.0, 80.0), Color("#b88450"))
	for layer in range(tower.size()):
		var y := ground - (layer + 1) * BLOCK_HEIGHT
		if layer == score and landing_time > 0.0:
			var progress := 1.0 - landing_time / DROP_DURATION
			y -= DROP_GAP * (1.0 - progress * progress)
		if y < size.y and y + BLOCK_HEIGHT > 0:
			var block := tower[layer]
			draw_tile(center + block.x, y, block.width, block.offset, block.tile)
	for piece in falling_pieces:
		var elapsed: float = piece.age
		var progress := minf(elapsed / DROP_DURATION, 1.0)
		var past_landing := maxf(elapsed - DROP_DURATION, 0.0)
		var y: float = ground - (piece.layer + 1) * BLOCK_HEIGHT - float(piece.gap) * (1.0 - progress * progress)
		y += 300.0 * past_landing + 420.0 * past_landing * past_landing
		draw_tile(center + piece.x, y, piece.width, piece.offset, piece.tile)
	if (screen == Screen.PLAY or screen == Screen.PAUSE) and landing_time <= 0.0:
		var top: Dictionary = tower.back()
		var target_y := ground - (score + 2) * BLOCK_HEIGHT
		if score < 3:
			draw_dashed_line(Vector2(center + top.x, target_y + BLOCK_HEIGHT), Vector2(center + top.x, target_y - DROP_GAP), Color("#fff2ca"), 1.5, 6.0)
			var font := ThemeDB.fallback_font
			var hint := "Bırakmak için dokun"
			draw_string(font, Vector2((size.x - font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) / 2.0, size.y * 0.94), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#fff3d9"))
		draw_tile(center + moving_x(), target_y - DROP_GAP, top.width, top.offset, (score + 2) % TILE_TEXTURES.size())
	if banner_time > 0.0:
		var alpha := minf(1.0, banner_time * 2.0)
		var block: Dictionary = tower[motif_height]
		var origin := Vector2(center + float(block.x) + float(block.width) / 2.0, ground - (motif_height - 0.5) * BLOCK_HEIGHT)
		for i in range(6):
			var ray := Vector2.from_angle(i * TAU / 6.0 - (1.3 - banner_time))
			draw_circle(origin + ray * (18.0 + (1.3 - banner_time) * 42.0), 5.0, Color(1.0, 0.82, 0.39, alpha))
		draw_string(ThemeDB.fallback_font, Vector2(20, 78), "Kusursuz seri!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.89, 0.52, alpha))

func draw_tile(x: float, y: float, width: float, offset: float, index: int) -> void:
	var texture := TILE_TEXTURES[index]
	var ratio := texture.get_width() / INITIAL_WIDTH
	draw_texture_rect_region(texture, Rect2(x, y, width, BLOCK_HEIGHT), Rect2(offset * ratio, 0, width * ratio, texture.get_height()))
