extends SceneTree
## Runs the real Main scene with bots only and reports match health.
## Usage: godot --headless --path . --fixed-fps 60 -s tests/soak_match.gd -- --seconds=480 --seed=7 [--players=8] [--no-hazards]
## Prints status lines every 30 in-game seconds and one final "SOAK_RESULT {json}" line.

const MAIN_SCENE := "res://scenes/Main.tscn"
const STATUS_INTERVAL := 30.0
const FRAME_TIME := 1.0 / 60.0

var main: Node
var seconds := 480.0
var seed_value := -1
var player_count := 0
var hazards_on := true
var defeats := 0
var defeats_by_player: Dictionary = {}
var nan_positions := 0
var defeats_by_cause: Dictionary = {}
var elimination_log: Array[String] = []
var first_pvp_hit_time := -1.0
var sampled_frames := 0
var shared_realm_frames := 0
var pvp_hits := 0
var monster_hits := 0
var hazard_hits := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = float(arg.get_slice("=", 1))
		elif arg == "--no-hazards":
			hazards_on = false
		elif arg.begins_with("--players="):
			player_count = int(arg.get_slice("=", 1))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.get_slice("=", 1))
	call_deferred("_run")

func _run() -> void:
	if seed_value >= 0:
		seed(seed_value)
	main = load(MAIN_SCENE).instantiate()
	main.bots_only = true
	if seed_value >= 0:
		main.match_seed = seed_value
	main.realm_hazards = hazards_on
	if player_count > 0:
		main.player_count = player_count
	root.add_child(main)
	await process_frame
	for player in main.players:
		player.defeated.connect(_on_defeated)
		player.damaged.connect(_on_damaged)
	var frames := int(seconds / FRAME_TIME)
	var next_status := STATUS_INTERVAL
	var finished_early := false
	for frame in frames:
		await physics_frame
		var elapsed: float = main.director.match_elapsed
		if elapsed >= next_status:
			next_status += STATUS_INTERVAL
			_print_status(elapsed)
		_check_positions()
		if frame % 30 == 0:
			_sample_encounters()
		if main.get("match_over") == true:
			finished_early = true
			break
	_print_status(main.director.match_elapsed)
	var result := _collect_result(finished_early)
	print("SOAK_RESULT ", JSON.stringify(result))
	main.queue_free()
	await process_frame
	quit(0)

func _on_defeated(player: Node, attacker: Node) -> void:
	var cause := _attacker_kind(attacker)
	defeats_by_cause[cause] = int(defeats_by_cause.get(cause, 0)) + 1
	elimination_log.append("%s t=%.0f by %s ringouts=%d dmg_dealt=%.0f" % [player.display_name, main.director.match_elapsed, cause, player.respawn_count, player.damage_dealt])
	defeats += 1
	var key: String = player.display_name
	defeats_by_player[key] = int(defeats_by_player.get(key, 0)) + 1

func _check_positions() -> void:
	for player in main.players:
		if is_instance_valid(player) and (is_nan(player.global_position.x) or is_nan(player.global_position.y)):
			nan_positions += 1

func _print_status(elapsed: float) -> void:
	var alive := 0
	var realms: Array[String] = []
	for player in main.players:
		if is_instance_valid(player) and not player.is_defeated:
			alive += 1
		realms.append("%s@%d" % [player.display_name, player.realm_index + 1])
	print("[soak] t=%3.0fs phase=%s playable=%d alive=%d/%d nodes=%d defeats=%d %s" % [
		elapsed,
		main.director.get_phase_name(),
		main.director.get_playable_indices().size(),
		alive,
		main.players.size(),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		defeats,
		" ".join(realms)
	])

func _collect_result(finished_early: bool) -> Dictionary:
	var winner := ""
	if main.has_method("get_winner"):
		var winner_node: Node = main.get_winner()
		if is_instance_valid(winner_node):
			winner = winner_node.display_name
	return {
		"seconds_simulated": snappedf(main.director.match_elapsed, 0.1),
		"match_over": finished_early,
		"winner": winner,
		"reason": main.director.finish_reason,
		"players": main.players.size(),
		"defeats": defeats,
		"defeats_by_player": defeats_by_player,
		"playable_realms": main.director.get_playable_indices().size(),
		"nan_positions": nan_positions,
		"defeats_by_cause": defeats_by_cause,
		"first_pvp_hit": snappedf(first_pvp_hit_time, 0.1),
		"ringouts": _total_ringouts(),
		"souls": _souls_summary(),
		"eliminations": elimination_log,
		"pvp_hits": pvp_hits,
		"monster_hits": monster_hits,
		"hazard_hits": hazard_hits,
		"shared_realm_ratio": snappedf(float(shared_realm_frames) / maxf(float(sampled_frames), 1.0), 0.01),
		"moves": _moves_summary(),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	}

func _attacker_kind(attacker: Variant) -> String:
	if not is_instance_valid(attacker):
		return "environment"
	if attacker.is_in_group("players"):
		return "player"
	if attacker.is_in_group("realm_monsters"):
		return "monster"
	return "other"

## Counts only direct hits by source (PlayerBase.damaged), not ring-out or zone damage.
func _on_damaged(_player: Node, _amount: float, attacker: Variant, source: String) -> void:
	if source == "hit" and attacker == null:
		hazard_hits += 1
	if source != "hit":
		return
	var kind := _attacker_kind(attacker)
	if kind == "player":
		pvp_hits += 1
		if first_pvp_hit_time < 0.0:
			first_pvp_hit_time = main.director.match_elapsed
	elif kind == "monster":
		monster_hits += 1

## Fraction of living players that share a realm with at least one other living player.
func _sample_encounters() -> void:
	var counts: Dictionary = {}
	var living: Array[Node] = []
	for player in main.players:
		if is_instance_valid(player) and not player.is_defeated:
			living.append(player)
			counts[player.realm_index] = int(counts.get(player.realm_index, 0)) + 1
	for player in living:
		sampled_frames += 1
		if int(counts[player.realm_index]) >= 2:
			shared_realm_frames += 1

func _total_ringouts() -> int:
	var total := 0
	for player in main.players:
		if is_instance_valid(player):
			total += int(player.respawn_count)
	return total

## What the bots used, summed per character: {"frey": {"seats": 2, "damage": 410.5, "j": 310, ...}}
## (PlayerBase.move_counts; "seats" is how many fighters of that character played, "damage" what
## they dealt).
func _moves_summary() -> Dictionary:
	var result: Dictionary = {}
	for player in main.players:
		if not is_instance_valid(player):
			continue
		var id := str(player.character_id)
		if not result.has(id):
			result[id] = {"seats": 0}
		result[id]["seats"] = int(result[id]["seats"]) + 1
		result[id]["damage"] = snappedf(float(result[id].get("damage", 0.0)) + float(player.damage_dealt), 0.1)
		for key in player.move_counts:
			result[id][key] = snappedf(float(result[id].get(key, 0.0)) + float(player.move_counts[key]), 0.1)
	return result

func _souls_summary() -> Array[String]:
	var result: Array[String] = []
	for player in main.players:
		if is_instance_valid(player):
			result.append("%s:%d/%d" % [player.display_name, player.souls, player.soul_picks])
	return result
