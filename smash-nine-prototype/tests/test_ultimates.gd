extends SceneTree
## Ultimates (routine 2026-10-08): a real cast emits ultimate_cast once and opens the
## character's ultimate window (follow-up presses do not re-emit); hits inside the window
## get the longer hitstop except for rapid repeats on the same target (D60).
## The HUD cut-in shows the caster and fades out.
## Codex QA-12 findings: a map move ends the window; Yuki's ward ends with Yuki and its hits
## signal like a strike.

const MAIN_SCENE := "res://scenes/Main.tscn"
const PLAYER_FACTORY := preload("res://scripts/PlayerFactory.gd")
const CHARACTER_REGISTRY := preload("res://characters/CharacterRegistry.gd")
const VFX := preload("res://scripts/Vfx.gd")
const ART_SETTINGS := preload("res://scripts/ArtSettings.gd")
const CATCHER := preload("res://tests/support/error_catcher.gd")
const FRAME_WATCHDOG := preload("res://tests/support/frame_watchdog.gd")

var arena: Node2D
var failed := false

func _initialize() -> void:
	FRAME_WATCHDOG.start(self, 60.0, "Ultimate tests timed out")
	call_deferred("_run")

func _run() -> void:
	var catcher := CATCHER.new()
	OS.add_logger(catcher)
	arena = Node2D.new()
	root.add_child(arena)
	var tests := [_test_cast_signal_and_window, _test_ultimate_hitstop, _test_hitstop_pairs,
		_test_beam_stack, _test_window_ends_on_map_move, _test_yuki_ward_lifecycle,
		_test_cutin, _test_effects, _test_attack_art, _test_nova_pull]
	for test in tests:
		await test.call()
	arena.queue_free()
	await process_frame
	OS.remove_logger(catcher)
	for line in catcher.take():
		_fail(line)
	if failed:
		quit(1)
		return
	print("Ultimate tests passed (%d cases)" % tests.size())
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	failed = true

func _fighter(character_id: String, player_id: int, at: Vector2) -> Node:
	var fighter: Node = PLAYER_FACTORY.create(character_id)
	arena.add_child(fighter)
	fighter.global_position = at
	fighter.setup(CHARACTER_REGISTRY.get_characters()[character_id], player_id, false)
	fighter.ringout_y = 100000.0
	fighter.set_physics_process(false)
	return fighter

func _test_cast_signal_and_window() -> void:
	var characters := CHARACTER_REGISTRY.get_characters()
	for id in CHARACTER_REGISTRY.get_character_ids():
		var fighter := _fighter(id, 1, Vector2(0, 0))
		var casts: Array = []
		fighter.ultimate_cast.connect(func(player: Node) -> void: casts.append(player))
		fighter.ultimate()
		if casts.size() != 1 or not is_equal_approx(fighter.ultimate_window_timer, float(characters[id].ultimate_window)):
			_fail("%s: a cast should emit once and open a %.1f s window (casts %d, window %.2f)" % [id, float(characters[id].ultimate_window), casts.size(), fighter.ultimate_window_timer])
		if str(fighter.ultimate_name) == "" or str(fighter.ultimate_name) == "Ultimate":
			_fail("%s has no ultimate name" % id)
		# Follow-up presses (Nova's stages, Luna's laser) or a press on cooldown: no new cast.
		fighter.attack_lock_timer = 0.0
		fighter.ultimate()
		if casts.size() != 1:
			_fail("%s: a second press emitted another cast" % id)
		fighter.queue_free()
		await process_frame
		if failed:
			return

func _test_ultimate_hitstop() -> void:
	var attacker := _fighter("frey", 1, Vector2(0, 0))
	var victim := _fighter("yuki", 2, Vector2(60, 0))
	victim.apply_hit(attacker, 5.0, 200.0, Vector2.RIGHT)
	var normal: float = victim.hitstop_timer
	attacker.ultimate_window_timer = 1.0
	victim.hitstop_timer = 0.0
	victim.hitstun_timer = 0.0
	victim.apply_hit(attacker, 5.0, 200.0, Vector2.RIGHT)
	if victim.hitstop_timer <= normal * 1.5:
		_fail("Hits inside an ultimate window should freeze longer (%.3f vs %.3f)" % [victim.hitstop_timer, normal])
	var hits: Array = []
	attacker.ultimate_hit.connect(func(_p: Node, _at: Vector2) -> void: hits.append(true))
	attacker.on_attack_landed(Vector2.ZERO, 5.0, 200.0)
	if hits.size() != 1 or attacker.hitstop_timer <= attacker.ATTACKER_HITSTOP * 1.5:
		_fail("An ultimate hit should signal once and give the attacker the longer hitstop")
	attacker.queue_free()
	victim.queue_free()
	await process_frame

## Check both timers in the hit's own frame, before either fighter can use any of it.
func _check_hit(attacker: Node, target: Node, scale: float, label: String, launch := false) -> void:
	if launch:
		target.apply_forced_launch_hit(attacker, 1.0, Vector2.RIGHT * 70.0, 0.1, 70.0, Vector2.RIGHT)
	else:
		target.apply_hit(attacker, 1.0, 70.0, Vector2.RIGHT)
	attacker.on_attack_landed(target.global_position, 1.0, 70.0)
	if not is_equal_approx(target.hitstop_timer, 0.065 * scale) or not is_equal_approx(attacker.hitstop_timer, 0.045 * scale):
		_fail("%s: expected %.1fx, got victim %.3f and attacker %.3f" % [label, scale, target.hitstop_timer, attacker.hitstop_timer])

func _test_hitstop_pairs() -> void:
	var caster := _fighter("luna", 1, Vector2.ZERO)
	var other := _fighter("luna", 2, Vector2(200, 0))
	var target := _fighter("frey", 3, Vector2(400, 0))
	var second := _fighter("frey", 4, Vector2(600, 0))
	for fighter in [caster, target]:
		fighter.is_dummy = true
		fighter.set_physics_process(true)
	await physics_frame
	_check_hit(caster, target, 1.0, "normal hit")
	caster.ultimate_window_timer = 3.0
	other.ultimate_window_timer = 3.0
	_check_hit(caster, target, 2.2, "first ultimate hit")
	for frame in 9:
		await physics_frame
	_check_hit(other, target, 2.2, "different attacker")
	other.free()
	_check_hit(caster, second, 2.2, "different target")
	_check_hit(caster, target, 1.0, "repeat after interleaved hits", true)
	for frame in 18:
		await physics_frame
	_check_hit(caster, target, 1.0, "exactly 0.3 s since the launch")
	for frame in 19:
		await physics_frame
	_check_hit(caster, target, 2.2, "more than 0.3 s including hitstop")
	caster.ultimate_window_timer = 0.0
	_check_hit(caster, target, 1.0, "outside the window")
	caster.ultimate_window_timer = 1.0
	_check_hit(caster, target, 2.2, "reopened window")
	caster.ultimate()
	_check_hit(caster, target, 2.2, "new cast")
	caster.queue_free()
	target.queue_free()
	second.queue_free()
	await process_frame

## Twenty 0.15 s beam hits. Read the speed carried INTO each hit like ult_rule_probe.gd.
func _test_beam_stack() -> void:
	var luna := _fighter("luna", 1, Vector2.ZERO)
	var target := _fighter("frey", 2, Vector2(400, 0))
	target.incoming_damage_scale = 0.26
	luna.ultimate_window_timer = luna.ultimate_window
	for fighter in [luna, target]:
		fighter.is_dummy = true
		fighter.set_physics_process(true)
	var peak := 0.0
	var short_hits := 0
	var hits: Array[Vector2] = []
	luna.ultimate_hit.connect(func(_caster: Node, at: Vector2) -> void: hits.append(at))
	await physics_frame
	for tick in 20:
		if tick > 0:
			for frame in roundi(luna.BEAM_TICK * Engine.physics_ticks_per_second):
				await physics_frame
		peak = maxf(peak, target.knockback_velocity.length())
		if not target.apply_hit(luna, luna.BEAM_TICK_DAMAGE, luna.BEAM_TICK_KNOCKBACK, Vector2.RIGHT):
			_fail("Beam tick %d missed" % tick)
		luna.on_attack_landed(target.global_position, luna.BEAM_TICK_DAMAGE, luna.BEAM_TICK_KNOCKBACK)
		if is_equal_approx(target.hitstop_timer, 0.065) and is_equal_approx(luna.hitstop_timer, 0.045):
			short_hits += 1
	print("Beam: %d short hits, peak carried knockback %.2f px/s" % [short_hits, peak])
	if hits.size() != 20:
		_fail("All beam ticks should still signal ultimate_hit")
	if short_hits != 19 or peak <= 0.0 or peak >= 200.0:
		_fail("Expected 19 short repeats and less than two ticks of carried knockback")
	luna.queue_free()
	target.queue_free()
	await process_frame

func _test_window_ends_on_map_move() -> void:
	var fighter := _fighter("frey", 1, Vector2.ZERO)
	fighter.ultimate_window_timer = 1.25
	var points: Array[Vector2] = [Vector2.ZERO]
	fighter.reset_for_map(Vector2.ZERO, points)
	var hits: Array = []
	fighter.ultimate_hit.connect(func(_p: Node, _at: Vector2) -> void: hits.append(true))
	fighter.on_attack_landed(Vector2.ZERO, 5.0, 200.0)
	if fighter.ultimate_window_timer > 0.0 or not hits.is_empty():
		_fail("A map move should end the ultimate window (timer %.2f, ultimate hits %d)" % [fighter.ultimate_window_timer, hits.size()])
	fighter.queue_free()
	await process_frame

func _test_yuki_ward_lifecycle() -> void:
	var yuki := _fighter("yuki", 1, Vector2.ZERO)
	var victim := _fighter("frey", 2, Vector2(40, 0))
	var ward := Node2D.new()
	ward.set_script(load("res://characters/yuki/YukiGrandWard.gd"))
	arena.add_child(ward)
	ward.global_position = Vector2.ZERO
	ward.configure(yuki, yuki.realm_index)
	# A landed pulse inside the window signals ultimate_hit (camera shake) once.
	yuki.ultimate_window_timer = 3.0
	var hits: Array = []
	yuki.ultimate_hit.connect(func(_p: Node, _at: Vector2) -> void: hits.append(true))
	ward._pulse(false)
	if hits.size() != 1:
		_fail("A ward pulse that lands should signal ultimate_hit once (got %d)" % hits.size())
	# Yuki defeated: the ward does no more damage and goes away.
	yuki.is_defeated = true
	victim.hitstun_timer = 0.0
	victim.hitstop_timer = 0.0
	var hp_before: float = victim.hp
	ward._pulse(false)
	await physics_frame
	await physics_frame
	if victim.hp < hp_before or (is_instance_valid(ward) and not ward.is_queued_for_deletion()):
		_fail("Yuki's ward should end when Yuki is defeated (damage %.2f, ward alive %s)" % [hp_before - victim.hp, is_instance_valid(ward)])
	yuki.queue_free()
	victim.queue_free()
	await process_frame

func _test_cutin() -> void:
	var main: Node = load(MAIN_SCENE).instantiate()
	main.bots_only = true
	main.player_count = 2
	root.add_child(main)
	await process_frame
	var caster: Node = main.players[0]
	main._set_map(caster.realm_index)
	# Bots are fighting, so a press can be refused (hitstun, attack lock): test the wiring and
	# the handler directly.
	if not caster.ultimate_cast.is_connected(main._on_ultimate_cast):
		_fail("Main should listen to every fighter's ultimate_cast")
	# The other bots keep fighting; none may cast its own ultimate (a new cut-in) during the
	# check (flaked once in run_all, 2026-10-08).
	for fighter in main.players:
		fighter.ultimate_cooldown_timer = 100.0
	main._on_ultimate_cast(caster)
	await process_frame
	if not main.hud.cutin_root.visible or main.hud.cutin_title.text != str(caster.ultimate_name).to_upper():
		_fail("Casting on screen should show the cut-in with the ultimate name")
	await create_timer(1.2).timeout
	if main.hud.cutin_root.visible:
		_fail("The cut-in should be gone after about a second")
	main.queue_free()
	await process_frame

## Every ultimate effect strip plays with its frame count in the original style; the plain
## style (F2) falls back to the old shapes.
func _test_effects() -> void:
	for effect in VFX.SPECS:
		# The code drawing was picked, or the art is not picked yet: no strip, so the caller draws its own.
		if effect in VFX.CODE_DRAWN or effect in VFX.PENDING_ART:
			if VFX.spawn(arena, effect, Vector2.ZERO) != null:
				_fail("Effect %s is listed as code-drawn or pending but drew art: drop it from its Vfx list" % effect)
				return
			continue
		var sprite := VFX.spawn(arena, effect, Vector2.ZERO)
		if sprite == null or sprite.sprite_frames.get_frame_count(&"play") != int(VFX.SPECS[effect][0]):
			_fail("Effect %s did not load with %d frames" % [effect, int(VFX.SPECS[effect][0])])
			return
		sprite.queue_free()
	ART_SETTINGS.style = ART_SETTINGS.STYLE_PROTOTYPE
	var plain := VFX.spawn(arena, "frey_ult_wave", Vector2.ZERO)
	ART_SETTINGS.style = ART_SETTINGS.STYLE_ORIGINAL
	if plain != null:
		_fail("The plain style should not draw effect art")
	await process_frame

## Melee hits draw the character's slash strip (CODEX-ART-13) and hide the coloured
## rectangle; the plain style (F2) keeps the rectangle and draws no art.
func _test_attack_art() -> void:
	var frey := _fighter("frey", 1, Vector2(0, 0))
	var points: Array[Vector2] = [Vector2(14, -34), Vector2(58, -32)]
	frey._spawn_sweeping_attack(Vector2(42, 34), points, 1.0, 10.0, Vector2.RIGHT, Color.WHITE, 0.2)
	var attack := _last_attack()
	var slash := arena.find_child("Vfx_frey_slash", true, false)
	if attack == null or slash == null or attack.get_node("Visual").visible:
		_fail("A melee hit should draw frey_slash and hide its rectangle (attack %s, slash %s)" % [attack, slash])
	ART_SETTINGS.style = ART_SETTINGS.STYLE_PROTOTYPE
	frey._spawn_sweeping_attack(Vector2(42, 34), points, 1.0, 10.0, Vector2.RIGHT, Color.WHITE, 0.2)
	var plain := _last_attack()
	ART_SETTINGS.style = ART_SETTINGS.STYLE_ORIGINAL
	if plain == null or not plain.get_node("Visual").visible:
		_fail("The plain style should keep the hit rectangle")
	frey.queue_free()
	await process_frame

func _last_attack() -> Node:
	var found: Node = null
	for child in arena.get_children():
		if child is Area2D and child.get("art_drawn") != null:
			found = child
	return found

## Nova's sphere (D47) catches a nearby opponent and swings it round; her launch drops it.
func _test_nova_pull() -> void:
	var nova := _fighter("nova", 1, Vector2(0, 0))
	var victim := _fighter("frey", 2, Vector2(200, 0))
	nova._sphere_start()
	nova._update_sphere(0.1)
	if not nova.sphere_caught.has(victim):
		_fail("Nova's sphere should catch a nearby opponent")
	nova._begin_ultimate_orbit()
	nova._begin_ultimate_launch(Vector2.RIGHT)
	if not nova.sphere_falling:
		_fail("Nova's launch should drop the sphere")
	nova._reset_nova_state()
	nova.ultimate_phase = nova.ULTIMATE_NONE
	nova.queue_free()
	victim.queue_free()
	await process_frame
