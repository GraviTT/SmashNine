extends SceneTree
## Phase 1.5, PR 09–11. Drive wave boundaries explicitly and sample combat on
## physics ticks. A failed engine/script call must fail a standalone run too.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
const MAIN := preload("res://scripts/Main.gd")
const DIRECTOR := preload("res://scripts/match/MatchDirector.gd")
const CARDS := preload("res://scripts/match/SoulCards.gd")
const GROWTH := preload("res://scripts/match/SoulGrowth.gd")
const FACTORY := preload("res://scripts/PlayerFactory.gd")
const REGISTRY := preload("res://characters/CharacterRegistry.gd")
const STAR := preload("res://characters/luna/LunaStar.gd")
const MONSTER := preload("res://scripts/RealmMonster.gd")
const STORY := preload("res://scripts/story/StoryCatalog.gd")
const PROGRESS := preload("res://scripts/story/StoryProgress.gd")
const LANGUAGE := preload("res://scripts/Language.gd")
const AUDIO := preload("res://scripts/audio/AudioManager.gd")
const RING := {1: [3, 4], 3: [1, 6], 4: [1, 6], 6: [3, 4]}

var catcher := CATCHER.new()
var failures: Array[String] = []
var checks := 0
var arena: Node2D

func _initialize() -> void:
	OS.add_logger(catcher)
	FRAME_WATCHDOG.start(self, 90.0, "Phase 1.5 systems polish timed out")
	call_deferred("_run")

func _run() -> void:
	await process_frame
	_collapse_finish()
	await _waves()
	await _fresh()
	await _barrier()
	await _fresh()
	_ringouts()
	_cards()
	await _beam()
	await _aim()
	await _boss()
	arena.queue_free()
	await _frames(3)
	_story_save()
	_limiter()
	await _frames(3)
	failures.append_array(catcher.take())
	OS.remove_logger(catcher)
	for message in failures:
		push_error(message)
	print("Phase 1.5 systems polish: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _match() -> MAIN:
	var game := MAIN.new()
	game.match_seed = 3001
	game.player_count = 2
	game.realm_hazards = false
	root.add_child(game)
	game._start_match("frey")
	game.set_process(false)
	return game

func _collapse_finish() -> void:
	var game := _match()
	var d := game.director
	var loser: Node = game.players[0]
	var winner: Node = game.players[1]
	loser.hp = 20.0
	winner.hp = 25.0
	var phases: Array[String] = []
	d.phase_changed.connect(func(phase: String) -> void: phases.append(phase))
	d.advance(120.0)
	d.advance(30.0)
	d.advance(90.0)
	_check(game.match_over and d.match_over and d.winner == winner and loser.is_defeated and winner.hp == 1.0,
		"Collapse must leave the healthiest fighter standing")
	_check(d.match_elapsed == 150.0 and d.phase == DIRECTOR.PHASE_OVER
		and phases == [DIRECTOR.PHASE_CORNER_WARNING, DIRECTOR.PHASE_OVER], "Finish phase overwritten: %s" % [phases])
	for spawner: Node in [game.realm_monster_spawner, game.soul_crystal_spawner]:
		_check(not spawner.is_physics_processing() and not spawner.is_processing(), "%s still ticking behind results" % spawner.name)
	game.queue_free()

func _waves() -> void:
	await _frames(2)
	var game := _match()
	var d := game.director
	var crystals: Node = game.soul_crystal_spawner
	d.advance(119.0)
	var original: Node = crystals.get_crystal(1)
	var original_id := original.get_instance_id()
	var hero: Node = game.players[0]
	game.layout.assign_combatant(hero, 1)
	for i in original.HITS_TO_BREAK:
		original.apply_hit(hero, 10.0, 0.0, Vector2.RIGHT)
	_check(crystals.get_crystal(1) == null, "Midgard crystal did not break at 119")
	for delta: float in [1.0, 23.99, 0.01]:
		d.advance(delta)
		crystals._physics_process(delta)
		var current: Node = crystals.get_crystal(1)
		if d.match_elapsed < 144.0:
			_check(current == null, "Crystal returned early at %.2f" % d.match_elapsed)
		else:
			_check(current != null and current.get_instance_id() != original_id, "No replacement at 144")
	game._set_map(1)
	d.advance(149.0 - d.match_elapsed)
	_check(_exit_count(game) == 16, "149 s must have 16 directional exits")
	d.advance(1.0)
	var old_route: Dictionary = {}
	for source: int in RING:
		var routes := game.get_ai_portals_for_realm(source)
		var destinations: Array[int] = []
		var dynamic := game.world.get_child(source).get_node("Dynamic")
		var labels := dynamic.get_children().filter(func(n: Node) -> bool: return n.is_in_group("portal_labels"))
		_check(labels.size() == 2, "Missing temporary labels in %d" % source)
		for route: Dictionary in routes:
			var dest: int = route.destination
			destinations.append(dest)
			var stand: Vector2 = route.layout.support
			_check(_supported(game, source, stand) and route.rect.has_point(stand), "Unsupported exit in %d" % source)
			var reverse := game.get_ai_portals_for_realm(dest).filter(func(p: Dictionary) -> bool: return p.destination == source)
			_check(reverse.size() == 1 and route.entry_position == reverse[0].layout.support + Vector2.UP * 24,
				"Arrival must be above the return portal %d -> %d" % [source, dest])
			if source == 1 and dest == 3:
				old_route = route
		destinations.sort()
		_check(destinations == RING[source], "Wrong ring neighbours for %d: %s" % [source, destinations])
	if not old_route.is_empty():
		await _transit(game, old_route)
	for second in range(150, 210):
		d.advance(second - d.match_elapsed)
		_check(_exit_count(game) == 8, "Disconnected edge ring at %d" % second)
	d.advance(1.0)
	_check(_exit_count(game) == 8 and game.get_ai_portals_for_realm(8).size() == 4, "Center must have four exits at 210")
	for edge: int in RING:
		var exits := game.get_ai_portals_for_realm(edge)
		_check(exits.size() == 1 and exits[0].destination == 8, "Ring still open in %d at 210" % edge)
	if not old_route.is_empty():
		game.move_ai_through_portal(game.players[1], old_route)
		_check(game.players[1].realm_index == 1, "Bot reused an expired ring portal")
	game.queue_free()

func _exit_count(game: MAIN) -> int:
	var total := 0
	for i in game.director.get_playable_indices():
		var exits := game.get_ai_portals_for_realm(i)
		if exits.is_empty():
			return -1
		total += exits.size()
	return total

func _supported(game: MAIN, realm: int, stand: Vector2) -> bool:
	for rect in game.layout.get_platform_rects(realm):
		if is_equal_approx(stand.y, rect.position.y) and stand.x > rect.position.x and stand.x < rect.end.x:
			return true
	return false

func _transit(game: MAIN, route: Dictionary) -> void:
	# Use the game's actual platforms. Keep the bot stationary until its portal command.
	for monster in get_nodes_in_group("realm_monsters"):
		monster.set_physics_process(false)
	var hero: Node = game.players[0]
	var bot: Node = game.players[1]
	var back: Dictionary = game.get_ai_portals_for_realm(3).filter(func(p: Dictionary) -> bool: return p.destination == 1)[0]
	game.layout.assign_combatant(bot, 3)
	bot.is_dummy = true
	hero.global_position = route.layout.support + Vector2.UP
	bot.global_position = back.layout.support + Vector2.UP
	await _frames(6)
	_check(hero.is_on_floor() and bot.is_on_floor(), "Ring endpoints must be standable")
	# Q is consumed in Main._process, after the input edge reaches the idle frame.
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.physical_keycode = KEY_Q
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	_check(Input.is_action_just_pressed("use_portal") and route.rect.has_point(hero.global_position),
		"Expected a Q press at the Midgard anchor")
	game._handle_portal_input()
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	_check(hero.realm_index == 3 and hero.global_position == route.entry_position,
		"Human Q to Alfheim reached %d at %s, expected %s" % [hero.realm_index, hero.global_position, route.entry_position])
	bot.ai_controller.portal_target = back
	_check(bot.ai_controller._try_use_portal(bot), "Bot could not reach the reverse portal")
	_check(bot.realm_index == 1 and bot.global_position == back.entry_position,
		"Bot to Midgard reached %d at %s, expected %s" % [bot.realm_index, bot.global_position, back.entry_position])
	await _frames(18)
	_check(hero.is_on_floor() and bot.is_on_floor() and hero.respawn_count + bot.respawn_count == 0, "Unsafe arrival")
	bot.is_dummy = false

func _fresh() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
	await _frames(2)
	arena = Node2D.new()
	root.add_child(arena)
	var floor_body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4500, 40)
	shape.shape = rect
	floor_body.position.y = 20
	floor_body.add_child(shape)
	arena.add_child(floor_body)

func _fighter(id: String, x: float) -> Node:
	var fighter: Node = FACTORY.create(id)
	fighter.position = Vector2(x, -1)
	arena.add_child(fighter)
	fighter.setup(REGISTRY.get_characters()[id], fighter.get_index(), true)
	fighter.ringout_y = 100000.0
	return fighter

func _barrier() -> void:
	var attacker := _fighter("frey", -350.0)
	var luna := _fighter("luna", 0.0)
	luna.hp = 18.0
	luna._raise_barrier()
	var shield_hp: float = luna.barrier.hp
	luna.apply_hit(attacker, 2.0, 300.0, Vector2.RIGHT)
	luna.apply_forced_launch_hit(attacker, 2.0, Vector2.UP, 0.2, 300.0, Vector2.UP)
	_check(luna.hp == 18.0 and luna.barrier.hp < shield_hp and luna.last_attacker == null and luna.last_attacker_timer == 0.0,
		"A shield-only hit or forced launch claimed credit")
	await _frames(120)
	luna._ringout()
	_check(luna.is_defeated and attacker.score == 0 and attacker.souls == 0 and attacker.damage_dealt == 0.0,
		"Blocked attack paid for a fall two seconds later")
	var prior := _fighter("rio", 500.0)
	var other := _fighter("luna", 900.0)
	other.apply_hit(prior, 5.0, 0.0, Vector2.LEFT)
	other._update_match_timers(3.0)
	other._raise_barrier()
	other.apply_hit(attacker, 2.0, 0.0, Vector2.RIGHT)
	_check(other.last_attacker == prior and other.last_attacker_timer == 5.0, "Barrier stole or renewed earlier credit")

func _ringouts() -> void:
	for loss: int in [20, 25, 30, 40]:
		var attacker := _fighter("frey", -300)
		var victim := _fighter("yuki", 0)
		victim.apply_hit(attacker, 5.0, 0.0, Vector2.RIGHT, victim.DAMAGE_FIXED)
		victim.ringout_damage = float(loss)
		var hp: float = victim.hp
		victim._ringout()
		_check(victim.hp == hp - loss and attacker.damage_dealt == 5.0 + loss and attacker.souls == 1 + loss / 5
			and attacker.score == 0, "Missing nonfatal ring-out credit for %d HP" % loss)
	var source := _fighter("frey", -600)
	var target := _fighter("rio", 300)
	target.apply_upgrade(CARDS.find("last_stand"))
	target.ringout_damage = 20.0
	target._remember_attacker(source)
	target._ringout()
	_check(source.damage_dealt == 14.0 and source.souls == 2 and is_equal_approx(source.soul_fraction, 0.8),
		"Last Stand must pay only the reduced loss")
	target.hp = 6.0
	target._remember_attacker(source)
	target._ringout()
	_check(target.is_defeated and source.score == 1 and source.damage_dealt == 20.0 and source.souls == 16
		and is_zero_approx(source.soul_fraction), "Overkill or duplicate KO reward on a fatal ring-out")
	for invalid in ["expired", "self", "dummy"]:
		var victim := _fighter("luna", 600)
		var attacker := _fighter("frey", -800)
		attacker.is_dummy = invalid == "dummy"
		victim.last_attacker = victim if invalid == "self" else attacker
		victim.last_attacker_timer = victim.LAST_ATTACKER_MEMORY
		if invalid == "expired":
			victim._update_match_timers(8.0)
		victim.hp = 10.0
		victim._ringout()
		_check(attacker.damage_dealt == 0.0 and attacker.souls == 0 and attacker.score == 0 and victim.score == 0
			and victim.damage_dealt == 0.0, "Invalid ring-out credit: " + invalid)

func _cards() -> void:
	var rio := _fighter("rio", -900)
	var control := _fighter("frey", -200)
	var anchor := _fighter("frey", 120)
	var sky := CARDS.find("sky_step")
	_check(rio.max_air_jumps == 2 and CARDS.available(rio.upgrades, "rio").has(sky), "Rio lost the first Sky Step")
	rio.apply_upgrade(sky)
	control.apply_upgrade(sky)
	anchor.apply_upgrade(CARDS.find("anchor"))
	_check(rio.max_air_jumps == 3 and not CARDS.available(rio.upgrades, "rio").has(sky)
		and CARDS.available(control.upgrades, "frey").has(sky), "Sky Step ignored base air jumps")
	# Match the repro's two growth picks without giving Rio a wasted second Sky Step.
	rio.apply_upgrade(CARDS.find("swiftness"))
	for p: Node in [control, anchor]:
		p.apply_hit(rio, 10.0, 300.0, Vector2.RIGHT)
	var baseline: float = control.knockback_velocity.length()
	var reduced: float = anchor.knockback_velocity.length()
	_check(is_equal_approx(baseline, 450.53) and is_equal_approx(reduced / baseline, 0.85), "Anchor: %.3f -> %.3f" % [baseline, reduced])
	print("Anchor knockback: %.3f -> %.3f" % [baseline, reduced])
	var growth := GROWTH.new()
	arena.add_child(growth)
	rio.is_human = false
	for p: Node in [rio, control]:
		growth.register_player(p)
		p.add_souls(25)
		_check(growth.get_offer(p).time_left == 8.0, "Both players must have 8 seconds")
	growth._process(7.99)
	_check(growth.active_offers.size() == 2 and not paused and Engine.time_scale == 1.0, "Early or paused offer")
	growth._process(0.02)
	_check(growth.active_offers.is_empty() and rio.soul_picks == 3 and control.soul_picks == 2, "Offer timeout")

func _beam() -> void:
	var losses: Array[float] = []
	for card: String in ["", "sky_step", "power"]:
		await _fresh()
		var luna := _fighter("luna", -400)
		var frey := _fighter("frey", 0)
		if card != "":
			luna.apply_upgrade(CARDS.find(card))
		frey.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
		await _frames(4)
		var hp: float = frey.hp
		luna._spawn_star_beam(Vector2.RIGHT)
		var raw: float = luna.heart_laser.damage_per_tick * luna.attack_power / (100.0 + frey.defense) * frey.incoming_damage_scale
		for tick in 8:
			await physics_frame
			if frey.hp < hp:
				break
		var loss: float = hp - frey.hp
		losses.append(loss)
		_check(luna.move_counts.get("beam_ticks", 0) == 1 and raw < 1.0 and is_equal_approx(raw, loss),
			"Beam %s expected %.6f, dealt %.6f" % [card, raw, loss])
	_check(is_equal_approx(losses[2], losses[1] * 1.12), "Power did not scale equal-growth ticks")
	print("Beam HP (base, one pick, Power): ", losses)

func _aim() -> void:
	await _fresh()
	var luna := _fighter("luna", 0)
	var target := _fighter("frey", 95)
	target.position.y = 145.0
	target.set_physics_process(false)
	await _frames(5)
	luna.is_human = false
	luna.is_dummy = true # Only the explicit AI intent below drives this bot.
	var ai: RefCounted = luna.ai_controller
	ai.aim_direction = Vector2(-0.3, 0.9)
	luna._get_attack_direction()
	_check(luna.facing == -1, "Left diagonal aim")
	ai.aim_direction = Vector2(0.04, 1.0)
	luna._get_attack_direction()
	_check(luna.facing == -1, "Near-vertical aim turned the bot")
	ai.target = target
	var aim: Vector2 = ai._attack_aim(luna, "basic")
	ai._apply_intent(luna, {"attack": "basic", "aim": aim})
	_check(luna.is_on_floor() and aim.x > 0.2 and aim.y > 0.45 and luna.facing == 1, "Down-J lost horizontal facing")
	await _frames(8)
	var star: Node2D
	for child in arena.get_children():
		if child.get_script() == STAR:
			star = child
	_check(is_instance_valid(star), "Down-J did not fire a star")
	if is_instance_valid(star):
		var start := star.global_position
		var velocity: Vector2 = star.direction * star.speed
		await _frames(6)
		_check(velocity.x > 0.0 and star.global_position.x > start.x, "Bot's star stood still")

func _boss() -> void:
	await _fresh()
	var stage := STORY.stage(7)
	var spec: Dictionary = stage.waves[0][0]
	var nova := _fighter("nova", 0)
	nova.realm_index = stage.realm
	var boss := MONSTER.new()
	var normal := MONSTER.new()
	for monster: MONSTER in [boss, normal]:
		monster.setup("mossling", stage.realm, Vector2(200 if monster == boss else -200, -1), spec.skin)
		if monster == boss:
			monster.make_boss()
			monster.hostile = spec.hostile
		arena.add_child(monster)
		monster.set_realm_active(true)
	await _frames(6)
	nova.skill_two()
	await _frames(40)
	_check(spec.kind == "boss" and is_instance_valid(nova.field) and nova.field.contains(boss.global_position)
		and normal.is_floating(), "Field must cover the stage 7 boss and lift an ordinary monster")
	_check(boss.is_boss and not boss.is_floating() and boss.gravity_float_timer == 0.0, "Nova disabled the boss")

func _story_save() -> void:
	MAIN.next_screen = "story_stage"
	MAIN.story_stage = 1
	var game := MAIN.new()
	root.add_child(game)
	var error := PROGRESS.save("user://missing-%d/progress.cfg" % OS.get_process_id())
	_check(error != OK and PROGRESS.last_save_error == error, "Save error was swallowed")
	LANGUAGE.set_locale("ko")
	game.story_session.finish(false)
	var menu: Node = game.hud.frontend
	var warning := menu.content.get_node_or_null("SaveWarning") as Label
	_check(menu.screen == "story_result" and is_instance_valid(warning) and warning.is_visible_in_tree()
		and warning.text.contains("저장"), "Korean save warning missing from the results")
	_check(game.story_last_result.save_error == error, "Result lost the save error")
	LANGUAGE.set_locale("en")
	menu.show_story_ending()
	warning = menu.content.get_node_or_null("SaveWarning") as Label
	_check(is_instance_valid(warning) and warning.text.contains("saved"), "Save failure hidden by ending")
	menu.show_story_select()
	var subtitle := menu.content.get_child(1) as Label
	_check(subtitle.text.contains("saved") and subtitle.get_line_count() == 1, "Difficulty save warning did not fit")
	menu.show_story_map()
	_check(menu.content.has_node("SaveWarning"), "New journey save failure hidden by map")
	_check(PROGRESS.new_journey("frey", "normal") == OK and PROGRESS.last_save_error == OK, "Save status failed to recover")
	menu.show_story_map()
	_check(not menu.content.has_node("SaveWarning"), "Stale warning after save succeeded")
	game.queue_free()

func _limiter() -> void:
	var manager := AUDIO.install(root)
	var master := AudioServer.get_bus_index("Master")
	var before := AudioServer.get_bus_effect_count(master)
	manager._ensure_master_limiter()
	_check(before == AudioServer.get_bus_effect_count(master), "Master limiter missing at startup or installed twice")
	var count := 0
	for i in AudioServer.get_bus_effect_count(master):
		var effect := AudioServer.get_bus_effect(master, i)
		if effect is AudioEffectLimiter:
			count += 1
			_check(AudioServer.is_bus_effect_enabled(master, i) and effect.ceiling_db == -0.5
				and effect.threshold_db == -1.5, "Master limiter disabled or incorrectly configured")
	_check(count == 1, "Expected one Master limiter, found %d" % count)
