extends Control

enum Screen { HOME, MAP, PLAY, PAUSE, RESULT, SHOP, COLLECTION, SETTINGS }

const INITIAL_WIDTH := 210.0
const BLOCK_HEIGHT := 64.0
const TILE_DEPTH := 8.0
const UI_SIGN := preload("res://assets/arayuz/tabela.png")
const UI_PRIMARY := preload("res://assets/arayuz/mercan.png")
const UI_SECONDARY := preload("res://assets/arayuz/krem.png")
const UI_PANEL := preload("res://assets/arayuz/pano.png")
const DROP_GAP := 80.0
const DROP_DURATION := 0.18
const PERFECT_TOLERANCE := 2.0
const Levels := preload("res://bolumler.gd")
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
var result_time := 0.0
var background: Texture2D
var harbor_background: Texture2D
var map_background: Texture2D
var twilight_background: Texture2D
var card_area: CenterContainer
var buildings: Array[Dictionary] = []
var level := 0
var unlocked_level := 1
var level_won := false
var map_page := 0
var selected_building := 0
var preview_building := 0
var music_enabled := true
var effects_enabled := true
var vibration_enabled := true
var voice_enabled := false
var narrator := ""
var music_player: AudioStreamPlayer
var effects_player: AudioStreamPlayer
var title_plaque: Label
var map_previous: Button
var map_next: Button
var shop_button: Button
var settings_button: Button
var restart_button: Button
var menu_options: VBoxContainer
var menu_return := Screen.HOME

const BUILDING_NAMES := ["Begonvilli Kule", "Liman Saat Kulesi"]
const SOUNDS := {
	"cini": preload("res://assets/sesler/cini.wav"),
	"kirik": preload("res://assets/sesler/kirik.wav"),
	"kusursuz": preload("res://assets/sesler/kusursuz.wav"),
	"tamam": preload("res://assets/sesler/tamam.wav"),
}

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
	if ResourceLoader.exists("res://assets/alacakaranlik.jpg"):
		twilight_background = load("res://assets/alacakaranlik.jpg")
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
		unlocked_level = clampi(int(save.get_value("oyun", "acik_bolum", 1)), 1, Levels.COUNT + 1)
		selected_building = clampi(int(save.get_value("oyun", "secili_kule", 0)), 0, 1)
		music_enabled = bool(save.get_value("ayarlar", "muzik", true))
		effects_enabled = bool(save.get_value("ayarlar", "ses", true))
		vibration_enabled = bool(save.get_value("ayarlar", "titresim", true))
		voice_enabled = bool(save.get_value("ayarlar", "anlatim", false))
	setup_audio()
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
	card.add_theme_stylebox_override("panel", ceramic(UI_PANEL, 24, 26, 20))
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
	levels_button.pressed.connect(func():
		limit_map_to_progress()
		show_screen(Screen.MAP)
	)
	shop_button = make_button("Mağaza", Color("#106467"))
	shop_button.pressed.connect(func(): show_screen(Screen.SHOP))
	var home_links := HBoxContainer.new()
	home_links.add_theme_constant_override("separation", 8)
	column.add_child(home_links)
	for button in [levels_button, shop_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		home_links.add_child(button)
	settings_button = make_button("Ayarlar", Color("#106467"))
	settings_button.pressed.connect(func():
		menu_return = screen
		show_screen(Screen.SETTINGS)
	)
	column.add_child(settings_button)
	restart_button = make_button("Yeniden başla", Color("#106467"))
	restart_button.pressed.connect(start_round)
	column.add_child(restart_button)
	menu_options = VBoxContainer.new()
	menu_options.add_theme_constant_override("separation", 8)
	column.add_child(menu_options)

	title_plaque = make_label(self, 36)
	title_plaque.text = "Kule Ustası"
	title_plaque.add_theme_font_override("font", TITLE_FONT)
	title_plaque.add_theme_stylebox_override("normal", ceramic(UI_SIGN, 0, 0, 12))
	title_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	for index in range(Levels.MAP_SIZE):
		var number := index + 1
		var color := Color("#106467")
		var button := make_button(str(number), color)
		button.add_theme_font_size_override("font_size", 15)
		button.tooltip_text = "Bölüm %d · %d kat" % [number, Levels.goal(index + 1)]
		map_content.add_child(button)
		level_buttons.append(button)
		button.pressed.connect(func(): start_level(map_page * Levels.MAP_SIZE + number))

	map_previous = make_button("‹", Color("#106467"))
	map_next = make_button("›", Color("#106467"))
	map_previous.pressed.connect(func(): turn_map_page(-1))
	map_next.pressed.connect(func(): turn_map_page(1))
	map_content.add_child(map_previous)
	map_content.add_child(map_next)

	primary.pressed.connect(func():
		if screen == Screen.PAUSE:
			show_screen(Screen.PLAY)
		elif screen == Screen.RESULT and level_won and level < Levels.COUNT:
			start_level(level + 1)
		elif screen == Screen.RESULT and level_won:
			show_screen(Screen.MAP)
		elif screen == Screen.HOME:
			level = 0
			start_round()
		else:
			start_round()
	)
	for button in [secondary, levels_button, shop_button, settings_button, restart_button]:
		dress_button(button, false)
	dress_button(primary, true)
	secondary.pressed.connect(func():
		if screen == Screen.SETTINGS:
			show_screen(menu_return)
		elif screen == Screen.COLLECTION:
			show_screen(Screen.SHOP)
		elif level > 0 and (screen == Screen.RESULT or screen == Screen.PAUSE):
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

func dress_button(button: Button, main: bool) -> void:
	var surface := UI_PRIMARY if main else UI_SECONDARY
	var normal := ceramic(surface, 0, 0, 11)
	var hover := ceramic(surface, 0, 0, 11)
	hover.modulate_color = Color(1.1, 1.06, 1.01)
	var pressed := ceramic(surface, 0, 0, 11)
	pressed.modulate_color = Color(0.84, 0.81, 0.79)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	var ink := Color("#fff9e8") if main else Color("#163e42")
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	if main:
		button.add_theme_font_override("font", TITLE_FONT)
		button.add_theme_font_size_override("font_size", 24)

func ceramic(texture: Texture2D, horizontal: float, vertical: float, padding: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_texture_margin(side, horizontal)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, vertical)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, padding)
	return box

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
	if screen == Screen.RESULT:
		result_time = 0.0
	card.visible = screen != Screen.PLAY and screen != Screen.MAP
	pause_button.visible = screen == Screen.PLAY
	counter.visible = screen == Screen.PLAY
	secondary.visible = screen != Screen.HOME
	secondary.text = "Bölümler" if level > 0 and screen != Screen.MAP else "Ana sayfa"
	levels_button.get_parent().visible = screen == Screen.HOME
	settings_button.visible = screen == Screen.HOME or screen == Screen.PAUSE
	restart_button.visible = screen == Screen.PAUSE
	title_plaque.visible = screen == Screen.HOME
	map_content.visible = screen == Screen.MAP
	card_title.visible = screen != Screen.HOME
	primary.visible = screen == Screen.HOME or screen == Screen.PAUSE or screen == Screen.RESULT
	card_detail.visible = primary.visible
	for child in menu_options.get_children():
		menu_options.remove_child(child)
		child.queue_free()
	match screen:
		Screen.HOME:
			card_title.text = "Kule Ustası"
			card_detail.text = "Rekorun  %d kat" % record
			primary.text = "Oyna"
		Screen.MAP:
			refresh_map()
		Screen.SHOP:
			card_title.text = "Mağaza"
			add_menu_button("Begonvilli Kule · Önizle", func(): show_collection(0))
			add_menu_button("Liman Saat Kulesi · Önizle", func(): show_collection(1))
			add_menu_button("Koleksiyon", func(): show_collection(selected_building))
		Screen.COLLECTION:
			card_title.text = "Koleksiyon"
			make_label(menu_options, 19).text = BUILDING_NAMES[preview_building]
			if preview_building == 1 and unlocked_level <= 5:
				make_label(menu_options, 16).text = "5. bölümden sonra açılır"
			else:
				add_menu_button("Seçili" if selected_building == preview_building else "Kullan", select_preview).disabled = selected_building == preview_building
		Screen.SETTINGS:
			card_title.text = "Ayarlar"
			add_toggle("Müzik", music_enabled, func(enabled: bool):
				music_enabled = enabled
				update_music()
			)
			add_toggle("Ses efektleri", effects_enabled, func(enabled: bool): effects_enabled = enabled)
			add_toggle("Titreşim", vibration_enabled, func(enabled: bool): vibration_enabled = enabled)
			if not narrator.is_empty():
				add_toggle("Türkçe anlatım", voice_enabled, func(enabled: bool): voice_enabled = enabled)
			make_label(menu_options, 16).text = "Dil · Türkçe"
		Screen.PAUSE:
			card_title.text = "Duraklatıldı"
			card_detail.text = "%d kat" % score
			primary.text = "Devam et"
		Screen.RESULT:
			if level > 0:
				card_title.text = "Bölüm tamam!" if level_won else "Tekrar dene"
				card_detail.text = "%d / %d kat" % [score, Levels.goal(level)]
				if level_won and Levels.adds_crown(level):
					card_detail.text = "Kule tamamlandı!"
				primary.text = "Sonraki bölüm" if level_won else "Tekrar oyna"
				if level_won and level == Levels.COUNT:
					primary.text = "Bölümler"
			else:
				card_title.text = "Yeni rekor!" if new_record else "Tur bitti"
				card_detail.text = "%d kat   ·   Rekor %d" % [score, record]
				primary.text = "Tekrar oyna"
	update_counter()
	update_layout()

func update_layout() -> void:
	if card_area:
		card_area.offset_top = size.y * 0.45 if screen in [Screen.HOME, Screen.RESULT, Screen.COLLECTION] else 0.0
	if title_plaque:
		title_plaque.size = Vector2(328, 92)
		title_plaque.position = Vector2((size.x - 328.0) * 0.5, 24.0)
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
			button.size = Vector2(68, 48)
			button.position = Vector2(clampf(center_point.x - 34.0, 12.0, size.x - 80.0), center_point.y - 24.0)
		area_label.size = Vector2(184, 48)
		area_label.position = Vector2((size.x - 184.0) / 2.0, 14)
		map_back.position = Vector2(14, 14)
		map_back.size = Vector2(48, 48)
		map_previous.position = Vector2(24, size.y - 72)
		map_next.position = Vector2(size.x - 72, size.y - 72)
		map_previous.size = Vector2(48, 48)
		map_next.size = Vector2(48, 48)
	queue_redraw()

func add_menu_button(label: String, action: Callable) -> Button:
	var button := make_button(label, Color("#106467"))
	menu_options.add_child(button)
	dress_button(button, false)
	button.pressed.connect(action)
	return button

func add_toggle(label: String, enabled: bool, action: Callable) -> void:
	var button := CheckButton.new()
	button.text = label
	button.button_pressed = enabled
	button.custom_minimum_size.y = 42
	button.add_theme_color_override("font_color", Color("#163e42"))
	button.add_theme_color_override("font_pressed_color", Color("#163e42"))
	menu_options.add_child(button)
	button.toggled.connect(func(value: bool):
		action.call(value)
		save_progress()
	)

func refresh_map() -> void:
	area_label.text = "Bölümler · %d / %d" % [map_page + 1, Levels.COUNT / Levels.MAP_SIZE]
	map_previous.disabled = map_page == 0
	map_next.disabled = (map_page + 1) * Levels.MAP_SIZE >= unlocked_level or (map_page + 1) * Levels.MAP_SIZE >= Levels.COUNT
	for index in range(level_buttons.size()):
		var button := level_buttons[index]
		var number := map_page * Levels.MAP_SIZE + index + 1
		button.disabled = number > unlocked_level
		button.text = "%d ✓" % number if number < unlocked_level else str(number)
		button.tooltip_text = "%s · %d kat" % [BUILDING_NAMES[Levels.building(number)], Levels.goal(number)]
		button.add_theme_stylebox_override("disabled", style(Color("#615d57"), 12, 7))
		button.add_theme_color_override("font_disabled_color", Color("#eee0cc"))

func turn_map_page(direction: int) -> void:
	map_page = clampi(map_page + direction, 0, mini(Levels.COUNT - 1, unlocked_level - 1) / Levels.MAP_SIZE)
	refresh_map()

func limit_map_to_progress() -> void:
	map_page = mini(Levels.COUNT - 1, unlocked_level - 1) / Levels.MAP_SIZE

func show_collection(index: int) -> void:
	preview_building = index
	show_screen(Screen.COLLECTION)

func select_preview() -> void:
	selected_building = preview_building
	save_progress()
	show_screen(Screen.COLLECTION)

func setup_audio() -> void:
	music_player = AudioStreamPlayer.new()
	var loop: AudioStreamWAV = preload("res://assets/sesler/kiyi.wav").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	music_player.stream = loop
	music_player.volume_db = -19.0
	add_child(music_player)
	effects_player = AudioStreamPlayer.new()
	effects_player.volume_db = -9.0
	add_child(effects_player)
	var voices := DisplayServer.tts_get_voices_for_language("tr")
	if not voices.is_empty():
		narrator = voices[0]
	update_music()

func update_music() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if music_enabled and not music_player.playing:
		music_player.play()
	elif not music_enabled:
		music_player.stop()

func play_sound(cue: String) -> void:
	if effects_enabled and DisplayServer.get_name() != "headless":
		effects_player.stream = SOUNDS[cue]
		effects_player.play()

func narrate(message: String) -> void:
	if voice_enabled and not narrator.is_empty():
		DisplayServer.tts_speak(message, narrator, 70, 1.0, 0.95, 0, true)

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
	if number < 1 or number > mini(unlocked_level, Levels.COUNT):
		return
	level = number
	start_round()

func update_counter() -> void:
	if level > 0:
		counter.text = "Bölüm %d  ·  %d / %d kat" % [level, score, Levels.goal(level)]
	else:
		counter.text = "%d kat   ·   Rekor %d" % [score, record]

func speed_for_layer(layer: int) -> float:
	return minf(145.0 + float(maxi(0, layer - 5)) * 9.0 + Levels.speed_bonus(level), 365.0)

func moving_x() -> float:
	var width: float = tower.back().width
	var travel := size.x / 2.0 - 10.0 + width * 0.2
	var progress := 1.0 - absf(fposmod(phase / (2.0 * travel), 2.0) - 1.0)
	var start := -1.0 if Levels.starts_left(level, score) else 1.0
	return start * travel * (1.0 - 2.0 * progress) - width / 2.0

func _process(delta: float) -> void:
	if screen == Screen.RESULT:
		if result_time < 1.8:
			result_time += delta
			queue_redraw()
		return
	if screen != Screen.PLAY:
		return
	if landing_time > 0.0:
		landing_time = maxf(0.0, landing_time - delta)
	else:
		phase += delta * speed_for_layer(score + 1)
	banner_time = maxf(0.0, banner_time - delta)
	if level > 0 and landing_time == 0.0 and score == Levels.goal(level):
		finish_level()
	var camera_target := maxf(0.0, (float(score + 2) * BLOCK_HEIGHT + DROP_GAP) - size.y * 0.49)
	camera = lerpf(camera, camera_target, 1.0 - exp(-delta * 12.0))
	for i in range(falling_pieces.size() - 1, -1, -1):
		var piece := falling_pieces[i]
		piece.age += delta
		if piece.age > 1.35:
			falling_pieces.remove_at(i)
	queue_redraw()

func _exit_tree() -> void:
	if is_instance_valid(music_player):
		music_player.stop()
	if is_instance_valid(effects_player):
		effects_player.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if screen == Screen.PLAY:
			show_screen(Screen.PAUSE)
		if music_player:
			music_player.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED and music_player:
		music_player.stream_paused = false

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
	var tile := Levels.tile(level, score + 1)
	var perfect := absf(x - float(top.x)) <= minf(PERFECT_TOLERANCE, width * 0.1)
	if perfect:
		x = top.x
	var left := maxf(x, top.x)
	var right := minf(x + width, float(top.x) + width)
	if right <= left:
		add_piece(x, width, top.offset, score + 1, tile, DROP_GAP)
		play_sound("kirik")
		if new_record:
			narrate("Yeni rekor!")
		show_screen(Screen.RESULT)
		return
	play_sound("cini" if perfect else "kirik")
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
		play_sound("kusursuz")
		narrate("Kusursuz seri!")
		if vibration_enabled and OS.has_feature("mobile"):
			Input.vibrate_handheld(35)
	if level == 0 and score > record:
		record = score
		new_record = true
		save_progress()
	update_counter()

func finish_level() -> void:
	level_won = true
	play_sound("tamam")
	narrate("Bölüm tamamlandı!")
	if level == unlocked_level:
		unlocked_level += 1
		save_progress()
	show_screen(Screen.RESULT)

func save_progress() -> void:
	var save := ConfigFile.new()
	save.set_value("oyun", "rekor", record)
	save.set_value("oyun", "acik_bolum", unlocked_level)
	save.set_value("oyun", "secili_kule", selected_building)
	save.set_value("ayarlar", "muzik", music_enabled)
	save.set_value("ayarlar", "ses", effects_enabled)
	save.set_value("ayarlar", "titresim", vibration_enabled)
	save.set_value("ayarlar", "anlatim", voice_enabled)
	if save.save(SAVE_FILE) != OK:
		push_warning("Oyun ilerlemesi cihazda saklanamadı.")

func current_building() -> Dictionary:
	if screen == Screen.COLLECTION:
		return buildings[preview_building]
	return buildings[selected_building if level == 0 else Levels.building(level)]

func add_piece(x: float, width: float, offset: float, layer: int, tile: int, gap := 0.0) -> void:
	falling_pieces.append({"x": x, "width": width, "offset": offset, "layer": layer, "tile": tile, "gap": gap, "age": 0.0})

func _draw() -> void:
	if tower.is_empty() or buildings.is_empty():
		return
	var backdrop := harbor_background if current_building() == buildings[1] else background
	if level > 10 and posmod(level, 5) < 2 and twilight_background:
		backdrop = twilight_background
	if screen == Screen.MAP:
		backdrop = map_background
	if backdrop:
		draw_texture_rect(backdrop, backdrop_bounds(backdrop), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1596ad"))
	var ground := size.y * 0.82 + camera
	var center := size.x / 2.0
	if screen in [Screen.MAP, Screen.SHOP, Screen.SETTINGS]:
		return
	if screen == Screen.RESULT:
		draw_result_tower(center)
		if level_won or new_record:
			draw_confetti(center)
		return
	var building := current_building()
	var plinth: Texture2D = building.base
	if screen in [Screen.HOME, Screen.COLLECTION]:
		ground = size.y * 0.59
		draw_texture_rect(plinth, Rect2(center - 112.0, ground - 10.0, 224.0, 49.0), false)
		for index in range(5):
			var width := 190.0 - 12.0 * index
			draw_texture_rect(building.tiles[index], Rect2(center - width / 2.0, ground - (index + 1) * 47.0, width, 47.0), false)
		var top: Texture2D = building.top
		var top_height := 146.0 * top.get_height() / top.get_width()
		var maximum_height := maxf(54.0, ground - 240.0 - 76.0)
		top_height = minf(top_height, maximum_height)
		draw_texture_rect(top, Rect2(center - 73.0, ground - 233.0 - top_height, 146.0, top_height), false)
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
	for piece in falling_pieces:
		var elapsed: float = piece.age
		var progress := minf(elapsed / DROP_DURATION, 1.0)
		var past_landing := maxf(elapsed - DROP_DURATION, 0.0)
		var y: float = ground - (piece.layer + 1) * BLOCK_HEIGHT - float(piece.gap) * (1.0 - progress * progress)
		y += 300.0 * past_landing + 420.0 * past_landing * past_landing
		var pivot := Vector2(center + float(piece.x) + float(piece.width) * 0.5, y + BLOCK_HEIGHT * 0.5)
		var direction := -1.0 if float(piece.x) < float(tower.back().x) else 1.0
		draw_set_transform(pivot, direction * past_landing * 2.6)
		draw_tile(-float(piece.width) * 0.5, -BLOCK_HEIGHT * 0.5, piece.width, piece.offset, piece.tile)
		draw_set_transform(Vector2.ZERO)
	if (screen == Screen.PLAY or screen == Screen.PAUSE) and landing_time <= 0.0:
		var top: Dictionary = tower.back()
		var target_y := ground - (score + 2) * BLOCK_HEIGHT
		if score < 3:
			for edge in [float(top.x), float(top.x) + float(top.width)]:
				draw_dashed_line(Vector2(center + edge, target_y + BLOCK_HEIGHT), Vector2(center + edge, target_y - DROP_GAP), Color("#fff2ca"), 1.5, 6.0)
			var font := UI_FONT
			var hint := "Bırakmak için dokun"
			var hint_width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var hint_x := (size.x - hint_width) / 2.0
			var hint_y := size.y * 0.94
			draw_rect(Rect2(hint_x - 10.0, hint_y - 18.0, hint_width + 20.0, 26.0), Color(0.07, 0.13, 0.15, 0.86))
			draw_string(font, Vector2(hint_x, hint_y), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#fff3d9"))
		draw_tile(center + moving_x(), target_y - DROP_GAP, top.width, top.offset, Levels.tile(level, score + 1))
	if banner_time > 0.0:
		var alpha := minf(1.0, banner_time * 2.0)
		var block: Dictionary = tower[motif_height]
		var origin := Vector2(center + float(block.x) + float(block.width) / 2.0, ground - (motif_height - 0.5) * BLOCK_HEIGHT)
		for i in range(6):
			var ray := Vector2.from_angle(i * TAU / 6.0 - (1.3 - banner_time))
			draw_circle(origin + ray * (18.0 + (1.3 - banner_time) * 42.0), 5.0, Color(1.0, 0.82, 0.39, alpha))
		draw_string(UI_FONT, Vector2(20, 78), "Kusursuz seri!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.89, 0.52, alpha))

func draw_result_tower(center: float) -> void:
	var building := current_building()
	var crown: Texture2D = building.top
	var top: Dictionary = tower.back()
	var crown_height := 0.0
	if level_won and Levels.adds_crown(level):
		crown_height = float(top.width) * crown.get_height() / crown.get_width()
	var total_height := tower.size() * BLOCK_HEIGHT + crown_height
	var zoom := minf(1.0, size.y * 0.44 / total_height)
	var ground := size.y * 0.59
	var reveal := ease(clampf(result_time / 0.42, 0.0, 1.0), 0.42)
	ground += (1.0 - reveal) * 28.0
	draw_set_transform(Vector2(center, ground), 0.0, Vector2.ONE * zoom)
	draw_texture_rect(building.base, Rect2(-135.0, -10.0, 270.0, 68.0), false)
	var first_layer := maxi(0, tower.size() - 600)
	for layer in range(first_layer, tower.size()):
		var block := tower[layer]
		draw_tile(block.x, -(layer + 1) * BLOCK_HEIGHT, block.width, block.offset, block.tile)
	if crown_height > 0.0:
		draw_texture_rect(crown, Rect2(top.x, -total_height + 5.0, top.width, crown_height), false)
	draw_set_transform(Vector2.ZERO)

func draw_confetti(center: float) -> void:
	var alpha := clampf(1.0 - result_time / 1.8, 0.0, 1.0)
	if alpha <= 0.0:
		return
	for index in range(28):
		var angle := float(index) * 2.39996
		var speed := 65.0 + float(index % 7) * 17.0
		var velocity := Vector2.from_angle(angle) * speed
		var position := Vector2(center, size.y * 0.23) + velocity * result_time
		position.y += result_time * result_time * 45.0
		var tint := Color("#ffd06b") if index % 2 == 0 else Color("#ff9173")
		tint.a = alpha
		draw_set_transform(position, angle + result_time * 3.0)
		draw_rect(Rect2(-2.0, -4.0, 4.0, 8.0), tint)
	draw_set_transform(Vector2.ZERO)

func draw_tile(x: float, y: float, width: float, offset: float, index: int) -> void:
	var texture: Texture2D = current_building().tiles[index]
	var ratio := texture.get_width() / INITIAL_WIDTH
	draw_texture_rect_region(texture, Rect2(x, y - TILE_DEPTH, width, BLOCK_HEIGHT + TILE_DEPTH), Rect2(offset * ratio, 0, width * ratio, texture.get_height()))
