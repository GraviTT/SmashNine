extends SceneTree
## PR 07/08. Exercise the shipped spawns, attacks, camera and wave signals.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
const MAIN := preload("res://scripts/Main.gd")
const FACTORY := preload("res://scripts/PlayerFactory.gd")
const REGISTRY := preload("res://characters/CharacterRegistry.gd")
const ART := preload("res://scripts/ArtSettings.gd")
const SEED := 3001

var catcher := CATCHER.new()
var checks := 0
var failures: Array[String] = []
var overlays := 0
var waves := 0

func _initialize() -> void:
	OS.add_logger(catcher)
	FRAME_WATCHDOG.start(self, 60.0, "Phase 1.5 RNG and rendering timed out")
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func _run() -> void:
	await process_frame
	var saved := ART.style
	seed(SEED)
	var reference := _sample()
	for style in [ART.STYLE_ORIGINAL, ART.STYLE_PROTOTYPE]:
		ART.style = style
		await _check_hit(reference)
		await _check_shot(reference)
		await _check_simultaneous_hits()
	ART.style = saved
	await _check_matches()
	await process_frame
	failures.append_array(catcher.take())
	OS.remove_logger(catcher)
	for message in failures:
		print("FAIL ", message)
	print("Phase 1.5 RNG and rendering: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _sample() -> Array[float]:
	return [randf(), randf(), randf()]

func _fighter(arena: Node2D, id: String) -> Node:
	var fighter := FACTORY.create(id)
	arena.add_child(fighter)
	fighter.setup(REGISTRY.get_characters()[id], 1, true)
	fighter.position = Vector2(150, -70)
	return fighter

func _check_hit(reference: Array[float]) -> void:
	var arena := Node2D.new()
	root.add_child(arena)
	var fighter := _fighter(arena, "frey")
	var start: Vector2 = fighter.global_position
	var rest: Vector2 = fighter.character_sprite.position
	seed(SEED)
	for i in 3:
		fighter.on_attack_landed(start + Vector2(50, -32), 8.0, 300.0)
		_check(start.distance_to(fighter.global_position) == 0.0, "Hit moved the collision body")
	_check(_sample() == reference, "Hits consumed match RNG in " + ART.style)
	_check(fighter.character_sprite.position != rest, "No visual hit shake")
	for i in 12:
		await physics_frame
	_check(fighter.character_sprite.position == rest, "Shake accumulated or did not settle")
	arena.queue_free()
	await process_frame

func _check_shot(reference: Array[float]) -> void:
	var arena := Node2D.new()
	root.add_child(arena)
	var fighter := _fighter(arena, "xion")
	await physics_frame
	seed(SEED)
	fighter.basic_attack()
	for i in 8:
		await physics_frame
	_check(fighter.ammo == fighter.magazine_size() - 1, "Xion J did not fire in " + ART.style)
	_check(_sample() == reference, "Xion J consumed match RNG in " + ART.style)
	arena.queue_free()
	await process_frame

## A repeat hit on a fighter and a simultaneous hit on a monster have different
## hitstop. The target order must follow the scene, not cosmetic allocations.
func _check_simultaneous_hits() -> void:
	var arena := Node2D.new()
	root.add_child(arena)
	var caster := _fighter(arena, "luna")
	var first := _fighter(arena, "frey")
	var second := _fighter(arena, "yuki")
	for actor: Node in [caster, first, second]:
		actor.set_physics_process(false)
	first.position.x += 180.0
	second.position.x += 300.0
	caster._spawn_star_beam(Vector2.RIGHT)
	for frame in 8:
		await physics_frame
	var beam: Area2D = caster.heart_laser
	_check(beam._ordered_targets() == [first, second], "Beam ignored scene order in " + ART.style)
	arena.move_child(second, first.get_index())
	_check(beam._ordered_targets() == [second, first], "Beam depended on allocation order")
	# A stunned bot can resume after the target's shorter prototype fade has ended.
	var brain: RefCounted = caster.ai_controller
	brain.state = brain.STATE_ENGAGE
	brain.target = first
	first.hp = 0.0
	first.is_defeated = true
	_check(brain._must_replan(caster), "Defeated target did not trigger a new decision")
	first.free()
	_check(brain._must_replan(caster), "Target fade duration changed the bot's decision")
	arena.queue_free()
	await process_frame

func _check_matches() -> void:
	var opponents := {}
	var first: Array[String] = []
	for s in [3001, 3002, 3003, 3004, 3005, 3001]:
		var game := MAIN.new()
		game.match_seed = s
		root.add_child(game)
		_check(not game.world.visible and not game.hazards.visible, "Title still shows the world")
		game.player_count = 8
		game._start_match("frey")
		game.process_mode = Node.PROCESS_MODE_DISABLED
		var ids: Array[String] = []
		var seats := {}
		for player in game.players:
			ids.append(player.character_id)
			var pair: Array = seats.get_or_add(player.realm_index, [])
			pair.append(player.character_id)
		_check(ids.size() == 8 and ids[0] == "frey" and game.players[0].is_human, "P1 choice lost")
		for id in REGISTRY.get_character_ids():
			_check(ids.slice(0, REGISTRY.ENTRIES.size()).has(id), "Seed %d missed %s before duplicates" % [s, id])
		_check(seats.size() == 4, "Expected four opening realms")
		for pair: Array in seats.values():
			_check(pair.size() == 2 and pair[0] != pair[1], "Seed %d bad pair %s" % [s, pair])
		opponents[seats[game.players[0].realm_index][1]] = true
		if first.is_empty():
			first = ids
			await _check_view_and_wave(game)
		elif s == SEED:
			_check(ids == first, "Same seed did not replay the roster")
		game.queue_free()
		await process_frame
	_check(opponents.size() > 1, "Frey always drew the same opponent")
	print("Frey opening opponents: ", opponents.keys())

func _check_view_and_wave(game: MAIN) -> void:
	var opening := game.current_map_index
	_check(game.world.visible and game.hazards.visible, "Match did not reveal world")
	for index in [opening, game.players[2].realm_index]:
		game._set_map(index)
		var shown := 0
		for realm in game.layout.realm_count():
			shown += int(game.world.get_child(realm).is_visible_in_tree())
		_check(shown == 1 and game.world.get_child(index).visible, "Camera should show one realm")
		for player in game.players:
			_check(player.visible == (player.realm_index == index) and player.is_physics_processing()
				and player.is_realm_active, "Camera changed fighter simulation or left a fighter visible")
		for monster in get_nodes_in_group("realm_monsters"):
			_check(monster.visible == (monster.realm_index == index) and monster.is_physics_processing()
				and monster.is_realm_active, "Camera changed monster simulation or left a monster visible")
	game._set_map(opening)
	game.director.realm_states_updated.connect(func() -> void: waves += 1)
	var dynamic := game.world.get_child(opening).get_node("Dynamic")
	dynamic.child_entered_tree.connect(func(child: Node) -> void:
		if child is Node2D and not child is AnimatedSprite2D:
			overlays += 1)
	game.director.advance(120.0)
	await process_frame
	_check(waves == 1, "Corner warning refreshed more than once")
	_check(game.director.warning_realms.size() == 4 and overlays == 1,
		"One four-realm wave built %d state overlays in the viewed realm" % overlays)
	_check(game.players[0].ai_aggression == game.director.get_bot_aggression(), "Phase rules stale")
	game.director.advance(30.0)
	await process_frame
	_check(waves == 2, "Corner collapse did not refresh exactly once")
	_check(game.director.get_playable_indices().size() == 4 and game.players[0].is_realm_active,
		"Collapse lost a relocated fighter")
	var ring := game.get_ai_portals_for_realm(game.players[0].realm_index)
	_check(ring.size() == 2 and ring.all(func(p: Dictionary) -> bool: return game.director.is_playable(p.destination)),
		"Corner collapse must replace old exits with two playable edge routes")
	game.director.advance(60.0)
	await process_frame
	_check(waves == 3, "Center opening and edge warning should share one refresh")
	_check(game.get_ai_portals_for_realm(game.players[0].realm_index).size() == 1, "Center opening not reflected")
	game.director.advance(30.0)
	await process_frame
	_check(waves == 4 and game.director.get_playable_indices().size() == 1, "Edge collapse did not refresh exactly once")
