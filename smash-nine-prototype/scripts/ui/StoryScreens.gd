extends "res://scripts/ui/FrontendMenu.gd"
## Reuses the battle-royale menu's art, layout helpers, focus and body preview.
const STORY := preload("res://scripts/story/StoryCatalog.gd")
const PROGRESS := preload("res://scripts/story/StoryProgress.gd")
const REALMS := preload("res://scripts/realms/RealmCatalog.gd")
## Story art applied 2026-10-29: each stage's picture on the start card inside the dialogue box's
## 9-slice family (SART-02, SART-03), and on the map a root path, a looping soul flame on the next
## stage and clear/locked seals (SART-04).
const CARD_ART := "res://assets/art/story/stage_card_%02d.png"
const CARD_FRAME_ART := "res://assets/art/story/start_card_frame.png"
const CARD_FRAME_MARGIN := 24
const CARD_PANEL := Rect2(190, 98, 900, 520)
const CARD_PICTURE := Rect2(224, 126, 384, 216)
const MAP_PATH_ART := "res://assets/art/story/map_path_tile.png"
const MAP_NEXT_ART := "res://assets/art/story/map_marker_next.png"
const MAP_SEAL_ART := "res://assets/art/story/map_seal_%s.png"
const MAP_NEXT_FPS := 8.0
## How long the start card stays before the stage begins on its own (the user's decision, to-do #39,
## is pending). The card's countdown bar reads this too, so it follows any new value.
const CARD_SECONDS := 2.5
var difficulty := "normal"
var card_bar: ColorRect
var map_stage := 1
var continue_button: Button
var difficulty_button: Button
var start_button: Button
var map_title: Label
var map_goal: Label
var map_realm: Label
var map_status: Label
var map_face: TextureRect
var stage_buttons: Array[Button] = []
var map_next_flame: AtlasTexture
var stage_result: Dictionary = {}
var card_deadline := 0
var _story_preview_id := ""

func _ready() -> void:
	super._ready()
	process_mode = Node.PROCESS_MODE_ALWAYS

## `ids`: the heroes to offer (default: the roster's story heroes; a test passes more to see the
## screen with nine).
func show_story_select(ids: Array[String] = []) -> void:
	_story_preview_id = ""
	# Story heroes only: a character whose story is not written yet (Xion, D43) stays out. The
	# difficulty takes two tile slots after them.
	super.show_select(ids if not ids.is_empty() else REGISTRY.get_story_character_ids(), 2)
	screen = "story_select"
	content.get_child(0).text = tr("CHOOSE YOUR HERO")
	# The select screen of the menu round's pick (B); each hero's progress on its tile's lower edge.
	for index in portrait_buttons.size():
		var id := select_ids[index]
		var run := PROGRESS.get_run(id)
		portrait_buttons[index].focus_entered.connect(func() -> void:
			selected_id = id
			_refresh_fighter())
		var tile := portrait_buttons[index].get_rect()
		# On the tile's lower edge; under its name once the tiles are small (nine heroes), where the
		# number key and this would cover the face.
		var below := strip_tile < 80.0
		var place := Rect2(tile.position.x - 6, tile.end.y + 24, tile.size.x + 12, 18) if below else Rect2(tile.position.x + 4, tile.end.y - 26, tile.size.x - 8, 22)
		var progress := _label("", place, 12 if below else 14, GOLD)
		progress.text = tr("CLEAR") if run.get("done", false) else "★ %d/9" % int(run.get("cleared", 0))
		progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		progress.autowrap_mode = TextServer.AUTOWRAP_OFF
		progress.add_theme_stylebox_override("normal", _box(Color(INK, 0.82), Color.TRANSPARENT, 0, 3))
	# Random (the tile after the heroes) gives its place, two tiles wide, to the difficulty.
	buttons[portrait_buttons.size()].visible = false
	buttons[portrait_buttons.size()].disabled = true
	random_caption.visible = false
	var slot := _select_tile(select_ids.size())
	difficulty_button = _button("", Rect2(slot.position, Vector2(slot.size.x + strip_pitch, slot.size.y)), "story_difficulty", "", "slant", 17 if strip_tile >= 80.0 else 15)
	select_start.text = tr("New journey")
	continue_button = _button("Continue", Rect2(632, 650, 296, 56), "story_continue", "", "slant", 21)
	set_footer(tr("1-%d: choose hero    V: body    Enter / J: continue    Esc: title") % select_ids.size())
	_refresh_story_selection()

func _refresh_fighter() -> void:
	super._refresh_fighter()
	if screen == "story_select":
		_refresh_story_selection()

func _refresh_story_selection() -> void:
	if not is_instance_valid(continue_button) or not is_instance_valid(difficulty_button):
		return
	var run := PROGRESS.get_run(selected_id)
	if _story_preview_id != selected_id:
		_story_preview_id = selected_id
		if not run.is_empty():
			difficulty = str(run.difficulty)
	continue_button.disabled = run.is_empty()
	difficulty_button.text = tr("Difficulty") + "\n" + tr("Easy" if difficulty == "easy" else "Normal")
	# The fighter name fills the right side here. Reuse the heading's subtitle.
	var subtitle := content.get_child(1) as Label
	subtitle.size.x = 500.0
	subtitle.text = tr("A journey through nine realms.") if PROGRESS.last_save_error == OK else _save_warning_text()
	subtitle.add_theme_color_override("font_color", DIM if PROGRESS.last_save_error == OK else GOLD)

func _save_warning_text() -> String:
	return tr("Progress could not be saved. Changes will be lost on exit.")

## The map, results and stage 9 ending all have room below the controls.
func _show_save_warning(error: Error) -> void:
	if error == OK:
		return
	var warning := _label(_save_warning_text(), Rect2(280, 646, 720, 46), 19, Color("ffdfae"))
	warning.name = "SaveWarning"
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning.add_theme_stylebox_override("normal", _box(Color("471929"), Color("fb906e"), 1, 5))

func refresh_body(next_body: String) -> void:
	if screen == "story_select":
		body = next_body
		_refresh_fighter()
	else:
		super.refresh_body(next_body)

func show_story_map(selected_stage := 1) -> void:
	_clear("story_map")
	var initial_stage := clampi(selected_stage, 1, 9)
	map_stage = initial_stage
	stage_buttons.clear()
	map_next_flame = null
	# The picked look (as the select screen): the heading on its plate, the stages as tiles, the
	# stage's card on a sheet with Start gold. The map's own art (the root, the seals, the flame) stays.
	var heading := _heading("STORY MAP", tr("%s's journey") % tr(str(_roster[selected_id].name)))
	var realms := REALMS.build_maps()
	var stages := STORY.stages()
	var cleared := int(PROGRESS.get_run(selected_id).get("cleared", 0))
	var path := Line2D.new()
	var root_tile := ART.original_texture(MAP_PATH_ART)
	if root_tile != null:
		# The root repeats along the path at 1x; the cells cover it except in the gaps between them.
		path.texture = root_tile
		path.texture_mode = Line2D.LINE_TEXTURE_TILE
		path.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		path.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		path.width = root_tile.get_height()
	else:
		path.width = 5
		path.default_color = Color("777255")
	content.add_child(path)
	for data in stages:
		var grid: Vector2i = realms[data.realm].grid
		path.add_point(Vector2(144 + grid.x * 214, 218 + grid.y * 168))
	for data in stages:
		var grid: Vector2i = realms[data.realm].grid
		var x := 46.0 + grid.x * 214
		var y := 132.0 + grid.y * 168
		var button := _button("", Rect2(x, y, 196, 152), "story_stage_pick", str(data.id), "tile")
		stage_buttons.append(button)
		button.focus_entered.connect(func() -> void:
			map_stage = int(data.id)
			_refresh_map_detail())
		var emblem := _picture(ART.original_texture("res://assets/art/ui/realm_emblems/%s.png" % str(realms[data.realm].name).to_lower().replace(" ", "_")), Rect2(x + 50, y + 4, 96, 96), true)
		emblem.modulate.a = 1.0 if int(data.id) <= cleared + 1 else 0.3
		var caption := _label("%d  %s" % [data.id, tr(str(realms[data.realm].name))], Rect2(x + 4, y + 98, 188, 26), 16)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var status := _label(tr("CLEAR") if int(data.id) <= cleared else (tr("Coming soon") if not data.ready else (tr("Next stage") if int(data.id) == cleared + 1 else tr("Locked"))), Rect2(x + 4, y + 124, 188, 22), 14, GOLD if int(data.id) <= cleared + 1 else DIM)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_map_badge(int(data.id), cleared, bool(data.ready), Vector2(x + 150, y + 6))
	_sheet(Rect2(730, 132, 510, 488))
	_plate(Rect2(730, 250, 510, 4), _box(Color(GOLD, 0.7), Color.TRANSPARENT, 0, 0))
	map_title = _label("", Rect2(754, 148, 460, 98), 30, GOLD)
	map_title.add_theme_font_override("font", _bold_font())
	map_realm = _label("", Rect2(754, 262, 460, 30), 22, DIM)
	map_goal = _label("", Rect2(754, 306, 460, 100), 23)
	map_face = _picture(null, Rect2(1046, 412, 150, 150))
	map_status = _label("", Rect2(754, 422, 274, 104), 20, DIM)
	start_button = _button("Start stage", Rect2(754, 548, 300, 52), "story_start", "", "primary", 21)
	_focus_cap(start_button, true)
	_back_button(heading, "story_select")
	_finish("Arrows / W-A-S-D: browse    Enter / J: start    Esc: back", HINTS_TOP, HORIZONTAL_ALIGNMENT_RIGHT)
	stage_buttons[initial_stage - 1].grab_focus()
	map_stage = initial_stage
	_refresh_map_detail()
	_show_save_warning(PROGRESS.last_save_error)

func _refresh_map_detail() -> void:
	if not is_instance_valid(map_title):
		return
	var data := STORY.stage(map_stage)
	var realm: Dictionary = REALMS.build_maps()[data.realm]
	map_title.text = tr("STAGE %d") % map_stage + "\n" + tr(str(data.title))
	map_realm.text = tr(str(realm.name))
	map_goal.text = tr("Defeat the home guardian") if STORY.is_home(data, selected_id) else tr(str(data.goal))
	var unlocked := map_stage <= int(PROGRESS.get_run(selected_id).get("cleared", 0)) + 1
	start_button.disabled = not data.ready or not unlocked
	var objective_label := {5: "Soul crystal escape", 7: "Boss battle", 9: "Shadow showdown"}
	map_status.text = tr("Coming soon") if not data.ready else (tr("Locked") if not unlocked else (tr("Home guardian") if STORY.is_home(data, selected_id) else (tr(str(_roster[data.rival].name)) if data.rival != "" else tr(str(objective_label.get(map_stage, "Two monster waves"))))))
	map_face.texture = ART.character_portrait(str(data.rival), REGISTRY.get_bodies(str(data.rival))[0]) if data.rival != "" and not STORY.is_home(data, selected_id) else ART.original_texture("res://assets/art/monsters/%s_sheet.png" % data.home_elite)
	if map_stage == 9:
		map_face.texture = ART.character_portrait(selected_id, body)
		map_face.modulate = Color(0.42, 0.24, 0.62)
	elif data.rival == "" or STORY.is_home(data, selected_id):
		map_face.modulate = Color.WHITE
		# Monster sheets have six columns; use their authored cell size.
		if map_face.texture != null:
			var atlas := AtlasTexture.new()
			atlas.atlas = map_face.texture
			var cell := map_face.texture.get_width() / 6
			atlas.region = Rect2(0, 0, cell, cell)
			map_face.texture = atlas
		map_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	else:
		map_face.modulate = Color.WHITE

## The cell's top-right badge: a seal on cleared and locked stages, the soul flame on the next one.
func _map_badge(id: int, cleared: int, playable: bool, at: Vector2) -> void:
	if not playable:
		return
	if id == cleared + 1:
		var strip := ART.original_texture(MAP_NEXT_ART)
		if strip != null:
			map_next_flame = AtlasTexture.new()
			map_next_flame.atlas = strip
			map_next_flame.region = Rect2(0, 0, strip.get_height(), strip.get_height())
			_picture(map_next_flame, Rect2(at - Vector2(4, 4), map_next_flame.region.size), true)
		return
	var seal := ART.original_texture(MAP_SEAL_ART % ("clear" if id <= cleared else "locked"))
	if seal != null:
		_picture(seal, Rect2(at, seal.get_size()), true)

func show_stage_card(data: Dictionary) -> void:
	_clear("story_start")
	_card_frame()
	var realm: Dictionary = REALMS.build_maps()[data.realm]
	# The stage's picture on the left with the title beside it; the realm emblem stands in when
	# that art is off (F2) or missing.
	var picture := ART.original_texture(CARD_ART % int(data.id))
	if picture != null:
		_panel(CARD_PICTURE.grow(2), 1.0)
		_picture(picture, CARD_PICTURE)
	else:
		_picture(ART.original_texture("res://assets/art/ui/realm_emblems/%s.png" % str(realm.name).to_lower().replace(" ", "_")), Rect2(CARD_PICTURE.get_center() - Vector2(48, 48), Vector2(96, 96)), true)
	_label(tr("STAGE %d") % int(data.id), Rect2(632, 124, 424, 42), 28, GOLD)
	_label(tr(str(data.title)), Rect2(632, 166, 424, 52), 32)
	_label(tr(str(realm.name)), Rect2(632, 222, 424, 36), 24, GOLD)
	_label(tr("Defeat the home guardian") if STORY.is_home(data, selected_id) else tr(str(data.goal)), Rect2(632, 262, 424, 66), 22)
	for index in data.tips.size():
		_label(tr(str(data.tips[index])), Rect2(224, 360 + index * 32, 832, 30), 19, DIM)
	if data.rival != "" and not STORY.is_home(data, selected_id):
		_picture(ART.original_texture("res://assets/art/vfx/ult_cutin_band.png"), Rect2(224, 436, 810, 94), true)
		_picture(ART.character_portrait(selected_id, body), Rect2(280, 434, 94, 94))
		_picture(ART.character_portrait(data.rival, "male"), Rect2(890, 434, 94, 94))
		var vs := _label("VS", Rect2(590, 454, 100, 40), 30, GOLD)
		vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# The card's frame and picture are the picked story art; only Begin takes the menus' gold.
	_focus_cap(_button("Begin", Rect2(490, 550, 300, 50), "story_begin", "", "primary", 21), true)
	# The card goes on by itself; a gold bar over Begin runs down until it does (UI audit 16-1: the
	# card changed while its tips were being read, with nothing to say it would). It keeps off the
	# card's authored frame, whose bottom edge is under the button.
	for track in [true, false]:
		var line := ColorRect.new()
		line.color = Color(1, 1, 1, 0.14) if track else GOLD
		line.position = Vector2(490, 536)
		line.size = Vector2(300, 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(line)
		if not track:
			card_bar = line
	card_deadline = Time.get_ticks_msec() + int(CARD_SECONDS * 1000.0)

## A dark backing under the start card's 9-slice frame, as under the dialogue box; the plain
## panel when that art is off (F2) or missing.
func _card_frame() -> void:
	var frame := ART.original_texture(CARD_FRAME_ART)
	if frame == null:
		_panel(CARD_PANEL, 0.98)
		return
	var backing := ColorRect.new()
	backing.position = CARD_PANEL.position + Vector2(6, 6)
	backing.size = CARD_PANEL.size - Vector2(12, 12)
	backing.color = Color(INK, 0.98)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(backing)
	var patch := NinePatchRect.new()
	patch.texture = frame
	patch.patch_margin_left = CARD_FRAME_MARGIN
	patch.patch_margin_top = CARD_FRAME_MARGIN
	patch.patch_margin_right = CARD_FRAME_MARGIN
	patch.patch_margin_bottom = CARD_FRAME_MARGIN
	patch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	patch.position = CARD_PANEL.position
	patch.size = CARD_PANEL.size
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(patch)

## Paused as the title stands: a dark band at the left over the stopped fight, the heading on its
## plate and the choices as a column of slanted buttons.
func show_story_pause() -> void:
	_clear("story_pause")
	_plate(Rect2(-40, 0, 560, 720), _box(Color(INK, 0.78), Color.TRANSPARENT, 0, 0))
	_heading("PAUSED")
	for entry in [["Resume", "story_resume"], ["Retry", "story_retry"], ["Story map", "story_map"], ["Title", "story_title"]]:
		var big := buttons.is_empty()
		var rect := Rect2(64, 150, 400, 62) if big else Rect2(64, 234 + (buttons.size() - 1) * 56, 340, 48)
		_focus_cap(_button(entry[0], rect, entry[1], "", "slant", 24 if big else 20))
	_finish("Esc: resume    Enter / J: confirm", Rect2(56, 640, 440, 40), HORIZONTAL_ALIGNMENT_LEFT, true)

func show_story_result(result: Dictionary) -> void:
	AUDIO.story_result(self, bool(result.clear))
	stage_result = result
	_clear("story_result")
	# The picked look: the hero over a band of its colour, the result on its plate, the numbers on a
	# sheet, the next step gold.
	_fighter_band(Rect2(48, 150, 420, 400), _roster[selected_id].color)
	_picture(illustration(selected_id, body), Rect2(64, 104, 400, 540))
	_heading("STAGE CLEAR" if result.clear else "STAGE FAILED", "", 40, Color(INK, 0.86), GOLD if result.clear else WHITE)
	_sheet(Rect2(536, 132, 704, 400))
	var stage_line := _label(tr("STAGE %d") % int(result.stage) + "  /  " + tr(str(STORY.stage(result.stage).title)), Rect2(564, 146, 650, 72), 24, GOLD)
	stage_line.add_theme_font_override("font", _bold_font())
	stage_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_plate(Rect2(536, 226, 704, 4), _box(Color(GOLD, 0.7), Color.TRANSPARENT, 0, 0))
	var seconds := int(result.seconds)
	_label(tr("Time: %s") % ("%d:%02d" % [seconds / 60, seconds % 60]), Rect2(564, 244, 650, 36), 24)
	_label(tr("Damage taken: %d") % int(result.damage), Rect2(564, 290, 650, 36), 24)
	var card_names: Array[String] = []
	for id in result.cards:
		card_names.append(tr(str(SOUL_CARDS.find(id).get("title", id))))
	_label(tr("Cards: %s") % (", ".join(card_names) if not card_names.is_empty() else tr("No soul cards")), Rect2(564, 336, 650, 96), 22)
	if not result.clear and result.get("reason", "") == "time up":
		_label("Time up", Rect2(564, 470, 650, 40), 21, GOLD)
	var next := _button("Next" if result.clear else "Retry", Rect2(536, 560, 226, 52), "story_next" if result.clear else "story_retry", "", "primary", 21)
	_focus_cap(next, true)
	_focus_cap(_button("Story map", Rect2(774, 560, 226, 52), "story_map", "", "slant", 20))
	_focus_cap(_button("Title", Rect2(1012, 560, 228, 52), "story_title", "", "slant", 20))
	_finish("R: retry    Enter / J: confirm    Esc: story map", HINTS_TOP, HORIZONTAL_ALIGNMENT_RIGHT)
	_show_save_warning(result.get("save_error", PROGRESS.last_save_error))

func show_story_ending() -> void:
	AUDIO.story_ending(self)
	_clear("story_ending")
	# D43: the story ending shows the hero's main illustration; the victory pose is for the results screen.
	# In the picked look: the hero over a band of its colour, its name on a band of that colour (as on
	# the select screen), the three closing lines on a sheet.
	var accent: Color = _roster[selected_id].color
	_fighter_band(Rect2(48, 150, 420, 400), accent)
	_picture(illustration(selected_id, body), Rect2(64, 104, 400, 540))
	_heading("STORY COMPLETE", "", 40, Color(INK, 0.86), GOLD)
	_sheet(Rect2(504, 132, 736, 400))
	_plate(Rect2(504, 132, 736, 64), _box(accent.darkened(0.42), Color.TRANSPARENT, 0, 6))
	_plate(Rect2(504, 192, 736, 4), _box(accent.lightened(0.35), Color.TRANSPARENT, 0, 0))
	var hero_name := _label(tr(str(_roster[selected_id].name)).to_upper(), Rect2(530, 138, 680, 52), 34, WHITE)
	hero_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	hero_name.add_theme_font_override("font", _bold_font())
	var ids := STORY.ending_ids(selected_id)
	for index in ids.size():
		_label(tr(ids[index]), Rect2(530, 216 + index * 96, 684, 80), 24)
	_focus_cap(_button("Story map", Rect2(504, 560, 300, 52), "story_map", "", "primary", 21), true)
	_focus_cap(_button("Title", Rect2(820, 560, 300, 52), "story_title", "", "slant", 20))
	_finish("Enter / J: confirm    Esc: story map", HINTS_TOP, HORIZONTAL_ALIGNMENT_RIGHT)
	_show_save_warning(PROGRESS.last_save_error)

func _activate(action: String, value: String) -> void:
	if screen == "story_select" and action in ["start", "title"]:
		action_requested.emit("story_new" if action == "start" else "story_title", "")
		return
	match action:
		"story_difficulty":
			difficulty = "easy" if difficulty == "normal" else "normal"
			PROGRESS.set_difficulty(selected_id, difficulty)
			_refresh_story_selection()
		"story_stage_pick":
			map_stage = int(value)
			_refresh_map_detail()
			if not start_button.disabled:
				action_requested.emit("story_start", str(map_stage))
		"pick":
			super._activate(action, value)
		_: super._activate(action, value)

func _input(event: InputEvent) -> void:
	if not screen.begins_with("story_"):
		super._input(event)
		return
	if not visible or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_F2:
		action_requested.emit("story_art", "")
	elif code == KEY_ESCAPE:
		action_requested.emit({"story_select": "story_title", "story_map": "story_select", "story_pause": "story_resume", "story_result": "story_map", "story_ending": "story_map", "story_start": "story_begin"}.get(screen, "story_title"), "")
	elif code == KEY_R and screen == "story_result":
		action_requested.emit("story_retry", "")
	elif code >= KEY_1 and code <= KEY_9 and screen == "story_select" and code - KEY_1 < select_ids.size():
		selected_id = select_ids[code - KEY_1]
		_refresh_fighter()
		portrait_buttons[code - KEY_1].grab_focus()
	elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_J]:
		if screen == "story_select" and focus_index < portrait_buttons.size():
			action_requested.emit("story_continue" if not continue_button.disabled else "story_new", "")
		elif screen == "story_start":
			action_requested.emit("story_begin", "")
		elif not buttons.is_empty() and focus_index >= 0 and not buttons[focus_index].disabled:
			buttons[focus_index].pressed.emit()
	elif code in [KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
		if screen in ["story_select", "story_map"]:
			var direction := SIDE_RIGHT
			if code in [KEY_UP, KEY_W]:
				direction = SIDE_TOP
			elif code in [KEY_DOWN, KEY_S]:
				direction = SIDE_BOTTOM
			elif code in [KEY_LEFT, KEY_A]:
				direction = SIDE_LEFT
			var neighbor := buttons[focus_index].find_valid_focus_neighbor(direction)
			if neighbor != null:
				neighbor.grab_focus()
			if screen == "story_select" and focus_index < select_ids.size():
				selected_id = select_ids[focus_index]
				_refresh_fighter()
		else:
			_move_focus(-1 if code in [KEY_UP, KEY_W, KEY_LEFT, KEY_A] else 1)
	else:
		return
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if screen == "story_start" and visible and is_instance_valid(card_bar) and card_deadline < 9223372036854775807:
		# Its scale, not its size: a transform change redraws nothing.
		card_bar.scale.x = clampf((card_deadline - Time.get_ticks_msec()) / (CARD_SECONDS * 1000.0), 0.0, 1.0)
	if screen == "story_start" and visible and Time.get_ticks_msec() >= card_deadline:
		card_deadline = 9223372036854775807
		action_requested.emit("story_begin", "")
	if screen == "story_map" and visible:
		var next := int(PROGRESS.get_run(selected_id).get("cleared", 0))
		for index in stage_buttons.size():
			if is_instance_valid(stage_buttons[index]):
				stage_buttons[index].modulate = Color(1.0, 0.88 + 0.12 * sin(Time.get_ticks_msec() * 0.004), 0.7) if index == next else Color.WHITE
		if map_next_flame != null:
			var cell := map_next_flame.region.size.x
			var frames := int(map_next_flame.atlas.get_width() / cell)
			map_next_flame.region.position.x = cell * (int(Time.get_ticks_msec() * MAP_NEXT_FPS / 1000.0) % frames)
