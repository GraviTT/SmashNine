extends RefCounted
## Global scales (routine 2026-10-08 work; user: "공격 범위와 이펙트들이 지금보다 최소 2배",
## "맵 1.5배"; 2026-10-09 after playing: "공격 범위가 2배가 되니 좀 과도한 느낌이다. 1.5배로
## 변경하고, 맵은 그대로 둔다"). Fighters keep their size (1x art, 42x64 hurtbox); attacks and realms are
## measured against them through these numbers, so a scale can be tried or rolled back in
## one place.

## Attack reach and hit areas, projectiles, attack effects, bots' fighting distances
## (2.0 on 2026-10-08, 1.5 since 2026-10-09).
const COMBAT := 1.5
## Realm layouts: platform spans, portals, spawns, hazards, blast lines.
const WORLD := 1.5
## D62. Restore MOVE = 1.2, DASH = WORLD and ACTION_TEMPO = 1.0 for the old pace.
## Running, acceleration, braking and flight.
const MOVE := 1.08
## Slower combat dashes cover the same ground. Scale travel time inversely.
const DASH := WORLD * 0.9
const DASH_TIME := WORLD / DASH
## Wind-up and end lag only. Active time, hitstun and cooldowns use game seconds.
const ACTION_TEMPO := 1.15
## Jump heights follow the platform spacing.
const JUMP_HEIGHT := WORLD
## Gravity is a little stronger so the higher jumps do not float (air time x1.12).
const GRAVITY := 1.2
## Launch speeds for JUMP_HEIGHT x the height under GRAVITY x the pull: sqrt(1.5 * 1.2).
## Fall speed caps scale the same way so falls keep their shape.
const JUMP_SPEED := 1.3416
## Knockback travels as far as the realms grew, in the same time (speed and decay both
## scale), so ring-outs need the same share of a realm as before.
const KNOCKBACK := WORLD

## Attack offsets are measured from the body's centre (origin at the feet, 64 px hurtbox),
## so a chest-high slash stays chest-high while its reach grows by COMBAT, and an upward or
## downward attack reaches that much farther up or down.
const BODY_CENTRE := Vector2(0, -32)

static func tempo(seconds: float) -> float:
	return seconds * ACTION_TEMPO

static func attack_point(point: Vector2) -> Vector2:
	return BODY_CENTRE + (point - BODY_CENTRE) * COMBAT

static func attack_points(points: Array[Vector2]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for point in points:
		result.append(attack_point(point))
	return result
