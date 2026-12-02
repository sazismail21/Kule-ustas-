extends Control

enum Screen { HOME, MAP, PLAY, PAUSE, RESULT }

const INITIAL_WIDTH := 210.0
const BLOCK_HEIGHT := 54.0
const DROP_GAP := 80.0
const DROP_DURATION := 0.18
const PERFECT_TOLERANCE := 2.0
const SAVE_FILE := "user://rekor.cfg"
const TITLE_FONT := preload("res://assets/fonts/DMSerifText-Regular.ttf")
const UI_FONT := preload("res://assets/fonts/DM-Sans.ttf")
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
var harbor_background: Texture2D
var map_background: Texture2D
var card_area: CenterContainer
var buildings: Array[Dictionary] = []
var level := 0
var unlocked_level := 1
var level_won := false

const LEVEL_GOALS := [5, 6, 7, 8, 10, 6, 7, 8, 9, 12]
const REGION_SIZE := 5

var card: PanelContainer
var card_title: Label
var card_detail: Label
var primary: Button
var secondary: Button
var counter: Label
var pause_button: Button
var levels_button: Button
var level_buttons: Array[Button] = []
var area_label: Label
var map_content: Control
var map_back: Button

func _ready() -> void:
	resized.connect(update_layout)
	background = load("res://assets/teras.jpg") if ResourceLoader.exists("res://assets/teras.jpg") else null
	harbor_background = load("res://assets/liman/manzara.jpg") if ResourceLoader.exists("res://assets/liman/manzara.jpg") else background
	map_background = preload("res://assets/bolum-haritasi.jpg")
	for region in ["begonvil", "liman"]:
		var tiles: Array[Texture2D] = []
		for index in range(5):
			tiles.append(load("res://assets/%s/kat-%d.png" % [region, index]))
		buildings.append({
			"tiles": tiles,
			"base": load("res://assets/%s/kaide.png" % region),
			"top": load("res://assets/%s/tepe.png" % region),
		})
	var save := ConfigFile.new()
	if save.load(SAVE_FILE) == OK:
		record = maxi(0, int(save.get_value("oyun", "rekor", 0)))
		unlocked_level = clampi(int(save.get_value("oyun", "acik_bolum", 1)), 1, LEVEL_GOALS.size() + 1)
	build_interface()
	reset_tower()
	show_screen(Screen.HOME)

func build_interface() -> void:
	theme = Theme.new()
	theme.default_font = UI_FONT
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

	card_area = CenterContainer.new()
	add_child(card_area)
	card_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card = PanelContainer.new()
	card.custom_minimum_size.x = 300
	card.add_theme_stylebox_override("panel", style(Color("#fff3d9"), 24, 22))
	card_area.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	card_title = make_label(column, 35)
	card_title.add_theme_font_override("font", TITLE_FONT)
	card_detail = make_label(column, 18)
	primary = make_button("", Color("#b84431"))
	secondary = make_button("Ana sayfa", Color("#106467"))
	column.add_child(primary)
	column.add_child(secondary)
	levels_button = make_button("Bölümler", Color("#106467"))
	levels_button.pressed.connect(func(): show_screen(Screen.MAP))
	column.add_child(levels_button)
	map_content = Control.new()
	add_child(map_content)
	map_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area_label = make_label(map_content, 23)
	area_label.add_theme_font_override("font", TITLE_FONT)
	area_label.add_theme_stylebox_override("normal", style(Color("#fff3d9"), 12, 8))
	map_back = make_button("‹", Color("#106467"))
	map_back.pressed.connect(func():
		level = 0
		reset_tower()
		show_screen(Screen.HOME)
	)
	map_content.add_child(map_back)
	for index in range(LEVEL_GOALS.size()):
		var number := index + 1
		var color := Color("#106467") if number <= REGION_SIZE else Color("#315687")
		var button := make_button(str(number), color)
		button.tooltip_text = "Bölüm %d · %d kat" % [number, LEVEL_GOALS[index]]
		map_content.add_child(button)
		level_buttons.append(button)
		button.pressed.connect(func(): start_level(number))

	primary.pressed.connect(func():
		if screen == Screen.PAUSE:
			show_screen(Screen.PLAY)
		elif screen == Screen.RESULT and level_won and level < LEVEL_GOALS.size():
			start_level(level + 1)
		elif screen == Screen.RESULT and level_won:
			show_screen(Screen.MAP)
		elif screen == Screen.HOME:
			level = 0
			start_round()
		else:
			start_round()
	)
	secondary.pressed.connect(func():
		if level > 0 and (screen == Screen.RESULT or screen == Screen.PAUSE):
			show_screen(Screen.MAP)
		else:
			level = 0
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
	box.set_border_width_all(2)
	box.border_color = Color("#e1ae64")
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 4)
	return box

func show_screen(next: Screen) -> void:
	screen = next
	card.visible = screen != Screen.PLAY and screen != Screen.MAP
	pause_button.visible = screen == Screen.PLAY
	counter.visible = screen == Screen.PLAY
	secondary.visible = screen != Screen.HOME
	secondary.text = "Bölümler" if level > 0 and screen != Screen.MAP else "Ana sayfa"
	levels_button.visible = screen == Screen.HOME
	map_content.visible = screen == Screen.MAP
	primary.visible = screen != Screen.MAP
	card_detail.visible = screen != Screen.MAP
	match screen:
		Screen.HOME:
			card_title.text = "Kule Ustası"
			card_detail.text = "Rekorun  %d kat" % record
			primary.text = "Oyna"
		Screen.MAP:
			area_label.text = "Bölümler"
			map_back.text = "‹"
			for index in range(level_buttons.size()):
				var button := level_buttons[index]
				button.disabled = index + 1 > unlocked_level
				var number := index + 1
				button.text = "%d ✓" % number if number < unlocked_level else str(number)
				button.add_theme_stylebox_override("disabled", style(Color("#615d57"), 12, 7))
				button.add_theme_color_override("font_disabled_color", Color("#eee0cc"))
		Screen.PAUSE:
			card_title.text = "Duraklatıldı"
			card_detail.text = "%d kat" % score
			primary.text = "Devam et"
		Screen.RESULT:
			if level > 0:
				card_title.text = "Bölüm tamam!" if level_won else "Tekrar dene"
				card_detail.text = "%d / %d kat" % [score, LEVEL_GOALS[level - 1]]
				if level_won and level % REGION_SIZE == 0:
					card_detail.text = "Kule tamamlandı!"
				primary.text = "Sonraki bölüm" if level_won else "Tekrar oyna"
				if level_won and level == LEVEL_GOALS.size():
					primary.text = "Bölümler"
			else:
				card_title.text = "Yeni rekor!" if new_record else "Tur bitti"
				card_detail.text = "%d kat   ·   Rekor %d" % [score, record]
				primary.text = "Tekrar oyna"
	update_counter()
	update_layout()

func update_layout() -> void:
	if card_area:
		card_area.offset_top = size.y * 0.5 if screen == Screen.HOME else 0.0
		if screen == Screen.RESULT and level_won and level % REGION_SIZE == 0:
			card_area.offset_top = size.y * 0.55
	if map_content and map_background and screen == Screen.MAP:
		var bounds := backdrop_bounds(map_background)
		var points: Array[Vector2] = [
			Vector2(0.18, 0.14), Vector2(0.48, 0.17), Vector2(0.71, 0.23),
			Vector2(0.55, 0.28), Vector2(0.24, 0.34), Vector2(0.47, 0.40),
			Vector2(0.75, 0.47), Vector2(0.48, 0.53), Vector2(0.18, 0.61),
			Vector2(0.56, 0.75),
		]
		for index in range(level_buttons.size()):
			var button := level_buttons[index]
			var center_point := bounds.position + bounds.size * points[index]
			button.size = Vector2(54, 48)
			button.position = Vector2(clampf(center_point.x - 27.0, 12.0, size.x - 66.0), center_point.y - 24.0)
		area_label.size = Vector2(184, 48)
		area_label.position = Vector2((size.x - 184.0) / 2.0, 14)
		map_back.position = Vector2(14, 14)
		map_back.size = Vector2(48, 48)
	queue_redraw()

func backdrop_bounds(texture: Texture2D) -> Rect2:
	var scale_factor := maxf(size.x / texture.get_width(), size.y / texture.get_height())
	var image_size := texture.get_size() * scale_factor
	return Rect2((size - image_size) * 0.5, image_size)

func reset_tower() -> void:
	tower.assign([{"x": -INITIAL_WIDTH / 2.0, "width": INITIAL_WIDTH, "offset": 0.0, "tile": 0}])
	falling_pieces.clear()
	score = 0
	perfect_streak = 0
	phase = 0.0
	camera = 0.0
	banner_time = 0.0
	landing_time = 0.0
	motif_height = -1
	new_record = false
	level_won = false

func start_round() -> void:
	reset_tower()
	show_screen(Screen.PLAY)

func start_level(number: int) -> void:
	if number < 1 or number > mini(unlocked_level, LEVEL_GOALS.size()):
		return
	level = number
	start_round()

func update_counter() -> void:
	if level > 0:
		counter.text = "Bölüm %d  ·  %d / %d kat" % [level, score, LEVEL_GOALS[level - 1]]
	else:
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
	if screen == Screen.PAUSE or screen == Screen.HOME or screen == Screen.MAP:
		return
	if screen == Screen.PLAY:
		if landing_time > 0.0:
			landing_time = maxf(0.0, landing_time - delta)
		else:
			phase += delta * speed_for_layer(score + 1)
		banner_time = maxf(0.0, banner_time - delta)
		if level > 0 and landing_time == 0.0 and score == LEVEL_GOALS[level - 1]:
			finish_level()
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
	var tile := (score + 1) % 5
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
	if level == 0 and score > record:
		record = score
		new_record = true
		save_progress()
	update_counter()

func finish_level() -> void:
	level_won = true
	if level == unlocked_level:
		unlocked_level += 1
		save_progress()
	show_screen(Screen.RESULT)

func save_progress() -> void:
	var save := ConfigFile.new()
	save.set_value("oyun", "rekor", record)
	save.set_value("oyun", "acik_bolum", unlocked_level)
	if save.save(SAVE_FILE) != OK:
		push_warning("Oyun ilerlemesi cihazda saklanamadı.")

func current_building() -> Dictionary:
	return buildings[1 if level > REGION_SIZE else 0]

func add_piece(x: float, width: float, offset: float, layer: int, tile: int, gap := 0.0) -> void:
	falling_pieces.append({"x": x, "width": width, "offset": offset, "layer": layer, "tile": tile, "gap": gap, "age": 0.0})

func _draw() -> void:
	if tower.is_empty() or buildings.is_empty():
		return
	var backdrop := harbor_background if level > REGION_SIZE else background
	if screen == Screen.MAP:
		backdrop = map_background
	if backdrop:
		draw_texture_rect(backdrop, backdrop_bounds(backdrop), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1596ad"))
	var ground := size.y * 0.82 + camera
	var center := size.x / 2.0
	if screen == Screen.MAP:
		return
	var building := current_building()
	var plinth: Texture2D = building.base
	if screen == Screen.HOME:
		ground = size.y * 0.59
		draw_texture_rect(plinth, Rect2(center - 112.0, ground - 10.0, 224.0, 49.0), false)
		for index in range(5):
			var width := 190.0 - 12.0 * index
			draw_texture_rect(building.tiles[index], Rect2(center - width / 2.0, ground - (index + 1) * 47.0, width, 47.0), false)
		draw_texture_rect(building.top, Rect2(center - 73.0, ground - 300.0, 146.0, 69.0), false)
		return
	draw_texture_rect(plinth, Rect2(center - 135.0, ground - 10.0, 270.0, 68.0), false)
	for layer in range(tower.size()):
		var y := ground - (layer + 1) * BLOCK_HEIGHT
		if layer == score and landing_time > 0.0:
			var progress := 1.0 - landing_time / DROP_DURATION
			y -= DROP_GAP * (1.0 - progress * progress)
		if y < size.y and y + BLOCK_HEIGHT > 0:
			var block := tower[layer]
			draw_tile(center + block.x, y, block.width, block.offset, block.tile)
	if level_won and level % REGION_SIZE == 0:
		var top: Dictionary = tower.back()
		var crown: Texture2D = current_building().top
		var crown_width := float(top.width)
		var crown_height := crown_width * crown.get_height() / crown.get_width()
		draw_texture_rect(crown, Rect2(center + top.x, ground - (score + 1) * BLOCK_HEIGHT - crown_height + 4.0, crown_width, crown_height), false)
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
			var font := UI_FONT
			var hint := "Bırakmak için dokun"
			var hint_width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var hint_x := (size.x - hint_width) / 2.0
			var hint_y := size.y * 0.94
			draw_rect(Rect2(hint_x - 10.0, hint_y - 18.0, hint_width + 20.0, 26.0), Color(0.07, 0.13, 0.15, 0.86))
			draw_string(font, Vector2(hint_x, hint_y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#fff3d9"))
		draw_tile(center + moving_x(), target_y - DROP_GAP, top.width, top.offset, (score + 1) % 5)
	if banner_time > 0.0:
		var alpha := minf(1.0, banner_time * 2.0)
		var block: Dictionary = tower[motif_height]
		var origin := Vector2(center + float(block.x) + float(block.width) / 2.0, ground - (motif_height - 0.5) * BLOCK_HEIGHT)
		for i in range(6):
			var ray := Vector2.from_angle(i * TAU / 6.0 - (1.3 - banner_time))
			draw_circle(origin + ray * (18.0 + (1.3 - banner_time) * 42.0), 5.0, Color(1.0, 0.82, 0.39, alpha))
		draw_string(UI_FONT, Vector2(20, 78), "Kusursuz seri!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.89, 0.52, alpha))

func draw_tile(x: float, y: float, width: float, offset: float, index: int) -> void:
	var texture: Texture2D = current_building().tiles[index]
	var ratio := texture.get_width() / INITIAL_WIDTH
	draw_texture_rect_region(texture, Rect2(x, y, width, BLOCK_HEIGHT), Rect2(offset * ratio, 0, width * ratio, texture.get_height()))
