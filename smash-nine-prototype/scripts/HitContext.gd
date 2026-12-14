extends RefCounted
## What is delivering the hit that is being applied right now.
## A swing's hit area raises `melee` round its apply_hit call: a fighter's swing (Attack.gd), a
## monster's (MonsterAttack.gd), Nova's flying body (NovaBodyHitbox.gd). Shots, beams, fields and
## the bursts a fighter sets off somewhere else (Luna's star burst, Rio's decoy: their hit areas
## carry the meta "ranged") do not.
## Riposte (a soul card) reads it: a parried swing stuns the foe who swung, a parried shot does not
## (2026-11-26, the lead's reading of D54's "패리에 성공하면 그 상대가 1초 기절한다": not a foe
## across the screen).

static var melee := 0

## Travel and knockback can point in opposite directions (Nova's beam).
## Only a guarding fighter needs the extra vector. Keep the ordinary hit
## interface for crystals, monsters and other destructible objects.
static func projectile_hit(body: Node, source: Node, damage: float, knockback: float, travel: Vector2, damage_type := "normal", push := Vector2.ZERO, stun := 0.0) -> Variant:
	var direction := travel if push.is_zero_approx() else push
	if body.has_method("apply_incoming_hit"):
		return body.apply_incoming_hit(source, damage, knockback, direction, damage_type, travel, stun)
	if stun > 0.0 and body.has_method("apply_stun_hit"):
		return body.apply_stun_hit(source, damage, knockback, direction, stun, damage_type)
	return body.apply_hit(source, damage, knockback, direction, damage_type)

## Activations increase for the caster's lifetime. Keep one number per live
## caster on each target, pruning retired fighters as new casters arrive.
static func accept_yuki_burst(seen: Dictionary[int, int], caster: Node, activation: int) -> bool:
	if not is_instance_valid(caster):
		return false
	var id := caster.get_instance_id()
	if activation <= seen.get(id, -1):
		return false
	if not seen.has(id):
		for other: int in seen.keys():
			if not is_instance_id_valid(other):
				seen.erase(other)
	seen[id] = activation
	return true
