extends SceneTree
## Shared fixture. A successful exit means all observations ran, including negative results.
const CATCHER := preload("res://tests/support/error_catcher.gd")
const WATCHDOG := preload("res://tests/support/frame_watchdog.gd")
const FACTORY := preload("res://scripts/PlayerFactory.gd")
const REGISTRY := preload("res://characters/CharacterRegistry.gd")
const CARDS := preload("res://scripts/match/SoulCards.gd")
const DIRECTOR := preload("res://scripts/match/MatchDirector.gd")
const LAYOUT := preload("res://scripts/realms/RealmLayout.gd")
const SEED := 3001
var arena: Node2D
var catcher := CATCHER.new()
var failures: Array[String] = []
var results := {}
var expected: Array[String] = []
var fighter_number := 0

func _initialize() -> void:
	OS.add_logger(catcher)
	WATCHDOG.start(self, 60.0, "Phase 1.5 frame limit")
	call_deferred("_run")

func _run() -> void:
	seed(SEED)
	Engine.time_scale = 1.0
	require(Engine.physics_ticks_per_second == 60, "Requires 60 Hz physics")
	await process_frame
	await run_cases()
	if is_instance_valid(arena):
		arena.queue_free()
	await frames(3)
	require(not expected.is_empty() and results.size() == expected.size(), "Unexpected case count")
	for id in expected:
		require(results.has(id), "Missing case %s" % id)
	failures.append_array(catcher.take())
	OS.remove_logger(catcher)
	for problem in failures:
		push_error(problem)
	print("PHASE15_END ", JSON.stringify({"cases": results, "errors": failures.size()}))
	quit(0 if failures.is_empty() else 1)

func run_cases() -> void:
	pass

func require(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func observe(id: String, checks: Dictionary, data: Dictionary) -> void:
	require(not results.has(id) and not checks.is_empty(), "Bad observation %s" % id)
	var hits := checks.values().count(true)
	var verdict := "CONFIRMED" if hits == checks.size() else ("NOT_REPRODUCED" if hits == 0 else "CONDITIONAL")
	results[id] = verdict
	print("PHASE15 ", JSON.stringify({"id": id, "verdict": verdict, "checks": checks, "observed": data}))

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func fresh(with_floor := true) -> void:
	if is_instance_valid(arena):
		arena.queue_free()
	await frames(2)
	arena = Node2D.new()
	root.add_child(arena)
	fighter_number = 0
	if with_floor:
		platform(Vector2.ZERO, 4500.0)

func platform(top: Vector2, width: float) -> void:
	var floor_body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(width, 40)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = top + Vector2(0, 20)
	arena.add_child(floor_body)

## A passive opponent keeps the real character physics and hit handling, with no bot decisions.
func fighter(id: String, x: float, y := -1.0, human := false) -> Node:
	var p: Node = FACTORY.create(id)
	p.position = Vector2(x, y)
	arena.add_child(p)
	fighter_number += 1
	p.setup(REGISTRY.get_characters()[id], fighter_number, human)
	p.is_dummy = not human
	p.ringout_y = 100000.0
	return p

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func near(a: float, b: float, epsilon := 0.0001) -> bool:
	return absf(a - b) <= epsilon

func move_count(p: Node, id: String) -> int:
	return int(p.move_counts.get(id, 0))
