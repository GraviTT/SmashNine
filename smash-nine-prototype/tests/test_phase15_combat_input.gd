extends SceneTree
## Phase 1.5, PR 04–06. Sample on physics ticks so the lock, hit and input
## assertions work even when several ticks run between rendered frames.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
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
	FRAME_WATCHDOG.start(self, 90.0, "Phase 1.5 combat and input timed out")
	call_deferred("_run")

func _run() -> void:
	await process_frame
	await _beam_interrupts()
	await _armor_and_hitstop()
	await _landings()
	await _seals_and_stuns()
	await _keyboard()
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
	_check(is_equal_approx(frey.ultimate_armor_timer, 0.6) and frey.ultimate_pulling, "Frey's light should be armored")
	luna._spawn_star_beam(Vector2.RIGHT)
	var peak := 0.0
	for tick in 36:
		await physics_frame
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
	for code in [KEY_W, KEY_UP]:
		await _fresh()
		var nova := _fighter("nova", 0, true)
		await _frames(5)
		_key(code, true)
		await physics_frame
		_check(Input.is_action_pressed("move_up") and not Input.is_action_pressed("jump"), "Up aim also requested jump")
		_tap(KEY_J)
		_check(nova.is_on_floor() and not nova.current_attack_started_airborne and nova.sprite_action == &"vector_upper"
			and is_equal_approx(nova.attack_lock_timer, 0.277), "One tick later J must be grounded up J")
		_key(code, false)
	await _fresh()
	var frey := _fighter("frey", 0, true)
	await _frames(5)
	_key(KEY_SPACE, true)
	await _frames(3)
	_check(not frey.is_on_floor() and frey.velocity.y < 0 and not frey.is_guarding, "Space must jump")
	_key(KEY_SPACE, false)
	await _fresh()
	frey = _fighter("frey", 0, true)
	await _frames(5)
	_key(KEY_SHIFT, true)
	_check(frey.is_guarding and frey.guard_parry_timer > 0.0, "Shift must guard with a fresh parry window")
	_key(KEY_SHIFT, false)

func _guard(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"guard"
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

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
