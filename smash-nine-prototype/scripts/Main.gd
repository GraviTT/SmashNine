extends Node2D

## Match scene root: start screen, spawning, camera, input routing and wiring of
## the realm layout, world, match director, soul growth and HUD.
## Bots call get_ai_* / move_ai_through_portal / get_realm_state on their parent.

const AUDIO := preload("res://scripts/audio/AudioManager.gd")
const CHARACTER_REGISTRY := preload("res://characters/CharacterRegistry.gd")
const ART_SETTINGS := preload("res://scripts/ArtSettings.gd")
const GAME_SPEED := preload("res://scripts/GameSpeed.gd")
const LANGUAGE := preload("res://scripts/Language.gd")
const PLAYER_FACTORY := preload("res://scripts/PlayerFactory.gd")
const REALM_LAYOUT_SCRIPT := preload("res://scripts/realms/RealmLayout.gd")
const REALM_WORLD_SCRIPT := preload("res://scripts/realms/RealmWorld.gd")
const REALM_HAZARDS_SCRIPT := preload("res://scripts/realms/RealmHazards.gd")
const MATCH_DIRECTOR_SCRIPT := preload("res://scripts/match/MatchDirector.gd")
const SOUL_GROWTH_SCRIPT := preload("res://scripts/match/SoulGrowth.gd")
const MATCH_HUD_SCRIPT := preload("res://scripts/ui/MatchHud.gd")
const REALM_MONSTER_SPAWNER_SCRIPT := preload("res://scripts/RealmMonsterSpawner.gd")
const SOUL_CRYSTAL_SPAWNER_SCRIPT := preload("res://scripts/SoulCrystalSpawner.gd")
const STORY_CATALOG := preload("res://scripts/story/StoryCatalog.gd")
const STORY_PROGRESS := preload("res://scripts/story/StoryProgress.gd")
const STORY_DIRECTOR := preload("res://scripts/story/StoryDirector.gd")
const STORY_SESSION := preload("res://scripts/story/StorySession.gd")
const PRACTICE_DIRECTOR := preload("res://scripts/practice/PracticeDirector.gd")
const PRACTICE_SESSION := preload("res://scripts/practice/PracticeSession.gd")
const PAD_INPUT := preload("res://scripts/input/PadInput.gd")
const PAD_GLYPHS := preload("res://scripts/input/PadGlyphs.gd")
const FIGHTER_NAMES := preload("res://scripts/ui/FighterNames.gd")
const CENTRAL_REALM_INDEX := REALM_LAYOUT_SCRIPT.CENTRAL_REALM_INDEX
const PORTAL_USE_ACTION := "use_portal"
const OFFSCREEN_AI_REALM_STEP_TIME := 0.25
const GAME_SCALE := preload("res://scripts/GameScale.gd")
const CAMERA_ZOOM := 0.85
## Off-screen fighter arrows sit this far inside the screen edge.
const OFFSCREEN_MARKER_INSET := 34.0
## The live bot panel refreshes this often (seconds).
const BOT_PANEL_REFRESH := 0.1
const BOT_STATE_LABELS := {"wander": "WANDER", "pursue": "CHASE", "engage": "FIGHT", "portal": "PORTAL", "recover": "RECOVER"}
const BOT_ATTACK_KEYS := {"basic": "J", "skill_1": "K", "skill_2": "L", "skill_3": "U", "ultimate": "I"}
var bot_panel_timer := 0.0
## Fighters' faces by art style, character and body for the bot panel (every 0.1 s) and the
## off-screen arrows (every frame), each with the file it shows. ArtSettings looks the files up
## again on each call, and a face no node held any more (the panel hidden) was read from disk
## again: 3.5 ms a face, a 16-player refresh frame 25 ms against 6 for the others (quality
## track 4, 2026-11-27). A face another resource took the place of while the game runs
## (take_over_path, as the story face test does) has lost its path and is looked up again.
var _faces := {}
const CAMERA_EDGE_PADDING := 80.0
const ULTIMATE_CAST_SHAKE := 6.0
const ULTIMATE_HIT_SHAKE := 3.5
## The number keys that quick-start a fighter by its place in the roster: nine since the roster is
## to grow to nine (D58; keys past the roster do nothing).
const CHOOSE_ACTIONS: Array[String] = ["choose_1", "choose_2", "choose_3", "choose_4", "choose_5", "choose_6", "choose_7", "choose_8", "choose_9"]
const BODY_TYPES: Array[String] = ["male", "female"]

## The body P1 plays characters that come in two (Nova, Rio); V on the start screen.
## Static so it survives the scene reload of F2 and R.
static var human_body := "male"
## Session front-end choices survive scene reloads; exported test/soak settings still work.
static var session_player_count := 8
static var session_bot_panel := true
static var last_character_id := "frey"
static var last_match_was_bots := false
static var next_screen := "title"
static var session_mode := "battle_royale"
static var story_hero := "frey"
static var story_stage := 1
static var story_difficulty := "normal"
static var story_last_result: Dictionary = {}
static var story_art_state: Dictionary = {}
var story_session: STORY_SESSION
var practice_session: PRACTICE_SESSION
## A gamepad, turned into the actions and keys the game already reads.
var pad: PAD_INPUT
var _frontend_transition := false

## Every slot is a bot and the camera spectates (soak tests, attract mode). Skips the start screen.
@export var bots_only := false
## design D7: 8 = two per corner realm, 16 = two per outer realm.
@export var player_count := 8
## -1 picks a random seed; soak tests pass a fixed one.
@export var match_seed := -1
## Realm gimmicks (ice, eruptions, quakes). Off restores the plain M1 arenas.
@export var realm_hazards := true

var layout: REALM_LAYOUT_SCRIPT
var director: MATCH_DIRECTOR_SCRIPT
var soul_growth: SOUL_GROWTH_SCRIPT
var world: REALM_WORLD_SCRIPT
var hazards: REALM_HAZARDS_SCRIPT
var hud: MATCH_HUD_SCRIPT
var camera: Camera2D
var realm_monster_spawner: Node
var soul_crystal_spawner: Node
var characters := CHARACTER_REGISTRY.get_characters()
var _character_ids := CHARACTER_REGISTRY.get_character_ids()

var players: Array[Node] = []
var spectate_target: Node
var dummy: Node
var match_started := false
var match_over := false
var current_map_index := CENTRAL_REALM_INDEX
var spawn_points: Array[Vector2] = []
var active_portals: Array[Dictionary] = []
var _portal_cache: Dictionary = {}
var _last_warning_sec := -1
var _last_realm_index := -1
var _last_hazards_enabled := false
var _last_phase := ""
var _last_speed := -1
var _phase_text := ""
var _alive_counts: Dictionary = {}
var _alive_total := 0
var _counts_dirty := true
var _last_hazard_phase := ""
var _hazard_warning := ""
var offscreen_ai_realm_step_timer := 0.0
var shake_time := 0.0
var shake_strength := 0.0
var _shake_rng := RandomNumberGenerator.new()
## Bots' body types, separate from the global RNG so it does not shift seeded matches.
var _body_rng := RandomNumberGenerator.new()
var _roster_rng := RandomNumberGenerator.new()
var _previous_low_usage := false

func _ready() -> void:
	_previous_low_usage = OS.low_processor_usage_mode
	AUDIO.install(self).watch(self)
	GAME_SPEED.load_saved()
	LANGUAGE.load_saved()
	if next_screen.begins_with("story_"):
		STORY_PROGRESS.load_saved()
	get_window().title = tr("Smash Nine Realms Prototype")
	GAME_SPEED.reset_engine()
	if next_screen == "story_stage" and not story_art_state.is_empty():
		match_seed = int(story_art_state.seed)
	if match_seed < 0:
		randomize()
		match_seed = randi()
	seed(match_seed)
	_body_rng.seed = match_seed
	layout = REALM_LAYOUT_SCRIPT.new()
	_create_director()
	_create_soul_growth()
	_create_realm_monster_spawner()
	_create_camera()
	_create_hud()
	_create_world()
	_create_pad()
	_set_map(CENTRAL_REALM_INDEX)
	if bots_only:
		_start_match("")
	else:
		hud.show_start_screen(_get_character_list(), human_body)
		var destination := next_screen
		next_screen = "title"
		if destination == "story_select":
			hud.frontend.selected_id = story_hero
			hud.frontend.difficulty = story_difficulty
			hud.frontend.show_story_select()
		elif destination == "story_map":
			hud.frontend.selected_id = story_hero
			hud.frontend.show_story_map(story_stage)
		elif destination == "story_stage":
			_start_story()
		elif destination == "practice":
			_start_practice()
		elif destination == "practice_select":
			hud.frontend.select_mode = "practice"
			hud.frontend.show_select()
		elif destination == "select":
			hud.frontend.show_select()
		elif destination == "options":
			hud.frontend.show_options()
		elif destination == "controls":
			hud.frontend.show_controls()
		elif destination == "rematch":
			bots_only = last_match_was_bots
			_start_match("" if bots_only else last_character_id)

func _exit_tree() -> void:
	if OS.has_feature("web"):
		OS.low_processor_usage_mode = _previous_low_usage
	GAME_SPEED.reset_engine()

func _create_director() -> void:
	if not bots_only and next_screen == "story_stage":
		director = STORY_DIRECTOR.new()
		director.configure(STORY_CATALOG.stage(story_stage), story_difficulty)
	elif not bots_only and next_screen == "practice":
		director = PRACTICE_DIRECTOR.new()
	else:
		director = MATCH_DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	director.setup(layout)
	director.realm_state_changed.connect(_on_realm_state_changed)
	director.realm_states_updated.connect(_refresh_realm_visuals)
	director.phase_changed.connect(_apply_phase_rules.unbind(1))
	director.announcement.connect(_show_message)
	director.combatant_relocated.connect(_on_combatant_relocated)
	director.match_finished.connect(_on_match_finished)

func _create_soul_growth() -> void:
	soul_growth = SOUL_GROWTH_SCRIPT.new()
	soul_growth.name = "SoulGrowth"
	soul_growth.match_seed = match_seed
	add_child(soul_growth)
	soul_growth.offer_closed.connect(_on_soul_offer_closed)

func _create_realm_monster_spawner() -> void:
	realm_monster_spawner = Node.new()
	realm_monster_spawner.name = "RealmMonsterSpawner"
	realm_monster_spawner.set_script(REALM_MONSTER_SPAWNER_SCRIPT)
	add_child(realm_monster_spawner)
	realm_monster_spawner.configure(Callable(layout, "get_spawn_points"), Callable(director, "get_playable_indices"), Callable(director, "get_phase_name"), match_seed)
	realm_monster_spawner.announcement.connect(_show_message)
	realm_monster_spawner.monster_spawned.connect(_update_actor_view)
	soul_crystal_spawner = Node.new()
	soul_crystal_spawner.name = "SoulCrystalSpawner"
	soul_crystal_spawner.set_script(SOUL_CRYSTAL_SPAWNER_SCRIPT)
	add_child(soul_crystal_spawner)
	soul_crystal_spawner.configure(Callable(layout, "get_spawn_points"), Callable(director, "get_playable_indices"), match_seed)
	soul_crystal_spawner.crystal_spawned.connect(_update_actor_view)

func _create_camera() -> void:
	camera = Camera2D.new()
	camera.name = "RealmCamera"
	camera.enabled = true
	camera.zoom = Vector2(CAMERA_ZOOM, CAMERA_ZOOM)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)

func _create_hud() -> void:
	hud = MATCH_HUD_SCRIPT.new()
	add_child(hud)
	hud.rebuild_minimap(layout, director, current_map_index)
	if player_count == 8:
		player_count = session_player_count
	hud.bot_panel_wanted = session_bot_panel
	hud.bot_panel.visible = session_bot_panel
	hud.frontend.fighter_count = player_count
	hud.frontend.bot_panel_at_start = session_bot_panel
	hud.frontend.selected_id = last_character_id
	hud.frontend.body = human_body
	hud.frontend.action_requested.connect(_on_frontend_action)

func _create_world() -> void:
	world = REALM_WORLD_SCRIPT.new()
	world.visible = false
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	world.build(layout, Callable(director, "get_state"), Callable(director, "is_warning"))
	hazards = REALM_HAZARDS_SCRIPT.new()
	hazards.visible = false
	hazards.name = "RealmHazards"
	hazards.z_index = 2
	world.add_child(hazards)
	hazards.setup(layout, Callable(director, "get_state"), match_seed)
	hazards.enabled = realm_hazards
	hazards.shake_requested.connect(_on_shake_requested)

func _create_pad() -> void:
	pad = PAD_INPUT.new()
	pad.name = "PadInput"
	add_child(pad)
	pad.device_changed.connect(_on_pad_device_changed)
	pad.setup(self)
	PAD_GLYPHS.apply(hud, pad.active)

## The screen names the buttons of the device in use: a pad's, or the keyboard's again.
func _on_pad_device_changed(on_pad: bool) -> void:
	PAD_GLYPHS.apply(hud, on_pad)

## What a pad's buttons are for right now: the fighter ("play"), practice mode's card list
## ("cards": the right stick takes a card there too), or a menu, a dialogue, a list ("menu").
func pad_context() -> String:
	if is_instance_valid(practice_session) and practice_session.panel == "cards":
		return "cards"
	if not match_started or match_over or get_tree().paused or hud.overlay.visible:
		return "menu"
	if is_instance_valid(story_session) and not story_session.accepts_gameplay():
		return "menu"
	if is_instance_valid(practice_session) and practice_session.panel != "":
		return "menu"
	return "play"

## The key a pad's Start stands for (its Back too, during play): practice mode's menu, or Esc to
## close the list open there; the story's pause and resume (Esc), Enter on its cards and
## dialogue; Enter in the menus; nothing in a battle royale's play (it has no pause).
func pad_menu_key() -> int:
	if match_started and not match_over and is_instance_valid(practice_session):
		return KEY_ESCAPE if practice_session.panel != "" else KEY_F1
	if match_started and not match_over and is_instance_valid(story_session):
		return KEY_ESCAPE if story_session.accepts_gameplay() or get_tree().paused else KEY_ENTER
	if not match_started or match_over:
		return KEY_ENTER
	return KEY_NONE

## Down and jump on a pad: true when player one dropped through a thin platform instead.
func pad_drop_through() -> bool:
	var human := _get_human_player()
	return _is_alive(human) and human.drop_through_by_jump()

func _on_shake_requested(realm_index: int, strength: float, duration: float) -> void:
	if realm_index == current_map_index:
		shake_strength = maxf(shake_strength if shake_time > 0.0 else 0.0, strength)
		shake_time = maxf(shake_time, duration)

func _get_character_list() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for character_id in CHARACTER_REGISTRY.get_character_ids():
		list.append(characters[character_id])
	return list

# --- Match flow ---

func _start_match(human_character_id: String) -> void:
	if match_started:
		return
	last_character_id = human_character_id if human_character_id != "" else last_character_id
	AUDIO.sound(self, "match_start")
	AUDIO.music(self, "music_battle")
	session_mode = "battle_royale"
	last_match_was_bots = bots_only
	match_started = true
	GAME_SPEED.apply_to_match()
	hud.hide_overlay()
	realm_monster_spawner.sync_playable_realms(director.get_playable_indices())
	soul_crystal_spawner.sync_playable_realms(director.get_playable_indices())
	_spawn_players(human_character_id)
	_set_map(players[0].realm_index)
	# Confirming the menu must not also attack/jump on the first match frame.
	get_viewport().set_input_as_handled()

func _on_frontend_action(action: String, _value: String) -> void:
	if _frontend_transition:
		return
	if action == "story" or action.begins_with("story_"):
		_on_story_action(action)
		return
	match action:
		"start":
			# The select screen serves both: a match, or practice with the fighter picked there.
			if hud.frontend.select_mode == "practice":
				_reload_frontend("practice")
				return
			bots_only = false
			_start_match(hud.frontend.selected_id)
		"watch":
			bots_only = true
			_start_match("")
		"body":
			human_body = BODY_TYPES[(BODY_TYPES.find(human_body) + 1) % BODY_TYPES.size()]
			hud.frontend.refresh_body(human_body)
		"speed":
			GAME_SPEED.cycle()
			hud.frontend.refresh_options()
		"art":
			ART_SETTINGS.toggle()
			_reload_frontend("options")
		"language":
			LANGUAGE.cycle()
			_reload_frontend("options")
		"count":
			var counts := [4, 6, 8]
			player_count = counts[(counts.find(player_count) + 1) % counts.size()]
			session_player_count = player_count
			hud.frontend.fighter_count = player_count
			hud.frontend.refresh_options()
		"panel":
			session_bot_panel = not session_bot_panel
			hud.bot_panel_wanted = session_bot_panel
			hud.frontend.bot_panel_at_start = session_bot_panel
			hud.frontend.refresh_options()
		"rematch": _reload_frontend("rematch")
		"return_select": _reload_frontend("select")
		"return_title": _reload_frontend("title")

func _reload_frontend(destination: String) -> void:
	if _frontend_transition:
		return
	_frontend_transition = true
	get_tree().paused = false
	next_screen = destination
	last_character_id = hud.frontend.selected_id if not match_started and not hud.frontend.screen.begins_with("story_") else last_character_id
	# Defer scene replacement until GUI/input callbacks have returned.
	get_tree().call_deferred("reload_current_scene")

func _process(delta: float) -> void:
	# A restart frees this scene right away: stop before touching the viewport (CODEX-TESTER-01).
	if _handle_global_input() or not is_inside_tree():
		return
	if not match_started:
		return
	if not match_over and (not is_instance_valid(story_session) or story_session.accepts_gameplay()):
		director.advance(delta)
		if match_over:
			return
		hazards.advance(delta)
		if director.phase == MATCH_DIRECTOR_SCRIPT.PHASE_SUDDEN_DEATH:
			var band := director.get_sudden_death_band()
			world.set_hazard_band(CENTRAL_REALM_INDEX, band.x, band.y)
		_update_offscreen_ai_realm_movement()
		_handle_portal_input()
		_handle_card_input()
	_update_camera_follow()
	_update_hud()

func _apply_phase_rules() -> void:
	for combatant in players:
		if is_instance_valid(combatant):
			_apply_combatant_rules(combatant)

func _apply_combatant_rules(combatant: Node) -> void:
	combatant.ringout_damage = director.get_ringout_damage()
	combatant.incoming_damage_scale = director.get_combat_damage_scale_for(combatant) if director.has_method("get_combat_damage_scale_for") else director.get_combat_damage_scale()
	combatant.recovery_rate = director.get_recovery_rate()
	combatant.ai_aggression = director.get_bot_aggression()

## Returns true when the scene is being reloaded and this frame must stop.
func _handle_global_input() -> bool:
	if _frontend_transition:
		return true
	if Input.is_action_just_pressed("toggle_debug"):
		hud.toggle_debug()
	if Input.is_action_just_pressed("toggle_bot_panel"):
		hud.toggle_bot_panel()
		session_bot_panel = hud.bot_panel.visible if match_started and not match_over else hud.bot_panel_wanted
		hud.frontend.bot_panel_at_start = session_bot_panel
		hud.frontend.refresh_options()
	if Input.is_action_just_pressed("game_speed"):
		GAME_SPEED.cycle()
		if not match_started:
			hud.frontend.refresh_options()
		elif not match_over:
			GAME_SPEED.apply_to_match()
		_show_message(tr("Game speed %d%%") % GAME_SPEED.percent())
	if is_instance_valid(story_session) and story_session.phase == "result" and match_over and Input.is_action_just_pressed("restart"):
		_reload_frontend("story_stage")
		return true
	if not match_started:
		if hud.frontend.screen == "title" or hud.frontend.screen == "select":
			for index in mini(CHOOSE_ACTIONS.size(), _character_ids.size()):
				if Input.is_action_just_pressed(CHOOSE_ACTIONS[index]):
					hud.frontend.selected_id = _character_ids[index]
					if hud.frontend.screen == "select" and hud.frontend.select_mode == "practice":
						_reload_frontend("practice")
						return true
					_start_match(_character_ids[index])
					return false
		if Input.is_action_just_pressed("toggle_body"):
			human_body = BODY_TYPES[(BODY_TYPES.find(human_body) + 1) % BODY_TYPES.size()]
			hud.frontend.refresh_body(human_body)
		if Input.is_action_just_pressed("toggle_art"):
			ART_SETTINGS.toggle()
			# The select screen opened from Practice comes back as that one.
			_reload_frontend("practice_select" if hud.frontend.screen == "select" and hud.frontend.select_mode == "practice" else hud.frontend.screen)
			return true
		if Input.is_action_just_pressed("watch_bots") and not hud.frontend.screen.begins_with("story_"):
			bots_only = true
			_start_match("")
		return false
	if match_over and not is_instance_valid(story_session) and Input.is_action_just_pressed("restart"):
		# Legacy bots-only R returns to a clean title (test_restart node baseline).
		# Human R and the Rematch button replay the same fighter/body immediately.
		_reload_frontend("title" if bots_only else "rematch")
		return true
	return false

func _on_match_finished(winner: Node, reason: String) -> void:
	match_over = true
	GAME_SPEED.reset_engine()
	soul_growth.set_process(false)
	hud.hide_card_offer()
	_freeze_combat()
	if is_instance_valid(winner):
		spectate_target = winner
	if is_instance_valid(story_session):
		story_session.finish(is_instance_valid(winner))
		return
	var standings := director.get_standings()
	var survival := {}
	for combatant in standings:
		survival[combatant] = director.get_survival_time(combatant)
	hud.show_results(winner, reason, standings, _get_human_player(), survival)

## The result screen is a snapshot: fighters, monsters, hitboxes and projectiles stop,
## and fighters are protected from attacks whose start-up timers were already running.
func _freeze_combat() -> void:
	realm_monster_spawner.set_physics_process(false)
	soul_crystal_spawner.set_physics_process(false)
	for child in get_children():
		if child is CharacterBody2D or child is Area2D:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	for player in players:
		if is_instance_valid(player):
			player.cancel_pending_actions()
			player.grant_protection(INF)
			player.modulate.a = 1.0

func get_winner() -> Node:
	return director.winner

func _on_realm_state_changed(_realm_index: int, _state: String) -> void:
	# An exit can change in any neighbour. Do not expose stale routes to signal listeners.
	_portal_cache.clear()

func _refresh_realm_visuals() -> void:
	world.refresh_dynamic(Callable(director, "get_state"), Callable(director, "is_warning"))
	_last_warning_sec = -1
	# A collapse can finish the match before its batched realm refresh arrives.
	if not match_over and not is_instance_valid(story_session):
		var playable := director.get_playable_indices()
		realm_monster_spawner.sync_playable_realms(playable)
		soul_crystal_spawner.sync_playable_realms(playable)
	active_portals = _get_portals_for_realm(current_map_index)
	hud.rebuild_minimap(layout, director, current_map_index)
	_sync_combatant_visibility()

func _on_combatant_relocated(combatant: Node, realm_index: int) -> void:
	_counts_dirty = true
	# The collapse marked fighters in the falling realm inactive before moving them: they play
	# on in the realm they land in (otherwise a fighter caught at 4:00 froze for good).
	combatant.set_realm_active(director.is_playable(realm_index))
	_update_actor_view(combatant)
	if combatant == _get_human_player():
		_show_message(tr("Caught in the collapse! Thrown into %s.") % tr(str(layout.get_realm(realm_index).name)))

# --- Camera and realm view ---

func _set_map(index: int) -> void:
	current_map_index = clampi(index, 0, layout.realm_count() - 1)
	# The static front end only needs another draw when input or layout changes.
	# Restore the engine's normal render policy for every gameplay mode.
	if OS.has_feature("web"):
		camera.enabled = match_started
		OS.low_processor_usage_mode = _previous_low_usage if match_started else true
	_counts_dirty = true
	world.set_viewed_realm(current_map_index if match_started else -1)
	hazards.set_viewed_realm(current_map_index if match_started else -1)
	for actor in _get_all_combatants():
		_update_actor_view(actor)
	for group in [&"realm_monsters", &"soul_crystals"]:
		for actor in get_tree().get_nodes_in_group(group):
			if actor.get_parent() == self:
				_update_actor_view(actor)
	spawn_points = layout.get_spawn_points(current_map_index)
	camera.global_position = _get_camera_target()
	camera.reset_smoothing()
	active_portals = _get_portals_for_realm(current_map_index)
	hud.set_minimap_focus(current_map_index)

## Never toggle collisions or processing just because the camera moved.
func _update_actor_view(actor: Node) -> void:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return
	if actor.is_in_group(&"players") and actor.is_defeated:
		if actor.realm_index != current_map_index:
			actor.visible = false
		return
	actor.visible = match_started and actor.is_realm_active and actor.realm_index == current_map_index

func _update_camera_follow() -> void:
	var focus := _get_focus_player()
	if is_instance_valid(focus) and focus.realm_index != current_map_index and director.is_playable(focus.realm_index):
		_set_map(focus.realm_index)
	camera.global_position = _get_camera_target()
	if shake_time > 0.0:
		shake_time = maxf(shake_time - get_process_delta_time(), 0.0)
		camera.offset = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * shake_strength
	else:
		camera.offset = Vector2.ZERO

## Follows the focus inside the realm; an axis smaller than the view stays centred.
func _get_camera_target() -> Vector2:
	if not is_inside_tree():
		return camera.global_position
	var bounds: Rect2 = layout.get_bounds(current_map_index).grow(CAMERA_EDGE_PADDING)
	var view := get_viewport().get_visible_rect().size / camera.zoom
	var focus := _get_focus_player()
	var point := bounds.get_center()
	if _is_in_view(focus):
		point = focus.global_position + Vector2(0, -60)
	var target := bounds.get_center()
	if view.x < bounds.size.x:
		target.x = clampf(point.x, bounds.position.x + view.x * 0.5, bounds.end.x - view.x * 0.5)
	if view.y < bounds.size.y:
		target.y = clampf(point.y, bounds.position.y + view.y * 0.5, bounds.end.y - view.y * 0.5)
	return target

## The human while they are in the fight, otherwise a living combatant to spectate.
func _get_focus_player() -> Node:
	var human := _get_human_player()
	if _is_alive(human):
		return human
	if not _is_alive(spectate_target) and not match_over:
		spectate_target = null
		var alive: Array[Node] = director.get_alive_combatants()
		if not alive.is_empty():
			spectate_target = alive[0]
	return spectate_target

func _is_alive(combatant: Node) -> bool:
	return is_instance_valid(combatant) and not combatant.is_defeated

func _is_in_view(combatant: Node) -> bool:
	return _is_alive(combatant) and combatant.realm_index == current_map_index

# --- Combatants ---

## Draw without replacement until every fighter has a seat. Array.shuffle() uses
## the global stream, so draw the permutation with the match's roster RNG.
func _opening_roster(human_character_id: String) -> Array[String]:
	_roster_rng.seed = match_seed
	var ids := CHARACTER_REGISTRY.get_character_ids()
	var remaining := ids.duplicate()
	var roster: Array[String] = []
	if remaining.has(human_character_id):
		roster.append(human_character_id)
		remaining.erase(human_character_id)
	while roster.size() < player_count:
		if remaining.is_empty():
			remaining = ids.duplicate()
		var pick := _roster_rng.randi_range(0, remaining.size() - 1)
		# An odd-sized roster can start the next permutation mid-pair.
		if roster.size() % 2 == 1 and remaining.size() > 1 and remaining[pick] == roster.back():
			pick = (pick + _roster_rng.randi_range(1, remaining.size() - 1)) % remaining.size()
		roster.append(remaining.pop_at(pick))
	return roster

## Two fighters per realm: corner realms for up to 8, all outer realms beyond (D7).
func _spawn_players(human_character_id: String) -> void:
	var roster := _opening_roster(human_character_id)
	var start_realms: Array[int] = layout.get_corner_indices()
	if player_count > start_realms.size() * 2:
		start_realms.append_array(layout.get_edge_indices())
	start_realms.shuffle()
	var used_points: Dictionary = {}
	for i in player_count:
		var slot := (i / 2) % start_realms.size()
		var realm_index := start_realms[slot]
		var character_id := roster[i]
		var human := i == 0 and not bots_only
		_add_player(character_id, human, _take_spawn_point(realm_index, used_points), realm_index, _pick_body(character_id, human))
	# Fighters sharing a name take a number after it in seat order (Nova 1, Nova 2; P1 counts but
	# shows none), once, here; the overhead names drawn at setup are drawn again with it.
	for player in FIGHTER_NAMES.number_doubles(players):
		player._update_visuals()
	_sync_combatant_visibility()

func _take_spawn_point(realm_index: int, used_points: Dictionary) -> Vector2:
	var points := layout.get_spawn_points(realm_index).duplicate()
	points.shuffle()
	var taken: Array = used_points.get(realm_index, [])
	for point in points:
		var far_enough := true
		for other in taken:
			if point.distance_to(other) < 320.0 * GAME_SCALE.WORLD:
				far_enough = false
				break
		if far_enough:
			taken.append(point)
			used_points[realm_index] = taken
			return point
	return points[0]

## P1 keeps the start-screen choice when the character has it; bots roll (seeded).
func _pick_body(character_id: String, human: bool) -> String:
	var bodies := CHARACTER_REGISTRY.get_bodies(character_id)
	if human and bodies.has(human_body):
		return human_body
	return bodies[_body_rng.randi_range(0, bodies.size() - 1)]

func _add_player(character_id: String, human: bool, position: Vector2, realm_index: int, body_type := "") -> Node:
	var player := PLAYER_FACTORY.create(character_id, body_type)
	add_child(player)
	player.global_position = position
	player.setup(characters[character_id], players.size() + 1, human)
	layout.assign_combatant(player, realm_index)
	player.respawned.connect(_on_combatant_respawned)
	player.defeated.connect(_on_player_defeated)
	player.ultimate_cast.connect(_on_ultimate_cast)
	player.ultimate_hit.connect(_on_ultimate_hit)
	director.register_combatant(player)
	hazards.register_combatant(player)
	# Practice has no soul thresholds: cards are taken from its own list (C).
	if not is_instance_valid(practice_session):
		soul_growth.register_player(player)
	players.append(player)
	_counts_dirty = true
	_apply_combatant_rules(player)
	_update_actor_view(player)
	return player

## Ultimates on screen (or P1's anywhere) get the face cut-in, a flash and a shake.
func _on_ultimate_cast(player: Node) -> void:
	if not is_instance_valid(player) or not (player.is_human or player.realm_index == current_map_index):
		return
	hud.show_ultimate_cutin(player)
	_on_shake_requested(player.realm_index, ULTIMATE_CAST_SHAKE, 0.25)

func _on_ultimate_hit(player: Node, _hit_position: Vector2) -> void:
	if is_instance_valid(player):
		_on_shake_requested(player.realm_index, ULTIMATE_HIT_SHAKE, 0.12)

func _get_human_player() -> Node:
	if players.is_empty():
		return null
	var human: Node = players[0]
	if is_instance_valid(human) and human.is_human:
		return human
	return null

func _get_all_combatants() -> Array[Node]:
	# Shared in seat order. Consumers must not change this list.
	if not is_instance_valid(dummy):
		return players
	var combatants := players.duplicate()
	combatants.append(dummy)
	return combatants

## The spawner keeps live monsters in scene order, including replacements and
## elites. Story and practice create their own enemies outside that spawner.
func get_ai_monsters_for_realm(realm_index: int) -> Array:
	if not realm_monster_spawner.population_started:
		return get_tree().get_nodes_in_group(&"realm_monsters")
	return realm_monster_spawner.monsters_by_realm.get(realm_index, [])

func _sync_combatant_visibility() -> void:
	_counts_dirty = true
	for combatant in _get_all_combatants():
		if is_instance_valid(combatant):
			combatant.set_realm_active(director.is_playable(combatant.realm_index))
			_update_actor_view(combatant)

func _count_alive_by_realm() -> Dictionary:
	var counts := {}
	for combatant in director.get_alive_combatants():
		counts[combatant.realm_index] = int(counts.get(combatant.realm_index, 0)) + 1
	return counts

# --- Soul cards ---

func _handle_card_input() -> void:
	var human := _get_human_player()
	if not _is_alive(human):
		return
	for index in 3:
		if Input.is_action_just_pressed(CHOOSE_ACTIONS[index]):
			soul_growth.choose(human, index)

func _on_soul_offer_closed(player: Node, card: Dictionary, auto_picked: bool) -> void:
	if player == _get_human_player():
		hud.hide_card_offer()
		_show_message(tr("Soul card: %s%s.") % [tr(str(card.title)), tr(" (auto-picked)") if auto_picked else ""])

# --- Portals ---

func _get_portals_for_realm(realm_index: int) -> Array[Dictionary]:
	if not _portal_cache.has(realm_index):
		_portal_cache[realm_index] = layout.get_portals(realm_index, Callable(director, "get_state"))
	return _portal_cache[realm_index]

func _handle_portal_input() -> void:
	if not Input.is_action_just_pressed(PORTAL_USE_ACTION):
		return
	var human := _get_human_player()
	if not _is_alive(human) or not human.is_on_floor() or not human.can_use_portal():
		return
	for portal in _get_portals_for_realm(human.realm_index):
		var rect: Rect2 = portal.rect
		if rect.has_point(human.global_position):
			if is_instance_valid(story_session) and story_session.use_portal(portal):
				return
			_move_through_portal(human, portal)
			_set_map(portal.destination)
			_show_message(tr("%s entered %s.") % [tr(str(human.display_name)), tr(str(layout.get_realm(portal.destination).name))])
			return

func _move_through_portal(combatant: Node, portal: Dictionary) -> void:
	var destination: int = portal.destination
	AUDIO.sound(combatant, "portal")
	layout.assign_combatant(combatant, destination)
	combatant.transit_to_map(portal.entry_position, layout.get_spawn_points(destination))
	_sync_combatant_visibility()

func get_ai_navigation_points_for_realm(realm_index: int) -> Array[Vector2]:
	return layout.get_navigation_points(realm_index)

func get_ai_platform_rects_for_realm(realm_index: int) -> Array[Rect2]:
	return layout.get_platform_rects(realm_index)

func get_ai_portals_for_realm(realm_index: int) -> Array:
	if realm_index < 0 or realm_index >= layout.realm_count():
		return []
	return _get_portals_for_realm(realm_index)

func move_ai_through_portal(ai_player: Node, portal: Dictionary) -> void:
	if not _is_alive(ai_player) or not ai_player.can_use_portal() or not director.is_playable(portal.destination):
		return
	# The bot may still be walking to an edge portal when the center opens.
	if not _get_portals_for_realm(ai_player.realm_index).has(portal):
		return
	_move_through_portal(ai_player, portal)

func get_ai_hazard(realm_index: int) -> Dictionary:
	return hazards.get_threat(realm_index) if is_instance_valid(hazards) else {}

func get_realm_state(realm_index: int) -> String:
	return director.get_state(realm_index)

## Bots outside the camera's realm also decide whether to hop realms, every 0.25 s.
func _update_offscreen_ai_realm_movement() -> void:
	offscreen_ai_realm_step_timer = maxf(offscreen_ai_realm_step_timer - get_process_delta_time(), 0.0)
	if offscreen_ai_realm_step_timer > 0.0:
		return
	offscreen_ai_realm_step_timer = OFFSCREEN_AI_REALM_STEP_TIME
	var combatants := _get_all_combatants()
	for combatant in combatants:
		if not _can_update_offscreen_ai(combatant):
			continue
		var portals := _get_portals_for_realm(combatant.realm_index)
		var ai_controller = combatant.get("ai_controller")
		# The step interval, not the frame delta: the AI's think timers count real seconds.
		var portal: Dictionary = ai_controller.update_offscreen_realm(combatant, OFFSCREEN_AI_REALM_STEP_TIME, combatants, portals, director.get_state(combatant.realm_index), Callable(director, "get_state"), Callable(layout, "grid_distance"))
		if not portal.is_empty():
			_move_through_portal(combatant, portal)

func _can_update_offscreen_ai(combatant: Node) -> bool:
	if not _is_alive(combatant) or combatant.is_human or combatant.is_dummy:
		return false
	if combatant.realm_index == current_map_index or not combatant.can_use_portal():
		return false
	return director.is_playable(combatant.realm_index) and combatant.get("ai_controller") != null

# --- HUD, debug and practice ---

## Fighters in the shown realm outside the camera view, as arrows on the screen edge.
func _offscreen_markers() -> Array:
	var result: Array = []
	var view_size := get_viewport().get_visible_rect().size
	var centre := view_size * 0.5
	var inner := centre - Vector2(OFFSCREEN_MARKER_INSET, OFFSCREEN_MARKER_INSET)
	var focus := _get_focus_player()
	for player in players:
		if player == focus or not _is_in_view(player):
			continue
		var screen: Vector2 = (player as CanvasItem).get_global_transform_with_canvas() * Vector2(0, -32)
		if Rect2(Vector2.ZERO, view_size).has_point(screen):
			continue
		var direction := (screen - centre).normalized()
		var reach := minf(inner.x / maxf(absf(direction.x), 0.001), inner.y / maxf(absf(direction.y), 0.001))
		result.append({"position": centre + direction * reach, "angle": direction.angle(), "color": player.body_color, "face": _face(player)})
	return result

func _face(player: Node) -> Texture2D:
	var key := "%s|%s|%s" % [ART_SETTINGS.style, player.character_id, player.body_type]
	var kept: Array = _faces.get(key, [])
	if kept.is_empty() or _face_source(kept[0]) != kept[1]:
		var face: Texture2D = ART_SETTINGS.character_portrait(player.character_id, player.body_type)
		kept = [face, _face_source(face)]
		_faces[key] = kept
	return kept[0]

## The file a face shows: its own path, or for the idle-frame fallback (an AtlasTexture made while
## the game runs, with no path of its own) its sheet's.
static func _face_source(face: Texture2D) -> String:
	if face is AtlasTexture:
		var sheet: Texture2D = (face as AtlasTexture).atlas
		return sheet.resource_path if sheet != null else ""
	return face.resource_path if face != null else ""

func _update_hud() -> void:
	hud.set_offscreen_markers(_offscreen_markers() if match_started and not match_over else [])
	bot_panel_timer -= get_process_delta_time()
	if bot_panel_timer <= 0.0:
		bot_panel_timer = BOT_PANEL_REFRESH
		# A hidden panel (F4, menus, results) drops its rows unread, so they are not built.
		if hud.bot_panel.visible:
			hud.update_bot_panel(_bot_panel_rows())
	var phase := director.get_phase_name()
	var speed := GAME_SPEED.percent()
	if phase != _last_phase or speed != _last_speed:
		_last_phase = phase
		_last_speed = speed
		_phase_text = tr(phase)
		if speed != 100:
			_phase_text += tr("   %d%% speed") % speed
	hud.set_clock(_phase_text, director.match_elapsed, director.get_next_event_label(), director.get_next_event_in())
	if _counts_dirty:
		_counts_dirty = false
		_alive_counts = _count_alive_by_realm()
		_alive_total = 0
		for count: int in _alive_counts.values():
			_alive_total += count
		hud.update_minimap_labels(director, _alive_counts)
	var focus := _get_focus_player()
	hud.set_status(_alive_total, players.size(), focus)
	hud.update_skill_bar(focus, get_process_delta_time())
	var seconds_left: int = director.get_warning_seconds_left()
	if seconds_left != _last_warning_sec:
		_last_warning_sec = seconds_left
		if not world.countdown_displays.is_empty():
			var countdown := tr("%ds") % seconds_left
			for display in world.countdown_displays:
				display.label.text = countdown
	var changed := current_map_index != _last_realm_index or hazards.enabled != _last_hazards_enabled
	if changed:
		_last_realm_index = current_map_index
		_last_hazards_enabled = hazards.enabled
		var realm := layout.get_realm(current_map_index)
		var hazard_text := hazards.get_hazard_text(current_map_index) if hazards.enabled else ""
		hud.set_realm_title(tr(str(realm.name)), realm.accent, hazard_text)
	var hazard_phase := hazards.get_phase(current_map_index)
	if changed or hazard_phase != _last_hazard_phase:
		_last_hazard_phase = hazard_phase
		_hazard_warning = hazards.get_warning_text(current_map_index)
	hud.tick_info(get_process_delta_time())
	hud.set_warning_banner(seconds_left if director.is_warning(current_map_index) and not match_over else -1, _hazard_warning if not match_over else "")
	var human := _get_human_player()
	var offer: Dictionary = soul_growth.get_offer(human) if is_instance_valid(human) else {}
	if is_instance_valid(practice_session):
		# The card panel is practice's own there (its card list), and so are two lines of text.
		practice_session.update_hud()
		practice_session.show_pad_help()
	elif not offer.is_empty() and not match_over:
		hud.show_card_offer(offer.cards, offer.time_left, float(offer.get("time_total", 0.0)))
	else:
		# An offer can also end without offer_closed (SoulGrowth drops it when P1 is eliminated).
		hud.hide_card_offer()
	if is_instance_valid(story_session):
		story_session.update_hud()
	if hud.debug_label.visible:
		_update_debug_text()
	# After everything the HUD wrote this frame: the names of the device in use (PadGlyphs).
	if PAD_GLYPHS.pad_in_use:
		PAD_GLYPHS.apply(hud, true)

## One row per fighter for the live bot panel: who, where, HP, and for bots what they are
## trying to do right now (EnemyAI.debug_snapshot). Fighters outside the shown realm dim.
func _bot_panel_rows() -> Array:
	var rows: Array = []
	for player in players:
		if not is_instance_valid(player):
			continue
		var title := "%s%s  %s  HP %d/%d" % ["P1 " if player.is_human else "", FIGHTER_NAMES.plain(player), layout.get_realm(player.realm_index).name, roundi(player.hp), roundi(player.max_hp)]
		var lines := ""
		if player.is_defeated:
			lines = "OUT"
		elif player.is_human:
			lines = "you"
		else:
			lines = _bot_plan_text(player)
		rows.append({
			"face": _face(player),
			"color": player.body_color,
			"title": title,
			"lines": lines,
			"dim": player.is_defeated or player.realm_index != current_map_index,
		})
	return rows

func _bot_plan_text(player: Node) -> String:
	var plan: Dictionary = player.ai_controller.debug_snapshot(player)
	var head := str(BOT_STATE_LABELS.get(plan.state, str(plan.state).to_upper()))
	if str(plan.action) != "":
		head += " " + str(plan.action).replace("_", " ")
	# Portal: where to. Fight and chase: whom, and how far (x, y) from the fighter.
	if int(plan.portal_destination) >= 0:
		head += " > %s" % layout.get_realm(int(plan.portal_destination)).name
	elif str(plan.target) != "" and (plan.state == "engage" or plan.state == "pursue"):
		var gap: Vector2 = plan.gap
		head += " > %s (%d, %d)" % [plan.target, roundi(gap.x), roundi(gap.y)]
	var move := float(plan.move)
	var doing: Array[String] = []
	doing.append("move >" if move > 0.1 else ("move <" if move < -0.1 else "stand"))
	if bool(plan.jump):
		doing.append("jump")
	if str(plan.attack) != "":
		doing.append("attack %s" % BOT_ATTACK_KEYS.get(str(plan.attack), str(plan.attack)))
	if float(plan.stuck) >= 0.5:
		doing.append("STUCK %.1fs" % float(plan.stuck))
	return "%s\n%s  | %s" % [head, " ".join(doing), plan.reason]

func _update_debug_text() -> void:
	var lines: Array[String] = [
		"seed %d  t=%.1f  phase %s" % [match_seed, director.match_elapsed, director.phase],
		"view: %s  monsters here: %d" % [layout.get_realm(current_map_index).name, realm_monster_spawner.get_monster_count(current_map_index)],
		""
	]
	for p in players:
		var status := "OUT" if p.is_defeated else "R%d" % (p.realm_index + 1)
		lines.append("%-6s %-4s HP %3.0f/%3.0f  S%2d  KO%d  ult %2.0f  %s" % [FIGHTER_NAMES.plain(p), status, p.hp, p.max_hp, p.souls, p.score, p.ultimate_cooldown_timer, ",".join(p.upgrades)])
	hud.set_debug_text("\n".join(lines))

func _show_message(text: String) -> void:
	hud.show_message(text)

func _on_player_defeated(player: Node, attacker: Node) -> void:
	_counts_dirty = true
	# Nobody is eliminated in practice; PracticeSession says the fighter stands up again.
	if is_instance_valid(practice_session):
		return
	var cause := tr("the realm")
	if is_instance_valid(attacker):
		var source_name := str(attacker.display_name)
		cause = tr("Elite %s") % tr(source_name.trim_prefix("Elite ")) if source_name.begins_with("Elite ") else FIGHTER_NAMES.shown(attacker)
	_show_message(tr("%s was eliminated by %s. %d left.") % [FIGHTER_NAMES.shown(player), cause, director.get_alive_combatants().size()])

func _on_combatant_respawned(_combatant: Node) -> void:
	_sync_combatant_visibility()

# --- Practice mode: routing only; its rules live in PracticeDirector, its keys in PracticeSession. ---

func _start_practice() -> void:
	AUDIO.sound(self, "match_start")
	AUDIO.music(self, "music_battle")
	session_mode = "practice"
	bots_only = false
	match_started = true
	hud.frontend.selected_id = last_character_id
	GAME_SPEED.apply_to_match()
	hud.hide_overlay()
	realm_monster_spawner.set_physics_process(false)
	soul_crystal_spawner.set_physics_process(false)
	hazards.enabled = false
	practice_session = PRACTICE_SESSION.new()
	practice_session.name = "PracticeSession"
	add_child(practice_session)
	practice_session.start(self, last_character_id)
	get_viewport().set_input_as_handled()

# --- Story mode (D43): mode/screen routing only; stage rules live in StoryDirector. ---

func _start_story() -> void:
	if not STORY_CATALOG.stage(story_stage).ready:
		hud.frontend.show_story_map(story_stage)
		return
	AUDIO.sound(self, "match_start")
	AUDIO.music(self, "music_story")
	session_mode = "story"
	bots_only = false
	match_started = true
	hud.frontend.selected_id = story_hero
	GAME_SPEED.apply_to_match()
	realm_monster_spawner.set_physics_process(false)
	soul_crystal_spawner.set_physics_process(false)
	hazards.enabled = realm_hazards and bool(STORY_CATALOG.stage(story_stage).rules.hazards)
	story_session = STORY_SESSION.new()
	story_session.name = "StorySession"
	add_child(story_session)
	story_session.start(self, STORY_CATALOG.stage(story_stage), story_art_state)
	story_art_state = {}
	get_viewport().set_input_as_handled()

func _on_story_action(action: String) -> void:
	match action:
		"story":
			session_mode = "story"
			_reload_frontend("story_select")
		"story_select": _reload_frontend("story_select")
		"story_new", "story_continue":
			story_hero = hud.frontend.selected_id
			if action == "story_new":
				story_difficulty = hud.frontend.difficulty
				STORY_PROGRESS.new_journey(story_hero, story_difficulty)
			else:
				if STORY_PROGRESS.get_run(story_hero).is_empty():
					return
				story_difficulty = str(STORY_PROGRESS.get_run(story_hero).difficulty)
			story_stage = STORY_PROGRESS.continue_stage(story_hero)
			_reload_frontend("story_map")
		"story_map": _reload_frontend("story_map")
		"story_start":
			story_stage = hud.frontend.map_stage
			if STORY_CATALOG.stage(story_stage).ready and story_stage <= int(STORY_PROGRESS.get_run(story_hero).get("cleared", 0)) + 1:
				_reload_frontend("story_stage")
		"story_begin":
			if is_instance_valid(story_session):
				story_session.begin_dialogue()
		"story_resume":
			if is_instance_valid(story_session):
				story_session.resume_stage()
		"story_retry": _reload_frontend("story_stage")
		"story_next":
			if story_stage == 9:
				_reload_frontend("story_map")
				return
			story_stage = mini(story_stage + 1, 9)
			_reload_frontend("story_stage" if STORY_CATALOG.stage(story_stage).ready else "story_map")
		"story_title":
			session_mode = "battle_royale"
			_reload_frontend("title")
		"story_art":
			ART_SETTINGS.toggle()
			if is_instance_valid(story_session):
				story_art_state = story_session.art_snapshot()
				_reload_frontend("story_stage")
			else:
				story_hero = hud.frontend.selected_id
				if hud.frontend.screen == "story_map":
					story_stage = hud.frontend.map_stage
				story_difficulty = hud.frontend.difficulty if hud.frontend.screen == "story_select" else story_difficulty
				_reload_frontend(hud.frontend.screen)

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(story_session) or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_ESCAPE and story_session.accepts_gameplay():
		story_session.pause_stage()
		get_viewport().set_input_as_handled()
	elif code == KEY_F2:
		_on_story_action("story_art")
		get_viewport().set_input_as_handled()
