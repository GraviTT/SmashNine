extends "res://tests/analysis/phase15_repro/probe_tree.gd"

const ATTACK := preload("res://scripts/Attack.gd")
const BULLET := preload("res://characters/xion/XionBullet.gd")
const WARD := preload("res://characters/yuki/YukiGrandWard.gd")
const TALISMAN := preload("res://characters/yuki/YukiTalisman.gd")

func run_cases() -> void:
	expected = ["P0-3a", "P0-3b", "P0-3c", "P0-3d"]
	await brave_lock()
	await armor()
	await landing()
	await stacked_hits()

func brave_lock() -> void:
	await fresh()
	var luna := fighter("luna", 0, -1, true)
	await frames(5)
	luna.ultimate()
	await frames(80)
	require(luna.transformed and luna._can_start_attack(), "Brave Luna not ready")
	var xion := fighter("xion", 14)
	luna.ultimate()
	var startup: float = luna.attack_startup
	var epoch: int = luna.action_epoch
	var pin_frame := -1
	xion.skill_three()
	for i in 9:
		await physics_frame
		if luna.is_pinned() and pin_frame < 0:
			pin_frame = i + 1
	require(pin_frame > 0 and pin_frame / 60.0 < startup, "Double missed beam startup")
	var canceled: bool = luna.action_epoch != epoch
	await frames(390)
	var flags := [luna.transformed, luna.transformation_finishing, luna.transformation_timer]
	var ready: bool = luna._can_start_attack()
	var casts: int = luna.heart_laser_cast_id
	luna.ultimate()
	var retry: bool = luna.heart_laser_cast_id != casts
	var stuck: bool = flags == [true, true, 0.0] and not luna.is_pinned() and not is_instance_valid(luna.heart_laser)
	luna.reset_for_map(Vector2.ZERO, [] as Array[Vector2])
	observe("P0-3a", {"stuck_past_duration": stuck and canceled and ready and not retry},
		{"pin_frame": pin_frame, "epoch_changed": canceled, "after_frames": 399, "flags": flags,
		"action_ready": ready, "I_restarted": retry, "transformed_after_reset": luna.transformed})

func wave_trial(laser: bool) -> Dictionary:
	await fresh()
	var frey := fighter("frey", 500, -1, true)
	frey.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
	var luna := fighter("luna", 0)
	await frames(5)
	var waves: Array = []
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n.get_script() == ATTACK:
			waves.append(Engine.get_physics_frames()))
	frey.ultimate()
	var armor_start: float = frey.ultimate_armor_timer
	require(frey.attack_startup > 0.0 and frey.is_on_floor(), "Frey pre-light failed")
	if laser:
		luna._spawn_star_beam(Vector2.RIGHT)
	var peak := 0.0
	var active := 0.0
	var absorbed := false
	for i in 36:
		await physics_frame
		if i == 8:
			require(frey.ultimate_pulling, "Frey light failed")
		if frey.hitstun_timer > peak:
			peak = frey.hitstun_timer
			active = frey.ultimate_armor_timer
			absorbed = frey.last_hit_absorbed
	return {"initial_armor": armor_start, "armor_at_peak": active, "absorbed": absorbed, "peak": peak,
		"ticks": move_count(luna, "beam_ticks"), "waves": waves.size(), "hp_lost": frey.max_hp - frey.hp,
		"cooldown": frey.ultimate_cooldown_timer, "pull_ended": not frey.ultimate_pulling}

func armor() -> void:
	var control := await wave_trial(false)
	var laser := await wave_trial(true)
	require(control.waves == 2 and laser.ticks > 0, "Need a grounded wave pair and a laser hit")
	observe("P0-3b", {"stun_in_armor": laser.absorbed and laser.armor_at_peak > 0 and laser.peak > 0,
		"canceled": laser.waves == 0 and laser.pull_ended and laser.cooldown > 0},
		{"control": control, "laser": laser})

func land_cast(id: String) -> Node:
	await fresh()
	var p := fighter(id, 0, -3, true)
	p.velocity.y = 240.0
	require(not p.is_on_floor(), "Must begin airborne")
	p.ultimate()
	p.set_meta("cast_lock", p.attack_lock_timer)
	await physics_frame
	require(p.is_on_floor(), "Expected landing on first tick")
	p.set_meta("landing_lock", p.attack_lock_timer)
	await frames(5)
	p.set_meta("lock_after_5", p.attack_lock_timer)
	return p

func landing() -> void:
	var shots := {}
	var checks := {}
	for code in [KEY_J, KEY_K, KEY_L]:
		var x := await land_cast("xion")
		var bullets: Array = []
		arena.child_entered_tree.connect(func(n: Node) -> void:
			if n.get_script() == BULLET:
				bullets.append(Engine.get_physics_frames()))
		key(KEY_D, true)
		await frames(15)
		key(KEY_D, false)
		var ratio: float = x.velocity.x / x.speed
		var name: String = OS.get_keycode_string(code).to_lower()
		var before := bullets.size()
		tap(code)
		await frames(9)
		var action: bool = move_count(x, name) == 1
		var effect: bool = x.ammo < x.magazine_size() if code != KEY_K else x.roll_cooldown_timer > 0
		shots[name] = {"lock": [x.get_meta("cast_lock"), x.get_meta("landing_lock"), x.get_meta("lock_after_5")],
			"speed_ratio": ratio, "accepted": action, "ammo": x.ammo, "roll": x.roll_cooldown_timer,
			"barrage": x.barrage_timer, "new_bullets": bullets.size() - before}
		checks["xion_" + name] = action and effect and x.is_barraging() and bullets.size() > before
		checks["speed"] = near(ratio, 0.4 / 0.48)
	var y := await land_cast("yuki")
	var spawned: Array = []
	var start := Engine.get_physics_frames() - 6
	arena.child_entered_tree.connect(func(n: Node) -> void:
		if n.get_script() == TALISMAN or n.get_script() == WARD:
			spawned.append({"cast": "J" if n.get_script() == TALISMAN else "I",
				"frame": Engine.get_physics_frames() - start, "lock": y.attack_lock_timer, "serial": y.attack_serial}))
	# Start J at frame 16 so that its recovery is still in progress at the original 0.52 s deadline.
	await frames(10)
	tap(KEY_J)
	await frames(22)
	checks["yuki_overlap"] = spawned.size() == 2 and spawned[0].cast == "J" and spawned[1].cast == "I" and spawned[1].lock > 0
	observe("P0-3c", checks, {"xion": shots, "yuki": spawned, "yuki_lock": [
		y.get_meta("cast_lock"), y.get_meta("landing_lock"), y.get_meta("lock_after_5")]})

func seals(both: bool) -> Dictionary:
	await fresh()
	var a := fighter("yuki", -145)
	var b := fighter("yuki", 145)
	b.facing = -1
	var victim := fighter("frey", 0)
	victim.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
	var hits := {"a": 0.0, "b": 0.0}
	victim.damaged.connect(func(_who: Node, amount: float, by: Node, _kind: String) -> void:
		hits["a" if by == a else "b"] += amount)
	await frames(5)
	if both:
		a.skill_one()
	b.skill_one()
	# Let the placement recovery end before activating either seal.
	await frames(ceili(b.attack_lock_timer * Engine.physics_ticks_per_second) + 1)
	require(b.seals.size() == 1 and (not both or a.seals.size() == 1), "Seal placement failed")
	var burst: Array = []
	b.seals[0].removed.connect(func(seal: Node) -> void:
		burst.append({"id": seal.activation_id, "elapsed": seal.active_elapsed,
			"distance": seal.global_position.distance_to(victim.global_position), "radius": seal.BURST_RADIUS}))
	if both:
		a.skill_two()
	b.skill_two()
	await frames(55)
	require(b.activation_id == 1 and (not both or a.activation_id == 1), "Seal activation failed")
	require(burst.size() == 1 and burst[0].id == 1 and burst[0].distance < burst[0].radius, "B did not burst in range")
	return {"B_burst": burst, "hits": hits, "ids": [a.activation_id, b.activation_id], "loss": victim.max_hp - victim.hp}

func stacked_hits() -> void:
	var solo := await seals(false)
	var pair := await seals(true)
	require(solo.hits.b > 0 and pair.loss > 0, "Seals missed")
	await fresh()
	var luna := fighter("luna", -500)
	var victim := fighter("frey", 0)
	await frames(5)
	victim.apply_star_mark(luna, 6.0)
	luna._burst_star_marks()
	var mark: float = victim.hitstun_timer
	await frames(6)
	var before: float = victim.hitstun_timer
	victim.apply_hit(luna, 6, 300, Vector2.RIGHT)
	var after: float = victim.hitstun_timer
	require(near(mark, 3.0), "Luna mark did not stun")
	observe("P0-3d", {"burst_collision": pair.hits.b == 0 and near(solo.hits.b, pair.hits.a),
		"shorter_stun": after < before and after > 0},
		{"B_only": solo, "A_then_B": pair, "mark_pre_post": [mark, before, after], "icon_timer": victim.status_stun_timer})
