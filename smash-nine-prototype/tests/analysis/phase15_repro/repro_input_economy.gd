extends "res://tests/analysis/phase15_repro/probe_tree.gd"

func run_cases() -> void:
	expected = ["P0-4a", "P0-4b", "P0-5"]
	var chord := await jump_attack(0)
	var late := await jump_attack(1)
	var boundary := await jump_attack(1, true)
	var next := await jump_attack(2, true)
	# D62 intentionally restores the W chord and the airborne J one tick later.
	observe("P0-4a", {"missing_shared_input": chord.both_actions != [true, true],
		"wrong_direction": chord.type != "up" or late.type != "air_up" or not late.airborne or late.vy >= 0},
		{"same_frame": chord, "one_later": late, "in_physics_1": boundary, "in_physics_2": next})
	await guard_and_buffer()
	await economy()

func jump_attack(gap: int, during_physics := false) -> Dictionary:
	await fresh()
	var p := fighter("nova", 0, -1, true)
	await frames(5)
	require(p.is_on_floor(), "W must start on floor")
	# Between ticks matches a keyboard event queued before the next physics step.
	# Also probe injection inside physics_frame, where the edge can be delivered one tick later.
	if not during_physics:
		await process_frame
	var start := Engine.get_physics_frames()
	key(KEY_W, true)
	var maps := [Input.is_action_pressed("move_up"), Input.is_action_pressed("jump")]
	for step in gap:
		if during_physics:
			await physics_frame
		else:
			await process_frame
	var floor_at_j: bool = p.is_on_floor()
	var selected: String = p._get_basic_attack_type(p._get_attack_direction())
	tap(KEY_J)
	var sample := {"ticks": Engine.get_physics_frames() - start, "both_actions": maps, "floor": floor_at_j, "vy": p.velocity.y, "type": selected,
		"airborne": p.current_attack_started_airborne, "row": str(p.sprite_action), "lock": p.attack_lock_timer}
	require(move_count(p, "j") == 1 and sample.ticks == gap, "Use --fixed-fps 60 for exact key spacing")
	key(KEY_W, false)
	await frames(8)
	return sample

func guard_trial(kind: String) -> Dictionary:
	await fresh()
	var p := fighter("frey", 0, -1, true)
	var enemy := fighter("frey", 200)
	await frames(5)
	key(KEY_SPACE, true)
	await frames(9)
	require(p.is_guarding and p.guard_direction == Vector2.RIGHT and p.guard_parry_timer == 0, "Right block not ready")
	var hp: float = p.hp
	var result: int = p._get_guard_result(enemy, Vector2.LEFT)
	var at: Vector2 = enemy.global_position
	if kind == "projectile":
		# Keep the incoming path fixed and relocate only its source after launch.
		var wave: Node = enemy._spawn_projectile(Vector2(30, 28), 10, 300, Vector2.LEFT, Color.WHITE, 600, 0.6)
		enemy.global_position.x = -200
		result = p._get_guard_result(enemy, wave.direction, wave.direction)
		for i in 20:
			await physics_frame
			if p.hp < hp:
				break
	else:
		if kind == "diagonal":
			enemy.global_position = p.global_position + Vector2(60, -100)
		result = p._get_guard_result(enemy, Vector2.LEFT)
		p.apply_hit(enemy, 10.0, 300, Vector2.LEFT)
	var sample := {"guard_result": result, "source_x": enemy.global_position.x, "initial_x": at.x,
		"source_y": enemy.global_position.y, "loss": hp - p.hp, "guard_after_hit": p.is_guarding}
	require(p.hp < hp, "Guard trial missed: " + kind)
	await frames(50)
	sample.held = Input.is_action_pressed("guard")
	sample.ready = p.is_on_floor() and p.hitstun_timer <= 0 and p.guard_recovery_timer <= 0
	sample.reengaged = p.is_guarding
	key(KEY_SPACE, false)
	if kind == "diagonal":
		key(KEY_SPACE, true)
		sample.repress = p.is_guarding
		key(KEY_SPACE, false)
	return sample

func early_key(code: Key) -> Dictionary:
	await fresh()
	var p := fighter("luna", 0, -1, true)
	await frames(5)
	tap(KEY_J)
	# Sample the tick closest to 50 ms before the scaled lock expires.
	await frames(roundi((p.attack_lock_timer - 0.05) * 60.0))
	var left: float = p.attack_lock_timer
	require(absf(left - 0.05) <= 0.5 / 60.0, "Expected about 50 ms of normal J recovery")
	tap(code)
	var buffer: float = p.attack_buffer_timer
	await frames(10)
	var data := {"left": left, "buffer": buffer, "j": move_count(p, "j"), "k": move_count(p, "k")}
	if code == KEY_K:
		tap(KEY_K)
		data.k_after_repress = move_count(p, "k")
	return data

func guard_and_buffer() -> void:
	var front := await guard_trial("front")
	var diag := await guard_trial("diagonal")
	var shot := await guard_trial("projectile")
	var j := await early_key(KEY_J)
	var k := await early_key(KEY_K)
	require(front.guard_result == 1 and diag.held and diag.ready and j.j == 2, "Guard or J control failed")
	observe("P0-4b", {"diagonal": diag.guard_result == 0 and not diag.guard_after_hit,
		"projectile": shot.guard_result == 0 and not shot.guard_after_hit,
		"hold": not diag.reengaged and diag.repress, "K_dropped": k.k == 0 and k.k_after_repress == 1},
		{"front": front, "diagonal": diag, "from_right": shot, "J": j, "K": k})

func ringout(at: float) -> Dictionary:
	await fresh(false)
	var layout := LAYOUT.new()
	var director := DIRECTOR.new()
	arena.add_child(director)
	director.setup(layout)
	director.advance(at)
	var realm := 1
	var edge: Rect2 = layout.get_platform_rects(realm)[1]
	platform(Vector2(edge.get_center().x, edge.position.y), edge.size.x)
	var a := fighter("frey", edge.end.x - 110, edge.position.y - 1, true)
	var b := fighter("yuki", edge.end.x - 10, edge.position.y - 1, true)
	for p in [a, b]:
		layout.assign_combatant(p, realm)
		p.incoming_damage_scale = director.get_combat_damage_scale()
		p.ringout_damage = director.get_ringout_damage()
	await frames(5)
	require(b.is_on_floor(), "Target must be standing before launch")
	b.apply_hit(a, 20, 460, Vector2.RIGHT)
	var hp: float = b.hp
	var damage: float = a.damage_dealt
	var souls: int = a.souls
	var fraction: float = a.soul_fraction
	for i in 150:
		await physics_frame
		if b.respawn_count > 0:
			break
	require(b.respawn_count == 1 and not b.is_defeated and damage > 0 and near(hp - b.hp, b.ringout_damage), "Ring-out missed")
	return {"strike": damage, "initial_souls": souls, "loss": hp - b.hp, "damage": a.damage_dealt - damage,
		"souls": a.souls - souls, "fraction": a.soul_fraction - fraction, "KO": a.score}

func barrier_ko(projectile: bool) -> Dictionary:
	await fresh()
	var a := fighter("frey", -350 if projectile else -150, -1, true)
	var luna := fighter("luna", 0, -1, true)
	luna.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
	luna.hp = 18.0
	await frames(5)
	luna.skill_two()
	await frames(12)
	require(luna._barrier_up(), "Star Barrier did not open")
	var barrier: float = luna.barrier.hp
	var before: float = luna.hp
	# Compare the body hit absorbed by the shield with interception at its outer edge.
	if projectile:
		a.skill_one()
	else:
		a.basic_attack()
	for i in 45:
		await physics_frame
		if luna.barrier.hp < barrier:
			break
	var shield_loss: float = barrier - luna.barrier.hp
	var hp_loss: float = before - luna.hp
	var memory: float = luna.last_attacker_timer
	await frames(120)
	var left: float = luna.last_attacker_timer
	# Only the fall is staged. PlayerBase checks the blast line on its next physics tick.
	luna.global_position.y = luna.ringout_y + 1
	await physics_frame
	require(shield_loss > 0 and luna.respawn_count == 1 and luna.is_defeated, "Shield hit and lethal ring-out required")
	return {"shield": shield_loss, "HP": hp_loss, "memory": [memory, left], "KO": a.score,
		"damage": a.damage_dealt, "souls": a.souls}

func tick(card: String) -> Dictionary:
	await fresh()
	var luna := fighter("luna", -400, -1, true)
	var frey := fighter("frey", 0)
	if card != "":
		luna.apply_upgrade(CARDS.find(card))
	frey.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
	await frames(4)
	var hp: float = frey.hp
	luna._spawn_star_beam(Vector2.RIGHT)
	var raw: float = luna.heart_laser.damage_per_tick * luna.attack_power / (100.0 + frey.defense) * frey.incoming_damage_scale
	for i in 8:
		await physics_frame
		if frey.hp < hp:
			break
	var loss: float = hp - frey.hp
	require(move_count(luna, "beam_ticks") == 1, "Expected one live laser tick")
	return {"attack": luna.attack_power, "raw": raw, "loss": loss, "inflation_pct": (loss / raw - 1) * 100}

func economy() -> void:
	var early := await ringout(0.0)
	var mid := await ringout(155.0)
	var shield := await barrier_ko(false)
	var intercepted := await barrier_ko(true)
	var base := await tick("")
	# Both stat cards grant the same growth, only Power changes the damage multiplier.
	var control := await tick("sky_step")
	var power := await tick("power")
	require(near(power.attack / control.attack, 1.12), "Power growth control failed")
	observe("P0-5", {"ringout": unpaid(early) and unpaid(mid),
		"shield_KO": shield.HP == 0 and shield.damage == 0 and shield.KO == 1,
		"floor": base.raw < 1 and near(base.loss, 1.0) and near(power.loss, control.loss)},
		{"early": early, "mid": mid, "shield": shield, "projectile_control": intercepted,
		"beam": base, "one_pick": control, "power": power})

func unpaid(sample: Dictionary) -> bool:
	return sample.damage == 0 and sample.souls == 0 and sample.fraction == 0
