extends SceneTree
## Phase 1.5, PR 01–03. Exercise the real input and transfer paths. Read timers on
## the transfer itself, before a physics step can run them down or finish a reload.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
const MAIN := preload("res://scripts/Main.gd")
const FACTORY := preload("res://scripts/PlayerFactory.gd")
const REGISTRY := preload("res://characters/CharacterRegistry.gd")
const CARDS := preload("res://scripts/match/SoulCards.gd")
const DIRECTOR := preload("res://scripts/match/MatchDirector.gd")

var catcher := CATCHER.new()
var failures: Array[String] = []
var checks := 0
var game: MAIN
var arena: Node2D
var portal: Dictionary
var stand: Vector2

func _initialize() -> void:
	OS.add_logger(catcher)
	FRAME_WATCHDOG.start(self, 90.0, "Phase 1.5 state integrity timed out")
	call_deferred("_run")

func _run() -> void:
	await process_frame
	await _public_matches()
	await _fresh()
	_dummy_rewards()
	await _fresh()
	await _sphere_and_collapse()
	await _fresh()
	_bot_portals()
	_resources()
	for mode in ["K", "I", "expiry", "owner"]:
		await _fresh()
		await _swords(mode)
	await _fresh()
	await _pulls_and_grabs()
	await _fresh()
	await _pins()
	arena.queue_free()
	game.queue_free()
	await _frames(3)
	failures.append_array(catcher.take())
	OS.remove_logger(catcher)
	for message in failures:
		push_error(message)
	print("Phase 1.5 state integrity: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _press_h() -> void:
	_key(KEY_H, true)
	await process_frame
	await process_frame
	_key(KEY_H, false)
	await process_frame

func _public_matches() -> void:
	MAIN.next_screen = "story_stage"
	var story := MAIN.new()
	story.match_seed = 3001
	root.add_child(story)
	story.story_session.begin_dialogue()
	story.story_session._on_dialogue_finished()
	_check(story.story_session.accepts_gameplay(), "Story must be in combat")
	await _press_h()
	_check(not is_instance_valid(story.dummy), "H spawned a dummy in Story")
	story.queue_free()
	await _frames(3)

	game = MAIN.new()
	game.match_seed = 3001
	game.player_count = 2
	root.add_child(game)
	game._start_match("xion")
	_check(game.practice_session == null and game.story_session == null, "Expected a normal match")
	await _press_h()
	_check(not is_instance_valid(game.dummy), "H spawned a dummy in Battle Royale")
	# Keep Main's real portals and input handler. Isolate each fight from bots and monsters.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for player in game.players:
		player.queue_free()
	game.players.clear()
	game.director.combatants.clear()
	for monster in get_nodes_in_group("realm_monsters"):
		monster.queue_free()
	for route in game._get_portals_for_realm(0):
		if route.destination == 1:
			portal = route
	stand = portal.layout.support
	Engine.time_scale = 1.0

func _fresh() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
	await _frames(2)
	arena = Node2D.new()
	root.add_child(arena)
	for point: Vector2 in [stand, portal.entry_position + Vector2(0, 24)]:
		var floor_body := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(1300, 40)
		shape.shape = rect
		floor_body.add_child(shape)
		floor_body.position = point + Vector2(0, 20)
		arena.add_child(floor_body)

func _fighter(id: String, offset := 0.0) -> Node:
	var fighter: Node = FACTORY.create(id)
	fighter.position = stand + Vector2(offset, -1)
	arena.add_child(fighter)
	fighter.setup(REGISTRY.get_characters()[id], arena.get_child_count(), true)
	game.layout.assign_combatant(fighter, 0)
	return fighter

func _dummy_rewards() -> void:
	var attacker := _fighter("frey")
	attacker.apply_upgrade(CARDS.find("soul_drain"))
	attacker.hp -= 40.0
	var hp: float = attacker.hp
	for mode in ["hit", "launch", "ringout"]:
		var dummy: Node = FACTORY.create()
		arena.add_child(dummy)
		dummy.setup_dummy(99)
		dummy.global_position = stand + Vector2.RIGHT * 90
		dummy.apply_hit(attacker, 40.0, 0.0, Vector2.RIGHT)
		_check(dummy.hp < dummy.max_hp and attacker.damage_dealt == 0 and attacker.souls == 0, "Dummy hit credit: " + mode)
		dummy.hp = 1.0
		match mode:
			"hit": dummy.apply_hit(attacker, 10.0, 0.0, Vector2.RIGHT)
			"launch": dummy.apply_forced_launch_hit(attacker, 10.0, Vector2.UP, 0.3, 100.0, Vector2.UP)
			"ringout": dummy._ringout()
		_check(dummy.is_defeated and attacker.score == 0 and attacker.hp == hp, "Dummy KO or Soul Drain: " + mode)
		_check(attacker.damage_dealt == 0 and attacker.souls == 0 and attacker.soul_fraction == 0, "Dummy damage or souls: " + mode)

func _sphere_and_collapse() -> void:
	var victim := _fighter("xion")
	var nova := _fighter("nova", -98)
	game.players.assign([victim])
	game._set_map(0)
	await _frames(5)
	nova.ultimate()
	await _frames(2)
	# Freeze this exact frame of contact while the Q event reaches the idle input handler.
	nova.set_physics_process(false)
	victim.set_physics_process(false)
	_key(KEY_Q, true)
	await process_frame
	_check(Input.is_action_just_pressed("use_portal") and victim.is_on_floor() and portal.rect.has_point(victim.global_position) and nova.sphere_caught.has(victim), "Q setup must be grounded, in the portal and caught")
	game._handle_portal_input()
	_key(KEY_Q, false)
	_check(victim.realm_index == 0, "Q escaped Nova's sphere")
	game.players.clear()

	# Only the victim belongs to this collapse wave. Nova keeps spinning in the old realm.
	var director := DIRECTOR.new()
	arena.add_child(director)
	director.setup(game.layout)
	director.register_combatant(victim)
	var hp: float = victim.hp
	victim._use_rounds(victim.magazine_size())
	var reload_time: float = victim.reload_timer
	director.advance(151.0)
	_check(victim.realm_index != 0 and victim.hp == hp - DIRECTOR.COLLAPSE_PENALTY, "Collapse must relocate the held fighter and charge only its penalty")
	_check(victim.ammo == 0 and victim.reload_timer == reload_time and reload_time > 0.0, "Collapse refilled Xion")
	_check(not nova.sphere_caught.has(victim) and victim.movement_freeze_timer == 0.0, "Collapse left the sphere attached")
	nova.set_physics_process(true)
	victim.set_physics_process(true)
	await _frames(10)
	_check(victim.respawn_count == 0 and victim.hp == hp - DIRECTOR.COLLAPSE_PENALTY and game.layout.get_bounds(victim.realm_index).has_point(victim.global_position), "The sphere pulled a relocated victim back out of bounds")

	# Reverse the roles. The holder leaves and the victim stays in the original realm.
	var other := _fighter("frey")
	nova._catch_into_sphere()
	_check(nova.sphere_caught.has(other), "Missing second sphere catch")
	game._move_through_portal(nova, portal)
	_check(not nova.sphere_active and other.movement_freeze_timer == 0 and other.hitstun_timer == 0, "Moving Nova did not free the victim")

func _bot_portals() -> void:
	var bot := _fighter("yuki")
	bot.is_human = false
	game._set_map(1)
	_check(game._can_update_offscreen_ai(bot), "Free offscreen bot should be eligible")
	for timer in ["movement_freeze_timer", "pin_hold_timer", "hitstun_timer", "gravity_root_timer"]:
		bot.set(timer, 0.5)
		_check(not game._can_update_offscreen_ai(bot), "Offscreen portal allowed during " + timer)
		game.move_ai_through_portal(bot, portal)
		_check(bot.realm_index == 0, "Bot entered portal during " + timer)
		bot.set(timer, 0.0)
	game.move_ai_through_portal(bot, portal)
	_check(bot.realm_index == 1, "A free bot could not enter")

func _resources() -> void:
	var xion := _fighter("xion")
	xion._use_rounds(xion.magazine_size())
	xion.roll_cooldown_timer = 0.45
	xion.double_cooldown_timer = 3.25
	xion.velocity = Vector2(500, 100)
	xion.knockback_velocity = Vector2.RIGHT * 400.0
	var shot: Node = xion._spawn_projectile(Vector2(12, 12), 5, 0, Vector2.RIGHT, Color.WHITE, 600, 1)
	xion._spawn_attack(Vector2(40, 30), Vector2.ZERO, 4, 0, Vector2.RIGHT, Color.WHITE, 0.5)
	var swing: Node = xion.last_attack
	game._move_through_portal(xion, portal)
	_check(xion.ammo == 0 and xion.reload_timer == xion.RELOAD_TIME and xion.roll_cooldown_timer == 0.45 and xion.double_cooldown_timer == 3.25, "Transit refilled Xion")
	_check(xion.global_position == portal.entry_position and xion.velocity.is_zero_approx() and xion.knockback_velocity.is_zero_approx(), "Transit kept old motion")
	for node: Node in [shot, swing]:
		_check(node.is_queued_for_deletion() and node.process_mode == Node.PROCESS_MODE_DISABLED, "Old attack still live: " + node.get_script().resource_path)
	xion.reset_for_map(xion.global_position, xion.spawn_points)
	_check(xion.ammo == xion.magazine_size() and xion.reload_timer == 0 and xion.roll_cooldown_timer == 0 and xion.double_cooldown_timer == 0, "Full reset must refill Xion")

	var partial := _fighter("xion")
	partial._use_rounds(4)
	partial.shot_timer = 0.25
	partial.since_shot = 1.5
	game._move_through_portal(partial, portal)
	_check(partial.ammo == partial.magazine_size() - 4 and partial.shot_timer == 0.25 and partial.since_shot == 1.5, "Transit changed a partial magazine or its timers")
	partial._respawn()
	_check(partial.ammo == partial.magazine_size() and partial.shot_timer == 0, "Respawn did not refill Xion")

	var nova := _fighter("nova")
	nova._cast_field()
	game._move_through_portal(nova, portal)
	_check(nova.field_cooldown_timer == nova.field_cooldown() and not is_instance_valid(nova.field), "Field must end without a refill")
	var luna := _fighter("luna")
	luna._raise_barrier()
	game._move_through_portal(luna, portal)
	_check(luna.barrier_cooldown_timer == luna.BARRIER_COOLDOWN and not luna._barrier_up(), "Barrier must end without a refill")
	var rio := _fighter("rio")
	rio.counter_cooldown_timer = 1.25
	rio.decoy_cooldown_timer = 2.75
	game._move_through_portal(rio, portal)
	_check(rio.counter_cooldown_timer == 1.25 and rio.decoy_cooldown_timer == 2.75, "Transit refilled Rio")

	var frey := _fighter("frey")
	frey.apply_upgrade(CARDS.find("chaser"))
	var base_speed: float = frey.speed
	frey.wing_uses = 1
	frey.air_jumps_left = 0
	frey.ultimate_cooldown_timer = 15.0
	for mode in ["portal", "respawn", "reset"]:
		frey.on_hard_launch(rio)
		_check(is_equal_approx(frey.speed, base_speed * 1.3), "Chaser did not trigger")
		match mode:
			"portal":
				game._move_through_portal(frey, portal)
				_check(frey.wing_uses == 1 and frey.air_jumps_left == 0 and frey.ultimate_cooldown_timer == 15.0, "Transit restored Frey's wing or ultimate")
			"respawn": frey._respawn()
			"reset": frey.reset_for_map(frey.global_position, frey.spawn_points)
		_check(frey.chaser_timer == 0 and is_equal_approx(frey.speed, base_speed), "Stale Chaser speed on " + mode)
	_check(frey.wing_uses == 0 and frey.air_jumps_left == frey.max_air_jumps, "Full reset must restore wings")

func _swords(mode: String) -> void:
	var rio := _fighter("rio", -160)
	var victim := _fighter("frey")
	await _frames(4)
	if mode == "K":
		rio.skill_one()
	else:
		rio.ultimate()
	await _frames(36)
	var swords: Array = [rio.thrown_sword] if mode == "K" else rio.flurry_swords.duplicate()
	_check(swords.size() == (1 if mode == "K" else 6), "Sword count: " + mode)
	for sword in swords:
		_check(is_instance_valid(sword) and sword.has_target() and sword.stuck_body == victim, "No stuck sword: " + mode)
	game._move_through_portal(rio if mode == "owner" else victim, portal)
	for sword in swords:
		_check(not is_instance_valid(sword) or (sword.gone and not sword.has_target()), "Sword not detached immediately: " + mode)
	var hp: float = victim.hp
	var start: Vector2 = rio.global_position
	if mode == "K":
		rio.skill_one()
	elif mode != "expiry":
		rio.ultimate()
	_check(rio.global_position.is_equal_approx(start), "Remote blink on " + mode)
	await _frames(200 if mode == "expiry" else 20)
	_check(victim.hp == hp and rio.respawn_count == 0 and victim.respawn_count == 0, "Remote hit or ring-out: " + mode)

func _pulls_and_grabs() -> void:
	var victim := _fighter("yuki")
	var nova := _fighter("nova", -180)
	var frey := _fighter("frey", 150)
	await _frames(4)
	nova.on_beam_hit(victim, Vector2.RIGHT)
	nova.orb_burst_at(victim.global_position + nova.GAME_SCALE.BODY_CENTRE)
	frey.ultimate()
	frey._pull_caught()
	_check(nova.beam_target == victim and nova.orb_pull_targets.has(victim) and frey.ultimate_caught.has(victim), "Missing beam, orb or light pull")
	game._move_through_portal(victim, portal)
	nova._update_beam_pull(1.0)
	nova._update_orb_pull(1.0)
	frey._pull_caught()
	_check(victim.knockback_velocity.is_zero_approx() and victim.gravity_stage == 0 and victim.hitstun_timer == 0, "A departed target was dragged or stacked")
	_check(not frey.ultimate_caught.has(victim) and not nova.orb_pull_targets.has(victim) and nova.beam_target == null, "A pull retained the departed target")

	await _fresh()
	victim = _fighter("yuki")
	var luna := _fighter("luna", -100)
	luna._grab(victim)
	_check(luna.grabbed == victim, "Missing Luna grab")
	game._move_through_portal(victim, portal)
	var hp: float = victim.hp
	luna._update_grab(1.0)
	_check(luna.grabbed == null and victim.hp == hp and victim.movement_freeze_timer == 0, "Luna threw a departed target")
	await _fresh()
	victim = _fighter("yuki")
	luna = _fighter("luna", -100)
	luna.on_cyclone_hit(victim, Vector2.RIGHT)
	_check(victim.hitstun_timer > 0.0, "Missing cyclone stun")
	hp = victim.hp
	game._move_through_portal(luna, portal)
	# A return to the same realm during the stun must not revive the old launch.
	game.layout.assign_combatant(luna, 0)
	luna.transit_to_map(stand + Vector2.LEFT * 100, game.layout.get_spawn_points(0))
	await _frames(135)
	_check(victim.hp == hp, "Cyclone launched a foe after Luna left and came back")

func _pins() -> void:
	var xion := _fighter("xion")
	var victim := _fighter("frey", 30)
	xion.skill_three()
	var old: Node = xion.double
	await _frames(6)
	_check(old.is_pinning() and victim.is_pinned(), "Missing Xion pin")
	game._move_through_portal(victim, portal)
	_check(not victim.is_pinned() and old.gone and xion.double_cooldown_timer > 0, "Pin did not end at relocation")
	var next := _fighter("xion")
	game._move_through_portal(next, portal)
	next.skill_three()
	await _frames(6)
	_check(victim.is_pinned(), "Second pin did not start")
	victim.release_pin_hold(old)
	old.vanish()
	_check(victim.is_pinned(), "Old double released the newer pin")
	next.reset_for_map(next.global_position, next.spawn_points)
	_check(not victim.is_pinned(), "Resetting the holder left a pin")
