extends "res://tests/analysis/phase15_repro/probe_tree.gd"

const MAIN := preload("res://scripts/Main.gd")
var layout := LAYOUT.new()
var portal: Dictionary
var host: MAIN

func run_cases() -> void:
	expected = ["P0-1", "P0-2a", "P0-2b", "P0-2c"]
	await fresh(false)
	var game := MAIN.new()
	game.match_seed = SEED
	game.player_count = 2
	root.add_child(game)
	game._start_match("frey")
	game.players[1].is_dummy = true
	for monster in get_nodes_in_group("realm_monsters"):
		monster.process_mode = Node.PROCESS_MODE_DISABLED
	await frames(3)
	await dummy_rewards(game)
	await sphere_portal(game)
	# Retain the real Q handler and map, isolating the later experiments from the first fight.
	host = game
	host.process_mode = Node.PROCESS_MODE_DISABLED
	for player in host.players:
		player.queue_free()
	host.players.clear()
	# Rio targets group members even when their processing is disabled.
	for monster in get_nodes_in_group("realm_monsters"):
		monster.remove_from_group("realm_monsters")
	await reset_probe()
	var cut := await rio_probe("cut")
	var burst := await rio_probe("burst")
	var mana := await rio_probe("mana")
	observe("P0-2c", {"ultimate_blink": cut.travel > 2000, "remote_burst": burst.loss > 0,
		"mana_blink": mana.travel > 2000, "I_and_K_damage": cut.loss > 0 and mana.loss > 0}, {"I": cut, "timeout": burst, "K": mana})
	host.queue_free()

func dummy_rewards(game: Node) -> void:
	var p: Node = game.players[0]
	require(p.is_human and game.practice_session == null and game.story_session == null, "Normal match required")
	key(KEY_H, true)
	await frames(2)
	key(KEY_H, false)
	var d: Node = game.dummy
	if not is_instance_valid(d):
		observe("P0-1", {"summoned": false}, {"human": p.is_human, "spawned": false})
		return
	# Keep the target at a known offset. Normal damage, scaled to exactly 375 before mitigation.
	p.global_position = game.spawn_points[1]
	d.global_position = p.global_position + Vector2(90, 0)
	var start_hp: float = d.hp
	p._spawn_attack(Vector2(60, 50), Vector2(60, -32), 37500.0 / p.attack_power, 0.0, Vector2.RIGHT, Color.WHITE, 0.10)
	await frames(6)
	var loss: float = start_hp - d.hp
	var dealt: float = p.damage_dealt
	var souls: int = p.souls
	var picks := 0
	for i in 3:
		if game.soul_growth.choose(p, 0):
			picks += 1
	# Soul Drain is an independent precondition, never rely on a particular random offer.
	p.clear_upgrades()
	p.apply_upgrade(CARDS.find("soul_drain"))
	# Shorten the grind, then land a genuine J on the last point of HP.
	d.apply_hit(p, (d.hp - 1.0) * 100.0 / p.attack_power, 0.0, Vector2.RIGHT)
	var tile: Rect2 = game.layout.get_platform_rects(game.current_map_index)[0]
	p.global_position = Vector2(tile.get_center().x - 45, tile.position.y - 1)
	d.global_position = p.global_position + Vector2(90, 0)
	await frames(12)
	var last_hp: float = d.hp
	p.hp = p.max_hp - 40.0
	var hp: float = p.hp
	var score: int = p.score
	p.facing = 1
	tap(KEY_J)
	await frames(16)
	require(move_count(p, "j") == 1 and near(last_hp, 1.0), "J finisher setup failed")
	observe("P0-1", {"unscaled": near(loss, 375.0) and near(dealt, loss) and near(d.incoming_damage_scale, 1.0),
		"rewards": souls == 75 and picks == 3, "KO": d.is_defeated and p.score == score + 1,
		"drain": near(p.hp - hp, 25.0)}, {"dummy_hp": start_hp, "dummy_scale": d.incoming_damage_scale,
		"human_scale": p.incoming_damage_scale, "loss": loss, "damage_dealt": dealt, "souls": souls,
		"chosen": picks, "pre_J": last_hp, "score_delta": p.score - score, "heal": p.hp - hp})
	game._toggle_dummy()
	await frames(2)

func sphere_portal(game: Node) -> void:
	var p: Node = game.players[0]
	for route in game._get_portals_for_realm(0):
		if route.destination == 1:
			portal = route
	var stand: Vector2 = portal.layout.support
	layout.assign_combatant(p, 0)
	p.reset_for_map(stand + Vector2.UP, layout.get_spawn_points(0))
	game._set_map(0)
	var nova: Node = game._add_player("nova", false, stand - Vector2(98, 1), 0)
	nova.is_dummy = true
	await frames(5)
	require(p.is_on_floor() and portal.rect.has_point(p.global_position), "Q must start on the portal")
	nova.ultimate()
	await frames(2)
	var caught: bool = nova.sphere_caught.has(p)
	var inside: bool = portal.rect.has_point(p.global_position) and p.is_on_floor()
	require(caught and inside, "Must be held inside the portal with ground contact")
	var events: Array = []
	p.damaged.connect(func(who: Node, amount: float, _by: Node, kind: String) -> void:
		if kind == "environment":
			events.append({"realm": who.realm_index, "x": who.global_position.x, "loss": amount,
				"origin_dx": absf(who.global_position.x - stand.x)}))
	var before: int = p.respawn_count
	key(KEY_Q, true)
	await physics_frame
	key(KEY_Q, false)
	var entered: Vector2 = p.global_position
	var realm: int = p.realm_index
	await frames(5)
	var pulled: bool = not events.is_empty() and events[0].realm == 1 and events[0].origin_dx < 400.0
	observe("P0-2a", {"caught_crossing": caught and realm == 1, "old_position": pulled,
		"ringout": p.respawn_count > before}, {"held": caught, "inside": inside, "realm": realm,
		"origin_spacing": layout.get_origin(1).x - layout.get_origin(0).x, "entry_x": entered.x,
		"entry_error": entered.distance_to(portal.entry_position), "events": events, "respawns": p.respawn_count - before})

## Deliver a real Q at the portal. Call the normal input handler once in the idle phase,
## with its other match processing disabled so no off-screen AI can affect the measurement.
func cross(p: Node) -> void:
	host.players.assign([p])
	host._set_map(p.realm_index)
	key(KEY_Q, true)
	await process_frame
	require(p.is_human and p.is_on_floor() and portal.rect.has_point(p.global_position), "Out of portal: %s %s floor=%s" % [p.character_id, p.global_position, p.is_on_floor()])
	host._handle_portal_input()
	key(KEY_Q, false)
	require(p.realm_index == 1 and p.global_position.is_equal_approx(portal.entry_position), "Q transfer failed: " + p.character_id)
	host.players.clear()
	await physics_frame

func portal_arena() -> void:
	await fresh(false)
	platform(portal.layout.support, 1300.0)
	platform(portal.entry_position + Vector2(0, 24), 1300.0)

func at_portal(id: String, offset := 0.0, human := false) -> Node:
	var stand: Vector2 = portal.layout.support
	var p := fighter(id, stand.x + offset, stand.y - 1, human)
	layout.assign_combatant(p, 0)
	p.incoming_damage_scale = DIRECTOR.COMBAT_DAMAGE_SCALE
	return p

func reset_probe() -> void:
	await portal_arena()
	var x := at_portal("xion", -180, true)
	await frames(4)
	x.skill_one()
	await frames(24)
	x.skill_two()
	for i in 10:
		await physics_frame
		if x.ammo == 0:
			break
	var reload_start: float = x.reload_timer
	for i in 75:
		await physics_frame
		if x.is_on_floor() and x.velocity.y >= 0:
			break
	var old := [x.ammo, x.reload_timer, x.roll_cooldown_timer]
	require(old[0] == 0 and old[1] > 0 and old[2] > 0, "Failed to start reload and roll cooldown")
	await cross(x)
	var new_state := [x.ammo, x.reload_timer, x.roll_cooldown_timer]
	var capacity: int = x.magazine_size()
	await portal_arena()
	var nova := at_portal("nova", 0.0, true)
	await frames(4)
	nova.skill_two()
	for i in 15:
		await physics_frame
		if nova.field_cooldown_timer > 0:
			break
	var cooldown: float = nova.field_cooldown_timer
	require(cooldown > 0, "Field not cast")
	await cross(nova)
	var after: float = nova.field_cooldown_timer
	await portal_arena()
	var luna := at_portal("luna", 0.0, true)
	await frames(4)
	luna.skill_two()
	for i in 15:
		await physics_frame
		if luna._barrier_up():
			break
	var barrier_cd: float = luna.barrier_cooldown_timer
	require(luna._barrier_up() and barrier_cd > 0, "Barrier not cast")
	await cross(luna)
	var barrier_after: float = luna.barrier_cooldown_timer
	await portal_arena()
	var p := at_portal("frey", 0.0, true)
	var foe := at_portal("yuki", -100)
	var control := at_portal("frey", 350, true)
	var other := at_portal("yuki", 250)
	control.apply_upgrade(CARDS.find("chaser"))
	p.apply_upgrade(CARDS.find("chaser"))
	var base: float = p.speed
	await frames(4)
	foe.apply_hit(p, 10, 650, Vector2.LEFT)
	other.apply_hit(control, 10, 650, Vector2.LEFT)
	var timer: float = p.chaser_timer
	var fast: float = p.speed
	require(near(timer, 2.0) and near(fast / base, 1.3) and near(control.speed, fast), "Chaser trigger failed")
	await cross(p)
	var cleared: float = p.chaser_timer
	await frames(120)
	key(KEY_D, true)
	await frames(20)
	key(KEY_D, false)
	var stale: float = p.speed
	var vx: float = p.velocity.x
	require(near(control.speed, base) and control.realm_index == 0, "Chaser control did not expire")
	# Recalculate with an ordinary card pick. Compare against the new, grown speed.
	p.apply_upgrade(CARDS.find("power"))
	var grown: float = p.base_speed + p.speed_growth * p.soul_picks * p.GROWTH_STEPS_PER_PICK
	var persists: bool = near(p.speed / grown, 1.3)
	observe("P0-2b", {"ammo_reload": new_state[0] == capacity and new_state[1] == 0,
		"roll_and_field": new_state[2] == 0 and after == 0, "barrier": barrier_after == 0,
		"past_expiry": cleared == 0 and near(stale / base, 1.3) and near(vx, stale),
		"survives_stat_refresh": persists}, {"reload_start": reload_start, "ammo_reload_roll": [old, new_state], "field": [cooldown, after],
		"barrier": [barrier_cd, barrier_after], "no_portal_140f": control.speed,
		"timer": [timer, cleared], "speed_base_fast_140f": [base, fast, stale], "vx_140f": vx,
		"post_card_ratio": p.speed / grown})

func rio_probe(mode: String) -> Dictionary:
	await portal_arena()
	var rio := at_portal("rio", -160, true)
	var victim := at_portal("frey", 0.0, true)
	await frames(4)
	if mode == "mana":
		rio.skill_one()
	else:
		rio.ultimate()
	await frames(36)
	var count := 0
	var swords: Array = [rio.thrown_sword] if mode == "mana" else rio.flurry_swords
	for sword in swords:
		if is_instance_valid(sword) and sword.has_target() and sword.stuck_body == victim:
			count += 1
	require(count > 0, "No attached sword for %s" % mode)
	await cross(victim)
	await frames(2)
	var hp: float = victim.hp
	var from: Vector2 = rio.global_position
	var start: float = rio.flurry_timer
	if mode == "cut":
		rio.ultimate()
	elif mode == "mana":
		rio.skill_one()
	var travel := from.distance_to(rio.global_position)
	var wait_frames := 0
	for i in (200 if mode == "burst" else 12):
		await physics_frame
		wait_frames += 1
		if victim.hp < hp:
			break
	return {"stuck": count, "realms": [rio.realm_index, victim.realm_index], "travel": travel,
		"loss": hp - victim.hp, "wait_left": start, "frames": wait_frames, "rio_ringouts": rio.respawn_count}
