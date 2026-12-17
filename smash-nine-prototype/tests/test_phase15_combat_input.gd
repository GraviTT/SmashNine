extends SceneTree
## Phase 1.5, PR 04–06. Sample on physics ticks so the lock, hit and input
## assertions work even when several ticks run between rendered frames.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
const GAME_SCALE := preload("res://scripts/GameScale.gd")
const FACTORY := preload("res://scripts/PlayerFactory.gd")
const REGISTRY := preload("res://characters/CharacterRegistry.gd")
const ART := preload("res://scripts/ArtSettings.gd")
const CARDS := preload("res://scripts/match/SoulCards.gd")
const MONSTER := preload("res://scripts/RealmMonster.gd")
const ATTACK := preload("res://scripts/Attack.gd")
const WARD := preload("res://characters/yuki/YukiGrandWard.gd")
const TALISMAN := preload("res://characters/yuki/YukiTalisman.gd")

var arena: Node2D
var catcher := CATCHER.new()
var failures: Array[String] = []
var checks := 0
var spawned: Array[Script] = []

func _initialize() -> void:
	OS.add_logger(catcher)
	# The D63 input trials add over 1,200 physics ticks. A headless run can
	# process more than two display frames per physics tick on an idle PC.
	FRAME_WATCHDOG.start(self, 240.0, "Phase 1.5 combat and input timed out")
	call_deferred("_run")

func _run() -> void:
	await process_frame
	await _beam_interrupts()
	await _armor_and_hitstop()
	await _landings()
	await _seals_and_stuns()
	await _keyboard()
	await _ground_up_grace()
	await _tempo_and_travel()
	await _ground_chain_timing()
	await _brave_chain()
	await _rising_chain()
	await _counter_lock()
	await _flurry_windup()
	await _flurry_cuts()
	await _guard_roll()
	await _spot_dodge()
	await _dodge_cleanup()
	await _guard_art()
	await _guard_direction()
	await _hold_guard()
	await _buffer()
	arena.queue_free()
	await _frames(3)
	failures.append_array(catcher.take())
	OS.remove_logger(catcher)
	for problem in failures:
		push_error(problem)
	print("Phase 1.5 combat and input: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _fresh() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
	await _frames(2)
	arena = Node2D.new()
	root.add_child(arena)
	var ground := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4500, 40)
	shape.shape = rect
	ground.position.y = 20
	ground.add_child(shape)
	arena.add_child(ground)
	spawned.clear()
	arena.child_entered_tree.connect(func(node: Node) -> void:
		if node.get_script() in [ATTACK, WARD, TALISMAN]:
			spawned.append(node.get_script()))

func _fighter(id: String, x := 0.0, human := false, y := -1.0) -> Node:
	var p: Node = FACTORY.create(id)
	p.position = Vector2(x, y)
	arena.add_child(p)
	p.setup(REGISTRY.get_characters()[id], p.get_index(), human)
	p.is_dummy = not human
	p.ringout_y = 100000.0
	return p

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _beam_interrupts() -> void:
	for cause in ["pin", "grab", "hit", "transit"]:
		await _fresh()
		var luna := _fighter("luna")
		var foe := _fighter("xion", 500)
		await _frames(5)
		luna.ultimate()
		await _frames(80)
		luna.ultimate()
		await _frames(2)
		_check(luna.transformed and luna.transformation_finishing and luna.transformation_timer == 0.0
			and not is_instance_valid(luna.heart_laser), "Expected beam startup before " + cause)
		match cause:
			"pin":
				_check(luna.apply_pin_hold(foe, 0.4), "Pin must connect")
			"grab":
				_check(luna.apply_grab_hold(foe, luna.position, 0.4), "Grab must connect")
			"hit":
				luna.ultimate_armor_timer = 0.0
				luna.apply_hit(foe, 4.0, 220.0, Vector2.LEFT)
			"transit":
				luna.transit_to_map(Vector2(800, -1), [] as Array[Vector2])
		await _frames(12)
		_check(not luna.transformed and not luna.transformation_finishing and not is_instance_valid(luna.heart_laser)
			and not is_instance_valid(luna.transformation_aura), "Brave form survived " + cause)
		await _frames(30)
		_check(luna._can_start_attack(), "Canceled beam still locks Luna after " + cause)

func _armor_and_hitstop() -> void:
	await _fresh()
	var frey := _fighter("frey", 500, true)
	var luna := _fighter("luna")
	await _frames(5)
	frey.ultimate()
	_check(is_equal_approx(frey.ultimate_armor_timer, 0.6) and is_equal_approx(frey.attack_startup, GAME_SCALE.tempo(0.45)),
		"Descent should telegraph within the original armor window")
	luna._spawn_star_beam(Vector2.RIGHT)
	var peak := 0.0
	for tick in 36:
		await physics_frame
		if tick == 8:
			_check(frey.ultimate_pulling and frey.ultimate_armor_timer > 0.0, "Frey's light should be armored")
		peak = maxf(peak, frey.hitstun_timer)
	_check(frey.hp < frey.max_hp and frey.last_hit_absorbed and peak == 0.0, "Laser should deal damage without stun")
	_check(spawned.count(ATTACK) == 2, "Both shockwaves must spawn under laser fire")

	await _fresh()
	var nova := _fighter("nova")
	frey = _fighter("frey", 240)
	await _frames(5)
	frey.ultimate_armor_timer = 0.6
	nova.on_beam_hit(frey, Vector2.RIGHT)
	await _frames(30)
	_check(frey.hp < frey.max_hp and frey.hitstun_timer == 0.0 and nova.beam_target == null, "Nova dazed an armored target")
	frey.ultimate_armor_timer = 0.0
	nova.on_beam_hit(frey, Vector2.RIGHT)
	_check(nova.beam_target == frey, "Normal target should be caught before gaining armor")
	frey.ultimate_armor_timer = 0.6
	var prior_stun: float = frey.hitstun_timer
	nova._update_beam_pull(1.0)
	_check(nova.beam_target == null and frey.hitstun_timer == prior_stun, "Armor gained during a pull still allowed daze")
	await _frames(30)
	frey.ultimate_armor_timer = 0.0
	frey.facing = -1
	frey._try_start_guard()
	frey.guard_parry_timer = 0.0
	nova.on_beam_hit(frey, Vector2.RIGHT)
	var block_stun: float = frey.hitstun_timer
	nova._update_beam_pull(1.0)
	_check(frey.is_guarding and block_stun < 0.3 and frey.hitstun_timer == block_stun, "Rejected pull added arrival daze")

	await _fresh()
	luna = _fighter("luna")
	frey = _fighter("frey", 500)
	luna.ultimate_window_timer = 2.0
	for gap in [0, 18, 19]:
		await _frames(gap)
		frey.apply_hit(luna, 2.0, 0.0, Vector2.RIGHT)
		luna.on_attack_landed(frey.global_position, 2.0, 0.0)
		var scale := 1.0 if gap == 18 else 2.2
		_check(is_equal_approx(frey.hitstop_timer, 0.065 * scale) and is_equal_approx(luna.hitstop_timer, 0.045 * scale),
			"D60 victim and caster freeze at gap %d" % gap)

func _landings() -> void:
	await _fresh()
	var xion := _fighter("xion", 0, true, -3)
	xion.velocity = Vector2(xion.speed, 240)
	xion.ultimate()
	_key(KEY_D, true)
	await physics_frame
	_check(absf(xion.velocity.x) <= xion.speed * 0.4 + 0.001, "Landing carried full running speed into barrage")
	await _frames(15)
	_check(xion.is_on_floor() and xion.barrage_timer > 2.0 and xion.attack_lock_timer > 2.0, "Barrage lost its landing lock")
	_check(is_equal_approx(xion.velocity.x / xion.speed, 0.4), "Barrage movement must be 40 percent")
	_key(KEY_D, false)
	for code in [KEY_J, KEY_K, KEY_L]:
		_tap(code)
		await _frames(8)
		_check(xion.is_barraging() and xion.ammo == xion.magazine_size() and xion.roll_cooldown_timer == 0.0
			and not xion.move_counts.has(OS.get_keycode_string(code).to_lower()), "Barrage accepted " + OS.get_keycode_string(code))

	await _fresh()
	var yuki := _fighter("yuki", 0, true, -3)
	yuki.velocity.y = 240
	yuki.ultimate()
	await _frames(16)
	_check(yuki.is_on_floor() and yuki.attack_lock_timer > 0.8, "Air ward lost its landing lock")
	_tap(KEY_J)
	await _frames(24)
	_check(spawned.count(WARD) == 1 and not spawned.has(TALISMAN) and not yuki.move_counts.has("j"), "J overlapped grand ward")

	await _fresh()
	yuki = _fighter("yuki", 0, true, -3)
	yuki.velocity.y = 240
	yuki.skill_one()
	# Seal placement slows an airborne Yuki to 38% of her entry speed.
	await _frames(2)
	_check(yuki.is_on_floor(), "Air seal must reach the floor during startup")
	_check(yuki.attack_lock_timer > 0.4, "Non-basic cast was shortened")
	# Supersede a wind-up without relocating or changing the cancellation epoch.
	yuki.attack_lock_timer = 0.0
	yuki.basic_attack()
	await _frames(15)
	_check(spawned.count(TALISMAN) == 1 and yuki.seals.is_empty(), "A superseded seal fired during J")

	await _fresh()
	xion = _fighter("xion", 0, true)
	await _frames(4)
	xion.skill_two()
	xion.attack_lock_timer = 0.0
	xion.ultimate()
	await _frames(8)
	_check(xion.is_barraging() and xion.ammo == xion.magazine_size() and xion.is_on_floor(),
		"A superseded recoil jump fired during barrage")

	# A live sphere lets Nova enter orbit during another move's wind-up.
	await _fresh()
	var nova := _fighter("nova")
	await _frames(5)
	nova.ultimate()
	await _frames(12)
	nova.skill_two()
	await physics_frame
	_check(nova.sprite_action == &"zero_gravity", "Gravity field must already be winding up")
	nova.ultimate()
	await _frames(24)
	_check(nova.ultimate_phase == nova.ULTIMATE_ORBIT and nova.field_cooldown_timer == 0.0,
		"An old gravity field fired during Nova's orbit")

	await _fresh()
	yuki = _fighter("yuki", 0, true, -3)
	yuki.velocity.y = 240
	yuki.basic_attack()
	await physics_frame
	_check(yuki.is_on_floor() and is_equal_approx(yuki.attack_lock_timer, 0.075), "Standard air J lost its landing recovery")

func _seals_and_stuns() -> void:
	await _fresh()
	var a := _fighter("yuki", -145)
	var b := _fighter("yuki", 145)
	var victim := _fighter("frey")
	var monster := MONSTER.new()
	monster.setup("mossling", 0, Vector2(0, -32))
	arena.add_child(monster)
	monster.set_physics_process(false)
	monster.hp = 200.0
	await _frames(5)
	# Run real seal bursts in A/B/A order. Only the second seal from A is a duplicate.
	a._place_seal(Vector2.RIGHT)
	b._place_seal(Vector2.LEFT)
	a._place_seal(Vector2.RIGHT)
	var seals: Array = [a.seals[0], b.seals[0], a.seals[1]]
	a._activate_seals()
	b._activate_seals()
	for index in seals.size():
		var hp: float = victim.hp
		var monster_hp: float = monster.hp
		var seal: Node = seals[index]
		seal._burst()
		_check(seal.activation_id == 1 and (victim.hp < hp) == (index < 2) and (monster.hp < monster_hp) == (index < 2),
			"Wrong caster or duplicate burst on fighter/monster at seal %d" % index)
	_check(victim.apply_yuki_seal_burst(a, 2, 1, 0, Vector2.UP), "A's next burst should land")

	for seconds in [3.0, 1.0]:
		await _fresh()
		var luna := _fighter("luna", -500)
		victim = _fighter("frey")
		await _frames(4)
		if seconds == 3.0:
			victim.apply_star_mark(luna, 6.0)
			luna._burst_star_marks()
		else:
			luna._riposte(victim)
		_check(is_equal_approx(victim.hitstun_timer, seconds), "Stun setup %.1f" % seconds)
		victim.apply_hit(luna, 4.0, 150.0, Vector2.RIGHT)
		_check(is_equal_approx(victim.hitstun_timer, seconds), "Normal hit shortened %.1f stun" % seconds)
		victim.apply_forced_launch_hit(luna, 4.0, Vector2.UP * 100, 0.2, 100.0, Vector2.UP)
		_check(is_equal_approx(victim.hitstun_timer, seconds), "Forced hit shortened %.1f stun" % seconds)

func _keyboard() -> void:
	for code: Key in [KEY_W, KEY_UP]:
		await _fresh()
		var nova := _fighter("nova", 0, true)
		await _frames(5)
		_key(code, true)
		_check(Input.is_action_pressed("move_up") and Input.is_action_pressed("jump")
			and not Input.is_action_pressed("guard"), "W/Up must both jump and aim up")
		await _frames(3)
		_check(not nova.is_on_floor() and nova.velocity.y < 0.0, "W/Up must lift the fighter")
		_tap(KEY_J)
		_check(nova.current_attack_started_airborne and nova.sprite_action == &"vector_upper"
			and is_equal_approx(nova.attack_lock_timer, GAME_SCALE.tempo(0.087 + 0.17)), "Held W/Up must aim air J up")
		_key(code, false)
	await _fresh()
	var frey := _fighter("frey", 0, true)
	await _frames(5)
	_key(KEY_SHIFT, true)
	_check(InputMap.has_action("shift_action") and Input.is_action_pressed("shift_action")
		and not Input.is_action_pressed("guard") and not frey.is_guarding, "Shift must reach its own action")
	_check(not frey.can_use_shift_action() and frey.attack_serial == 0 and frey._can_start_attack(),
		"Unassigned Shift should have no effect")
	_key(KEY_SHIFT, false)
	_key(KEY_SPACE, true)
	_check(frey.is_guarding and is_equal_approx(frey.guard_parry_timer, 0.10)
		and not Input.is_action_pressed("jump"), "Space must guard with a fresh parry window")
	_key(KEY_SPACE, false)
	_check(not frey.is_guarding and is_equal_approx(frey.guard_recovery_timer, 0.26), "Space release must end guard")

func _ground_up_grace() -> void:
	# Nova uses the same drawing but different recoveries for up and air_up.
	for cause: String in ["early", "last tick", "late", "high", "air jump", "coyote"]:
		await _fresh()
		var nova := _fighter("nova", 0, true)
		await _frames(5)
		var origin := 0.0
		if cause in ["last tick", "late", "air jump"]:
			nova.jump_velocity = -240.0 # Isolate the time limit from the height limit.
		if cause == "coyote":
			nova.global_position.x = 2350
			await physics_frame
			_check(not nova.is_on_floor() and nova.coyote_timer > 0.0, "Expected a coyote jump")
		_key(KEY_W, true)
		for tick in 3:
			origin = nova.global_position.y
			await physics_frame
			if nova.velocity.y < 0.0:
				break
		_check(nova.velocity.y < 0.0 and not nova.is_on_floor(), "Expected lift-off for " + cause)
		match cause:
			"last tick": await _frames(3)
			"late": await _frames(4)
			"high": await _frames(2)
			"air jump": nova._perform_air_jump()
		if cause == "late":
			_check(nova.global_position.y >= origin - 24.0 and nova._jump_grace_timer == 0.0, "Time alone must close grace")
		if cause == "high":
			_check(nova.global_position.y < origin - 24.0 and nova._jump_grace_timer > 0.0, "Height alone must reject grace")
		_tap(KEY_J)
		var grounded := cause in ["early", "last tick", "coyote"]
		var recovery := 0.19 if grounded else 0.17
		_check(nova.current_attack_started_airborne != grounded and nova.sprite_action == &"vector_upper"
			and is_equal_approx(nova.attack_lock_timer, GAME_SCALE.tempo(0.087 + recovery)), "Wrong W+J variant for " + cause)
		if grounded:
			_check(absf(nova.global_position.y - origin) < 0.1 and nova.velocity.y == 0.0
				and nova._jump_grace_timer == 0.0, "W+J did not return to takeoff height for " + cause)
			await _frames(2)
			_check(nova.attack_lock_timer > 0.2, "Grace attack lost recovery on landing")
		_key(KEY_W, false)

func _tempo_and_travel() -> void:
	_check(is_equal_approx(GAME_SCALE.MOVE, 1.14) and is_equal_approx(GAME_SCALE.DASH, 1.425)
		and is_equal_approx(GAME_SCALE.DASH_TIME, 1.0 / 0.95)
		and is_equal_approx(GAME_SCALE.ACTION_TEMPO, 1.15), "D63 movement and action scales")
	_check(GAME_SCALE.WORLD == 1.5 and GAME_SCALE.KNOCKBACK == GAME_SCALE.WORLD, "Realm and launch scales")
	await _fresh()
	var frey := _fighter("frey")
	await _frames(5)
	frey.basic_attack()
	_check(is_equal_approx(frey.attack_startup, 0.07) and is_equal_approx(frey.attack_lock_timer, 0.07 + 0.16 * 1.15)
		and is_equal_approx(frey.sprite_pose_times[1], frey.attack_startup), "J1 must scale only recovery")
	await _frames(4)
	_check(not spawned.has(ATTACK), "J1 hit before its wind-up")
	await physics_frame
	_check(spawned.count(ATTACK) == 1 and frey.character_sprite.frame == 1, "J1 strike drawing and hit must coincide")
	await _frames(10)
	_check(not frey._can_start_attack(), "Missed J1 must keep its full recovery")
	await physics_frame
	_check(frey._can_start_attack() and frey.combo_timer > 0.1, "J2 needs room after a missed J1")

	await _fresh()
	var xion := _fighter("xion", -600)
	var rio := _fighter("rio")
	await _frames(5)
	xion.facing = 1
	rio.facing = 1
	xion.skill_one()
	rio._pierce_slash()
	_check(is_equal_approx(xion.skill_dash_velocity.x, 180.0 / 0.35 * 0.95)
		and is_equal_approx(rio.skill_dash_velocity.x, 1425.0), "Roll and pierce should run at 95 percent")
	await _frames(25)
	_check(absf(xion.position.x + 420.0) < 0.1 and absf(rio.position.x - 150.0) < 0.1,
		"Fixed dash distances must survive fractional ticks (roll %.2f, pierce %.2f)" % [xion.position.x + 600, rio.position.x])

	await _fresh()
	var nova := _fighter("nova", 0, false, -500)
	await _frames(2)
	nova.ultimate()
	_check(is_equal_approx(nova.sphere_timer, 3.0) and is_equal_approx(nova.attack_lock_timer, GAME_SCALE.tempo(0.16)),
		"Nova's initial cast lock must be separate from sphere time")
	nova.try_ultimate_followup()
	nova._begin_ultimate_launch(Vector2.RIGHT)
	await _frames(ceili(nova.ULTIMATE_LAUNCH_DURATION * Engine.physics_ticks_per_second))
	_check(absf(nova.position.x - 690.0) < 0.1, "Nova must cover the entire launch (%.2f)" % nova.position.x)

	await _fresh()
	frey = _fighter("frey", 0, false, -12)
	frey._ultimate_dive()
	frey.skill_dash_timer = 1.0 / Engine.physics_ticks_per_second
	await physics_frame
	_check(frey.is_on_floor() and spawned.count(ATTACK) == 2, "Frey must slam even on the last dive tick")

func _ground_chain_timing() -> void:
	for row: Array in [
		["frey", [0.07, 0.08, 0.11], [0.16, 0.18, 0.26]],
		["nova", [0.07, 0.07, 0.09], [0.15, 0.16, 0.24]],
		["rio", [0.079 * 1.15, 0.079 * 1.15, 0.08 * 1.15], [0.12, 0.13, 0.22]],
	]:
		await _fresh()
		var p := _fighter(row[0])
		await _frames(5)
		for step in 3:
			p.basic_attack()
			var startup: float = row[1][step]
			var duration: float = startup + row[2][step] * 1.15
			_check(is_equal_approx(p.attack_startup, startup) and is_equal_approx(p.attack_lock_timer, duration),
				"%s J%d startup or recovery" % [row[0], step + 1])
			await _frames(ceili(duration * 60.0))

## Real J presses during Brave form. The damage signal arrives before each new hitstun is applied.
func _brave_chain_against(id: String, distance: float, hp_fraction: float) -> void:
	await _fresh()
	var luna := _fighter("luna", 0, true)
	await _frames(5)
	luna.ultimate()
	await _frames(80)
	_check(luna.transformed and luna._can_start_attack(), "Brave Luna should be ready after the transformation")
	var foe := _fighter(id, distance)
	foe.hp = foe.max_hp * hp_fraction
	await _frames(5)
	luna.facing = 1
	var prior_stun: Array[float] = []
	foe.damaged.connect(func(_victim: Node, _amount: float, _attacker: Node, _source: String) -> void:
		prior_stun.append(foe.hitstun_timer))
	for step in 3:
		_tap(KEY_J)
		_check(luna.brave_rush_step == step and luna.character_sprite.frame == step * 2, "Wrong rush step J%d" % (step + 1))
		_check(is_equal_approx(luna.attack_startup, 0.05) and luna.brave_rush_time == 0.0
			and is_equal_approx(luna.attack_lock_timer, 0.05 + GAME_SCALE.tempo(luna.BRAVE_RUSH_RECOVERY[step])),
			"Close J%d vs %s at %.0f px must keep a full 0.05 s after hitstop" % [step + 1, id, distance])
		for tick in 20:
			await physics_frame
			if prior_stun.size() > step:
				break
		_check(prior_stun.size() == step + 1 and luna.character_sprite.frame == step * 2 + 1,
			"Close J%d must hit on the strike drawing" % (step + 1))
		if step < 2:
			_check(luna.attack_lock_timer == 0.0 and luna.hitstop_timer > 0.0 and luna.brave_combo_timer > 0.0,
				"J%d hit must cancel recovery immediately" % (step + 1))
	_check(prior_stun.size() == 3 and prior_stun[1] > 0.0 and prior_stun[2] > 0.0
		and foe.knockback_velocity.y < 0.0, "J2 and J3 must chain inside hitstun and launch vs %s at %.0f px" % [id, distance])

func _brave_chain() -> void:
	for id: String in ["frey", "luna", "nova", "rio", "yuki", "xion"]:
		await _brave_chain_against(id, 55.0, 1.0)
		# Lower HP increases knockback. J2 can push light fighters out of reach during J3's wind-up.
		await _brave_chain_against(id, 45.0, 0.75)

	await _fresh()
	var luna := _fighter("luna", 0, true)
	await _frames(5)
	luna._enter_transformation()
	await _frames(15)
	_tap(KEY_J)
	_check(is_equal_approx(luna.attack_lock_timer, GAME_SCALE.tempo(0.14 + 0.1)), "Whiff must include the whole approach")
	await _frames(10)
	_check(luna.brave_rush_step == -1 and is_equal_approx(luna.attack_lock_timer, GAME_SCALE.tempo(0.1)),
		"Whiff must keep the full scaled J1 recovery")

	await _frames(10)
	_tap(KEY_K)
	_check(is_equal_approx(luna.attack_startup, GAME_SCALE.tempo(0.08))
		and is_equal_approx(luna.attack_lock_timer, GAME_SCALE.tempo(0.08 + 0.28) + 0.18 / 0.95),
		"Brave K must keep its travel separate from wind-up and recovery")
	await _frames(40)
	_tap(KEY_L)
	_check(is_equal_approx(luna.attack_lock_timer, GAME_SCALE.tempo(0.1) + 3.0), "Brave L must only scale its wind-up")
	await _frames(7)
	_check(is_equal_approx(luna.cyclone_timer, 3.0), "Brave L must spin for three seconds")
	_tap(KEY_L)
	_check(luna.cyclone_timer == 0.0 and is_equal_approx(luna.attack_lock_timer, GAME_SCALE.tempo(0.22)),
		"Brave L must fire on the second press and keep its recovery")

## The fast rising opponent from analysis/lead/combo_probe.gd. Extra wind-up
## used to let the target clear the swing before a confirmed follow-up hit.
func _rising_chain() -> void:
	for id: String in ["frey", "luna"]:
		await _fresh()
		var attacker := _fighter(id)
		await _frames(5)
		if id == "luna":
			attacker._enter_transformation()
			await _frames(30)
		var foe := _fighter("frey", 45.0)
		await _frames(5)
		attacker.facing = 1
		foe.velocity.y = -600.0
		await physics_frame
		var prior_stun: Array[float] = []
		foe.damaged.connect(func(_victim: Node, _amount: float, _attacker: Node, _source: String) -> void:
			prior_stun.append(foe.hitstun_timer))
		for step in 3:
			attacker.basic_attack()
			for tick in 24:
				await physics_frame
				if prior_stun.size() > step:
					_check(attacker.character_sprite.frame == step * 2 + 1, "%s J%d hit before its strike drawing" % [id, step + 1])
					break
		_check(prior_stun.size() == 3 and prior_stun[1] > 0.0 and prior_stun[2] > 0.0,
			"%s lost the rising close-range chain" % id)

func _counter_lock() -> void:
	# 24 frames in stance and 20.7 in recovery. The early J expires, then
	# a new press in the last tick must fire on frame 45, never on frame 24.
	for press in range(18, 25):
		await _fresh()
		var rio := _fighter("rio", 0, true)
		await _frames(5)
		_tap(KEY_L)
		var duration: float = rio.COUNTER_TIME + GAME_SCALE.tempo(rio.COUNTER_WHIFF_RECOVERY)
		_check(is_equal_approx(rio.attack_lock_timer, duration), "Rio L must reserve its entire whiff lock")
		for frame in range(1, 45):
			await physics_frame
			if frame == press:
				_tap(KEY_J)
			if frame == 24:
				_check(rio.counter_timer == 0.0 and rio.movement_freeze_timer == 0.0
					and is_equal_approx(rio.attack_lock_timer, duration - 0.4), "Stance end changed recovery")
			_check(not rio.move_counts.has("j") and rio.attack_lock_timer > 0.0,
				"Rio L allowed J pressed at %d on frame %d" % [press, frame])
		_check(rio.attack_buffer_timer == 0.0 and not spawned.has(ATTACK), "Early J survived Rio's whiff")
		_tap(KEY_J)
		await physics_frame
		_check(rio.move_counts.get("j", 0) == 1, "Late J must start on Rio L's first free tick")

func _flurry_windup() -> void:
	await _fresh()
	var rio := _fighter("rio")
	var foe := _fighter("frey", 116, true)
	await _frames(5)
	foe.facing = -1
	rio.ultimate()
	_check(is_equal_approx(rio.attack_startup, 0.25) and is_equal_approx(rio.attack_lock_timer, 0.5 + 0.05 * 1.15)
		and is_instance_valid(rio.flurry_circle), "Rio I needs a visible 15-frame tell before the volley")
	for frame in range(1, 15):
		await physics_frame
		_check(rio.flurry_swords.is_empty() and foe.hp == foe.max_hp, "Rio I threw early at %d" % frame)
		if frame == 13:
			_key(KEY_SPACE, true)
	await physics_frame
	_check(rio.flurry_swords.size() == 1 and is_equal_approx(rio.ultimate_armor_timer, 0.35)
		and rio.character_sprite.frame == 2, "First gem sword and strike pose must coincide at 15F")
	await _frames(3)
	_check(foe.is_guarding and foe.guard_recovery_waived and foe.hp == foe.max_hp, "Guard on 13F must parry sword one")
	_key(KEY_SPACE, false)
	await _frames(12)
	# Parry recoil freezes Rio's recovery, but the volley still uses physics ticks.
	_check(rio.flurry_swords.size() == 6 and rio.flurry_phase == rio.Flurry.WAITING
		and rio.attack_lock_timer + 0.000001 >= 0.05 * 1.15, "Six throws must fit inside the volley lock")
	for cause: String in ["hit", "grab", "defeat", "transit", "cancel"]:
		await _fresh()
		rio = _fighter("rio", 0, true)
		foe = _fighter("luna", 150)
		await _frames(5)
		rio.ultimate()
		await _frames(10)
		match cause:
			"hit": rio.apply_hit(foe, 4.0, 200.0, Vector2.LEFT)
			"grab": rio.apply_grab_hold(foe, rio.global_position, 0.25)
			"defeat": rio.apply_environment_damage(rio.hp)
			"transit": rio.transit_to_map(Vector2(600, -1), [] as Array[Vector2])
			"cancel": rio.cancel_pending_actions()
		await _frames(26)
		_check(rio.flurry_phase == rio.Flurry.NONE and not is_instance_valid(rio.flurry_circle)
			and rio.flurry_swords.is_empty() and foe.hp == foe.max_hp, "Rio I survived wind-up " + cause)

func _flurry_cuts() -> void:
	for count: int in [1, 3]:
		await _fresh()
		var rio := _fighter("rio", 800, true)
		var targets: Array[Node] = []
		for i in count:
			targets.append(_fighter("frey", (i - 1) * 350.0))
		await _frames(5)
		# Fix the sword distribution and keep all targets stationary. Observe the
		# actual hitboxes before backstab, defense and match damage multipliers.
		rio.attack_power = 100.0
		for target in targets:
			target.set_physics_process(false)
			target.defense = 0.0
			target.max_hp = 1000.0
			target.hp = 1000.0
		for i in 6:
			var target := targets[i % count]
			rio._throw_gem_sword(i, target)
			rio.flurry_swords.back()._stick(target)
		rio._flurry_thrown()
		rio.ultimate()
		for i in 6:
			for tick in 16:
				if spawned.count(ATTACK) > i:
					break
				await physics_frame
			var scale := 0.6 if count == 1 and i >= 2 else 1.0
			var base := 18.0 if i == 5 else 11.0
			var hit: Node = rio.last_attack
			_check(spawned.count(ATTACK) == i + 1 and is_instance_valid(hit)
				and is_equal_approx(hit.damage, base * scale) and hit.knockback == (520.0 if i == 5 else 320.0),
				"Wrong Rio cut %d on %d target(s)" % [i + 1, count])
		await _frames(12)
		# Every cut comes from behind. Check actual HP as well as base damage.
		var totals := [52.6] if count == 1 else [22.0, 22.0, 29.0]
		for i in count:
			_check(is_equal_approx(1000.0 - targets[i].hp, totals[i] * 1.5),
				"Wrong total damage to target %d of %d (%.2f)" % [i + 1, count, 1000.0 - targets[i].hp])

func _guard(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"guard"
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _guard_roll() -> void:
	await _fresh()
	var p := _fighter("frey", 0, true)
	await _frames(5)
	_key(KEY_A, true)
	_key(KEY_SPACE, true)
	await _frames(2)
	_check(p.is_guarding and p.facing == -1 and p.guard_dodge_timer == 0.0, "A held before Space must just aim")
	var echo := InputEventKey.new()
	echo.physical_keycode = KEY_A
	echo.pressed = true
	echo.echo = true
	p._unhandled_input(echo)
	_key(KEY_A, false)
	_key(KEY_W, true)
	await _frames(2)
	_check(p.is_guarding and p.guard_direction == Vector2.UP and p.is_on_floor(), "Echo or W triggered a dodge or jump")
	_key(KEY_W, false)
	var start: float = p.position.x
	_tap(KEY_D)
	_check(not p.is_guarding and p.guard_recovery_timer == 0.0 and is_equal_approx(p.attack_lock_timer, 0.26 / 0.95)
		and is_equal_approx(p.guard_dodge_cooldown_timer, 1.4), "Roll should replace guard without release lag")
	for frame in range(1, 18):
		await physics_frame
		var active := frame >= 2 and frame <= 9
		_check(p.is_invulnerable() == active and is_equal_approx(p.modulate.a, 0.55 if active else 1.0),
			"Roll invulnerability or alpha on frame %d" % frame)
		if frame < 17:
			_check(not p._can_start_attack(), "Roll unlocked early on frame %d" % frame)
	_check(absf(p.position.x - start - 125.0) < 0.05 and p.facing == -1 and p.guard_dodge_timer == 0.0,
		"Roll should cover exactly 125 px and turn around (got %.2f)" % (p.position.x - start))
	await physics_frame
	_tap(KEY_S)
	_check(p.is_guarding and p.guard_dodge_timer == 0.0, "Spot dodge bypassed roll cooldown")
	await _frames(65)
	_tap(KEY_A)
	_check(p.is_guarding and p.guard_dodge_cooldown_timer > 0.0, "Cooldown must last the full 1.4 s")
	await physics_frame
	_tap(KEY_LEFT)
	_check(not p.is_guarding and p.guard_dodge_timer > 0.0, "Roll still locked after 1.4 s")
	_key(KEY_SPACE, false)
	await _frames(17)
	_check(absf(p.position.x - start) < 0.05 and p.facing == 1, "Left roll did not turn back right")

	await _fresh()
	p = _fighter("nova", 0, true)
	var attacker := _fighter("frey", 300)
	await _frames(5)
	_guard(true)
	_tap(KEY_D)
	_guard(false)
	await _frames(9)
	_check(not p.apply_hit(attacker, 7.0, 200.0, Vector2.LEFT), "Roll failed to dodge on frame 9")
	await physics_frame
	_check(p.apply_forced_launch_hit(attacker, 7.0, Vector2.UP * 500.0, 0.2, 300.0, Vector2.UP)
		and p.guard_dodge_timer == 0.0 and p.knockback_velocity.y < 0.0, "Roll must be punishable from frame 10")

	for obstacle: String in ["ledge", "wall"]:
		await _fresh()
		p = _fighter("rio", 2200 if obstacle == "ledge" else 0, true)
		if obstacle == "wall":
			var wall := StaticBody2D.new()
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(20, 180)
			shape.shape = rect
			wall.position = Vector2(80, -90)
			wall.add_child(shape)
			arena.add_child(wall)
		await _frames(5)
		start = p.position.x
		_guard(true)
		_tap(KEY_RIGHT)
		_guard(false)
		await _frames(24)
		_check(p.is_on_floor() and p.position.x - start > 38.0 and p.position.x - start <= 50.0 and p.facing == -1,
			"Roll failed to stop at %s (moved %.2f)" % [obstacle, p.position.x - start])

	await _fresh()
	p = _fighter("xion", 0, true)
	var nova := _fighter("nova", 250)
	await _frames(5)
	for stack in 3:
		p.add_gravity_stack(nova)
	_guard(true)
	_tap(KEY_D)
	_check(p.is_gravity_rooted() and p.is_guarding and p.guard_dodge_cooldown_timer == 0.0, "Gravity root allowed a roll")
	_tap(KEY_DOWN)
	await _frames(3)
	_check(p.is_invulnerable() and p.position.x == 0.0 and not p.is_guarding, "Gravity root must allow a spot dodge")
	_guard(false)

func _spot_dodge() -> void:
	await _fresh()
	var luna := _fighter("luna", -41)
	await _frames(5)
	luna._enter_transformation()
	await _frames(18)
	var p := _fighter("nova", 0, true)
	await _frames(5)
	luna.facing = 1
	luna.skill_one()
	await _frames(4)
	_guard(true)
	_tap(KEY_S)
	_check(not p.is_guarding and p.guard_recovery_timer == 0.0 and is_equal_approx(p.attack_lock_timer, 0.24),
		"Spot dodge should lock for 0.24 s")
	var start: Vector2 = p.position
	var crossed := false
	for frame in range(1, 16):
		await physics_frame
		var active := frame >= 2 and frame < 9
		_check(p.is_invulnerable() == active and is_equal_approx(p.modulate.a, 0.45 if active else 1.0),
			"Spot dodge invulnerability or alpha on frame %d" % frame)
		_check(p.position.is_equal_approx(start) and p.velocity.x == 0.0 and not p.is_grabbed_by(luna),
			"Spot dodge moved or was grabbed on frame %d" % frame)
		if frame < 15:
			_check(not p._can_start_attack(), "Spot dodge unlocked early")
		if active and luna.grab_dash_timer > 0.0 and absf(luna.position.x - start.x) <= luna.GRAB_REACH:
			crossed = true
			_check(luna._grab_foe() == null and not p.apply_grab_hold(luna, start, 0.2)
				and not p.apply_hit(luna, 7.0, 150.0, Vector2.RIGHT), "Strike or Brave K hit through spot dodge")
	_check(crossed and luna.position.x > start.x and p.hp == p.max_hp and p.guard_dodge_timer == 0.0,
		"Brave K must pass through a spot dodge")
	await physics_frame
	_tap(KEY_A)
	_check(p.is_guarding and p.guard_dodge_timer == 0.0, "Roll bypassed spot cooldown")
	p.refill_cooldowns()
	_tap(KEY_A)
	_check(p.guard_dodge_timer > 0.0, "Practice refill did not restore dodge")
	_guard(false)

	for frame in [1, 9]:
		await _fresh()
		p = _fighter("frey", 0, true)
		var foe := _fighter("rio", 250)
		await _frames(5)
		_guard(true)
		_tap(KEY_S)
		_guard(false)
		await _frames(frame)
		_check(p.apply_hit(foe, 8.0, 250.0, Vector2.LEFT) and p.guard_dodge_timer == 0.0
			and p.guard_dodge_cooldown_timer > 0.0, "Spot dodge should be punishable on frame %d" % frame)
		await _frames(7)
		_check(not p.is_invulnerable() and p.modulate == Color.WHITE, "Hit restarted dodge invulnerability")

func _dodge_cleanup() -> void:
	await _fresh()
	var tinted := _fighter("frey", 0, true)
	await _frames(5)
	var shadow := Color(0.42, 0.24, 0.62)
	tinted.modulate = shadow
	tinted.set_concealed(true)
	_guard(true)
	_tap(KEY_S)
	_guard(false)
	await _frames(4)
	_check(is_equal_approx(tinted.modulate.a, 0.45), "Hidden fighter should phase during spot dodge")
	tinted.cancel_pending_actions()
	_check(tinted.modulate.is_equal_approx(Color(shadow, 0.55)), "Cancellation lost concealment or original tint")
	tinted.set_concealed(false)
	_check(tinted.modulate == shadow, "Leaving cover lost the fighter's tint")

	for cause: String in ["cleanup", "cancel", "respawn", "transit", "reset"]:
		await _fresh()
		var p := _fighter("frey", 0, true)
		await _frames(5)
		_guard(true)
		_tap(KEY_D)
		_guard(false)
		await _frames(4)
		_check(p.is_invulnerable(), "Expected roll before " + cause)
		match cause:
			"cleanup": p.character_cleanup()
			"cancel": p.cancel_pending_actions()
			"respawn": p._respawn()
			"transit": p.transit_to_map(Vector2(600, -1), [] as Array[Vector2])
			"reset": p.reset_for_map(Vector2(300, -1), [] as Array[Vector2])
		_check(p.guard_dodge_timer == 0.0 and p.guard_dodge_cooldown_timer == 0.0 and p.guard_dodge_invuln_timer == 0.0
			and p.modulate == Color.WHITE and p.sprite_action_timer == 0.0 and p.attack_lock_timer == 0.0,
			"Dodge survived " + cause)

func _guard_art() -> void:
	var old_style := ART.style
	for style in [ART.STYLE_ORIGINAL, ART.STYLE_PROTOTYPE]:
		ART.style = style
		for cause in ["release", "block", "parry", "break", "stun", "pin", "transit", "cancel"]:
			await _fresh()
			var p := _fighter("frey", 0, true)
			var foe := _fighter("nova", 200)
			await _frames(5)
			_guard(true)
			await _frames(2 if cause == "parry" else 9)
			var bubble := p.get_node_or_null("Vfx_guard_bubble") as AnimatedSprite2D
			var arc := p.get_node("GuardVisual") as Line2D
			var label := "%s guard %s" % [style, cause]
			var original: bool = style == ART.STYLE_ORIGINAL
			_check(p.is_guarding and arc.visible != original and (bubble != null and bubble.visible) == original, label + " never shown")
			match cause:
				"block":
					p.apply_hit(foe, 10, 300, Vector2.LEFT)
					_check(p.is_guarding and p.hp < p.max_hp and p.hp > p.max_hp - 5, "Block should absorb most damage")
				"parry":
					p.apply_hit(foe, 10, 300, Vector2.LEFT)
					_check(p.guard_recovery_waived and p.hp == p.max_hp and p.guard_parry_timer == 0.0, "Parry must not renew itself")
				"break":
					foe.position.x = -200
					p.apply_hit(foe, 10, 300, Vector2.RIGHT)
				"stun":
					p.apply_parry_stun(foe, 1.0)
				"pin":
					p.apply_pin_hold(foe, 0.4)
				"transit":
					p.transit_to_map(Vector2(500, -1), [] as Array[Vector2])
				"cancel":
					p.cancel_pending_actions()
			if cause in ["release", "block", "parry"]:
				_guard(false)
			_check(not p.is_guarding and not arc.visible and (bubble == null or not bubble.visible)
				and (not is_instance_valid(p._parry_flash) or not p._parry_flash.visible)
				and p.character_sprite.animation != p._get_sprite_animation_name(&"shield"), label + " still visible on exit")
			_guard(false)
			await _frames(18)
			_check(not arc.visible and (bubble == null or not bubble.visible) and arena.get_node_or_null("Vfx_parry_flash") == null,
				label + " left a shield or flash")
	ART.style = old_style

func _guard_direction() -> void:
	await _fresh()
	var p := _fighter("frey", 0, true)
	var foe := _fighter("frey", 200)
	await _frames(5)
	_guard(true)
	await _frames(9)
	for degrees in [-71, -70, 70, 71]:
		foe.position = p.position + Vector2.RIGHT.rotated(deg_to_rad(degrees)) * 150
		_check((p._get_guard_result(foe, Vector2.LEFT) == p.GUARD_BLOCK) == (absi(degrees) <= 70),
			"Guard boundary %d degrees" % degrees)
	foe.position = p.position + Vector2(60, -100)
	var before: float = p.hp
	p.apply_hit(foe, 10, 300, Vector2.LEFT)
	_check(p.is_guarding and before - p.hp > 0 and before - p.hp < 4, "Front diagonal should be blocked")
	_guard(false)
	await _fresh()
	p = _fighter("frey", 0, true)
	foe = _fighter("frey", 200)
	await _frames(5)
	_key(KEY_D, true)
	_key(KEY_W, true)
	_guard(true)
	_check(p.guard_direction.is_equal_approx(Vector2(1, -1).normalized()), "Guard must keep diagonal aim")
	_key(KEY_W, false)
	_key(KEY_D, false)
	await _frames(9)
	foe._spawn_projectile(Vector2(30, 28), 10, 300, Vector2.LEFT, Color.WHITE, 600, 0.6)
	foe.global_position.x = -200
	await _frames(15)
	_check(p.is_guarding and p.max_hp - p.hp > 0 and p.max_hp - p.hp < 4, "Shot came from right after shooter crossed")
	_guard(false)
	await _fresh()
	p = _fighter("frey", 0, true)
	var luna := _fighter("luna", -300)
	await _frames(5)
	_guard(true)
	await _frames(9)
	luna.on_cyclone_hit(p, Vector2.LEFT)
	_check(p.is_guarding and is_equal_approx(p.hitstun_timer, 0.6), "Travel direction must also apply to the cyclone stun")
	_guard(false)
	await _fresh()
	p = _fighter("frey", 0, true)
	var nova := _fighter("nova", 220)
	await _frames(5)
	_guard(true)
	await _frames(9)
	nova.facing = -1
	nova._fire_orb()
	nova.global_position.x = -250
	await _frames(24)
	_check(p.is_guarding and p.max_hp - p.hp > 0 and p.max_hp - p.hp < 4, "Orb came from right after Nova crossed")
	_guard(false)

func _hold_guard() -> void:
	for cause in ["hitstun", "lock", "land"]:
		await _fresh()
		var p := _fighter("frey", 0, true)
		await _frames(5)
		p.apply_upgrade(CARDS.find("air_dash"))
		match cause:
			"hitstun":
				p.hitstun_timer = 0.05
			"lock":
				p.attack_lock_timer = 0.05
			"land":
				p.velocity.y = -250.0
				await _frames(3)
				_check(not p.is_on_floor(), "Must be airborne for held guard test")
				p.attack_lock_timer = 0.05
		_guard(true)
		_check(not p.is_guarding, "Premature guard during " + cause)
		for i in 60:
			await physics_frame
			if p.is_guarding:
				break
		_check(p.is_guarding and p.guard_parry_timer == 0 and not p.move_counts.has("air_dash"),
			"Holding through %s should restore plain guard only" % cause)
		_guard(false)

func _buffer() -> void:
	for code in [KEY_K, KEY_L, KEY_U, KEY_I]:
		var slot := OS.get_keycode_string(code).to_lower()
		for cause in ["lock", "hitstun", "boundary", "expired"]:
			await _fresh()
			var p := _fighter("nova", 0, true)
			await _frames(5)
			match cause:
				"lock": p.attack_lock_timer = 0.05
				"hitstun": p.hitstun_timer = 0.05
				"boundary": p.attack_lock_timer = 0.10
				"expired": p.attack_lock_timer = 0.15
			_tap(code)
			_check(not p.move_counts.has(slot), slot + " fired early during " + cause)
			var ticks := 9 if cause == "expired" else (6 if cause == "boundary" else 3)
			await _frames(ticks - 1)
			_check(not p.move_counts.has(slot), slot + " fired a tick before recovery ended during " + cause)
			await physics_frame
			var expected := 0 if cause == "expired" else 1
			_check(p.move_counts.get(slot, 0) == expected, slot + " on first free tick after " + cause)
			await _frames(10)
			_check(p.move_counts.get(slot, 0) == expected, slot + " stale input after " + cause)
	await _fresh()
	var nova := _fighter("nova", 0, true)
	await _frames(5)
	nova.attack_lock_timer = 0.05
	_tap(KEY_K)
	_tap(KEY_U)
	await _frames(10)
	_check(nova.move_counts.get("u", 0) == 1 and not nova.move_counts.has("k"), "Most recent skill must replace the pending one")
	nova.attack_lock_timer = 0.05
	_tap(KEY_I)
	nova.transit_to_map(Vector2(400, -1), [] as Array[Vector2])
	await _frames(10)
	_check(not nova.move_counts.has("i"), "A queued ultimate crossed realms")
