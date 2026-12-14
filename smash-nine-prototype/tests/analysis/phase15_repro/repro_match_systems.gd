extends "res://tests/analysis/phase15_repro/probe_tree.gd"

const ART := preload("res://scripts/ArtSettings.gd")
const MAIN := preload("res://scripts/Main.gd")
const STAR := preload("res://characters/luna/LunaStar.gd")
const STORY := preload("res://scripts/story/StoryCatalog.gd")
const MONSTER := preload("res://scripts/RealmMonster.gd")
var layout := LAYOUT.new()

func run_cases() -> void:
	expected = ["P0-6a", "P0-6b", "P1-mid", "P1-16", "P1-17", "P1-18", "P1-extra"]
	await random_streams()
	await roster_and_crystal()
	await portals()
	await bot_aim()
	await collapse()
	await extras()

func sample_rng(n := 3) -> Array[float]:
	var values: Array[float] = []
	for i in n:
		values.append(randf())
	return values

func stream_offset(reference: Array[float], sample: Array) -> int:
	for i in range(reference.size() - sample.size() + 1):
		if reference.slice(i, i + sample.size()) == sample:
			return i
	return -1

func shot(style: String) -> Dictionary:
	ART.style = style
	await fresh()
	var x := fighter("xion", 0, -1, true)
	await frames(4)
	seed(SEED)
	x.basic_attack()
	await frames(6)
	var values := sample_rng()
	var pellets := 0
	for child in arena.get_children():
		if child is Line2D:
			pellets += 1
	require(x.ammo == x.magazine_size() - 1, "J did not fire")
	return {"next": values, "pellets": pellets, "ammo": x.ammo}

func random_streams() -> void:
	await fresh()
	var p := fighter("frey", 150, -70, true)
	var start: Vector2 = p.global_position
	var at := start + Vector2(50, -32)
	seed(SEED)
	var reference := sample_rng(32)
	# Matched visual control includes the slash's random rotation but omits position shake.
	seed(SEED)
	p._spawn_hit_effect(at, 8.0, 300.0)
	p._spawn_hit_slash(at, 300.0)
	var effects := sample_rng()
	seed(SEED)
	p.on_attack_landed(at, 8.0, 300.0)
	var after: Vector2 = p.global_position
	var hit := sample_rng()
	var saved := ART.style
	var original := await shot(ART.STYLE_ORIGINAL)
	var prototype := await shot(ART.STYLE_PROTOTYPE)
	ART.style = saved
	var skips := [stream_offset(reference, effects), stream_offset(reference, hit),
		stream_offset(reference, original.next), stream_offset(reference, prototype.next)]
	observe("P0-6a", {"shift": not after.is_equal_approx(start), "shake_rng": effects != hit,
		"art_rng": original.next != prototype.next}, {"start": start, "end": after, "distance": start.distance_to(after),
		"baseline": reference.slice(0, 3), "fx_only": effects, "hit": hit, "original": original,
		"prototype": prototype, "offsets": skips})

func roster_and_crystal() -> void:
	await fresh(false)
	var main := MAIN.new()
	main.match_seed = SEED
	main.player_count = 8
	arena.add_child(main)
	# Keep the real Main signal connections but advance the match clock explicitly.
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var samples: Array = []
	var yuki := 0
	var xion := 0
	for s in range(SEED, SEED + 5):
		for p in main.players:
			p.queue_free()
		main.players.clear()
		main.hazards.combatants.clear()
		main.director.setup(main.layout)
		main.match_seed = s
		main._body_rng.seed = s
		seed(s)
		main._spawn_players("frey")
		var ids: Array[String] = []
		var opponents: Array[String] = []
		var realm: int = main.players[0].realm_index
		for p in main.players:
			ids.append(p.character_id)
			if not p.is_human and p.realm_index == realm:
				opponents.append(p.character_id)
		require(ids.size() == 8 and ids[0] == "frey" and opponents.size() == 1, "Roster fixture incomplete")
		yuki += int(opponents[0] == "yuki")
		xion += int(ids.has("xion"))
		samples.append({"seed": s, "p1_realm": realm, "opponent": opponents[0], "roster": ids})
	observe("P0-6b", {"paired": yuki == 5, "omitted": xion == 0}, {"pairs": yuki, "xion": xion, "seeds": samples})
	await frames(2)
	var d: Node = main.director
	var spawner: Node = main.soul_crystal_spawner
	spawner.sync_playable_realms(d.get_playable_indices())
	d.advance(119.0)
	var mid := 1
	var old: Node = spawner.get_crystal(mid)
	var attacker: Node = main.players[0]
	layout.assign_combatant(attacker, mid)
	attacker.global_position = old.global_position + Vector2(-50, 0)
	var old_id := old.get_instance_id()
	for i in old.HITS_TO_BREAK:
		old.apply_hit(attacker, 10, 0, Vector2.RIGHT)
	require(not is_instance_valid(spawner.get_crystal(mid)), "Crystal did not break")
	await frames(60)
	var missing := not is_instance_valid(spawner.get_crystal(mid))
	var signals: Array = []
	d.realm_state_changed.connect(func(realm: int, state: String) -> void:
		signals.append([realm, state, is_instance_valid(spawner.get_crystal(mid))]))
	d.advance(1.0)
	var replacement: Node = spawner.get_crystal(mid)
	var replaced := is_instance_valid(replacement) and replacement.get_instance_id() != old_id
	require(missing and signals.size() == 4, "Expected 4 corner signals with no pre-warning respawn")
	observe("P1-17", {"early_respawn": replaced and d.match_elapsed == 120.0},
		{"realm": layout.get_realm(mid).name, "broken": 119, "delay": spawner.RESPAWN_DELAY, "missing_before": missing,
		"clock": d.match_elapsed, "new_instance": replaced, "signals": signals, "midgard_state": d.get_state(mid)})

func new_director() -> Node:
	var d := DIRECTOR.new()
	arena.add_child(d)
	d.setup(layout)
	return d

func portals() -> void:
	await fresh(false)
	var d := new_director()
	var samples := {}
	for second in [149, 150, 155, 185, 209, 210]:
		d.advance(second - d.match_elapsed)
		var by_realm := {}
		var total := 0
		for realm in d.get_playable_indices():
			var count := layout.get_portals(realm, Callable(d, "get_state")).size()
			by_realm[realm] = count
			total += count
		samples[second] = {"portals": by_realm, "total": total}
	require(samples[149].total > 0 and samples[210].total > 0, "Missing open controls")
	var checks := {}
	for second in [150, 155, 185, 209]:
		checks[str(second)] = samples[second].portals.size() == 4 and samples[second].total == 0
	observe("P1-mid", checks, samples)

func bot_aim() -> void:
	await fresh()
	var luna := fighter("luna", 0)
	var target := fighter("frey", 95, 145)
	target.set_physics_process(false)
	await frames(5)
	require(luna.is_on_floor() and not luna.is_human, "Need grounded AI Luna")
	var ai: RefCounted = luna.ai_controller
	ai.target = target
	var aim: Vector2 = ai._attack_aim(luna, "basic")
	require(aim.x > 0.2 and aim.y > 0.45, "Expected a diagonal target")
	var before: int = luna.facing
	ai._apply_intent(luna, {"attack": "basic", "aim": aim})
	var facing: int = luna.facing
	await frames(8)
	var star: Node
	for child in arena.get_children():
		if child.get_script() == STAR:
			star = child
	if star == null:
		require(false, "Star not found after J")
		return
	var velocity: Vector2 = star.direction * star.speed
	var start: Vector2 = star.global_position
	await frames(6)
	var displacement := start.distance_to(star.global_position)
	observe("P1-16", {"facing": facing == 0, "stopped": velocity == Vector2.ZERO and near(displacement, 0)},
		{"aim": aim, "before": before, "after": facing, "velocity": velocity, "speed": star.speed, "travel_6f": displacement})

func collapse() -> void:
	await fresh(false)
	var d := new_director()
	var a := fighter("frey", 250, 300, true)
	var b := fighter("yuki", 450, 300, true)
	for p in [a, b]:
		layout.assign_combatant(p, 0)
		d.register_combatant(p)
	a.hp = 20.0
	b.hp = 25.0
	var trace: Array = []
	d.phase_changed.connect(func(phase: String) -> void: trace.append(phase))
	d.advance(120.0)
	d.advance(30.0)
	require(d.winner == b and a.is_defeated and d.get_alive_combatants().size() == 1, "Collapse finish required")
	observe("P1-18", {"overwritten": d.match_over and d.phase != DIRECTOR.PHASE_OVER},
		{"over": d.match_over, "final": d.phase, "trace": trace, "hp": [a.hp, b.hp], "winner": b.character_id})

func extras() -> void:
	await fresh()
	var rio := fighter("rio", -600)
	var jumps := [rio.max_air_jumps]
	rio.apply_upgrade(CARDS.find("sky_step"))
	jumps.append(rio.max_air_jumps)
	var offered := CARDS.available(rio.upgrades, "rio").has(CARDS.find("sky_step"))
	rio.apply_upgrade(CARDS.find("sky_step"))
	jumps.append(rio.max_air_jumps)
	var control := fighter("frey", -250)
	var anchor := fighter("frey", 0)
	control.apply_upgrade(CARDS.find("sky_step"))
	anchor.apply_upgrade(CARDS.find("anchor"))
	await frames(5)
	for p in [control, anchor]:
		p.apply_hit(rio, 10, 300, Vector2.RIGHT)
	var v0: float = control.knockback_velocity.length()
	var v1: float = anchor.knockback_velocity.length()
	require(v0 > 0 and near(control.hp, anchor.hp), "Unmatched knockback controls")
	var reduction := (1.0 - v1 / v0) * 100.0
	await fresh()
	var stage := STORY.stage(7)
	var spec: Dictionary = stage.waves[0][0]
	var nova := fighter("nova", 0, -1, true)
	nova.realm_index = stage.realm
	var boss := MONSTER.new()
	boss.setup("mossling", stage.realm, Vector2(200, -1), spec.skin)
	boss.make_boss()
	boss.hostile = spec.hostile
	arena.add_child(boss)
	boss.set_realm_active(true)
	await frames(6)
	var y0 := boss.global_position.y
	nova.skill_two()
	await frames(54)
	var rise := y0 - boss.global_position.y
	require(spec.kind == "boss" and boss.is_boss and is_instance_valid(nova.field), "Stage 7 boss or field missing")
	observe("P1-extra", {"sky": offered and jumps == [2, 3, 3], "anchor": near(reduction, 13.04348, 0.01),
		"boss": boss.is_floating() and rise > 0},
		{"sky_available": offered, "jumps": jumps, "knockback": [v0, v1], "reduction_pct": reduction,
		"boss": spec.skin, "boss_hp": boss.max_hp, "float_timer": boss.gravity_float_timer, "rise": rise})
